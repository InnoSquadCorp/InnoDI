import InnoDICore
import InnoDIWorkspaceAnalysis

struct PendingHierarchyIssue {
    let parentContainerID: String
    let issue: ValidationIssue
}

struct ResolvedHierarchyModuleContext: Equatable {
    let moduleID: String
    let displayName: String
    let manifestPath: String

    init(record: WorkspaceModuleRecord) {
        self.moduleID = record.moduleID
        self.displayName = record.name
        self.manifestPath = record.manifestPath
    }
}

struct ResolvedHierarchyEdge: Equatable {
    let parentContainerID: String
    let parentPath: String
    let parentLocation: ValidationIssueLocation
    let parentModule: ResolvedHierarchyModuleContext?
    let subContainer: WorkspaceHierarchySubContainerRecord
    let childContainerID: String
    let childPath: String
    let childLocation: ValidationIssueLocation
    let childModule: ResolvedHierarchyModuleContext?
}

struct ReachableHierarchy {
    let containerIDs: Set<String>
    let edges: [ResolvedHierarchyEdge]
}

struct ResolvedHierarchyEdgesResult {
    let edges: [ResolvedHierarchyEdge]
    let pendingIssues: [PendingHierarchyIssue]
}

/// Resolves child references and member types from the target that
/// declares them.
///
/// A manifest snapshot holds the primary target and every dependency
/// target, so one unqualified path can name declarations in several
/// targets. A reference matches its own target's declarations through the
/// nested-type suffix lookup, but another target's declarations only by
/// their written (or module-qualified) path: Swift never reaches
/// `Client.Config` or `Shop.Cart` declared in another module through a bare
/// `Config` or `Cart`. A root-path snapshot is a single scope and keeps its
/// workspace-wide lookup.
struct HierarchySemanticScopes {
    private struct Scope {
        let resolver: SemanticResolverIndex
        let typePaths: Set<String>
        let externalTypePaths: Set<String>
        let containerPaths: Set<String>
        let externalContainerPaths: Set<String>
    }

    private let workspaceWide: Scope
    private let scopesByKey: [String?: Scope]
    private let scopeKeysByContainerFilePath: [String: String?]

    /// - Parameter files: each source file's collector with its declaring
    ///   target, or `nil` for a root-path snapshot.
    init(files: [(scope: String?, collector: WorkspaceHierarchyFileCollector)]) {
        var orderedKeys: [String?] = []
        var nominalTypesByKey: [String?: [SemanticNominalTypeRecord]] = [:]
        var aliasesByKey: [String?: [SemanticTypeAliasRecord]] = [:]
        var containerPathsByKey: [String?: Set<String>] = [:]
        var scopeKeysByContainerFilePath: [String: String?] = [:]

        for file in files {
            if nominalTypesByKey[file.scope] == nil {
                orderedKeys.append(file.scope)
            }
            nominalTypesByKey[file.scope, default: []]
                .append(contentsOf: file.collector.nominalTypes)
            aliasesByKey[file.scope, default: []]
                .append(contentsOf: file.collector.typeAliases)
            for container in file.collector.containers {
                containerPathsByKey[file.scope, default: []].insert(container.nominalPath)
                scopeKeysByContainerFilePath.updateValue(file.scope, forKey: container.filePath)
            }
        }

        let allNominalTypes = orderedKeys.flatMap { nominalTypesByKey[$0] ?? [] }
        let allAliases = orderedKeys.flatMap { aliasesByKey[$0] ?? [] }
        let allTypePaths = Set(allNominalTypes.map(\.path))
        let allContainerPaths = orderedKeys.reduce(into: Set<String>()) { paths, key in
            paths.formUnion(containerPathsByKey[key] ?? [])
        }
        workspaceWide = Scope(
            resolver: SemanticResolverIndex(
                nominalTypes: allNominalTypes,
                topLevelTypeAliases: allAliases
            ),
            typePaths: allTypePaths,
            externalTypePaths: [],
            containerPaths: allContainerPaths,
            externalContainerPaths: []
        )

        var scopesByKey: [String?: Scope] = [:]
        if orderedKeys.count > 1 {
            // Only targets that declare containers write references.
            for key in orderedKeys where containerPathsByKey[key] != nil {
                let nominalTypes = nominalTypesByKey[key] ?? []
                let typePaths = Set(nominalTypes.map(\.path))
                let containerPaths = containerPathsByKey[key] ?? []
                scopesByKey.updateValue(
                    Scope(
                        resolver: SemanticResolverIndex(
                            nominalTypes: nominalTypes,
                            topLevelTypeAliases: aliasesByKey[key] ?? [],
                            externalTypeAliases: orderedKeys
                                .filter { $0 != key }
                                .flatMap { aliasesByKey[$0] ?? [] }
                        ),
                        typePaths: typePaths,
                        externalTypePaths: allTypePaths.subtracting(typePaths),
                        containerPaths: containerPaths,
                        externalContainerPaths: allContainerPaths.subtracting(containerPaths)
                    ),
                    forKey: key
                )
            }
        }
        self.scopesByKey = scopesByKey
        self.scopeKeysByContainerFilePath = scopeKeysByContainerFilePath
    }

    /// A single workspace-wide scope over an existing resolver.
    init(resolver: SemanticResolverIndex, typeCandidatePaths: Set<String>) {
        workspaceWide = Scope(
            resolver: resolver,
            typePaths: typeCandidatePaths,
            externalTypePaths: [],
            containerPaths: [],
            externalContainerPaths: []
        )
        scopesByKey = [:]
        scopeKeysByContainerFilePath = [:]
    }

    private func scope(declaring container: WorkspaceHierarchyContainerRecord) -> Scope {
        guard let key = scopeKeysByContainerFilePath[container.filePath],
              let scope = scopesByKey[key] else {
            return workspaceWide
        }
        return scope
    }

    func resolveChildReference(
        _ reference: SemanticTypeReference,
        from parent: WorkspaceHierarchyContainerRecord
    ) -> SemanticResolutionResult {
        let scope = scope(declaring: parent)
        return scope.resolver.resolvePath(
            for: reference,
            candidatePaths: scope.containerPaths,
            externalCandidatePaths: scope.externalContainerPaths
        )
    }

    func resolveMemberType(
        _ member: WorkspaceHierarchyMemberRecord,
        of container: WorkspaceHierarchyContainerRecord
    ) -> HierarchyMemberTypeResolution {
        guard let reference = member.semanticTypeReference else {
            return .fallback
        }

        let scope = scope(declaring: container)
        let resolution = scope.resolver.resolvePath(
            for: reference,
            candidatePaths: scope.typePaths,
            externalCandidatePaths: scope.externalTypePaths
        )
        switch resolution.state {
        case .resolved:
            guard let resolvedPath = resolution.resolvedPath else {
                return .fallback
            }
            return .resolved(resolvedPath)
        case .ambiguous:
            return .ambiguous
        case .excluded, .unresolved:
            return .fallback
        }
    }
}

/// Module information for the two snapshots whose module graph has no
/// boundaries between the modules a workspace really has.
///
/// - A root-path snapshot records no module names. A child type that
///   resolves to nothing as written may spell a module qualifier, read with
///   `SemanticTypeReference.moduleQualifiedRemainder(declaredTypeNames:)`,
///   the rule `InnoDI-DependencyGraph --root` applies.
/// - The Xcode plugin's Tuist fallback puts every workspace source in one
///   target, and each source the module its `Project.swift` assigns
///   (`WorkspaceSourceFile.moduleScope`). Among same-named children the
///   parent's own module wins, then a module its file imports; a qualifier
///   that names an assigned module selects that module's container.
///
/// Every other snapshot uses `.none`, which changes nothing.
struct HierarchyModuleScopes {
    private enum Kind {
        case none
        case rootPath(declaredTypeNames: Set<String>)
        case tuistFallback
    }

    private let kind: Kind
    private let scopesByFilePath: [String: WorkspaceSourceModuleScope]
    private let importsByFilePath: [String: Set<String>]

    static let none = HierarchyModuleScopes(
        kind: .none,
        scopesByFilePath: [:],
        importsByFilePath: [:]
    )

    private init(
        kind: Kind,
        scopesByFilePath: [String: WorkspaceSourceModuleScope],
        importsByFilePath: [String: Set<String>]
    ) {
        self.kind = kind
        self.scopesByFilePath = scopesByFilePath
        self.importsByFilePath = importsByFilePath
    }

    static func rootPath(declaredTypeNames: Set<String>) -> Self {
        Self(
            kind: .rootPath(declaredTypeNames: declaredTypeNames),
            scopesByFilePath: [:],
            importsByFilePath: [:]
        )
    }

    /// - Parameter files: each source's path, assigned module, and the
    ///   modules its top-level imports name.
    static func tuistFallback(
        files: [(filePath: String, scope: WorkspaceSourceModuleScope?, imports: Set<String>)]
    ) -> Self {
        Self(
            kind: .tuistFallback,
            scopesByFilePath: Dictionary(
                files.compactMap { file in file.scope.map { (file.filePath, $0) } },
                uniquingKeysWith: { first, _ in first }
            ),
            importsByFilePath: Dictionary(
                files.map { ($0.filePath, $0.imports) },
                uniquingKeysWith: { first, second in first.union(second) }
            )
        )
    }

    var isTuistFallback: Bool {
        if case .tuistFallback = kind { return true }
        return false
    }

    func scope(ofFile filePath: String) -> WorkspaceSourceModuleScope? {
        scopesByFilePath[filePath]
    }

    func imports(ofFile filePath: String) -> Set<String> {
        importsByFilePath[filePath] ?? []
    }

    /// The modules any file assigned to `moduleName` imports.
    func importedModuleNames(ofModule moduleName: String) -> Set<String> {
        scopesByFilePath.reduce(into: Set<String>()) { names, entry in
            if entry.value.moduleName == moduleName {
                names.formUnion(imports(ofFile: entry.key))
            }
        }
    }

    /// Tuist fallback only: same-named candidates in the parent's own module,
    /// else in modules the parent's file imports. Leaves the candidates
    /// unchanged when neither selects one.
    func narrow(
        _ candidates: [WorkspaceHierarchyContainerRecord],
        for parent: WorkspaceHierarchyContainerRecord
    ) -> [WorkspaceHierarchyContainerRecord] {
        guard isTuistFallback, candidates.count > 1 else {
            return candidates
        }
        if let parentScope = scope(ofFile: parent.filePath) {
            let own = candidates.filter { scope(ofFile: $0.filePath) == parentScope }
            if !own.isEmpty {
                return own
            }
        }
        let imported = imports(ofFile: parent.filePath)
        let reachable = candidates.filter { candidate in
            scope(ofFile: candidate.filePath).map { imported.contains($0.moduleName) } ?? false
        }
        return reachable.isEmpty ? candidates : reachable
    }

    /// The containers a module-qualified child reference names after it
    /// resolved to nothing as written, with the path they share; `nil` when
    /// the reference is not read as module-qualified here.
    func moduleQualifiedCandidates(
        for reference: SemanticTypeReference,
        containersByNominalPath: [String: [WorkspaceHierarchyContainerRecord]]
    ) -> (path: String, candidates: [WorkspaceHierarchyContainerRecord])? {
        switch kind {
        case .none:
            return nil
        case .rootPath(let declaredTypeNames):
            guard let path = reference.moduleQualifiedRemainder(
                declaredTypeNames: declaredTypeNames
            ), let candidates = containersByNominalPath[path], !candidates.isEmpty else {
                return nil
            }
            return (path, candidates)
        case .tuistFallback:
            guard reference.components.count > 1,
                  let qualifier = reference.components.first else {
                return nil
            }
            let path = reference.components.dropFirst().joined(separator: ".")
            let candidates = (containersByNominalPath[path] ?? []).filter {
                scope(ofFile: $0.filePath)?.moduleName == qualifier
            }
            return candidates.isEmpty ? nil : (path, candidates)
        }
    }
}

func resolveHierarchyEdges(
    containers: [WorkspaceHierarchyContainerRecord],
    containersByNominalPath: [String: [WorkspaceHierarchyContainerRecord]],
    moduleGraph: WorkspaceModuleGraphSnapshot,
    scopes: HierarchySemanticScopes,
    moduleScopes: HierarchyModuleScopes = .none,
    modulesByContainerID: [String: ResolvedHierarchyModuleContext]
) -> ResolvedHierarchyEdgesResult {
    var pendingIssues: [PendingHierarchyIssue] = []

    let edges: [ResolvedHierarchyEdge] = containers.flatMap { parent in
        parent.subContainers.compactMap { child -> ResolvedHierarchyEdge? in
            guard let childReference = child.childReference else {
                pendingIssues.append(
                    PendingHierarchyIssue(
                        parentContainerID: parent.containerID,
                        issue: makeUnresolvedChildReferenceIssue(
                            parent: parent,
                            subContainer: child,
                            childReferenceDisplayPath: child.childReferenceDisplayPath,
                            resolutionState: SemanticResolutionState.excluded.rawValue,
                            excludedReason: "unsupported semantic reference shape"
                        )
                    )
                )
                return nil
            }

            let resolution = scopes.resolveChildReference(
                childReference,
                from: parent
            )
            var moduleQualified: (path: String, candidates: [WorkspaceHierarchyContainerRecord])?
            if resolution.state == .unresolved {
                moduleQualified = moduleScopes.moduleQualifiedCandidates(
                    for: childReference,
                    containersByNominalPath: containersByNominalPath
                )
            }
            switch resolution.state {
            case .resolved:
                break
            case .unresolved where moduleQualified != nil:
                break
            case .ambiguous:
                pendingIssues.append(
                    PendingHierarchyIssue(
                        parentContainerID: parent.containerID,
                        issue: makeAmbiguousChildReferenceIssue(
                            parent: parent,
                            subContainer: child,
                            childNominalPath: child.childReferenceDisplayPath,
                            semanticCandidates: resolution.candidates,
                            aliasExpansionTrace: resolution.aliasExpansionTrace,
                            resolutionSource: "semantic-resolver"
                        )
                    )
                )
                return nil
            case .unresolved, .excluded:
                pendingIssues.append(
                    PendingHierarchyIssue(
                        parentContainerID: parent.containerID,
                        issue: makeUnresolvedChildReferenceIssue(
                            parent: parent,
                            subContainer: child,
                            childReferenceDisplayPath: child.childReferenceDisplayPath,
                            resolutionState: resolution.state.rawValue,
                            aliasExpansionTrace: resolution.aliasExpansionTrace,
                            excludedReason: resolution.excludedReason
                        )
                    )
                )
                return nil
            }

            guard let childNominalPath = moduleQualified?.path ?? resolution.resolvedPath,
                  let childCandidates = moduleQualified?.candidates
                    ?? containersByNominalPath[childNominalPath],
                  !childCandidates.isEmpty else {
                pendingIssues.append(
                    PendingHierarchyIssue(
                        parentContainerID: parent.containerID,
                        issue: makeUnresolvedChildReferenceIssue(
                            parent: parent,
                            subContainer: child,
                            childReferenceDisplayPath: child.childReferenceDisplayPath,
                            resolutionState: SemanticResolutionState.unresolved.rawValue,
                            aliasExpansionTrace: resolution.aliasExpansionTrace
                        )
                    )
                )
                return nil
            }

            let visibleCandidates = fileScopeVisibleChildCandidates(
                childCandidates,
                for: parent
            )
            // A module qualifier in a root-path snapshot names a module the
            // snapshot does not know, so the parent's own module cannot
            // break a tie between its candidates.
            let childResolution: HierarchyChildResolution
            if moduleQualified != nil, !moduleScopes.isTuistFallback,
               visibleCandidates.count > 1 {
                childResolution = .ambiguous(
                    makeAmbiguousChildReferenceIssue(
                        parent: parent,
                        subContainer: child,
                        childNominalPath: childNominalPath,
                        candidates: visibleCandidates
                    )
                )
            } else {
                childResolution = resolveHierarchyChildContainer(
                    parent: parent,
                    subContainer: child,
                    childNominalPath: childNominalPath,
                    childCandidates: moduleScopes.narrow(visibleCandidates, for: parent),
                    moduleGraph: moduleGraph
                )
            }
            switch childResolution {
            case .resolved(let childContainer):
                return ResolvedHierarchyEdge(
                    parentContainerID: parent.containerID,
                    parentPath: parent.nominalPath,
                    parentLocation: parent.location,
                    parentModule: modulesByContainerID[parent.containerID]
                        ?? moduleGraph.moduleRecord(moduleID: parent.moduleID).map(ResolvedHierarchyModuleContext.init),
                    subContainer: child,
                    childContainerID: childContainer.containerID,
                    childPath: childContainer.nominalPath,
                    childLocation: childContainer.location,
                    childModule: modulesByContainerID[childContainer.containerID]
                        ?? moduleGraph.moduleRecord(moduleID: childContainer.moduleID).map(ResolvedHierarchyModuleContext.init)
                )
            case .ambiguous(let issue):
                pendingIssues.append(
                    PendingHierarchyIssue(
                        parentContainerID: parent.containerID,
                        issue: issue
                    )
                )
                return nil
            }
        }
    }

    return ResolvedHierarchyEdgesResult(edges: edges, pendingIssues: pendingIssues)
}

/// Same-named child containers narrowed by the rule the graph applies
/// (`fileScopeVisibleCandidates`): a file-private candidate in the parent's
/// file wins, and file-private candidates in other files are invisible.
/// A single candidate, or a narrowing that would leave none, is kept as is.
private func fileScopeVisibleChildCandidates(
    _ candidates: [WorkspaceHierarchyContainerRecord],
    for parent: WorkspaceHierarchyContainerRecord
) -> [WorkspaceHierarchyContainerRecord] {
    guard candidates.count > 1 else {
        return candidates
    }
    let visible = fileScopeVisibleCandidates(
        candidates,
        referencingFile: parent.filePath,
        fileScopedDeclaringFile: { $0.isFileScoped ? $0.filePath : nil }
    ).candidates
    return visible.isEmpty ? candidates : visible
}

func reachablePathsAndEdges(
    from rootContainerIDs: [String],
    edges: [ResolvedHierarchyEdge]
) -> ReachableHierarchy {
    let groupedEdges = Dictionary(grouping: edges, by: \.parentContainerID)
    var visited: Set<String> = []
    var reachableEdges: [ResolvedHierarchyEdge] = []
    var queue = rootContainerIDs
    var index = 0

    while index < queue.count {
        let current = queue[index]
        index += 1
        if !visited.insert(current).inserted {
            continue
        }

        for edge in groupedEdges[current] ?? [] {
            reachableEdges.append(edge)
            queue.append(edge.childContainerID)
        }
    }

    return ReachableHierarchy(containerIDs: visited, edges: reachableEdges)
}

private enum HierarchyChildResolution {
    case resolved(WorkspaceHierarchyContainerRecord)
    case ambiguous(ValidationIssue)
}

private func resolveHierarchyChildContainer(
    parent: WorkspaceHierarchyContainerRecord,
    subContainer: WorkspaceHierarchySubContainerRecord,
    childNominalPath: String,
    childCandidates: [WorkspaceHierarchyContainerRecord],
    moduleGraph: WorkspaceModuleGraphSnapshot
) -> HierarchyChildResolution {
    if childCandidates.count == 1, let child = childCandidates.first {
        return .resolved(child)
    }

    let sameModuleCandidates = childCandidates.filter { $0.moduleID == parent.moduleID }
    if sameModuleCandidates.count == 1, let child = sameModuleCandidates.first {
        return .resolved(child)
    }
    if sameModuleCandidates.count > 1 {
        return .ambiguous(
            makeAmbiguousChildReferenceIssue(
                parent: parent,
                subContainer: subContainer,
                childNominalPath: childNominalPath,
                candidates: sameModuleCandidates
            )
        )
    }

    if let parentModule = moduleGraph.moduleRecord(moduleID: parent.moduleID) {
        let dependencyCandidates = childCandidates.filter { candidate in
            guard let childModule = moduleGraph.moduleRecord(moduleID: candidate.moduleID) else {
                return false
            }
            return moduleGraph.declaresDependencyEdge(from: parentModule, to: childModule) == true
        }
        if dependencyCandidates.count == 1, let child = dependencyCandidates.first {
            return .resolved(child)
        }
        if dependencyCandidates.count > 1 {
            return .ambiguous(
                makeAmbiguousChildReferenceIssue(
                    parent: parent,
                    subContainer: subContainer,
                    childNominalPath: childNominalPath,
                    candidates: dependencyCandidates
                )
            )
        }
    }

    return .ambiguous(
        makeAmbiguousChildReferenceIssue(
            parent: parent,
            subContainer: subContainer,
            childNominalPath: childNominalPath,
            candidates: childCandidates
        )
    )
}

struct ResolvedDependencyMapping {
    let parentName: String
    let location: ValidationIssueLocation
}

struct ResolvedDependencyMappingsResult {
    let mappings: [String: ResolvedDependencyMapping]
    let issues: [ValidationIssue]
    let suppressesDependencySatisfaction: Bool

    init(
        mappings: [String: ResolvedDependencyMapping],
        issues: [ValidationIssue],
        suppressesDependencySatisfaction: Bool = false
    ) {
        self.mappings = mappings
        self.issues = issues
        self.suppressesDependencySatisfaction = suppressesDependencySatisfaction
    }
}

func resolvedDependencyMappings(
    parent: WorkspaceHierarchyContainerRecord,
    child: WorkspaceHierarchyContainerRecord,
    edge: ResolvedHierarchyEdge
) -> ResolvedDependencyMappingsResult {
    var conflictIssues: [ValidationIssue] = []

    if edge.subContainer.hasBindingsArgument,
       let bindingsConflictLabel = edge.subContainer.sameNameWiring.label {
        conflictIssues.append(
            makeConflictingSameNameAndBindingsIssue(
                parent: parent,
                child: child,
                edge: edge,
                label: bindingsConflictLabel
            )
        )
    }

    if !conflictIssues.isEmpty {
        return ResolvedDependencyMappingsResult(
            mappings: [:],
            issues: conflictIssues,
            suppressesDependencySatisfaction: true
        )
    }

    if let invalidBindingsLocation = edge.subContainer.invalidBindingsLocation {
        return ResolvedDependencyMappingsResult(
            mappings: [:],
            issues: [
                makeInvalidBindingsIssue(
                    parent: parent,
                    child: child,
                    edge: edge,
                    location: invalidBindingsLocation
                )
            ],
            suppressesDependencySatisfaction: true
        )
    }

    if edge.subContainer.hasBindingsArgument {
        return resolvedDependencyMappings(
            parent: parent,
            child: child,
            edge: edge,
            kind: .binding,
            candidates: edge.subContainer.bindings.map {
                (
                    key: $0.childInputName,
                    mapping: ResolvedDependencyMapping(
                        parentName: $0.parentMemberName,
                        location: $0.parentLocation
                    ),
                    location: $0.childLocation
                )
            }
        )
    }

    switch edge.subContainer.sameNameWiring {
    case let .parsed(_, dependencies):
        return resolvedDependencyMappings(
            parent: parent,
            child: child,
            edge: edge,
            kind: .withDependency,
            candidates: dependencies.map {
                (
                    key: $0.name,
                    mapping: ResolvedDependencyMapping(parentName: $0.name, location: $0.location),
                    location: $0.location
                )
            }
        )
    case let .invalid(label, location):
        return ResolvedDependencyMappingsResult(
            mappings: [:],
            issues: [
                makeInvalidSameNameWiringIssue(
                    parent: parent,
                    child: child,
                    edge: edge,
                    label: label,
                    location: location
                )
            ],
            suppressesDependencySatisfaction: true
        )
    case .omitted:
        break
    }

    // The keys are a dictionary's keys today; build without trapping anyway
    // so a later change to their source cannot turn a repeated declaration
    // name into a crash.
    return ResolvedDependencyMappingsResult(
        mappings: Dictionary(
            child.inputMembers.keys.compactMap { inputName in
                guard parent.providedMembers[inputName] != nil else {
                    return nil
                }
                return (
                    inputName,
                    ResolvedDependencyMapping(parentName: inputName, location: edge.subContainer.location)
                )
            },
            uniquingKeysWith: { first, _ in first }
        ),
        issues: []
    )
}

private func makeConflictingSameNameAndBindingsIssue(
    parent: WorkspaceHierarchyContainerRecord,
    child: WorkspaceHierarchyContainerRecord,
    edge: ResolvedHierarchyEdge,
    label: SubContainerSameNameWiringLabel
) -> ValidationIssue {
    ValidationIssue(
        code: "hierarchy.bindings-conflicts-with-with",
        severity: .error,
        message: "@SubContainer '\(edge.subContainer.memberName)' in '\(edge.parentPath)' cannot use \(label.rawValue): together with bindings:.",
        location: edge.subContainer.location,
        notes: [
            ValidationIssueNote(
                message: "child component '\(child.path)' is reached from parent container '\(parent.path)'.",
                location: child.location
            )
        ],
        remediation: "Use with: for same-name subset/reorder wiring, or bindings: for explicit child-to-parent remapping.",
        metadata: [
            "parentContainerPath": parent.path,
            "childContainerPath": child.path,
            "subContainerMemberName": edge.subContainer.memberName,
            "label": label.rawValue
        ]
    )
}

private func makeInvalidSameNameWiringIssue(
    parent: WorkspaceHierarchyContainerRecord,
    child: WorkspaceHierarchyContainerRecord,
    edge: ResolvedHierarchyEdge,
    label: SubContainerSameNameWiringLabel,
    location: ValidationIssueLocation
) -> ValidationIssue {
    let literalExample: String
    switch label {
    case .with:
        literalExample = "with: [\\.config] or with: []"
    }

    return ValidationIssue(
        code: "hierarchy.invalid-same-name-wiring",
        severity: .error,
        message: "@SubContainer '\(edge.subContainer.memberName)' in '\(edge.parentPath)' uses \(label.rawValue): that is not a fully parseable literal array.",
        location: location,
        notes: [
            ValidationIssueNote(
                message: "child component '\(child.path)' is reached from parent container '\(parent.path)'.",
                location: child.location
            )
        ],
        remediation: "Use a literal array such as \(literalExample). Runtime variables and computed elements are not supported; use bindings: for renamed child inputs.",
        metadata: [
            "parentContainerPath": parent.path,
            "childContainerPath": child.path,
            "subContainerMemberName": edge.subContainer.memberName,
            "label": label.rawValue
        ]
    )
}

private func makeInvalidBindingsIssue(
    parent: WorkspaceHierarchyContainerRecord,
    child: WorkspaceHierarchyContainerRecord,
    edge: ResolvedHierarchyEdge,
    location: ValidationIssueLocation
) -> ValidationIssue {
    ValidationIssue(
        code: "hierarchy.invalid-bindings",
        severity: .error,
        message: "@SubContainer '\(edge.subContainer.memberName)' in '\(edge.parentPath)' uses bindings: that is not a fully parseable literal child-to-parent key-path tuple array.",
        location: location,
        notes: [
            ValidationIssueNote(
                message: "child component '\(child.path)' is reached from parent container '\(parent.path)'.",
                location: child.location
            )
        ],
        remediation: "Use a literal array such as bindings: [(child: \\FeatureContainer.config, parent: \\Self.appConfig)]. Runtime variables and malformed tuple entries are not supported.",
        metadata: [
            "parentContainerPath": parent.path,
            "childContainerPath": child.path,
            "subContainerMemberName": edge.subContainer.memberName
        ]
    )
}

extension WorkspaceHierarchySameNameWiringRecord {
    var label: SubContainerSameNameWiringLabel? {
        switch self {
        case .omitted:
            return nil
        case let .parsed(label, _), let .invalid(label, _):
            return label
        }
    }
}

private enum ResolvedDependencyMappingKind {
    case binding
    case withDependency

    var duplicateIssueCode: String {
        switch self {
        case .binding:
            "hierarchy.duplicate-binding-mapping"
        case .withDependency:
            "hierarchy.duplicate-with-dependency"
        }
    }

    func duplicateMessage(
        edge: ResolvedHierarchyEdge,
        child: WorkspaceHierarchyContainerRecord,
        dependencyName: String
    ) -> String {
        switch self {
        case .binding:
            return "@SubContainer '\(edge.subContainer.memberName)' in '\(edge.parentPath)' maps child input '\(dependencyName)' more than once in bindings: for '\(child.displayName)'."
        case .withDependency:
            return "@SubContainer '\(edge.subContainer.memberName)' in '\(edge.parentPath)' lists dependency '\(dependencyName)' more than once in with: for '\(child.displayName)'."
        }
    }

    var remediation: String {
        switch self {
        case .binding:
            "Keep at most one bindings: entry per child input."
        case .withDependency:
            "Keep each with: dependency name listed at most once."
        }
    }
}

private func resolvedDependencyMappings(
    parent: WorkspaceHierarchyContainerRecord,
    child: WorkspaceHierarchyContainerRecord,
    edge: ResolvedHierarchyEdge,
    kind: ResolvedDependencyMappingKind,
    candidates: [(key: String, mapping: ResolvedDependencyMapping, location: ValidationIssueLocation)]
) -> ResolvedDependencyMappingsResult {
    var mappings: [String: ResolvedDependencyMapping] = [:]
    var firstLocations: [String: ValidationIssueLocation] = [:]
    var issues: [ValidationIssue] = []

    for candidate in candidates {
        if mappings[candidate.key] == nil {
            mappings[candidate.key] = candidate.mapping
            firstLocations[candidate.key] = candidate.location
            continue
        }

        let firstLocation = firstLocations[candidate.key]
        issues.append(
            ValidationIssue(
                code: kind.duplicateIssueCode,
                severity: .error,
                message: kind.duplicateMessage(edge: edge, child: child, dependencyName: candidate.key),
                location: candidate.location,
                notes: firstLocation.map {
                    [ValidationIssueNote(message: "first mapping for '\(candidate.key)' appears here.", location: $0)]
                } ?? [],
                remediation: kind.remediation,
                metadata: [
                    "parentContainerPath": parent.path,
                    "childContainerPath": child.path,
                    "childInputName": candidate.key
                ]
            )
        )
    }

    return ResolvedDependencyMappingsResult(mappings: mappings, issues: issues)
}

func hierarchyMemberTypesMatch(
    _ parentMember: WorkspaceHierarchyMemberRecord,
    of parent: WorkspaceHierarchyContainerRecord,
    _ childMember: WorkspaceHierarchyMemberRecord,
    of child: WorkspaceHierarchyContainerRecord,
    scopes: HierarchySemanticScopes
) -> Bool {
    let parentResolution = scopes.resolveMemberType(parentMember, of: parent)
    let childResolution = scopes.resolveMemberType(childMember, of: child)

    switch (parentResolution, childResolution) {
    case let (.resolved(parentPath), .resolved(childPath)):
        return parentPath == childPath
    case (.ambiguous, _), (_, .ambiguous):
        return false
    case (.fallback, _), (_, .fallback):
        return parentMember.rawTypeSpelling == childMember.rawTypeSpelling
    }
}

enum HierarchyMemberTypeResolution {
    case resolved(String)
    case ambiguous
    case fallback
}
