import Foundation
import InnoDICore
import InnoDIDependencyGraphCore
import InnoDIWorkspaceAnalysis
import Testing

/// Pins which spellings record an edge between containers, in `--root` and
/// `--analysis-manifest` mode, against the table in `Validation.md` and its
/// Korean mirror. Edges are read from syntax, like sibling edges; a spelling
/// that constructs a child without naming it in a call records none.
@Suite("Container edge spelling table")
struct ContainerEdgeSpellingTableTests {
    struct Row: Sendable, CustomTestStringConvertible {
        /// The first column of the documentation table, without backticks.
        let documented: String
        /// Members written in `ParentContainer`.
        let members: String
        let rootKind: String
        let manifestKind: String

        var testDescription: String { documented }
    }

    static let rows: [Row] = [
        Row(
            documented: "@SubContainer var child: ChildContainer",
            members: """
                @SubContainer(scope: .shared)
                var child: ChildContainer
            """,
            rootKind: "ownership",
            manifestKind: "ownership"
        ),
        Row(
            documented: "@SubContainer var child: Feature.ChildContainer",
            members: """
                @SubContainer(scope: .shared)
                var child: Feature.ChildContainer
            """,
            rootKind: "ownership",
            manifestKind: "ownership"
        ),
        Row(
            documented: "@SubContainerFactory(ChildContainer.self, bindings: ...)",
            members: """
                @SubContainerFactory(
                    AssistedChildContainer.self,
                    bindings: [(child: \\AssistedChildContainer.seed, parent: \\Self.seed)]
                )
                var child: AssistedChildContainer.AssistedFactory
            """,
            rootKind: "assistedFactoryOwnership",
            manifestKind: "assistedFactoryOwnership"
        ),
        Row(
            documented: "@Provide(.shared, ChildContainer.self, with: [...])",
            members: """
                @Provide(.shared, ChildContainer.self, with: [\\Self.seed])
                var child: ChildContainer
            """,
            rootKind: "none",
            manifestKind: "none"
        ),
        Row(
            documented: "factory: { ... ChildContainer(...) }",
            members: """
                @Provide(.shared, factory: { (seed: Int) in ChildContainer(seed: seed) })
                var child: ChildContainer
            """,
            rootKind: "hard",
            manifestKind: "hard"
        ),
        Row(
            documented: "factory: { ... ChildContainer.init(...) }",
            members: """
                @Provide(.shared, factory: { (seed: Int) in ChildContainer.init(seed: seed) })
                var child: ChildContainer
            """,
            rootKind: "hard",
            manifestKind: "hard"
        ),
        Row(
            documented: "factory: { ... -> ChildContainer in .init(...) }",
            members: """
                @Provide(.shared, factory: { (seed: Int) -> ChildContainer in .init(seed: seed) })
                var child: ChildContainer
            """,
            rootKind: "none",
            manifestKind: "none"
        ),
        Row(
            documented: "factory: { ... Feature.ChildContainer(...) }",
            members: """
                @Provide(.shared, factory: { (seed: Int) in Feature.ChildContainer(seed: seed) })
                var child: ChildContainer
            """,
            rootKind: "none",
            manifestKind: "hard"
        ),
        Row(
            documented: "factory: { ... Feature.ChildContainer(...) }` on `var child: Feature.ChildContainer",
            members: """
                @Provide(.shared, factory: { (seed: Int) in Feature.ChildContainer(seed: seed) })
                var child: Feature.ChildContainer
            """,
            rootKind: "hard",
            manifestKind: "hard"
        ),
        Row(
            documented: "factory: ChildContainer(...)",
            members: """
                @Provide(.shared, factory: ChildContainer(seed: 1))
                var child: ChildContainer
            """,
            rootKind: "hard",
            manifestKind: "hard"
        ),
        Row(
            documented: "factory: Wrapper(child: ChildContainer(...))",
            members: """
                @Provide(.shared, factory: Wrapper(child: ChildContainer(seed: 1)))
                var wrapper: Wrapper
            """,
            rootKind: "hard",
            manifestKind: "hard"
        ),
        Row(
            documented: "factory: ChildContainer.make()",
            members: """
                @Provide(.shared, factory: ChildContainer.make())
                var child: ChildContainer
            """,
            rootKind: "none",
            manifestKind: "none"
        ),
        Row(
            documented: "var child: ChildContainer = ChildContainer(...)",
            members: """
                @Provide(.shared)
                var child: ChildContainer = ChildContainer(seed: 1)
            """,
            rootKind: "none",
            manifestKind: "none"
        ),
        Row(
            documented: "factory: { (child: Lazy<ChildContainer>) in ... }",
            members: """
                @Provide(.shared, ChildContainer.self, with: [\\Self.seed])
                var child: ChildContainer
                @Provide(.shared, factory: { (child: Lazy<ChildContainer>) in LazyHolder(child: child) })
                var holder: LazyHolder
            """,
            rootKind: "soft",
            manifestKind: "soft"
        ),
        Row(
            documented: "factory: { (child: Lazy<Feature.ChildContainer>) in ... }",
            members: """
                @Provide(.shared, Feature.ChildContainer.self, with: [\\Self.seed])
                var child: Feature.ChildContainer
                @Provide(.shared, factory: { (child: Lazy<Feature.ChildContainer>) in LazyHolder(child: child) })
                var holder: LazyHolder
            """,
            rootKind: "soft",
            manifestKind: "soft"
        ),
        Row(
            documented: "factory: { (child: Provider<ChildContainer>) in ... }",
            members: """
                @Provide(.transient, ChildContainer.self, with: [\\Self.seed])
                var child: ChildContainer
                @Provide(.shared, factory: { (child: Provider<ChildContainer>) in ProviderHolder(child: child) })
                var holder: ProviderHolder
            """,
            rootKind: "provider",
            manifestKind: "provider"
        ),
        Row(
            documented: "var child: ChildContainer { ChildContainer(...) }",
            members: """
                var child: ChildContainer { ChildContainer(seed: seed) }
            """,
            rootKind: "none",
            manifestKind: "none"
        ),
    ]

    @Test("Each spelling records the documented edge in both modes", arguments: rows)
    func spellingRecordsDocumentedEdge(row: Row) throws {
        let fixture = try EdgeTableFixture(parentMembers: row.members)
        defer { fixture.remove() }

        let rootGraph = collectDependencyGraph(
            snapshot: try loadWorkspaceSourceSnapshot(rootPath: fixture.root.path),
            validateDAG: false
        )
        #expect(rootGraph.preflightFailure == nil)
        #expect(parentToChildKinds(rootGraph) == row.rootKind)

        let manifestGraph = collectDependencyGraph(
            snapshot: try loadWorkspaceSourceSnapshot(
                manifest: try loadWorkspaceAnalysisManifest(at: fixture.manifestURL)
            ),
            validateDAG: false
        )
        #expect(manifestGraph.preflightFailure == nil)
        #expect(parentToChildKinds(manifestGraph) == row.manifestKind)

        // The table names the JSON `kind` field; read it from the CLI.
        let rendered = try runCLI([
            "--analysis-manifest", fixture.manifestURL.path,
            "--format", "json",
            "--root-pruning", "all",
        ])
        #expect(rendered.exitCode == 0)
        #expect(try jsonParentToChildKinds(rendered.stdout) == row.manifestKind)
    }

    @Test("The English and Korean tables match the pinned rows")
    func documentationTablesMatchRows() throws {
        let expected = Self.rows.map {
            [$0.documented, $0.rootKind, $0.manifestKind]
        }
        let documents = [
            ("Sources/InnoDI/InnoDI.docc/Validation.md", "### Container Edges"),
            ("Sources/InnoDI/InnoDI.docc/ko.lproj/Validation.md", "### 컨테이너 간 edge"),
        ]
        for (path, heading) in documents {
            let source = try String(
                contentsOf: packageRootURL().appendingPathComponent(path),
                encoding: .utf8
            )
            #expect(try tableRows(in: source, after: heading) == expected, "\(path)")
        }
    }

    /// Mutual construction that compiles in one module and runs without
    /// recursion: `.onDemand` cells store no child inline. With no edge for
    /// `Type.self` or a property initializer, neither graph fails validation.
    @Test(
        "Compiling on-demand mutual construction validates in both modes",
        arguments: [
            (
                "@Provide(.shared, BContainer.self, with: [], initialization: .onDemand)\n    var b: BContainer",
                "@Provide(.shared, AContainer.self, with: [], initialization: .onDemand)\n    var a: AContainer"
            ),
            (
                "@Provide(.shared, initialization: .onDemand)\n    var b: BContainer = BContainer()",
                "@Provide(.shared, initialization: .onDemand)\n    var a: AContainer = AContainer()"
            ),
        ]
    )
    func onDemandMutualConstructionValidates(aMember: String, bMember: String) throws {
        let root = try makeEdgeTableRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeEdgeTableFile(
            """
            import InnoDI

            @DIContainer
            struct AContainer {
                \(aMember)
            }

            @DIContainer
            struct BContainer {
                \(bMember)
            }
            """,
            to: root,
            "Sources/App/App.swift"
        )
        let manifestURL = try writeEdgeTableManifest(
            root: root,
            targets: [("App", ["Sources/App/App.swift"], [])]
        )

        let rootResult = try runCLI(["--root", root.path, "--validate-dag"])
        let manifestResult = try runCLI(["--analysis-manifest", manifestURL.path, "--validate-dag"])
        #expect(rootResult.exitCode == 0)
        #expect(rootResult.stdout == "DAG validation passed.\n")
        #expect(manifestResult.exitCode == 0)
        #expect(manifestResult.stdout == "DAG validation passed.\n")
    }

    private func parentToChildKinds(_ graph: DependencyGraphAnalysis) -> String {
        guard let parent = graph.nodes.first(where: { $0.displayName == "ParentContainer" })
        else {
            return "missing ParentContainer"
        }
        let kinds = Set(
            graph.edges
                .filter { $0.fromID == parent.id && $0.toID != parent.id }
                .map(edgeKindName)
        )
        return kinds.isEmpty ? "none" : kinds.sorted().joined(separator: "+")
    }

    private func jsonParentToChildKinds(_ json: String) throws -> String {
        let object = try #require(
            JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        )
        let nodes = try #require(object["nodes"] as? [[String: Any]])
        let edges = try #require(object["edges"] as? [[String: Any]])
        let parentID = try #require(
            nodes.first { $0["displayName"] as? String == "ParentContainer" }?["id"]
                as? String
        )
        let kinds = Set(
            edges
                .filter {
                    $0["from"] as? String == parentID && $0["to"] as? String != parentID
                }
                .compactMap { $0["kind"] as? String }
        )
        return kinds.isEmpty ? "none" : kinds.sorted().joined(separator: "+")
    }

    private func tableRows(in source: String, after heading: String) throws -> [[String]] {
        let headingRange = try #require(source.range(of: "\n\(heading)\n"))
        var rows: [[String]] = []
        var inTable = false
        for line in source[headingRange.upperBound...].split(
            separator: "\n",
            omittingEmptySubsequences: false
        ) {
            if line.hasPrefix("|") {
                inTable = true
                let cells = line.split(separator: "|").map {
                    $0.trimmingCharacters(in: .whitespaces)
                }
                // Skip the header and the delimiter row.
                guard cells.count == 3, cells[0].hasPrefix("`") else { continue }
                rows.append(cells.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "`")) })
            } else if inTable {
                break
            }
        }
        return rows
    }
}

/// The JSON `kind` names, as `renderJSON` derives them.
private func edgeKindName(_ edge: DependencyGraphEdge) -> String {
    if edge.isContribution { return "contribution" }
    if edge.isAssistedFactoryOwnership { return "assistedFactoryOwnership" }
    if edge.isOwnership { return "ownership" }
    if edge.isProvider { return "provider" }
    if edge.isSoft { return "soft" }
    return "hard"
}

/// A parent in module `App` and its children in module `Feature`, the shape in
/// which every call spelling in the table also compiles: Swift does not let a
/// `@Provide` argument call the generated initializer of a container declared
/// in the same module.
private struct EdgeTableFixture {
    let root: URL
    let manifestURL: URL

    init(parentMembers: String) throws {
        root = try makeEdgeTableRoot()
        try writeEdgeTableFile(
            """
            import InnoDI

            @DIContainer
            public struct ChildContainer {
                @Input public var seed: Int
            }

            extension ChildContainer {
                public static func make() -> ChildContainer { ChildContainer(seed: 1) }
            }

            @DIContainer
            public struct AssistedChildContainer {
                @Input public var seed: Int
                @Input(.assisted) public var id: Int

                @AssistedFactory(
                    AssistedChildContainer.self,
                    static: [\\AssistedChildContainer.seed],
                    assisted: [\\AssistedChildContainer.id]
                )
                public struct AssistedFactory {}
            }
            """,
            to: root,
            "Sources/Feature/Child.swift"
        )
        try writeEdgeTableFile(
            """
            import Feature
            import InnoDI

            struct Wrapper { let child: ChildContainer }
            struct LazyHolder { let child: Lazy<ChildContainer> }
            struct ProviderHolder { let child: Provider<ChildContainer> }

            @DIContainer
            struct ParentContainer {
                @Input var seed: Int
            \(parentMembers)
            }
            """,
            to: root,
            "Sources/App/Parent.swift"
        )
        manifestURL = try writeEdgeTableManifest(
            root: root,
            targets: [
                ("App", ["Sources/App/Parent.swift"], ["Feature"]),
                ("Feature", ["Sources/Feature/Child.swift"], []),
            ]
        )
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}

private func makeEdgeTableRoot() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("InnoDI-EdgeTable-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func writeEdgeTableFile(_ contents: String, to root: URL, _ relativePath: String) throws {
    let url = root.appendingPathComponent(relativePath)
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try contents.write(to: url, atomically: true, encoding: .utf8)
}

/// Writes a SwiftPM manifest whose first target is primary and whose other
/// targets are its dependencies.
private func writeEdgeTableManifest(
    root: URL,
    targets: [(module: String, sources: [String], dependencies: [String])]
) throws -> URL {
    let packageIdentity = "edge-table"
    let rootPath = root.path(percentEncoded: false)
    let id = { (module: String) in
        WorkspaceTargetID.swiftPM(packageIdentity: packageIdentity, moduleName: module)
    }
    let manifest = WorkspaceAnalysisManifest(
        rootPackageIdentity: packageIdentity,
        rootPackageDirectory: rootPath,
        primaryTargetID: id(targets[0].module),
        targets: targets.enumerated().map { index, target in
            WorkspaceAnalysisTarget(
                id: id(target.module),
                packageIdentity: packageIdentity,
                packageDisplayName: "Edge Table",
                packageDirectory: rootPath,
                targetName: target.module,
                moduleName: target.module,
                kind: .generic,
                role: index == 0 ? .primary : .dependency,
                sources: target.sources.map {
                    WorkspaceAnalysisSource(
                        filePath: root.appendingPathComponent($0).path(percentEncoded: false),
                        logicalPath: $0,
                        origin: .declared
                    )
                },
                dependencies: target.dependencies.map {
                    WorkspaceAnalysisDependency(kind: .target, name: $0, targetIDs: [id($0)])
                }
            )
        }
    )
    let url = root.appendingPathComponent("workspace-analysis.json")
    try encodeWorkspaceAnalysisManifest(manifest).write(to: url)
    return url
}
