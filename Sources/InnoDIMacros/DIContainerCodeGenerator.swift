import SwiftSyntax
import SwiftSyntaxBuilder

/// Raised by codegen helpers when they encounter an invariant that the
/// validator was supposed to reject earlier. Callers at the macro
/// expansion boundary convert this into an `internalCodegenInvariant`
/// diagnostic so the user sees a clear "please file a bug" message
/// instead of an anonymous macro plugin crash.
struct CodegenInvariantError: Error {
    let description: String
}

struct DIContainerCodeGenerator {
    /// Exercise the same throwing factory/dependency builders as emission,
    /// without constructing syntax that the member-attribute role discards.
    static func validateInitialization(for model: DIContainerExpansionModel) throws {
        let initializationPlan = try DIContainerInitializationPlan(model: model)
        _ = try makeInitDecl(
            sharedMembers: model.sharedMembers,
            syncSharedMembers: model.syncSharedMembers,
            asyncSharedMembers: model.asyncSharedMembers,
            initializationPlan: initializationPlan,
            inputMembers: model.inputMembers,
            transientMembers: model.transientMembers,
            subContainerMembers: model.subContainerMembers,
            accessLevel: model.accessLevel,
            mainActorEnabled: model.isMainActor,
            validateDAGEnabled: model.options.validateDAG,
            emittingStatements: false
        )
    }

    static func generateInit(
        for model: DIContainerExpansionModel,
        prependingInitializationMARK: Bool = true
    ) throws -> DeclSyntax {
        let initializationPlan = try DIContainerInitializationPlan(model: model)
        let initDecl = try makeInitDecl(
            sharedMembers: model.sharedMembers,
            syncSharedMembers: model.syncSharedMembers,
            asyncSharedMembers: model.asyncSharedMembers,
            initializationPlan: initializationPlan,
            inputMembers: model.inputMembers,
            transientMembers: model.transientMembers,
            subContainerMembers: model.subContainerMembers,
            accessLevel: model.accessLevel,
            mainActorEnabled: model.isMainActor,
            validateDAGEnabled: model.options.validateDAG
        )
        if prependingInitializationMARK {
            return initDecl.prependingMARK("// MARK: - Initialization")
        }
        return initDecl
    }

    /// Generates the full member set: primary init + (if applicable) `Overrides`
    /// struct + convenience init + 4 `withOverrides` effect overloads.
    ///
    /// All valid `@DIContainer` types synthesize the complete overrides
    /// scaffolding. A user-defined nested `Overrides` type is rejected before
    /// this path. Input-only and empty containers receive an empty builder so
    /// parents can always forward `@SubContainer` override closures into child
    /// containers.
    ///
    /// Each generated declaration is prefixed with a `// MARK:` comment so
    /// that consumers expanding the macro in Xcode (or reading recorded
    /// snapshots in code review) can scan the four logical sections —
    /// initialization, overrides builder, convenience init, withOverrides
    /// effect overloads — without parsing the whole expansion.
    static func generateAll(
        for model: DIContainerExpansionModel,
        prependingInitializationMARK: Bool = true
    ) throws -> [DeclSyntax] {
        var decls: [DeclSyntax] = []

        // `.transient` sub-containers are backed by a stored builder closure
        // that `_InnoDISubContainerAccessor` emits. The init connects it to a
        // dependency-only resolver context after every peer is initialized;
        // no whole-container snapshot is retained.

        decls.append(
            try generateInit(
                for: model,
                prependingInitializationMARK: prependingInitializationMARK
            )
        )

        let prewarmDecls = makeTypedPrewarmDecls(model: model)
        for (index, declaration) in prewarmDecls.enumerated() {
            decls.append(index == 0
                ? declaration.prependingMARK("// MARK: - On-Demand Prewarming")
                : declaration)
        }

        if let close = try makeCloseAsyncProvidersDecl(model: model) {
            decls.append(
                close.prependingMARK("// MARK: - Async Provider Lifetime")
            )
        }

        let featureRootHelpers = makeFeatureRootHelperDecls(
            subContainerMembers: model.subContainerMembers,
            accessLevel: model.accessLevel,
            isMainActor: model.isMainActor
        )
        for (index, helper) in featureRootHelpers.enumerated() {
            if index == 0 {
                decls.append(helper.prependingMARK("// MARK: - SwiftUI Feature Roots"))
            } else {
                decls.append(helper)
            }
        }

        decls.append(
            makeOverridesStructDecl(model: model)
                .prependingMARK("// MARK: - Overrides Builder")
        )
        decls.append(makeMountOverridesAliasDecl(model: model))
        decls.append(
            makeConvenienceInitDecl(model: model)
                .prependingMARK("// MARK: - Convenience Init with Overrides")
        )

        // The four withOverrides effect overloads form one logical group.
        // The first overload carries the group's `// MARK: -` header; each
        // subsequent overload carries a sub-MARK that names its effect
        // shape so reviewers can see which variant they are looking at.
        decls.append(contentsOf: makeWithOverridesMethods(model: model))
        if model.options.generateOwned {
            decls.append(contentsOf: try makeOwnedContainerDecls(model: model))
        }

        return decls
    }
}

/// The generated method that closes every asynchronous on-demand provider.
let closeAsyncProvidersMethodName = "closeAsyncProviders"

/// Closes each asynchronous on-demand provider cell in reverse dependency order.
///
/// A non-main-actor container is an arbitrary, possibly non-`Sendable` value,
/// so the method runs on the caller's executor instead of sending `self`.
private func makeCloseAsyncProvidersDecl(
    model: DIContainerExpansionModel
) throws -> DeclSyntax? {
    guard !model.asyncOnDemandMembers.isEmpty else { return nil }
    let members = try DIContainerInitializationPlan.asyncTeardownMembers(model: model)
    guard !members.isEmpty else { return nil }

    let accessPrefix = model.accessLevel.map { "\($0) " } ?? ""
    let actorPrefix = model.isMainActor ? "@_Concurrency.MainActor\n" : ""
    let isolationModifier = model.isMainActor ? "" : "nonisolated(nonsending) "
    let closes = members.map { member in
        "await self._storage_\(member.name)!.close()"
    }.joined(separator: "\n")

    return DeclSyntax(
        stringLiteral: """
        \(actorPrefix)\(accessPrefix)\(isolationModifier)func \(closeAsyncProvidersMethodName)() async {
            \(closes)
        }
        """
    )
}

/// Tracks an async `Task`-based binding introduced by `makeInitDecl` so that
/// downstream factory/dependency expression builders can emit
/// `await <task>.value` (or `try await`) references in the correct order.
internal struct AsyncTaskBinding {
    let name: String
    let providerName: String
    let isThrowing: Bool
}

/// Nonthrowing statements are lazy in validation-only mode. Throwing builders
/// are deliberately evaluated before append so their invariant checks cannot
/// disappear. No process-wide cache or retained expansion model is involved.
private struct InitStatementBuffer {
    let emitting: Bool
    var items: [CodeBlockItemSyntax] = []

    mutating func append(_ statement: @autoclosure () -> CodeBlockItemSyntax) {
        if emitting { items.append(statement()) }
    }

    mutating func append(contentsOf statements: [CodeBlockItemSyntax]) {
        if emitting { items.append(contentsOf: statements) }
    }
}

private func makeInitDecl(
    sharedMembers: [ProvideMemberModel],
    syncSharedMembers: [ProvideMemberModel],
    asyncSharedMembers: [ProvideMemberModel],
    initializationPlan: DIContainerInitializationPlan,
    inputMembers: [ProvideMemberModel],
    transientMembers: [ProvideMemberModel],
    subContainerMembers: [SubContainerMemberModel],
    accessLevel: String?,
    mainActorEnabled: Bool,
    validateDAGEnabled: Bool,
    emittingStatements: Bool = true
) throws -> DeclSyntax {
    let modifiers = accessModifiers(accessLevel)
    var params: [FunctionParameterSyntax] = []
    let allowUnresolvedDependencyFallback = !validateDAGEnabled
    let fallbackOverrideNames = Set(sharedMembers.map(\.name) + transientMembers.map(\.name))

    // Start with deferred wrappers consumed by shared construction. A
    // transient target's detached resolver may itself contain deferred edges,
    // so walk only the hard-transient portion reachable from those roots and
    // add its Lazy/Provider targets. Unrelated transient accessors keep their
    // allocation-free direct path.
    // Name-keyed lookups keep the first member: duplicate managed names are
    // rejected before codegen, and a trap would crash the compiler plugin.
    let transientMembersByNameForDeferredPlanning = Dictionary(
        transientMembers.map { ($0.name, $0) },
        uniquingKeysWith: { first, _ in first }
    )
    var initTimeDeferredTargetNames = Set(
        sharedMembers.flatMap {
            $0.softClosureDependencies + $0.providerClosureDependencies
        }
    )
    var pendingDetachedSourceNames = Array(initTimeDeferredTargetNames)
    var visitedDetachedSourceNames = Set<String>()
    while let name = pendingDetachedSourceNames.popLast() {
        guard let transient = transientMembersByNameForDeferredPlanning[name],
              !transient.isAsyncFactory,
              visitedDetachedSourceNames.insert(name).inserted else {
            continue
        }
        let nestedDeferredNames = transient.softClosureDependencies
            + transient.providerClosureDependencies
        initTimeDeferredTargetNames.formUnion(nestedDeferredNames)
        pendingDetachedSourceNames.append(contentsOf: nestedDeferredNames)
        pendingDetachedSourceNames.append(contentsOf: transient.hardClosureDependencies)
        pendingDetachedSourceNames.append(contentsOf: transient.withDependencies)
    }
    let allPossibleDeferredTargets = inputMembers + sharedMembers + transientMembers
    let deferredTargetMembers = allPossibleDeferredTargets.filter { member in
        initTimeDeferredTargetNames.contains(member.name)
            && member.supportsLazySoftTarget
    }
    let deferredTargetNameSet = Set(deferredTargetMembers.map(\.name))
    let hasTransientSubContainer = subContainerMembers.contains(where: { $0.scope == .transient })

    for member in inputMembers {
        let param = FunctionParameterSyntax(
            firstName: .identifier(member.name),
            secondName: nil,
            colon: .colonToken(),
            type: inputParameterType(for: member),
            ellipsis: nil,
            defaultValue: nil,
            trailingComma: .commaToken()
        )
        params.append(param)
    }

    for member in sharedMembers {
        let param = FunctionParameterSyntax(
            firstName: .identifier(member.name),
            secondName: nil,
            colon: .colonToken(),
            type: optionalParameterType(for: member.type),
            ellipsis: nil,
            defaultValue: InitializerClauseSyntax(value: NilLiteralExprSyntax()),
            trailingComma: .commaToken()
        )
        params.append(param)
    }

    for member in transientMembers {
        let param = FunctionParameterSyntax(
            firstName: .identifier(member.name),
            secondName: nil,
            colon: .colonToken(),
            type: optionalParameterType(for: member.type),
            ellipsis: nil,
            defaultValue: InitializerClauseSyntax(value: NilLiteralExprSyntax()),
            trailingComma: .commaToken()
        )
        params.append(param)
    }

    // Two parameters per `@SubContainer` member — a direct
    // replacement (`<name>: Child? = nil`) and a trailing-closure override
    // block forwarded into the child's own convenience init
    // (`<name>Overrides: ((inout Child._InnoDIMountOverrides) -> Void)? = nil`). Both
    // default to `nil` so existing call sites stay unchanged; the Overrides
    // builder threads named values in via the convenience init.
    for member in subContainerMembers {
        let directType = optionalParameterType(for: member.type)
        let childTypeDescription = member.type.trimmedDescription
        let applyTypeSyntax = overrideApplyClosureType(
            overridesTypeDescription: "\(childTypeDescription).\(innoDIMountOverridesTypeName)",
            isMainActor: mainActorEnabled,
            isOptional: true
        )

        let directParam = FunctionParameterSyntax(
            firstName: .identifier(member.name),
            secondName: nil,
            colon: .colonToken(),
            type: directType,
            ellipsis: nil,
            defaultValue: InitializerClauseSyntax(value: NilLiteralExprSyntax()),
            trailingComma: .commaToken()
        )
        params.append(directParam)

        let applyParam = FunctionParameterSyntax(
            firstName: .identifier(member.overrideClosureName),
            secondName: nil,
            colon: .colonToken(),
            type: applyTypeSyntax,
            ellipsis: nil,
            defaultValue: InitializerClauseSyntax(value: NilLiteralExprSyntax()),
            trailingComma: .commaToken()
        )
        params.append(applyParam)
    }

    params.append(
        FunctionParameterSyntax(
            firstName: .identifier("_innoDITrace"),
            secondName: nil,
            colon: .colonToken(),
            type: TypeSyntax(stringLiteral: "DITraceContext"),
            ellipsis: nil,
            defaultValue: InitializerClauseSyntax(
                value: ExprSyntax(
                    MemberAccessExprSyntax(name: .identifier("disabled"))
                )
            ),
            trailingComma: nil
        )
    )

    let signature = FunctionSignatureSyntax(
        parameterClause: FunctionParameterClauseSyntax(parameters: FunctionParameterListSyntax(params))
    )

    var statements = InitStatementBuffer(emitting: emittingStatements)
    var resolvedDependencyExpressions: [String: ExprSyntax] = [:]
    var taskBindings: [String: AsyncTaskBinding] = [:]
    var availableDependencyExpressions: [String: ExprSyntax] = [:]
    let asyncResolvedTargetNames = Set(
        asyncSharedMembers.flatMap { member in
            member.closureParameterReferences
                .filter { $0.kind == .hard }
                .map(\.name)
        }
    )
    // An async task can retain these cells alongside the original container.
    // Check both payloads and captures, including transitive on-demand inputs.
    // Main-actor factories stay on their actor and keep unrestricted handles.
    var sendableOnDemandNames = mainActorEnabled ? Set<String>() : asyncResolvedTargetNames
    var pendingSendableNames = Array(sendableOnDemandNames)
    let onDemandMembersByName = Dictionary(
        syncSharedMembers
            .filter { $0.initialization == .onDemand }.map { ($0.name, $0) },
        uniquingKeysWith: { first, _ in first }
    )
    while let name = pendingSendableNames.popLast() {
        guard let member = onDemandMembersByName[name] else { continue }
        for dependency in member.explicitDependencies {
            if sendableOnDemandNames.insert(dependency).inserted {
                pendingSendableNames.append(dependency)
            }
        }
    }
    let onDemandHardDependencyNames = Set(
        syncSharedMembers
            .filter { $0.initialization == .onDemand }
            .flatMap(\.explicitDependencies)
    )

    if !deferredTargetMembers.isEmpty || hasTransientSubContainer {
        statements.append(
            CodeBlockItemSyntax(item: .decl(makeDeferredCellSupportDecl()))
        )
    }

    if !syncSharedMembers.isEmpty
        || !asyncSharedMembers.isEmpty
        || !transientMembers.isEmpty {
        statements.append(
            """
            let _innoDITraceOwner = _InnoDITraceOwner(
                context: _innoDITrace,
                containerType: Self.self
            )
            """
        )
        for member in syncSharedMembers where member.initialization != .onDemand {
            statements.append("self._innoDITraceOwner_\(raw: member.name) = _innoDITraceOwner")
        }
        // Asynchronous on-demand cells retain the owner themselves.
        for member in asyncSharedMembers + transientMembers
            where !member.isAsyncOnDemand {
            statements.append("self._innoDITraceOwner_\(raw: member.name) = _innoDITraceOwner")
        }
    }

    // Declare one local reference box per soft-target member. These boxes are
    // `let` bindings wrapping a class instance, so the Lazy wrappers we emit
    // below can resolve after init completes, even though factories that
    // capture the box run before the target storage is assigned. For struct
    // containers, this avoids the "cannot capture self in init" problem
    // entirely because the box is a local `let`, not a reference to `self`.
    for target in deferredTargetMembers {
        statements.append(
            CodeBlockItemSyntax(item: .decl(makeLazyCellDecl(name: target.name, type: target.type)))
        )
    }

    for member in inputMembers {
        let storageName = "_storage_\(member.name)"
        statements.append(CodeBlockItemSyntax(item: .expr(assignExpr(targetName: storageName, valueName: member.name))))
        if onDemandHardDependencyNames.contains(member.name) {
            availableDependencyExpressions[member.name] = ExprSyntax(
                DeclReferenceExprSyntax(baseName: .identifier(member.name))
            )
        }

        if asyncResolvedTargetNames.contains(member.name) {
            resolvedDependencyExpressions[member.name] = ExprSyntax(
                DeclReferenceExprSyntax(baseName: .identifier(member.name))
            )
        }

        if deferredTargetNameSet.contains(member.name) {
            // _innoDILazyCell_<name>.store(self._storage_<name>)
            statements.append(
                CodeBlockItemSyntax(item: .expr(makeLazyCellStoreExpr(name: member.name, storageName: storageName)))
            )
        }
    }

    let inputStorageNames = inputMembers.map { "_storage_\($0.name)" }
    for (index, member) in initializationPlan.syncShared.enumerated() {
        let availableStorageNames = inputStorageNames + initializationPlan.syncShared.prefix(index).map { "_storage_\($0.name)" }
        let factoryExpr = try makeFactoryExpr(
            member: member,
            availableNames: availableStorageNames,
            availableExpressions: availableDependencyExpressions,
            deferredTargetNameSet: deferredTargetNameSet,
            fallbackOverrideNames: fallbackOverrideNames,
            allowUnresolvedDependencyFallback: allowUnresolvedDependencyFallback
        )

        let storageName = "_storage_\(member.name)"
        if member.initialization == .onDemand {
            let cellName = "_innoDIOnDemand_\(member.name)"
            let typeDescription = member.type.trimmedDescription
            let isSendableCell = sendableOnDemandNames.contains(member.name)
            let cellType = isSendableCell ? "_InnoDISendableSharedCell" : "_InnoDISharedCell"
            statements.append("""
                let \(raw: cellName): InnoDI.\(raw: cellType)<\(raw: typeDescription)> = if let _innoDIOverride = \(raw: member.name) {
                    InnoDI.\(raw: cellType)(
                        traceOwner: _innoDITraceOwner,
                        providerName: "\(raw: member.name)",
                        value: _innoDIOverride
                    )
                } else {
                    InnoDI.\(raw: cellType)(
                        traceOwner: _innoDITraceOwner,
                        providerName: "\(raw: member.name)"
                    ) { \(factoryExpr) }
                }
                """)
            statements.append(
                CodeBlockItemSyntax(
                    item: .expr(
                            assignExprWithValue(
                                targetName: storageName,
                                value: isSendableCell
                                    ? ExprSyntax(MemberAccessExprSyntax(
                                        base: DeclReferenceExprSyntax(baseName: .identifier(cellName)),
                                        declName: DeclReferenceExprSyntax(baseName: .identifier("isolated"))
                                    ))
                                    : ExprSyntax(DeclReferenceExprSyntax(baseName: .identifier(cellName)))
                        )
                    )
                )
            )
            let valueExpression: ExprSyntax = "\(raw: cellName).value()"
            availableDependencyExpressions[member.name] = valueExpression
        } else {
            let traceSpanName = "_innoDITraceSpan_\(member.name)"
            let resolvedValueName = "_innoDIResolved_\(member.name)"
            statements.append("""
                if let _innoDIOverride = \(raw: member.name) {
                    self.\(raw: storageName) = _innoDITraceOwner.overridden(
                        member: "\(raw: member.name)",
                        value: _innoDIOverride
                    )
                } else {
                    let \(raw: traceSpanName) = _innoDITraceOwner.start(
                        member: "\(raw: member.name)"
                    )
                    let \(raw: resolvedValueName) = \(factoryExpr)
                    _innoDITraceOwner.finish(.success, span: \(raw: traceSpanName))
                    self.\(raw: storageName) = \(raw: resolvedValueName)
                }
                """)
            if onDemandHardDependencyNames.contains(member.name) {
                let localName = "_innoDIOnDemandDependency_\(member.name)"
                statements.append(
                    CodeBlockItemSyntax(
                        item: .decl(
                            letBinding(
                                name: localName,
                                value: makeProviderStorageReadExpr(
                                    name: storageName
                                )
                            )
                        )
                    )
                )
                availableDependencyExpressions[member.name] = ExprSyntax(
                    DeclReferenceExprSyntax(baseName: .identifier(localName))
                )
            }
        }

        if asyncResolvedTargetNames.contains(member.name) {
            if member.initialization == .onDemand,
               let expression = availableDependencyExpressions[member.name] {
                // Keep the shared-cell read inside the async task's live
                // factory branch so a direct async override does not trigger
                // an otherwise unused on-demand dependency.
                resolvedDependencyExpressions[member.name] = expression
            } else {
                let resolvedName = "_innoDIResolved_\(member.name)"
                let resolvedDecl = letBinding(
                    name: resolvedName,
                    value: makeProviderStorageReadExpr(name: storageName)
                )
                statements.append(CodeBlockItemSyntax(item: .decl(resolvedDecl)))
                resolvedDependencyExpressions[member.name] = ExprSyntax(
                    DeclReferenceExprSyntax(baseName: .identifier(resolvedName))
                )
            }
        }

        if deferredTargetNameSet.contains(member.name) {
            if member.initialization == .onDemand {
                let cellName = "_innoDIOnDemand_\(member.name)"
                let bind: CodeBlockItemSyntax = """
                    _innoDILazyCell_\(raw: member.name).bindResolver {
                        \(raw: cellName).value()
                    }
                    """
                statements.append(bind)
            } else {
                statements.append(
                    CodeBlockItemSyntax(item: .expr(makeLazyCellStoreExpr(name: member.name, storageName: storageName)))
                )
            }
        }
    }

    for member in transientMembers {
        let overrideName = "_override_\(member.name)"
        statements.append(CodeBlockItemSyntax(item: .expr(assignExpr(targetName: overrideName, valueName: member.name))))
    }

    // Sub-container storage.
    //
    // `.shared` children are built (or replaced by an override) exactly
    // once here and assigned to `_storage_sub_<name>`.
    //
    // `.transient` children capture a closure in `_innoDISubBuild_<name>`
    // (a `private let` peer emitted by `_InnoDISubContainerAccessor`). The
    // closure initially resolves through an init-local cell. Once every peer
    // is initialized, that cell is bound to a dependency-only context below.
    let autoWireParentMemberNames = (inputMembers + sharedMembers + transientMembers).map(\.name)
    let onDemandParentMemberNames = Set(
        syncSharedMembers
            .filter { $0.initialization == .onDemand }
            .map(\.name)
    )
    for member in subContainerMembers {
        statements.append(contentsOf: makeSubContainerInitStatements(
            member: member,
            autoWireParentMemberNames: autoWireParentMemberNames,
            onDemandParentMemberNames: onDemandParentMemberNames
        ))
    }
    if hasTransientSubContainer {
        for member in subContainerMembers where member.scope == .transient {
            statements.append(
                CodeBlockItemSyntax(
                    item: .decl(
                        makeDeferredCellDecl(
                            cellName: "_innoDISubBuildCell_\(member.name)",
                            memberName: member.name,
                            type: member.type
                        )
                    )
                )
            )
            let assignBuildClosure: CodeBlockItemSyntax = """
                self._innoDISubBuild_\(raw: member.name) = {
                    _innoDISubBuildCell_\(raw: member.name).resolve()
                }
                """
            statements.append(assignBuildClosure)
        }

    }

    // Build dependency-only contexts after synchronous storage is initialized.
    // Inputs are captured from their init parameters. Eager shared values are
    // copied into locals; on-demand shared dependencies retain their cell and
    // remain unevaluated until a transient resolver actually asks for them.
    let transientDeferredTargetMembers = transientMembers.filter { deferredTargetNameSet.contains($0.name) }
    if !transientDeferredTargetMembers.isEmpty || hasTransientSubContainer {
        let transientMembersByName = Dictionary(
            transientMembers.map { ($0.name, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var detachedRequiredStableNames = Set<String>()
        var pendingDetachedNames = transientDeferredTargetMembers.map(\.name)
        for member in subContainerMembers where member.scope == .transient {
            pendingDetachedNames.append(contentsOf: resolvedSubContainerArguments(
                member: member,
                autoWireParentMemberNames: autoWireParentMemberNames
            ).map(\.parentName))
        }
        var visitedDetachedTransientNames = Set<String>()
        while let name = pendingDetachedNames.popLast() {
            guard let transient = transientMembersByName[name],
                  !transient.isAsyncFactory else {
                detachedRequiredStableNames.insert(name)
                continue
            }
            guard visitedDetachedTransientNames.insert(name).inserted else {
                continue
            }
            let hardNames = transient.hardClosureDependencies
                + transient.withDependencies
            pendingDetachedNames.append(contentsOf: hardNames)
        }

        var detachedStableExpressions: [String: ExprSyntax] = [:]
        for member in inputMembers {
            detachedStableExpressions[member.name] = ExprSyntax(
                DeclReferenceExprSyntax(baseName: .identifier(member.name))
            )
        }
        for member in syncSharedMembers
            where detachedRequiredStableNames.contains(member.name) {
            if member.initialization == .onDemand {
                detachedStableExpressions[member.name] = "_innoDIOnDemand_\(raw: member.name).value()"
            } else {
                let localName = "_innoDIResolverValue_\(member.name)"
                statements.append(
                    CodeBlockItemSyntax(
                        item: .decl(
                            letBinding(
                                name: localName,
                                value: makeProviderStorageReadExpr(
                                    name: "_storage_\(member.name)"
                                )
                            )
                        )
                    )
                )
                detachedStableExpressions[member.name] = ExprSyntax(
                    DeclReferenceExprSyntax(baseName: .identifier(localName))
                )
            }
        }

        statements.append(contentsOf: try makeDetachedTransientResolverStatements(
            members: transientMembers.filter { visitedDetachedTransientNames.contains($0.name) },
            stableExpressions: detachedStableExpressions,
            deferredTargetNameSet: deferredTargetNameSet,
            fallbackOverrideNames: fallbackOverrideNames,
            allowUnresolvedDependencyFallback: allowUnresolvedDependencyFallback
        ))
        for member in transientDeferredTargetMembers {
            statements.append(
                """
                _innoDILazyCell_\(raw: member.name).bindResolver(_innoDIResolver_\(raw: member.name))
                """
            )
        }

        for member in subContainerMembers where member.scope == .transient {
            let childTypeDesc = member.type.trimmedDescription
            let selectedArguments = resolvedSubContainerArguments(
                member: member,
                autoWireParentMemberNames: autoWireParentMemberNames
            )
            var parentExpressions = detachedStableExpressions
            for parentName in selectedArguments.map(\.parentName)
                where parentExpressions[parentName] == nil {
                guard let transient = transientMembersByName[parentName],
                      !transient.isAsyncFactory else {
                    continue
                }
                parentExpressions[parentName] = "_innoDIResolver_\(raw: transient.name)()"
            }
            let baseInitializer = subContainerInitializerExpr(
                childType: member.type,
                argumentMappings: selectedArguments,
                parentMemberExpressions: parentExpressions
            )
            let overrideInitializer = subContainerInitializerExpr(
                childType: member.type,
                argumentMappings: selectedArguments,
                trailingOverrideExpression: ExprSyntax(
                    DeclReferenceExprSyntax(baseName: .identifier("_innoDIApply"))
                ),
                parentMemberExpressions: parentExpressions
            )
            // Parent inputs are referenced by their bare initializer
            // parameter names inside the override branch, so its binding must
            // stay in the reserved namespace.
            let assignStmt: CodeBlockItemSyntax = """
                _innoDISubBuildCell_\(raw: member.name).bindResolver { () -> \(raw: childTypeDesc) in
                    if let direct = \(raw: member.name) {
                        return direct
                    }
                    if let _innoDIApply = \(raw: member.overrideClosureName) {
                        return \(overrideInitializer)
                    }
                    return \(baseInitializer)
                }
                """
            statements.append(assignStmt)
        }
    }

    // A task may execute as soon as it is created. Finish every deferred
    // resolver binding first, including detached transient dependency contexts,
    // so no generated async factory can race initialization of a captured cell.
    for member in initializationPlan.asyncShared {
        let createExpr = try makeAsyncFactoryExpr(
            member: member,
            resolvedDependencyExpressions: resolvedDependencyExpressions,
            taskBindings: taskBindings,
            deferredTargetNameSet: deferredTargetNameSet,
            fallbackOverrideNames: fallbackOverrideNames,
            allowUnresolvedDependencyFallback: allowUnresolvedDependencyFallback
        )

        let awaitedFactoryExpr: ExprSyntax = member.asyncFactoryIsThrowing
            ? "try await \(createExpr)"
            : "await \(createExpr)"

        if member.isAsyncOnDemand {
            // Nothing starts here. The cell's owned task runs the factory on
            // the first read, and later async members await the same cell.
            let cellName = "_innoDIOnDemandAsync_\(member.name)"
            let typeDescription = member.type.trimmedDescription
            let isolation = mainActorEnabled ? "@_Concurrency.MainActor in\n" : ""
            statements.append("""
                let \(raw: cellName): InnoDI._InnoDIAsyncSharedCell<\(raw: typeDescription)> = if let _innoDIOverride = \(raw: member.name) {
                    InnoDI._InnoDIAsyncSharedCell(
                        traceOwner: _innoDITraceOwner,
                        providerName: "\(raw: member.name)",
                        value: _innoDIOverride
                    )
                } else {
                    InnoDI._InnoDIAsyncSharedCell(
                        traceOwner: _innoDITraceOwner,
                        providerName: "\(raw: member.name)"
                    ) { \(raw: isolation)\(awaitedFactoryExpr) }
                }
                """)
            statements.append(
                CodeBlockItemSyntax(
                    item: .expr(
                        assignExpr(
                            targetName: "_storage_\(member.name)",
                            valueName: cellName
                        )
                    )
                )
            )
            resolvedDependencyExpressions[member.name] = "try await \(raw: cellName).value()"
            continue
        }

        let taskName = "_innoDITask_\(member.name)"
        let traceSpanName = "_innoDITraceSpan_\(member.name)"
        let successType = taskSuccessTypeDescription(for: member.type)
        let failureType = member.asyncFactoryIsThrowing ? "Error" : "Never"

        let traceSpanDecl: DeclSyntax = """
            let \(raw: traceSpanName) = _innoDITraceOwner.start(
                member: "\(raw: member.name)"
            )
            """
        statements.append(CodeBlockItemSyntax(item: .decl(traceSpanDecl)))

        let taskDecl = makeAsyncTaskDecl(
            taskName: taskName,
            overrideName: member.name,
            providerName: member.name,
            traceSpanName: traceSpanName,
            successType: successType,
            failureType: failureType,
            awaitedFactoryExpr: awaitedFactoryExpr
        )
        statements.append(CodeBlockItemSyntax(item: .decl(taskDecl)))

        let storageName = "_storage_task_\(member.name)"
        statements.append(CodeBlockItemSyntax(item: .expr(assignExpr(targetName: storageName, valueName: taskName))))

        taskBindings[member.name] = AsyncTaskBinding(
            name: taskName,
            providerName: member.name,
            isThrowing: member.asyncFactoryIsThrowing
        )
    }

    let initDecl = InitializerDeclSyntax(
        attributes: mainActorEnabled ? mainActorAttributeList() : AttributeListSyntax([]),
        modifiers: modifiers,
        signature: signature,
        body: CodeBlockSyntax(statements: CodeBlockItemListSyntax(statements.items))
    )

    return DeclSyntax(initDecl)
}
