import InnoDICore
import InnoDIWorkspaceAnalysis

/// Outcome of grouping container declarations by graph identity.
struct SettledContainerIdentities {
    /// Groups that Swift itself would reject, or that the snapshot cannot
    /// prove distinct. Reported as `graph.duplicate-semantic-identity` or
    /// `graph.conditional-identity-unresolved`.
    let collisions: [DependencyGraphIdentityCollision]
    /// Declaration paths, per declaring file, whose shared identity names
    /// declarations Swift lets coexist. Each takes the file-qualified form
    /// (see `GraphIdentity.makeContainerID`).
    let fileQualifiedPathsBySourceFile: [String: Set<String>]
}

/// Groups declarations by identity and separates the namesakes Swift accepts
/// from real duplicates.
///
/// Two declarations of one path coexist when Swift could never see both from
/// one file: both are file-private (`private` or `fileprivate`, on the
/// declaration or an enclosing type) and live in different files, or they
/// belong to different modules of a Tuist fallback snapshot. Any other pair,
/// including a declaration whose module is unknown, keeps the group a
/// collision, exactly as before. Root-path identities already name the file,
/// so there a group only ever holds declarations of one file.
func settleContainerIdentities(
    _ declarations: [ContainerDeclarationOccurrence],
    moduleScopeBySourceFile: [String: WorkspaceSourceModuleScope] = [:]
) -> SettledContainerIdentities {
    var collisions: [DependencyGraphIdentityCollision] = []
    var fileQualifiedPaths: [String: Set<String>] = [:]

    for (id, occurrences) in Dictionary(grouping: declarations, by: \.containerID) {
        guard occurrences.count > 1 else {
            continue
        }
        if declarationsCoexist(
            occurrences,
            moduleScopeBySourceFile: moduleScopeBySourceFile
        ) {
            for occurrence in occurrences {
                fileQualifiedPaths[occurrence.sourceFile, default: []]
                    .insert(occurrence.semanticPath)
            }
            continue
        }
        collisions.append(
            DependencyGraphIdentityCollision(
                id: id,
                declarations: occurrences.sorted { lhs, rhs in
                    if lhs.source.path != rhs.source.path {
                        return lhs.source.path < rhs.source.path
                    }
                    if lhs.source.line != rhs.source.line {
                        return lhs.source.line < rhs.source.line
                    }
                    return lhs.source.column < rhs.source.column
                }
            )
        )
    }

    return SettledContainerIdentities(
        collisions: collisions.sorted { $0.id < $1.id },
        fileQualifiedPathsBySourceFile: fileQualifiedPaths
    )
}

private func declarationsCoexist(
    _ occurrences: [ContainerDeclarationOccurrence],
    moduleScopeBySourceFile: [String: WorkspaceSourceModuleScope]
) -> Bool {
    for (offset, lhs) in occurrences.enumerated() {
        for rhs in occurrences.dropFirst(offset + 1) {
            if let lhsScope = moduleScopeBySourceFile[lhs.sourceFile],
               let rhsScope = moduleScopeBySourceFile[rhs.sourceFile],
               lhsScope.id != rhsScope.id {
                continue
            }
            guard lhs.isFileScoped,
                  rhs.isFileScoped,
                  lhs.sourceFile != rhs.sourceFile else {
                return false
            }
        }
    }
    return true
}

/// Swift visibility facts about the collected containers that a
/// target-wide lookup does not see: which declarations are file-private,
/// and, in a Tuist fallback snapshot, which module declares each one.
struct GraphContainerVisibilityIndex {
    private let declaringFileByFileScopedID: [String: String]
    private let moduleScopeByID: [String: WorkspaceSourceModuleScope]
    private let idsByModuleNameAndPath: [String: [String: [String]]]
    private let eligibleIDsByModuleNameAndPath: [String: [String: [String]]]

    init(
        nodes: [DependencyGraphNode],
        declarations: [ContainerDeclarationOccurrence],
        moduleScopeBySourceFile: [String: WorkspaceSourceModuleScope] = [:],
        validateDAG: Bool
    ) {
        let nodesByID = Dictionary(
            nodes.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var declaringFileByFileScopedID: [String: String] = [:]
        var moduleScopeByID: [String: WorkspaceSourceModuleScope] = [:]
        var idsByModuleNameAndPath: [String: [String: [String]]] = [:]
        var eligibleIDsByModuleNameAndPath: [String: [String: [String]]] = [:]
        for declaration in declarations {
            guard let node = nodesByID[declaration.containerID] else {
                continue
            }
            if declaration.isFileScoped {
                declaringFileByFileScopedID[node.id] = declaration.sourceFile
            }
            guard let scope = moduleScopeBySourceFile[declaration.sourceFile]
            else {
                continue
            }
            moduleScopeByID[node.id] = scope
            // A file-private container is invisible to a module-qualified
            // reference, which always comes from another file.
            guard !declaration.isFileScoped else {
                continue
            }
            idsByModuleNameAndPath[scope.moduleName, default: [:]][
                node.semanticPath, default: []
            ].append(node.id)
            if !validateDAG || node.validateDAG {
                eligibleIDsByModuleNameAndPath[scope.moduleName, default: [:]][
                    node.semanticPath, default: []
                ].append(node.id)
            }
        }
        self.declaringFileByFileScopedID = declaringFileByFileScopedID
        self.moduleScopeByID = moduleScopeByID
        self.idsByModuleNameAndPath = idsByModuleNameAndPath.mapValues {
            $0.mapValues { Array(Set($0)).sorted() }
        }
        self.eligibleIDsByModuleNameAndPath = eligibleIDsByModuleNameAndPath
            .mapValues { $0.mapValues { Array(Set($0)).sorted() } }
    }

    /// Wraps `base` for references written in `referencingFile`.
    ///
    /// Several candidates narrow by Swift's lookup rules: a file-private
    /// namesake in the referencing file wins; file-private namesakes in other
    /// files are invisible; in a Tuist fallback snapshot a candidate from the
    /// file's own module wins, else one from a module the file imports. A
    /// narrowing that would leave nothing keeps the original candidates.
    ///
    /// `moduleQualifiedResolution` is consulted only for reported references
    /// (see `GraphContainerResolver.resolveReported`). The Tuist module
    /// lookup comes first: a leading component that names a module
    /// `Project.swift` assigns sources to resolves against that module's
    /// containers.
    func resolver(
        wrapping base: GraphContainerResolver,
        referencingFile: String,
        moduleScope: WorkspaceSourceModuleScope?,
        imports: TargetAwareSourceImports,
        moduleQualifiedResolution: ((SemanticTypeReference) -> GraphContainerResolution?)? = nil
    ) -> GraphContainerResolver {
        let narrow: (GraphContainerResolution) -> GraphContainerResolution = { resolution in
            narrowing(
                resolution,
                referencingFile: referencingFile,
                moduleScope: moduleScope,
                imports: imports
            )
        }
        return GraphContainerResolver(
            resolution: { reference in
                narrow(base.resolve(reference))
            },
            moduleQualifiedResolution: { reference in
                let qualified = scopedModuleQualifiedResolution(reference)
                    ?? moduleQualifiedResolution?(reference)
                return qualified.map(narrow)
            }
        )
    }

    private func scopedModuleQualifiedResolution(
        _ reference: SemanticTypeReference
    ) -> GraphContainerResolution? {
        guard reference.components.count > 1,
              let moduleName = reference.components.first,
              let idsByPath = idsByModuleNameAndPath[moduleName] else {
            return nil
        }
        let path = reference.components.dropFirst().joined(separator: ".")
        guard let ids = idsByPath[path], !ids.isEmpty else {
            return nil
        }
        return GraphContainerResolution(
            state: ids.count > 1 ? .ambiguous : .resolved,
            allCandidateIDs: ids,
            eligibleCandidateIDs: eligibleIDsByModuleNameAndPath[moduleName]?[path] ?? [],
            excludedReason: nil,
            aliasExpansionTrace: [],
            usedSuffixFallback: false
        )
    }

    private func narrowing(
        _ resolution: GraphContainerResolution,
        referencingFile: String,
        moduleScope: WorkspaceSourceModuleScope?,
        imports: TargetAwareSourceImports
    ) -> GraphContainerResolution {
        let candidates = resolution.allCandidateIDs
        guard candidates.count > 1,
              resolution.state == .resolved || resolution.state == .ambiguous
        else {
            return resolution
        }

        let sameFile = candidates.filter {
            declaringFileByFileScopedID[$0] == referencingFile
        }
        var chosen = sameFile.isEmpty
            ? candidates.filter { declaringFileByFileScopedID[$0] == nil }
            : sameFile
        if sameFile.isEmpty,
           let moduleScope,
           chosen.count > 1,
           chosen.allSatisfy({ moduleScopeByID[$0] != nil }) {
            let sameModule = chosen.filter {
                moduleScopeByID[$0]?.id == moduleScope.id
            }
            let imported = chosen.filter { id in
                guard let scope = moduleScopeByID[id] else { return false }
                return imports.entries.contains {
                    !$0.isConditional && $0.moduleName == scope.moduleName
                }
            }
            if !sameModule.isEmpty {
                chosen = sameModule
            } else if !imported.isEmpty {
                chosen = imported
            }
        }

        guard !chosen.isEmpty, chosen.count < candidates.count else {
            return resolution
        }
        return GraphContainerResolution(
            state: chosen.count > 1 ? .ambiguous : .resolved,
            allCandidateIDs: chosen,
            eligibleCandidateIDs: resolution.eligibleCandidateIDs.filter(
                chosen.contains
            ),
            excludedReason: resolution.excludedReason,
            aliasExpansionTrace: resolution.aliasExpansionTrace,
            usedSuffixFallback: resolution.usedSuffixFallback,
            requiresDiagnostic: resolution.requiresDiagnostic
        )
    }
}

/// Root-path analysis has no module names. A reference that does not resolve
/// as written, and is reported if it stays unresolved, may still spell a
/// module qualifier: `Feature.ChildContainer` for a top-level
/// `ChildContainer` declared in module `Feature`. The leading component is
/// read as a module only when no type or typealias in the workspace has that
/// name, and the remaining path must spell a container's declared path
/// exactly. Several such containers keep the ambiguity diagnostic.
func rootModuleQualifiedResolution(
    allContainerIDsBySemanticPath: [String: [String]],
    eligibleContainerIDsBySemanticPath: [String: [String]],
    declaredTypeNames: Set<String>
) -> (SemanticTypeReference) -> GraphContainerResolution? {
    { reference in
        guard reference.components.count > 1,
              let qualifier = reference.components.first,
              !declaredTypeNames.contains(qualifier) else {
            return nil
        }
        let path = reference.components.dropFirst().joined(separator: ".")
        guard let ids = allContainerIDsBySemanticPath[path], !ids.isEmpty else {
            return nil
        }
        return GraphContainerResolution(
            state: ids.count > 1 ? .ambiguous : .resolved,
            allCandidateIDs: ids,
            eligibleCandidateIDs: eligibleContainerIDsBySemanticPath[path] ?? [],
            excludedReason: nil,
            aliasExpansionTrace: [],
            usedSuffixFallback: false
        )
    }
}
