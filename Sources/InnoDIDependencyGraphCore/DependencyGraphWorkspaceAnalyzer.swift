import Foundation
import InnoDICore
import InnoDIWorkspaceAnalysis

package struct DependencyGraphAnalysis {
    package let nodes: [DependencyGraphNode]
    package let edges: [DependencyGraphEdge]
    package let providers: [DependencyGraphProvider]
    package let preflightFailure: DependencyGraphCommandResult?

    package init(
        nodes: [DependencyGraphNode],
        edges: [DependencyGraphEdge],
        providers: [DependencyGraphProvider] = [],
        preflightFailure: DependencyGraphCommandResult? = nil
    ) {
        self.nodes = nodes
        self.edges = edges
        self.providers = providers
        self.preflightFailure = preflightFailure
    }
}

package struct DependencyGraphCommandResult: Equatable, Sendable {
    package let exitCode: Int32
    package let stdout: String
    package let stderr: String

    package init(exitCode: Int32, stdout: String, stderr: String) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
    }
}

package enum DependencyGraphCoreExitCode {
    package static let success: Int32 = 0
    package static let dagValidationFailure: Int32 = 3
}

package enum DependencyGraphRootPruning: String, Codable, Equatable, Sendable {
    case all
    case roots
}

package func collectDependencyGraph(
    snapshot: WorkspaceSourceSnapshot,
    validateDAG: Bool
) -> DependencyGraphAnalysis {
    let collection = collectDependencyGraphWithDiagnostics(
        snapshot: snapshot,
        validateDAG: validateDAG
    )
    return DependencyGraphAnalysis(
        nodes: collection.nodes,
        edges: collection.edges,
        providers: collection.providers,
        preflightFailure: identityCollisionFailure(
            collection.identityCollisions
        )
    )
}

package func collectRenderableDependencyGraph(
    snapshot: WorkspaceSourceSnapshot,
    validateDAG: Bool,
    rootPruning: DependencyGraphRootPruning
) -> DependencyGraphAnalysis {
    let analysis = collectDependencyGraph(snapshot: snapshot, validateDAG: validateDAG)
    guard rootPruning == .roots else {
        return analysis
    }
    guard let rendered = rootPrunedRenderGraph(
        nodes: analysis.nodes,
        edges: analysis.edges
    ) else {
        return DependencyGraphAnalysis(
            nodes: [],
            edges: [],
            providers: [],
            preflightFailure: analysis.preflightFailure
                ?? rootPruningWithoutRootsFailure()
        )
    }
    return DependencyGraphAnalysis(
        nodes: rendered.nodes,
        edges: rendered.edges,
        providers: analysis.providers.filter { provider in
            rendered.nodes.contains { node in
                node.id == provider.containerID
            }
        },
        preflightFailure: analysis.preflightFailure
    )
}

package func validateDependencyGraph(snapshot: WorkspaceSourceSnapshot) -> DependencyGraphCommandResult {
    let collection = collectDependencyGraphWithDiagnostics(snapshot: snapshot, validateDAG: true)
    if let failure = identityCollisionFailure(collection.identityCollisions) {
        return failure
    }
    guard !collection.nodes.isEmpty else {
        return DependencyGraphCommandResult(
            exitCode: DependencyGraphCoreExitCode.success,
            stdout: "DAG validation passed (no @DIContainer declarations found).\n",
            stderr: ""
        )
    }

    if let failure = providerCycleFailure(providers: collection.providers) {
        return failure
    }

    return validateDependencyGraph(
        nodes: collection.nodes,
        edges: collection.edges,
        semanticIssues: collection.semanticIssues,
        identityCollisions: collection.identityCollisions
    )
}

private struct DependencyGraphDiagnosticCollection {
    let nodes: [DependencyGraphNode]
    let edges: [DependencyGraphEdge]
    let providers: [DependencyGraphProvider]
    let semanticIssues: [SemanticContainerReferenceIssue]
    let identityCollisions: [DependencyGraphIdentityCollision]
}

struct DependencyGraphIdentityCollision: Hashable, Sendable {
    let id: String
    let declarations: [ContainerDeclarationOccurrence]

    var isConditional: Bool {
        // Two unconditional declarations prove a duplicate even when another
        // declaration is conditional. Unknown conditions matter only when
        // choosing a branch could still eliminate the collision.
        declarations.filter { !$0.isConditional }.count < 2
            && declarations.contains(where: \.isConditional)
    }
}

private func collectDependencyGraphWithDiagnostics(
    snapshot: WorkspaceSourceSnapshot,
    validateDAG: Bool
) -> DependencyGraphDiagnosticCollection {
    if let manifest = snapshot.analysisManifest {
        return collectTargetScopedDependencyGraphWithDiagnostics(
            snapshot: snapshot,
            manifest: manifest,
            validateDAG: validateDAG
        )
    }

    let collector = ContainerCollector()
    for sourceFile in snapshot.files {
        collector.walkFile(
            relativePath: sourceFile.relativePath,
            tree: sourceFile.syntax,
            sourceFilePath: sourceFile.filePath
        )
    }

    // Root-path identities name the declaring file, so only declarations of
    // one file can share an identity, and those never coexist.
    let collisions = settleContainerIdentities(
        collector.declarationOccurrences
    ).collisions
    guard collisions.isEmpty else {
        return identityPreflightCollection(collisions)
    }
    let nodes = normalizeNodes(collector.nodes)
    guard !nodes.isEmpty else {
        return DependencyGraphDiagnosticCollection(
            nodes: [],
            edges: [],
            providers: [],
            semanticIssues: [],
            identityCollisions: []
        )
    }

    let semanticResolver = SemanticResolverIndex(
        nominalTypes: nodes.map {
            SemanticNominalTypeRecord(
                path: $0.semanticPath,
                components: $0.semanticPath.split(separator: ".").map(String.init)
            )
        },
        topLevelTypeAliases: collector.typeAliases
    )
    let containerIDsBySemanticPathAll = Dictionary(grouping: nodes, by: { $0.semanticPath })
        .mapValues { group in group.map(\.id).sorted() }
    let eligibleNodes = nodes.filter(\.validateDAG)
    let containerIDsBySemanticPathEligible = Dictionary(grouping: eligibleNodes, by: { $0.semanticPath })
        .mapValues { group in group.map(\.id).sorted() }

    let eligibleContainerIDsBySemanticPath = validateDAG
        ? containerIDsBySemanticPathEligible
        : containerIDsBySemanticPathAll
    let workspaceResolver = GraphContainerResolver.legacy(
        allContainerIDsBySemanticPath: containerIDsBySemanticPathAll,
        eligibleContainerIDsBySemanticPath: eligibleContainerIDsBySemanticPath,
        semanticResolver: semanticResolver
    )
    let visibility = GraphContainerVisibilityIndex(
        nodes: nodes,
        declarations: collector.declarationOccurrences,
        validateDAG: validateDAG
    )
    let moduleQualifiedResolution = rootModuleQualifiedResolution(
        allContainerIDsBySemanticPath: containerIDsBySemanticPathAll,
        eligibleContainerIDsBySemanticPath: eligibleContainerIDsBySemanticPath,
        declaredTypeNames: collector.declaredTypeNames
    )
    let resolverForFile: (String) -> GraphContainerResolver = { file in
        visibility.resolver(
            wrapping: workspaceResolver,
            referencingFile: file,
            moduleScope: nil,
            imports: .empty,
            moduleQualifiedResolution: moduleQualifiedResolution
        )
    }

    let usageCollector = ContainerUsageCollector(
        resolverForFile: resolverForFile
    )
    for sourceFile in snapshot.files {
        usageCollector.walkFile(relativePath: sourceFile.relativePath, tree: sourceFile.syntax)
    }

    var ownershipEdges: [DependencyGraphEdge] = []
    var resolvedContainerBindings: [String: [DependencyGraphProvider.ContainerBinding]] = [:]
    var ownershipSemanticIssues: [SemanticContainerReferenceIssue] = []
    var ownershipFallbackMatchedReferences: [String] = []
    for reference in collector.subContainerReferences {
        guard let childReference = reference.childReference else {
            ownershipSemanticIssues.append(
                SemanticContainerReferenceIssue(
                    sourceID: reference.parentID,
                    destinationDisplayName: reference.childDisplayName,
                    state: .excluded,
                    destinationCandidates: [],
                    excludedReason: nil,
                    aliasExpansionTrace: [],
                    usedSuffixFallback: false
                )
            )
            continue
        }
        guard let resolvedID = resolveContainerReferenceID(
            reference: childReference,
            sourceID: reference.parentID,
            resolver: resolverForFile(reference.sourceFile),
            semanticIssues: &ownershipSemanticIssues,
            fallbackMatchedReferences: &ownershipFallbackMatchedReferences
        ) else {
            continue
        }
        ownershipEdges.append(
            DependencyGraphEdge(
                fromID: reference.parentID,
                toID: resolvedID,
                label: reference.memberName,
                isOwnership: true,
                isAssistedFactoryOwnership:
                    reference.ownershipKind == .assistedFactory
            )
        )
        resolvedContainerBindings["\(reference.parentID).\(reference.memberName)"] = containerBindings(
            reference: reference,
            childContainerID: resolvedID,
            providers: collector.providers
        )
    }

    let contributionEdges = collector.multibindingContributions.map {
        contributionEdge(from: $0)
    }

    return DependencyGraphDiagnosticCollection(
        nodes: nodes,
        edges: deduplicateEdges(
            usageCollector.edges + ownershipEdges + contributionEdges
        ),
        providers: normalizeProviders(collector.providers.map { provider in
            guard let bindings = resolvedContainerBindings[provider.id] else {
                return provider
            }
            return provider.replacingContainerBindings(bindings)
        }),
        semanticIssues: usageCollector.semanticIssues + ownershipSemanticIssues,
        identityCollisions: []
    )
}

private struct TargetScopedCollectedSource {
    let sourceFile: WorkspaceSourceFile
    let targetID: WorkspaceTargetID
    let sourceImports: TargetAwareSourceImports
    let subContainerReferences: [PendingSubContainerReference]
    let multibindingContributions: [PendingMultibindingContribution]
    let providers: [DependencyGraphProvider]
}

private func collectTargetScopedDependencyGraphWithDiagnostics(
    snapshot: WorkspaceSourceSnapshot,
    manifest: WorkspaceAnalysisManifest,
    validateDAG: Bool
) -> DependencyGraphDiagnosticCollection {
    struct CollectedFile {
        let sourceFile: WorkspaceSourceFile
        let targetID: WorkspaceTargetID
        let sourceImports: TargetAwareSourceImports
        var collector: ContainerCollector
    }
    func collect(
        _ sourceFile: WorkspaceSourceFile,
        targetID: WorkspaceTargetID,
        fileQualifiedPaths: Set<String>
    ) -> ContainerCollector {
        let collector = ContainerCollector(
            moduleIdentity: targetID.rawValue
        )
        collector.walkFile(
            relativePath: sourceFile.sourceIdentity,
            tree: sourceFile.syntax,
            sourceFilePath: sourceFile.filePath,
            fileQualifiedPaths: fileQualifiedPaths
        )
        return collector
    }

    var collectedFiles: [CollectedFile] = []
    for sourceFile in snapshot.files.sorted(by: {
        $0.sourceIdentity < $1.sourceIdentity
    }) {
        guard let targetID = sourceFile.targetID else {
            continue
        }
        collectedFiles.append(
            CollectedFile(
                sourceFile: sourceFile,
                targetID: targetID,
                sourceImports: targetAwareSourceImports(in: sourceFile.syntax),
                collector: collect(
                    sourceFile,
                    targetID: targetID,
                    fileQualifiedPaths: []
                )
            )
        )
    }

    let moduleScopeBySourceFile = Dictionary(
        collectedFiles.compactMap { file in
            file.sourceFile.moduleScope.map {
                (file.sourceFile.sourceIdentity, $0)
            }
        },
        uniquingKeysWith: { first, _ in first }
    )
    let settledIdentities = settleContainerIdentities(
        collectedFiles.flatMap(\.collector.declarationOccurrences),
        moduleScopeBySourceFile: moduleScopeBySourceFile
    )
    let identityCollisions = settledIdentities.collisions
    guard identityCollisions.isEmpty else {
        return identityPreflightCollection(identityCollisions)
    }
    // Namesakes Swift lets coexist take file-qualified identities. Walk
    // their files again so every collected ID uses that form.
    let fileQualifiedPathsBySourceFile =
        settledIdentities.fileQualifiedPathsBySourceFile
    for index in collectedFiles.indices {
        let file = collectedFiles[index]
        guard let paths = fileQualifiedPathsBySourceFile[
            file.sourceFile.sourceIdentity
        ] else {
            continue
        }
        collectedFiles[index].collector = collect(
            file.sourceFile,
            targetID: file.targetID,
            fileQualifiedPaths: paths
        )
    }

    var collectedSources: [TargetScopedCollectedSource] = []
    var rawNodesByTargetID: [
        WorkspaceTargetID: [DependencyGraphNode]
    ] = [:]
    var aliasesByTargetID: [
        WorkspaceTargetID: [TargetAwareContainerAlias]
    ] = [:]
    var exportedImportsByTargetID: [
        WorkspaceTargetID: TargetAwareSourceImports
    ] = [:]
    for file in collectedFiles {
        let sourceFile = file.sourceFile
        let targetID = file.targetID
        let sourceImports = file.sourceImports
        let collector = file.collector
        let aliases = collector.typeAliases.map {
            TargetAwareContainerAlias(
                record: $0,
                sourceIdentity: sourceFile.sourceIdentity,
                sourceImports: sourceImports
            )
        }
        rawNodesByTargetID[targetID, default: []].append(
            contentsOf: collector.nodes
        )
        aliasesByTargetID[targetID, default: []].append(
            contentsOf: aliases
        )
        exportedImportsByTargetID[targetID] =
            (exportedImportsByTargetID[targetID] ?? .empty).merging(
                sourceImports.exportedOnly
            )
        collectedSources.append(
            TargetScopedCollectedSource(
                sourceFile: sourceFile,
                targetID: targetID,
                sourceImports: sourceImports,
                subContainerReferences: collector.subContainerReferences,
                multibindingContributions:
                    collector.multibindingContributions,
                providers: collector.providers
            )
        )
    }

    let nodesByTargetID = rawNodesByTargetID.mapValues(normalizeNodes)
    let nodes = normalizeNodes(nodesByTargetID.values.flatMap { $0 })
    guard !nodes.isEmpty else {
        return DependencyGraphDiagnosticCollection(
            nodes: [],
            edges: [],
            providers: [],
            semanticIssues: [],
            identityCollisions: identityCollisions
        )
    }

    let resolutionIndex = TargetAwareContainerResolutionIndex(
        manifest: manifest,
        nodesByTargetID: nodesByTargetID,
        aliasesByTargetID: aliasesByTargetID,
        exportedImportsByTargetID: exportedImportsByTargetID,
        validateDAG: validateDAG
    )
    let visibility = GraphContainerVisibilityIndex(
        nodes: nodes,
        declarations: collectedFiles.flatMap(
            \.collector.declarationOccurrences
        ),
        moduleScopeBySourceFile: moduleScopeBySourceFile,
        validateDAG: validateDAG
    )
    var edges: [DependencyGraphEdge] = []
    var semanticIssues: [SemanticContainerReferenceIssue] = []
    var resolvedContainerBindings: [String: [DependencyGraphProvider.ContainerBinding]] = [:]
    let allCollectedProviders = collectedSources.flatMap(\.providers)

    for collectedSource in collectedSources {
        let sourceIdentity = collectedSource.sourceFile.sourceIdentity
        let resolver = visibility.resolver(
            wrapping: resolutionIndex.resolver(
                from: collectedSource.targetID,
                sourceImports: collectedSource.sourceImports
            ),
            referencingFile: sourceIdentity,
            moduleScope: collectedSource.sourceFile.moduleScope,
            imports: collectedSource.sourceImports.merging(
                exportedImportsByTargetID[collectedSource.targetID] ?? .empty
            )
        )
        let usageCollector = ContainerUsageCollector(
            referenceResolver: resolver,
            moduleIdentity: collectedSource.targetID.rawValue
        )
        usageCollector.walkFile(
            relativePath: sourceIdentity,
            tree: collectedSource.sourceFile.syntax,
            fileQualifiedPaths:
                fileQualifiedPathsBySourceFile[sourceIdentity] ?? []
        )
        edges.append(contentsOf: usageCollector.edges)
        edges.append(contentsOf: collectedSource.multibindingContributions.map {
            contributionEdge(from: $0)
        })
        semanticIssues.append(contentsOf: usageCollector.semanticIssues)

        var ownershipFallbackMatchedReferences: [String] = []
        for reference in collectedSource.subContainerReferences {
            guard let childReference = reference.childReference else {
                semanticIssues.append(
                    SemanticContainerReferenceIssue(
                        sourceID: reference.parentID,
                        destinationDisplayName: reference.childDisplayName,
                        state: .excluded,
                        destinationCandidates: [],
                        excludedReason: nil,
                        aliasExpansionTrace: [],
                        usedSuffixFallback: false
                    )
                )
                continue
            }
            guard let resolvedID = resolveContainerReferenceID(
                reference: childReference,
                sourceID: reference.parentID,
                resolver: resolver,
                semanticIssues: &semanticIssues,
                fallbackMatchedReferences:
                    &ownershipFallbackMatchedReferences
            ) else {
                continue
            }
            edges.append(
                DependencyGraphEdge(
                    fromID: reference.parentID,
                    toID: resolvedID,
                    label: reference.memberName,
                    isOwnership: true,
                    isAssistedFactoryOwnership:
                        reference.ownershipKind == .assistedFactory
                )
            )
            resolvedContainerBindings["\(reference.parentID).\(reference.memberName)"] = containerBindings(
                reference: reference,
                childContainerID: resolvedID,
                providers: allCollectedProviders
            )
        }
    }

    return DependencyGraphDiagnosticCollection(
        nodes: nodes,
        edges: sortedGraphEdges(deduplicateEdges(edges)),
        providers: normalizeProviders(
            allCollectedProviders.map { provider in
                guard let bindings = resolvedContainerBindings[provider.id]
                else { return provider }
                return provider.replacingContainerBindings(bindings)
            }
        ),
        semanticIssues: semanticIssues,
        identityCollisions: identityCollisions
    )
}

private func containerBindings(
    reference: PendingSubContainerReference,
    childContainerID: String,
    providers: [DependencyGraphProvider]
) -> [DependencyGraphProvider.ContainerBinding] {
    let pairs: [SubContainerBindingArgument]
    if reference.usesImplicitSameNameWiring {
        pairs = providers
            .filter {
                $0.containerID == childContainerID
                    && $0.role == .input
                    && $0.inputKind == .container
            }
            .map {
                SubContainerBindingArgument(
                    childName: $0.name,
                    parentName: $0.name
                )
            }
    } else {
        pairs = reference.bindingPairs
    }

    let ownership: DependencyGraphProvider.ContainerBinding.Ownership =
        reference.ownershipKind == .assistedFactory ? .assisted : .fixed
    return pairs.map { pair in
        DependencyGraphProvider.ContainerBinding(
            childInputID: "\(childContainerID).\(pair.childName)",
            parentProviderID: "\(reference.parentID).\(pair.parentName)",
            ownership: ownership
        )
    }
}

private func contributionEdge(
    from contribution: PendingMultibindingContribution
) -> DependencyGraphEdge {
    DependencyGraphEdge(
        fromID: contribution.containerID,
        toID: contribution.containerID,
        label: contribution.collectionName,
        isContribution: true,
        contributor: contribution.contributorName,
        order: contribution.order
    )
}

private func sortedGraphEdges(
    _ edges: [DependencyGraphEdge]
) -> [DependencyGraphEdge] {
    edges.sorted { lhs, rhs in
        if lhs.fromID != rhs.fromID {
            return lhs.fromID < rhs.fromID
        }
        if lhs.toID != rhs.toID {
            return lhs.toID < rhs.toID
        }
        if lhs.label != rhs.label {
            switch (lhs.label, rhs.label) {
            case (nil, .some):
                return true
            case (.some, nil):
                return false
            case (.some(let lhsLabel), .some(let rhsLabel)):
                return lhsLabel < rhsLabel
            case (nil, nil):
                break
            }
        }
        if lhs.isOwnership != rhs.isOwnership {
            return lhs.isOwnership && !rhs.isOwnership
        }
        if lhs.isAssistedFactoryOwnership
            != rhs.isAssistedFactoryOwnership {
            return lhs.isAssistedFactoryOwnership
                && !rhs.isAssistedFactoryOwnership
        }
        if lhs.isContribution != rhs.isContribution {
            return lhs.isContribution && !rhs.isContribution
        }
        if lhs.order != rhs.order {
            return (lhs.order ?? .min) < (rhs.order ?? .min)
        }
        if lhs.contributor != rhs.contributor {
            return (lhs.contributor ?? "") < (rhs.contributor ?? "")
        }
        if lhs.isProvider != rhs.isProvider {
            return lhs.isProvider && !rhs.isProvider
        }
        if lhs.isSoft != rhs.isSoft {
            return lhs.isSoft && !rhs.isSoft
        }
        return false
    }
}

private func rootPrunedRenderGraph(
    nodes: [DependencyGraphNode],
    edges: [DependencyGraphEdge]
) -> (nodes: [DependencyGraphNode], edges: [DependencyGraphEdge])? {
    let rootIDs = nodes.filter(\.isRoot).map(\.id)
    guard !rootIDs.isEmpty else {
        return nil
    }

    var adjacency: [String: [String]] = [:]
    for edge in edges {
        adjacency[edge.fromID, default: []].append(edge.toID)
    }

    var reachableIDs = Set(rootIDs)
    var queue = rootIDs
    var index = 0
    while index < queue.count {
        let currentID = queue[index]
        index += 1
        for nextID in adjacency[currentID, default: []] where reachableIDs.insert(nextID).inserted {
            queue.append(nextID)
        }
    }

    return (
        nodes.filter { reachableIDs.contains($0.id) },
        edges.filter { reachableIDs.contains($0.fromID) && reachableIDs.contains($0.toID) }
    )
}

private func rootPruningWithoutRootsFailure() -> DependencyGraphCommandResult {
    DependencyGraphCommandResult(
        exitCode: DependencyGraphCoreExitCode.dagValidationFailure,
        stdout: "",
        stderr: "[graph.root-pruning-no-roots] Root pruning requires at least one @DIContainerRole(role: ContainerRole.root) declaration.\n"
    )
}

private func validateDependencyGraph(
    nodes: [DependencyGraphNode],
    edges: [DependencyGraphEdge],
    semanticIssues: [SemanticContainerReferenceIssue],
    identityCollisions: [DependencyGraphIdentityCollision]
) -> DependencyGraphCommandResult {
    let eligibleNodes = nodes.filter(\.validateDAG)
    guard !eligibleNodes.isEmpty || !identityCollisions.isEmpty else {
        return DependencyGraphCommandResult(
            exitCode: DependencyGraphCoreExitCode.success,
            stdout: "DAG validation passed (all containers opted out via validateDAG: false).\n",
            stderr: ""
        )
    }

    let nodeIDs = Set(eligibleNodes.map(\.id))
    let eligibleEdges = edges.filter { nodeIDs.contains($0.fromID) && nodeIDs.contains($0.toID) }
    let eligibleSemanticIssues = semanticIssues.filter { nodeIDs.contains($0.sourceID) }

    let adjacency = buildCycleDetectionAdjacency(nodes: eligibleNodes, edges: eligibleEdges)
    let cycleResult = analyzeDependencyCycles(adjacency: adjacency)
    let cycles = cycleResult.cycles
    if cycles.isEmpty,
       eligibleSemanticIssues.isEmpty,
       identityCollisions.isEmpty,
       !cycleResult.truncatedByDepthLimit {
        return DependencyGraphCommandResult(
            exitCode: DependencyGraphCoreExitCode.success,
            stdout: "DAG validation passed.\n",
            stderr: ""
        )
    }

    let labelsByID = Dictionary(
        nodes.map { ($0.id, $0.displayName) },
        uniquingKeysWith: { first, _ in first }
    )
    var lines: [String] = ["DAG validation failed."]

    if let failure = identityCollisionFailure(identityCollisions) {
        lines.append(contentsOf: failure.stderr.split(separator: "\n").map(String.init))
    }

    let ambiguousIssues = eligibleSemanticIssues.filter { $0.state == .ambiguous }
    let unresolvedIssues = eligibleSemanticIssues.filter { $0.state == .unresolved }
    let excludedIssues = eligibleSemanticIssues.filter { $0.state == .excluded }

    if !ambiguousIssues.isEmpty {
        lines.append("Ambiguous container references:")
        let unique = Set(ambiguousIssues).sorted { lhs, rhs in
            if lhs.sourceID == rhs.sourceID {
                return lhs.destinationDisplayName < rhs.destinationDisplayName
            }
            return lhs.sourceID < rhs.sourceID
        }
        for item in unique {
            let source = labelsByID[item.sourceID] ?? item.sourceID
            if item.destinationCandidates.isEmpty {
                lines.append("- [graph.ambiguous-container-reference] \(source) -> \(item.destinationDisplayName)")
            } else {
                let candidateSummary = item.destinationCandidates.joined(separator: ", ")
                lines.append(
                    "- [graph.ambiguous-container-reference] \(source) -> \(item.destinationDisplayName) candidates: \(candidateSummary)"
                )
            }
        }
    }

    if !unresolvedIssues.isEmpty {
        lines.append("Unresolved container references:")
        let unique = Set(unresolvedIssues).sorted { lhs, rhs in
            if lhs.sourceID == rhs.sourceID {
                return lhs.destinationDisplayName < rhs.destinationDisplayName
            }
            return lhs.sourceID < rhs.sourceID
        }
        for item in unique {
            let source = labelsByID[item.sourceID] ?? item.sourceID
            lines.append("- [graph.unresolved-container-reference] \(source) -> \(item.destinationDisplayName)")
        }
    }

    if !excludedIssues.isEmpty {
        lines.append("Excluded container references:")
        let unique = Set(excludedIssues).sorted { lhs, rhs in
            if lhs.sourceID == rhs.sourceID {
                return lhs.destinationDisplayName < rhs.destinationDisplayName
            }
            return lhs.sourceID < rhs.sourceID
        }
        for item in unique {
            let source = labelsByID[item.sourceID] ?? item.sourceID
            let detail = item.excludedReason ?? "unsupported semantic reference shape"
            lines.append("- [graph.excluded-container-reference] \(source) -> \(item.destinationDisplayName) reason: \(detail)")
        }
    }

    if !cycles.isEmpty {
        lines.append("Detected dependency cycles:")
        for cycle in cycles {
            let labels = cycle.map { labelsByID[$0] ?? $0 }
            lines.append("- [graph.dependency-cycle] \(labels.joined(separator: " -> "))")
        }
    }

    if cycleResult.truncatedByDepthLimit {
        if cycles.isEmpty {
            lines.append("Detected dependency cycles:")
        }
        lines.append("- [graph.dependency-cycle] cycle detection truncated at depth limit before validation completed")
    }

    return DependencyGraphCommandResult(
        exitCode: DependencyGraphCoreExitCode.dagValidationFailure,
        stdout: "",
        stderr: lines.joined(separator: "\n") + "\n"
    )
}

/// The snapshot does not carry active compiler conditions. Fail
/// before normalization so mutually exclusive graphs are never combined.
private func identityPreflightCollection(
    _ collisions: [DependencyGraphIdentityCollision]
) -> DependencyGraphDiagnosticCollection {
    DependencyGraphDiagnosticCollection(
        nodes: [],
        edges: [],
        providers: [],
        semanticIssues: [],
        identityCollisions: collisions
    )
}

private func identityCollisionFailure(
    _ collisions: [DependencyGraphIdentityCollision]
) -> DependencyGraphCommandResult? {
    guard !collisions.isEmpty else {
        return nil
    }
    var lines = ["Container identities could not be resolved:"]
    for collision in collisions {
        let code = collision.isConditional
            ? "graph.conditional-identity-unresolved"
            : "graph.duplicate-semantic-identity"
        lines.append(
            "- [\(code)] \(collision.id) declarations: \(collision.declarations.count)"
        )
        for declaration in collision.declarations {
            let source = declaration.source
            lines.append("\(source.path):\(source.line):\(source.column): note: container declaration")
        }
        if collision.isConditional {
            lines.append(
                "  Active compiler conditions are unavailable; graph validation cannot select "
                    + "or combine these conditional declarations. Keep one declaration per "
                    + "semantic identity in the analyzed source set, for example by selecting "
                    + "source files in the build target."
            )
        }
    }
    return DependencyGraphCommandResult(
        exitCode: DependencyGraphCoreExitCode.dagValidationFailure,
        stdout: "",
        stderr: lines.joined(separator: "\n") + "\n"
    )
}
