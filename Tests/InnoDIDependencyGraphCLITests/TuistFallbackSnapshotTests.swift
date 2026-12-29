import Foundation
import InnoDIWorkspaceAnalysis
import Testing

/// In a Tuist workspace the Xcode plugin cannot see the cross-project target
/// graph, so it validates one primary target that holds every production
/// source of the workspace, plus the workspace's `Project.swift` files. The
/// analysis reads each target's literal `sources:` globs to learn which module
/// declares a source, so same-named containers of different modules coexist.
/// Without that information it keeps the previous whole-workspace behavior.
/// `IntegrationGuide.md` documents both; change it together with this suite.
@Suite("Tuist fallback snapshot")
struct TuistFallbackSnapshotTests {
    @Test("Same-named containers in two Tuist modules coexist, each mounted by its own module")
    func sameNamedContainersCoexist() throws {
        let fixture = try TuistFallbackFixture()
        defer { fixture.remove() }

        let result = try runCLI(["--analysis-manifest", fixture.manifestURL.path, "--validate-dag"])
        #expect(result.exitCode == 0, Comment(rawValue: result.stderr))
        #expect(result.stdout == "DAG validation passed.\n")

        let graph = try fixture.renderedGraph()
        let featureA = "xcode:Demo:App::Projects/Demo/FeatureA/Sources/Session.swift#SessionContainer"
        let featureB = "xcode:Demo:App::Projects/Demo/FeatureB/Sources/Session.swift#SessionContainer"
        // Unique containers keep their target-scoped identities byte for byte.
        #expect(graph.nodeIDs == [
            "xcode:Demo:App::AppContainer",
            "xcode:Demo:App::FeatureAContainer",
            "xcode:Demo:App::FeatureBContainer",
            featureA,
            featureB,
        ])
        #expect(graph.ownership == [
            "xcode:Demo:App::FeatureAContainer": featureA,
            "xcode:Demo:App::FeatureBContainer": featureB,
        ])
    }

    @Test("Without Project.swift the fallback keeps one identity per name")
    func withoutProjectManifestNamesakesCollide() throws {
        let fixture = try TuistFallbackFixture(listsProjectManifest: false)
        defer { fixture.remove() }

        let result = try runCLI(["--analysis-manifest", fixture.manifestURL.path, "--validate-dag"])
        #expect(result.exitCode == 3)
        #expect(result.stderr.contains(
            "- [graph.duplicate-semantic-identity] xcode:Demo:App::SessionContainer declarations: 2"
        ))
    }

    enum UnassigningEdit: String, CaseIterable, Sendable {
        case helperBuiltTargets
        case globWithExclusions
        case targetWithoutSources
        case sourceMatchedByTwoTargets
        case notATuistManifest
        case unparsableSwift

        func apply(to project: String) -> String {
            switch self {
            case .helperBuiltTargets:
                return "import ProjectDescription\nimport ProjectDescriptionHelpers\n\n"
                    + "let project = Project.app(name: \"Demo\")\n"
            case .globWithExclusions:
                return project.replacingOccurrences(
                    of: "sources: [\"FeatureB/Sources/**\"]",
                    with: "sources: [.glob(\"FeatureB/Sources/**\", excluding: [])]"
                )
            case .targetWithoutSources:
                return project.replacingOccurrences(
                    of: ", sources: [\"FeatureB/Sources/**\"]",
                    with: ""
                )
            case .sourceMatchedByTwoTargets:
                return project.replacingOccurrences(
                    of: "sources: [\"App/Sources/**\"]",
                    with: "sources: [\"App/Sources/**\", \"FeatureB/**\"]"
                )
            case .notATuistManifest:
                return project.replacingOccurrences(
                    of: "import ProjectDescription",
                    with: "import Foundation"
                )
            case .unparsableSwift:
                return "let project = Project(name: \"Demo\", targets: [ .target(\n"
            }
        }
    }

    @Test(
        "A Project.swift that does not assign both sources keeps the previous behavior",
        arguments: UnassigningEdit.allCases
    )
    func unassignedSourcesKeepPreviousBehavior(edit: UnassigningEdit) throws {
        let fixture = try TuistFallbackFixture(editProject: edit.apply(to:))
        defer { fixture.remove() }

        let result = try runCLI(["--analysis-manifest", fixture.manifestURL.path, "--validate-dag"])
        #expect(result.exitCode == 3, "\(edit)")
        #expect(result.stderr.contains(
            "- [graph.duplicate-semantic-identity] xcode:Demo:App::SessionContainer declarations: 2"
        ), "\(edit): \(result.stderr)")
    }

    @Test("Without Workspace.swift and Tuist.swift the manifest is not the Tuist fallback")
    func requiresTuistWorkspaceFiles() throws {
        let fixture = try TuistFallbackFixture(writesTuistFiles: false)
        defer { fixture.remove() }

        let result = try runCLI(["--analysis-manifest", fixture.manifestURL.path, "--validate-dag"])
        #expect(result.exitCode == 3)
        #expect(result.stderr.contains("[graph.duplicate-semantic-identity] xcode:Demo:App::SessionContainer"))
    }

    @Test("Two internal namesakes in one Tuist module stay duplicates")
    func sameModuleNamesakesStayDuplicates() throws {
        let fixture = try TuistFallbackFixture(extraSources: [
            "Projects/Demo/FeatureA/Sources/Session2.swift": sessionSource(module: "A2"),
        ])
        defer { fixture.remove() }

        let result = try runCLI(["--analysis-manifest", fixture.manifestURL.path, "--validate-dag"])
        #expect(result.exitCode == 3)
        #expect(result.stderr.contains(
            "- [graph.duplicate-semantic-identity] xcode:Demo:App::SessionContainer declarations: 3"
        ))
    }

    @Test(
        "A reference from another module follows its imports and qualifiers",
        arguments: [
            ("import FeatureA\nimport FeatureB", "FeatureB.SessionContainer", "FeatureB"),
            ("import FeatureA\nimport FeatureB", "FeatureA.FeatureAContainer", nil),
            ("import FeatureA", "SessionContainer", "FeatureA"),
        ] as [(String, String, String?)]
    )
    func crossModuleReferenceResolves(imports: String, type: String, module: String?) throws {
        let fixture = try TuistFallbackFixture(appMember: type, appImports: imports)
        defer { fixture.remove() }

        let result = try runCLI(["--analysis-manifest", fixture.manifestURL.path, "--validate-dag"])
        #expect(result.exitCode == 0, Comment(rawValue: result.stderr))
        if let module {
            #expect(try fixture.renderedGraph().ownership["xcode:Demo:App::AppContainer"]
                == "xcode:Demo:App::Projects/Demo/\(module)/Sources/Session.swift#SessionContainer")
        }
    }

    @Test("A reference Swift finds ambiguous, or to an unknown module, is still reported")
    func ambiguousOrUnknownReferenceIsReported() throws {
        let ambiguous = try TuistFallbackFixture(
            appMember: "SessionContainer",
            appImports: "import FeatureA\nimport FeatureB"
        )
        defer { ambiguous.remove() }
        let ambiguousResult = try runCLI(["--analysis-manifest", ambiguous.manifestURL.path, "--validate-dag"])
        #expect(ambiguousResult.exitCode == 3)
        #expect(ambiguousResult.stderr.contains(
            "[graph.ambiguous-container-reference] AppContainer -> SessionContainer"
        ))

        let unknown = try TuistFallbackFixture(appMember: "Other.SessionContainer", appImports: "import FeatureA")
        defer { unknown.remove() }
        let unknownResult = try runCLI(["--analysis-manifest", unknown.manifestURL.path, "--validate-dag"])
        #expect(unknownResult.exitCode == 3)
        #expect(unknownResult.stderr.contains(
            "[graph.unresolved-container-reference] AppContainer -> Other.SessionContainer"
        ))
    }

    @Test("Project.swift files are read for modules, not validated as sources")
    func projectManifestsAreNotAnalyzedAsSources() throws {
        let fixture = try TuistFallbackFixture(editProject: { project in
            project + "\n@DIContainer\nstruct SessionContainer {}\n"
        })
        defer { fixture.remove() }

        let result = try runCLI(["--analysis-manifest", fixture.manifestURL.path, "--validate-dag"])
        #expect(result.exitCode == 0, Comment(rawValue: result.stderr))
        #expect(try fixture.renderedGraph().nodeIDs.count == 5)
    }

    @Test("The integration guide documents the module rule in both languages")
    func guideDocumentsModuleRule() throws {
        for path in [
            "Sources/InnoDI/InnoDI.docc/IntegrationGuide.md",
            "Sources/InnoDI/InnoDI.docc/ko.lproj/IntegrationGuide.md",
        ] {
            let guide = try String(
                contentsOf: packageRootURL().appendingPathComponent(path),
                encoding: .utf8
            )
            #expect(guide.contains("`Project.swift`"), "\(path)")
            #expect(guide.contains("`sources:`"), "\(path)")
            #expect(guide.contains("`graph.duplicate-semantic-identity`"), "\(path)")
            #expect(guide.contains("`SessionContainer`"), "\(path)")
        }
    }
}

private func sessionSource(module: String) -> String {
    """
    import InnoDI

    @DIContainer
    struct SessionContainer {
        @Provide(.shared, factory: 1)
        var value: Int
    }

    @DIContainer
    struct Feature\(module)Container {
        @SubContainer(scope: .shared)
        var session: SessionContainer
    }
    """
}

private let defaultProjectManifest = """
    import ProjectDescription

    let project = Project(
        name: "Demo",
        targets: [
            .target(name: "FeatureA", destinations: .macOS, product: .staticFramework, bundleId: "a", sources: ["FeatureA/Sources/**"]),
            .target(name: "FeatureB", destinations: .macOS, product: .staticFramework, bundleId: "b", sources: ["FeatureB/Sources/**"]),
            .target(
                name: "App", destinations: .macOS, product: .staticFramework, bundleId: "app",
                sources: ["App/Sources/**"],
                dependencies: [.target(name: "FeatureA"), .target(name: "FeatureB")]
            ),
        ]
    )
    """

/// The manifest shape `XcodeWorkspaceAnalysisManifestProducer` builds for a
/// Tuist workspace: build system `xcode`, one primary target rooted at the
/// workspace, every production source and every `Project.swift` listed under
/// it, and `Workspace.swift` plus `Tuist.swift` at the root.
private struct TuistFallbackFixture {
    struct RenderedGraph {
        let nodeIDs: [String]
        let ownership: [String: String]
    }

    let root: URL
    let manifestURL: URL

    init(
        listsProjectManifest: Bool = true,
        writesTuistFiles: Bool = true,
        editProject: (String) -> String = { $0 },
        extraSources: [String: String] = [:],
        appMember: String? = nil,
        appImports: String = "import FeatureA\nimport FeatureB"
    ) throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InnoDI-TuistFallback-\(UUID().uuidString)", isDirectory: true)
        let appMembers = appMember.map {
            "    @SubContainer(scope: .shared)\n    var mounted: \($0)"
        } ?? "    @Provide(.shared, factory: 0)\n    var seed: Int"
        var sources = [
            "Projects/Demo/App/Sources/App.swift": """
                \(appImports)
                import InnoDI

                @DIContainerRole(role: ContainerRole.root)
                struct AppContainer {
                \(appMembers)
                }
                """,
            "Projects/Demo/FeatureA/Sources/Session.swift": sessionSource(module: "A"),
            "Projects/Demo/FeatureB/Sources/Session.swift": sessionSource(module: "B"),
        ].merging(extraSources) { first, _ in first }
        var listed = sources.keys.sorted()
        sources["Projects/Demo/Project.swift"] = editProject(defaultProjectManifest)
        if listsProjectManifest {
            listed.append("Projects/Demo/Project.swift")
        }
        if writesTuistFiles {
            sources["Workspace.swift"] = "import ProjectDescription\n\nlet workspace = Workspace(name: \"Demo\")\n"
            sources["Tuist.swift"] = "import ProjectDescription\n\nlet tuist = Tuist()\n"
        }
        for (path, contents) in sources {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try contents.write(to: url, atomically: true, encoding: .utf8)
        }
        let rootPath = root.path(percentEncoded: false)
        let targetID = WorkspaceTargetID.xcode(projectIdentity: "Demo", moduleName: "App")
        let manifest = WorkspaceAnalysisManifest(
            buildSystem: WorkspaceAnalysisManifest.xcodeBuildSystem,
            rootPackageIdentity: "Demo",
            rootPackageDirectory: rootPath,
            primaryTargetID: targetID,
            targets: [
                WorkspaceAnalysisTarget(
                    id: targetID,
                    packageIdentity: "Demo",
                    packageDisplayName: "Demo",
                    packageDirectory: rootPath,
                    targetName: "App",
                    moduleName: "App",
                    kind: .generic,
                    role: .primary,
                    sources: listed.sorted().map {
                        WorkspaceAnalysisSource(
                            filePath: rootPath + "/" + $0,
                            logicalPath: $0,
                            origin: .declared
                        )
                    },
                    dependencies: []
                ),
            ]
        )
        manifestURL = root.appendingPathComponent("workspace-analysis.json")
        try encodeWorkspaceAnalysisManifest(manifest).write(to: manifestURL)
    }

    func renderedGraph() throws -> RenderedGraph {
        let result = try runCLI([
            "--analysis-manifest", manifestURL.path,
            "--format", "json",
            "--root-pruning", "all",
        ])
        let object = try #require(
            JSONSerialization.jsonObject(with: Data(result.stdout.utf8)) as? [String: Any],
            Comment(rawValue: result.stderr)
        )
        let nodes = try #require(object["nodes"] as? [[String: Any]])
        let edges = try #require(object["edges"] as? [[String: Any]])
        return RenderedGraph(
            nodeIDs: nodes.compactMap { $0["id"] as? String }.sorted(),
            ownership: Dictionary(
                edges
                    .filter { $0["kind"] as? String == "ownership" }
                    .compactMap { edge in
                        (edge["from"] as? String).flatMap { from in
                            (edge["to"] as? String).map { (from, $0) }
                        }
                    },
                uniquingKeysWith: { first, _ in first }
            )
        )
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
