import InnoDICore
import SwiftSyntax

/// A pending ownership reference discovered inside a `@DIContainer` body:
/// "this parent owns a child container of this written type". The type
/// description is whatever the author wrote at the `@SubContainer` property
/// site — `FeatureContainer`, `Feature.Container`, `NestedModule.Scope`,
/// etc. The CLI resolves these into concrete parent→child container IDs
/// after every container has been catalogued.
struct PendingSubContainerReference {
    enum OwnershipKind: Equatable {
        case subContainer
        case assistedFactory
    }
    /// Stable ID of the parent container node.
    let parentID: String
    /// Dotted semantic path of the parent container (used for diagnostics
    /// and disambiguation when the same type name appears under multiple
    /// namespaces).
    let parentSemanticPath: String
    /// Identity of the file that declares the parent: the relative path in
    /// root-path analysis, the target-qualified source identity otherwise.
    /// Resolution uses it to prefer a file-private namesake in that file.
    let sourceFile: String
    /// Parent member name (e.g. `feature`) — threaded into the edge label
    /// so "owns" edges are readable in the graph.
    let memberName: String
    /// Type text as written at the `@SubContainer` declaration
    /// (`"FeatureContainer"`, `"ChildAlias"`, `"FeatureContainer<T>"`, …).
    /// Used for diagnostics when the type cannot be normalized into a
    /// semantic reference.
    let childDisplayName: String
    /// Normalized semantic reference for the child when the written type
    /// shape is supported by the shared resolver. `nil` for excluded forms
    /// such as generic specializations.
    let childReference: SemanticTypeReference?
    let ownershipKind: OwnershipKind
    let bindingPairs: [SubContainerBindingArgument]
    let usesImplicitSameNameWiring: Bool
}

struct PendingMultibindingContribution {
    let containerID: String
    let collectionName: String
    let contributorName: String
    let order: Int
}

private struct PendingCollectionContract {
    let providerID: String
    let kind: DependencyGraphProvider.CollectionContract.Kind
    let entries: [CollectionMetadataEntryArgument]
}

struct ContainerDeclarationOccurrence: Hashable, Sendable {
    let containerID: String
    let source: DependencyGraphProvider.SourceLocation
    let isConditional: Bool
    /// Identity of the declaring file, as passed to `walkFile`.
    let sourceFile: String
    let semanticPath: String
    /// The declaration or an enclosing type is `private` or `fileprivate`,
    /// so Swift confines the name to the declaring file.
    let isFileScoped: Bool
}

final class ContainerCollector: SyntaxVisitor, DeclarationPathTracking {
    var nodes: [DependencyGraphNode] = []
    var declarationOccurrences: [ContainerDeclarationOccurrence] = []
    var typeAliases: [SemanticTypeAliasRecord] = []
    /// `@SubContainer` references collected while walking each container
    /// body. Resolved into graph edges by `resolveSubContainerReferences`
    /// once every container has been visited.
    var subContainerReferences: [PendingSubContainerReference] = []
    var multibindingContributions: [PendingMultibindingContribution] = []
    var providers: [DependencyGraphProvider] = []
    /// Simple names of every type and typealias the walked files declare, at
    /// any nesting level. Root-path analysis uses them to tell a module
    /// qualifier from an enclosing type.
    var declaredTypeNames: Set<String> = []

    private let moduleIdentity: String?
    private var currentRelativeFilePath: String = ""
    private var sourceLocationConverter: SourceLocationConverter?
    private var currentDiagnosticFilePath: String = ""
    private var conditionalCompilationDepth = 0
    private var fileQualifiedPaths: Set<String> = []
    /// Parallel to `declarationPath`: whether each enclosing declaration is
    /// `private` or `fileprivate`.
    private var fileScopeStack: [Bool] = []
    var declarationPath: [String] = []

    override init(viewMode: SyntaxTreeViewMode = .sourceAccurate) {
        moduleIdentity = nil
        super.init(viewMode: viewMode)
    }

    init(
        moduleIdentity: String,
        viewMode: SyntaxTreeViewMode = .sourceAccurate
    ) {
        self.moduleIdentity = moduleIdentity
        super.init(viewMode: viewMode)
    }

    override func visit(_ node: IfConfigDeclSyntax) -> SyntaxVisitorContinueKind {
        conditionalCompilationDepth += 1
        return .visitChildren
    }

    override func visitPost(_ node: IfConfigDeclSyntax) {
        conditionalCompilationDepth -= 1
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        visitContainerDeclaration(node, name: node.name.text)
    }

    override func visitPost(_ node: StructDeclSyntax) {
        endContainerDeclarationContext()
    }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        visitContainerDeclaration(node, name: node.name.text)
    }

    override func visitPost(_ node: ClassDeclSyntax) {
        endContainerDeclarationContext()
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        visitContainerDeclaration(node, name: node.name.text)
    }

    override func visitPost(_ node: ActorDeclSyntax) {
        endContainerDeclarationContext()
    }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        visitContainerDeclaration(node, name: node.name.text)
    }

    override func visitPost(_ node: EnumDeclSyntax) {
        endContainerDeclarationContext()
    }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        declaredTypeNames.insert(node.name.text)
        return .visitChildren
    }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        declaredTypeNames.insert(node.name.text)
        guard let target = normalizedSemanticTypeReference(node.initializer.value) else {
            return .skipChildren
        }

        let components = declarationPath + [node.name.text]
        let path = components.joined(separator: ".")

        typeAliases.append(
            SemanticTypeAliasRecord(
                path: path,
                components: components,
                target: target
            )
        )
        return .skipChildren
    }

    /// - Parameter fileQualifiedPaths: Declaration paths in this file whose
    ///   target-scoped identity is shared by a declaration Swift lets coexist,
    ///   so they take the file-qualified form (see `GraphIdentity`).
    func walkFile(
        relativePath: String,
        tree: SourceFileSyntax,
        sourceFilePath: String? = nil,
        fileQualifiedPaths: Set<String> = []
    ) {
        currentRelativeFilePath = relativePath
        self.fileQualifiedPaths = fileQualifiedPaths
        fileScopeStack.removeAll(keepingCapacity: true)
        currentDiagnosticFilePath = sourceFilePath ?? relativePath
        conditionalCompilationDepth = 0
        sourceLocationConverter = SourceLocationConverter(
            fileName: relativePath,
            tree: tree
        )
        declarationPath.removeAll(keepingCapacity: true)
        walk(tree)
    }

    private func visitContainerDeclaration(_ node: some DeclGroupSyntax, name: String) -> SyntaxVisitorContinueKind {
        beginDeclarationContext(named: name)
        fileScopeStack.append(node.modifiers.contains { modifier in
            modifier.name.tokenKind == .keyword(.private)
                || modifier.name.tokenKind == .keyword(.fileprivate)
        })
        declaredTypeNames.insert(name)
        collectIfContainer(node, displayName: name)
        return .visitChildren
    }

    private func endContainerDeclarationContext() {
        _ = fileScopeStack.popLast()
        _ = endDeclarationContext()
    }

    private func collectIfContainer(_ node: some DeclGroupSyntax, displayName: String) {
        guard let containerAttr = parseDIContainerAttribute(node.attributes) else { return }
        guard classifyDIContainerDeclaration(node).isSupported else { return }
        let semanticPath = declarationPath.joined(separator: ".")
        let parentID = GraphIdentity.makeContainerID(
            fileRelativePath: currentRelativeFilePath,
            declarationPath: declarationPath,
            moduleIdentity: moduleIdentity,
            qualifiesByFile: fileQualifiedPaths.contains(semanticPath)
        )

        var requiredInputs: [String] = []
        var assistedInputs: [String] = []
        var collectionContracts: [PendingCollectionContract] = []
        // Collection contracts belong to this declaration. A source-accurate
        // walk can encounter another #if branch (or invalid duplicate source)
        // with the same semantic ID. Never use that declaration's providers to
        // resolve this declaration's contributor lifetimes.
        var providers: [DependencyGraphProvider] = []
        for member in node.memberBlock.members {
            guard let varDecl = member.decl.as(VariableDeclSyntax.self) else { continue }
            guard let binding = varDecl.bindings.first,
                  let pattern = binding.pattern.as(IdentifierPatternSyntax.self),
                  let typeAnnotation = binding.typeAnnotation else {
                continue
            }
            let memberName = pattern.identifier.text
            let memberType = typeAnnotation.type.trimmedDescription
            let source = providerSourceLocation(for: varDecl)

            // `@SubContainer` ownership edge collection. Parent/child IDs
            // stay unresolved at this stage — the AppMain pass feeds the
            // child's semantic reference through the shared resolver after
            // the full file set has been walked so ownership edges follow
            // the same alias/suffix/ambiguity policy as regular container
            // references.
            if let subcontainer = parseSubContainerAttribute(varDecl.attributes) {
                let childType = typeAnnotation.type.trimmedDescription
                let bindingPairs: [SubContainerBindingArgument]
                let usesImplicitSameNameWiring: Bool
                if subcontainer.bindingsParseState.hasArgument {
                    bindingPairs = subcontainer.bindings
                    usesImplicitSameNameWiring = false
                } else {
                    switch subcontainer.sameNameWiring {
                    case let .parsed(_, dependencies):
                        bindingPairs = dependencies.map {
                            SubContainerBindingArgument(
                                childName: $0,
                                parentName: $0
                            )
                        }
                        usesImplicitSameNameWiring = false
                    case .omitted:
                        bindingPairs = []
                        usesImplicitSameNameWiring = true
                    case .invalid:
                        bindingPairs = []
                        usesImplicitSameNameWiring = false
                    }
                }
                providers.append(
                    DependencyGraphProvider(
                        id: providerID(containerID: parentID, memberName: memberName),
                        containerID: parentID,
                        name: memberName,
                        type: memberType,
                        role: .subcontainer,
                        lifetime: subcontainer.scope == .transient ? .transient : .shared,
                        initialization: subcontainer.scope == .transient ? .onAccess : .eager,
                        isolation: containerAttr.mainActor ? .mainActor : .nonisolated,
                        effect: .sync,
                        dependencies: subcontainer.dependencies + subcontainer.bindings.map(\.parentName),
                        source: source
                    )
                )
                subContainerReferences.append(
                    PendingSubContainerReference(
                        parentID: parentID,
                        parentSemanticPath: semanticPath,
                        sourceFile: currentRelativeFilePath,
                        memberName: pattern.identifier.text,
                        childDisplayName: childType,
                        childReference: normalizedSemanticTypeReference(typeAnnotation.type),
                        ownershipKind: .subContainer,
                        bindingPairs: bindingPairs,
                        usesImplicitSameNameWiring: usesImplicitSameNameWiring
                    )
                )
                continue
            }

            guard let provide = parseProvideAttribute(varDecl.attributes)
            else { continue }
            let factoryWiring = providerFactoryWiring(
                provide: provide,
                containerID: parentID
            )
            if let childType = provide.assistedFactoryChildType {
                providers.append(
                    DependencyGraphProvider(
                        id: providerID(containerID: parentID, memberName: memberName),
                        containerID: parentID,
                        name: memberName,
                        type: memberType,
                        role: .assistedFactory,
                        lifetime: .transient,
                        initialization: .assisted,
                        isolation: containerAttr.mainActor ? .mainActor : .nonisolated,
                        effect: .sync,
                        dependencies: factoryWiring.dependencies,
                        dependencyBindings: factoryWiring.bindings,
                        source: source
                    )
                )
                subContainerReferences.append(
                    PendingSubContainerReference(
                        parentID: parentID,
                        parentSemanticPath: semanticPath,
                        sourceFile: currentRelativeFilePath,
                        memberName: pattern.identifier.text,
                        childDisplayName: childType.trimmedDescription,
                        childReference: normalizedSemanticTypeReference(
                            childType
                        ),
                        ownershipKind: .assistedFactory,
                        bindingPairs: zip(
                            provide.dependencyLabels,
                            provide.dependencies
                        ).map {
                            SubContainerBindingArgument(
                                childName: $0.0,
                                parentName: $0.1
                            )
                        },
                        usesImplicitSameNameWiring: false
                    )
                )
                continue
            }

            if provide.isMultibinding {
                let collectionProviderID = providerID(
                    containerID: parentID,
                    memberName: memberName
                )
                providers.append(
                    DependencyGraphProvider(
                        id: collectionProviderID,
                        containerID: parentID,
                        name: memberName,
                        type: memberType,
                        role: .multibinding,
                        lifetime: .transient,
                        initialization: .onAccess,
                        isolation: containerAttr.mainActor ? .mainActor : .nonisolated,
                        effect: .sync,
                        dependencies: factoryWiring.dependencies,
                        dependencyBindings: factoryWiring.bindings,
                        source: source
                    )
                )
                for (order, contributor) in provide.dependencies.enumerated() {
                    multibindingContributions.append(
                        PendingMultibindingContribution(
                            containerID: parentID,
                            collectionName: pattern.identifier.text,
                            contributorName: contributor,
                            order: order
                        )
                    )
                }
                collectionContracts.append(
                    PendingCollectionContract(
                        providerID: collectionProviderID,
                        kind: .ordered,
                        entries: provide.dependencies.map {
                            CollectionMetadataEntryArgument(
                                key: nil,
                                contributor: $0
                            )
                        }
                    )
                )
                continue
            }

            let role: DependencyGraphProvider.Role = provide.scope == .input
                ? .input : .provider
            let lifetime: DependencyGraphProvider.Lifetime
            let initialization: DependencyGraphProvider.Initialization
            switch provide.scope {
            case .input:
                lifetime = .external
                initialization = provide.inputKind == .assisted ? .assisted : .external
            case .transient:
                lifetime = .transient
                initialization = .onAccess
            case .shared, .none:
                lifetime = .shared
                initialization = provide.initialization == .onDemand
                    ? .onDemand : .eager
            }
            let effect: DependencyGraphProvider.Effect
            if provide.asyncFactoryExpr == nil {
                effect = .sync
            } else if provide.asyncFactoryIsThrowing {
                effect = .asyncThrows
            } else {
                effect = .async
            }
            providers.append(
                DependencyGraphProvider(
                    id: providerID(containerID: parentID, memberName: memberName),
                    containerID: parentID,
                    name: memberName,
                    type: memberType,
                    role: role,
                    lifetime: lifetime,
                    initialization: initialization,
                    isolation: containerAttr.mainActor ? .mainActor : .nonisolated,
                    effect: effect,
                    inputKind: provide.scope == .input
                        ? (provide.inputKind == .assisted ? .assisted : .container)
                        : nil,
                    dependencies: factoryWiring.dependencies,
                    dependencyBindings: factoryWiring.bindings,
                    source: source
                )
            )
            if case let .parsed(kind, entries) =
                provide.collectionMetadataParseState {
                collectionContracts.append(
                    PendingCollectionContract(
                        providerID: providerID(
                            containerID: parentID,
                            memberName: memberName
                        ),
                        kind: graphCollectionKind(kind),
                        entries: entries
                    )
                )
            }

            guard provide.scope == .input else { continue }
            if provide.inputKind == .assisted {
                assistedInputs.append(pattern.identifier.text)
            } else {
                requiredInputs.append(pattern.identifier.text)
            }
        }

        if !collectionContracts.isEmpty {
            let providersByID = Dictionary(grouping: providers, by: \.id)
                .compactMapValues { $0.count == 1 ? $0.first : nil }
            // Invalid duplicate members remain available to declaration/
            // identity validation. Do not trap or silently choose a winner.
            let contractsByProviderID = Dictionary(grouping: collectionContracts, by: \.providerID)
                .compactMapValues { contracts -> DependencyGraphProvider.CollectionContract? in
                    guard contracts.count == 1, let pending = contracts.first else { return nil }
                    let entries = pending.entries.enumerated().map {
                        order, entry in
                        let contributorID = providerID(
                            containerID: parentID,
                            memberName: entry.contributor
                        )
                        return DependencyGraphProvider.CollectionContract.Entry(
                            key: entry.key,
                            order: order,
                            providerID: contributorID,
                            providerLifetime: providersByID[contributorID]?.lifetime
                        )
                    }
                    return DependencyGraphProvider.CollectionContract(
                        kind: pending.kind,
                        entries: entries
                    )
                }
            providers = providers.map { provider in
                guard providersByID[provider.id] != nil,
                      let contract = contractsByProviderID[provider.id] else {
                    return provider
                }
                return provider.replacingCollectionContract(contract)
            }
        }

        self.providers.append(contentsOf: providers)
        let location = sourceLocationConverter?.location(
            for: node.positionAfterSkippingLeadingTrivia
        )
        declarationOccurrences.append(
            ContainerDeclarationOccurrence(
                containerID: parentID,
                source: DependencyGraphProvider.SourceLocation(
                    path: currentDiagnosticFilePath,
                    line: location?.line ?? 1,
                    column: location?.column ?? 1
                ),
                isConditional: conditionalCompilationDepth > 0,
                sourceFile: currentRelativeFilePath,
                semanticPath: semanticPath,
                isFileScoped: fileScopeStack.contains(true)
            )
        )
        nodes.append(
            DependencyGraphNode(
                id: parentID,
                displayName: displayName,
                semanticPath: semanticPath,
                isRoot: containerAttr.root,
                validateDAG: containerAttr.validateDAG,
                requiredInputs: requiredInputs,
                assistedInputs: assistedInputs
            )
        )
    }

    private func providerID(containerID: String, memberName: String) -> String {
        "\(containerID).\(memberName)"
    }

    private func graphCollectionKind(
        _ kind: CollectionMetadataKindValue
    ) -> DependencyGraphProvider.CollectionContract.Kind {
        switch kind {
        case .ordered: .ordered
        case .keyed: .keyed
        case .providers: .providers
        case .keyedProviders: .keyedProviders
        }
    }

    private func providerFactoryWiring(
        provide: ProvideArguments,
        containerID: String
    ) -> (
        dependencies: [String],
        bindings: [DependencyGraphProvider.DependencyBinding]
    ) {
        if let expression = provide.asyncFactoryExpr ?? provide.factoryExpr,
           let references = managedFactoryDependencyReferences(in: expression) {
            return (
                references.map(\.name),
                references.map { reference in
                    DependencyGraphProvider.DependencyBinding(
                        parameter: reference.name,
                        providerID: providerID(
                            containerID: containerID,
                            memberName: reference.name
                        ),
                        kind: reference.kind
                    )
                }
            )
        }

        let labels = provide.dependencyLabels.count == provide.dependencies.count
            ? provide.dependencyLabels
            : provide.dependencies
        return (
            provide.dependencies,
            zip(labels, provide.dependencies).map { label, dependency in
                DependencyGraphProvider.DependencyBinding(
                    parameter: label,
                    providerID: providerID(
                        containerID: containerID,
                        memberName: dependency
                    ),
                    kind: .hard
                )
            }
        )
    }

    private func providerSourceLocation(
        for declaration: VariableDeclSyntax
    ) -> DependencyGraphProvider.SourceLocation {
        let location = sourceLocationConverter?.location(
            for: declaration.positionAfterSkippingLeadingTrivia
        )
        return DependencyGraphProvider.SourceLocation(
            path: currentRelativeFilePath,
            line: location?.line ?? 1,
            column: location?.column ?? 1
        )
    }
}
