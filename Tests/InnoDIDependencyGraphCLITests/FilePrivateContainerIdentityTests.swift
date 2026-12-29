import Foundation
import InnoDIWorkspaceAnalysis
import Testing

@testable import InnoDIDependencyGraphCore

/// Swift confines a `private` or `fileprivate` declaration, or one nested in
/// such a type, to its file, so two files of one target may each declare a
/// file-private container with the same name. Manifest identities name the
/// target, not the file; these tests pin that such namesakes are accepted in
/// both modes, that each file's references reach its own namesake, and that
/// the shapes Swift rejects stay rejected.
extension WorkspaceTargetIdentityGraphTests {
    @Test("File-private namesakes in two files coexist, each mounted by its own file")
    func filePrivateNamesakesCoexist() throws {
        let fixture = try SingleTargetFixture(files: [
            "Sources/App/A.swift": filePrivateSessionSource(host: "AHost", member: "a"),
            "Sources/App/B.swift": filePrivateSessionSource(host: "BHost", member: "b"),
        ])
        defer { fixture.remove() }

        let manifestGraph = try fixture.collectManifestGraph()
        let aSession = "swiftpm:pkg:App::Sources/App/A.swift#SessionContainer"
        let bSession = "swiftpm:pkg:App::Sources/App/B.swift#SessionContainer"
        #expect(manifestGraph.preflightFailure == nil)
        #expect(Set(manifestGraph.nodes.map(\.id)) == [
            "swiftpm:pkg:App::AHost",
            "swiftpm:pkg:App::BHost",
            aSession,
            bSession,
        ])
        #expect(ownershipTargets(manifestGraph) == [
            "swiftpm:pkg:App::AHost": aSession,
            "swiftpm:pkg:App::BHost": bSession,
        ])
        // Providers follow the file-qualified container identity.
        #expect(manifestGraph.providers.contains { $0.id == "\(aSession).a" })

        let rootGraph = try fixture.collectRootGraph()
        #expect(ownershipTargets(rootGraph) == [
            "Sources/App/A.swift#AHost": "Sources/App/A.swift#SessionContainer",
            "Sources/App/B.swift#BHost": "Sources/App/B.swift#SessionContainer",
        ])

        for arguments in fixture.validationArguments {
            let result = try runCLI(arguments)
            #expect(result.exitCode == 0, Comment(rawValue: result.stderr))
            #expect(result.stdout == "DAG validation passed.\n")
        }
    }

    @Test("A container nested in a file-private type coexists with its namesake")
    func nestedInFilePrivateTypeCoexists() throws {
        for keyword in ["fileprivate", "private"] {
            let namespace = { (host: String) in
                """
                import InnoDI

                \(keyword) enum Namespace {
                    @DIContainer
                    struct SessionContainer {
                        @Provide(.shared, factory: 1)
                        var value: Int
                    }
                }

                @DIContainer
                fileprivate struct \(host) {
                    @SubContainer(scope: .shared)
                    var session: Namespace.SessionContainer
                }
                """
            }
            let fixture = try SingleTargetFixture(files: [
                "Sources/App/A.swift": namespace("AHost"),
                "Sources/App/B.swift": namespace("BHost"),
            ])
            defer { fixture.remove() }

            let graph = try fixture.collectManifestGraph()
            #expect(graph.preflightFailure == nil, "\(keyword)")
            #expect(ownershipTargets(graph)["swiftpm:pkg:App::AHost"]
                == "swiftpm:pkg:App::Sources/App/A.swift#Namespace.SessionContainer")
            for arguments in fixture.validationArguments {
                #expect(try runCLI(arguments).exitCode == 0, "\(keyword) \(arguments[0])")
            }
        }
    }

    @Test("A file-private container inside a namespace keeps its unique identity")
    func filePrivateContainerInNamespaceKeepsIdentity() throws {
        let fixture = try SingleTargetFixture(files: [
            "Sources/App/A.swift": """
                import InnoDI

                enum Namespace {
                    @DIContainer
                    fileprivate struct SessionContainer {
                        @Provide(.shared, factory: 1)
                        var value: Int
                    }
                }
                """,
        ])
        defer { fixture.remove() }

        #expect(try fixture.collectManifestGraph().nodes.map(\.id)
            == ["swiftpm:pkg:App::Namespace.SessionContainer"])
    }

    @Test("Unique containers keep byte-identical identities")
    func uniqueIdentitiesUnchanged() throws {
        // One file-private container, and one unique per file beside a
        // namesake pair: only the namesakes take the file-qualified form.
        let single = try SingleTargetFixture(files: [
            "Sources/App/A.swift": filePrivateSessionSource(host: "AHost", member: "a"),
        ])
        defer { single.remove() }
        #expect(Set(try single.collectManifestGraph().nodes.map(\.id)) == [
            "swiftpm:pkg:App::AHost",
            "swiftpm:pkg:App::SessionContainer",
        ])
        #expect(Set(try single.collectRootGraph().nodes.map(\.id)) == [
            "Sources/App/A.swift#AHost",
            "Sources/App/A.swift#SessionContainer",
        ])
    }

    @Test(
        "Shapes Swift rejects stay duplicates",
        arguments: [
            ("internal twice", sessionSource(access: ""), sessionSource(access: "")),
            ("fileprivate and internal", sessionSource(access: "fileprivate "), sessionSource(access: "")),
            (
                "internal namespace and fileprivate namespace",
                "import InnoDI\nenum NS {\n\(sessionSource(access: "", imports: false))\n}",
                "import InnoDI\nfileprivate enum NS {\n\(sessionSource(access: "", imports: false))\n}"
            ),
        ]
    )
    func rejectedNamesakesStayDuplicates(name: String, a: String, b: String) throws {
        let fixture = try SingleTargetFixture(files: [
            "Sources/App/A.swift": a,
            "Sources/App/B.swift": b,
        ])
        defer { fixture.remove() }

        let result = try runCLI(fixture.validationArguments[0])
        #expect(result.exitCode == 3, "\(name)")
        #expect(result.stderr.contains("[graph.duplicate-semantic-identity] swiftpm:pkg:App::"), "\(name)")
    }

    @Test("Two file-private namesakes in one file stay duplicates")
    func sameFileNamesakesStayDuplicates() throws {
        let declaration = sessionSource(access: "fileprivate ", imports: false)
        let fixture = try SingleTargetFixture(files: [
            "Sources/App/A.swift": "import InnoDI\n\(declaration)\n\(declaration)",
            "Sources/App/B.swift": sessionSource(access: "fileprivate "),
        ])
        defer { fixture.remove() }

        for arguments in fixture.validationArguments {
            let result = try runCLI(arguments)
            #expect(result.exitCode == 3)
            #expect(result.stderr.contains("[graph.duplicate-semantic-identity]"))
        }
        // The message is the one the target-scoped identity always produced.
        #expect(try runCLI(fixture.validationArguments[0]).stderr.contains(
            "- [graph.duplicate-semantic-identity] swiftpm:pkg:App::SessionContainer declarations: 3"
        ))
    }

    @Test("A file that sees neither file-private namesake stays ambiguous")
    func thirdFileReferenceStaysAmbiguous() throws {
        let fixture = try SingleTargetFixture(files: [
            "Sources/App/A.swift": sessionSource(access: "fileprivate "),
            "Sources/App/B.swift": sessionSource(access: "fileprivate "),
            "Sources/App/C.swift": """
                import InnoDI

                @DIContainer
                struct CHost {
                    @SubContainer(scope: .shared)
                    var session: SessionContainer
                }
                """,
        ])
        defer { fixture.remove() }

        for arguments in fixture.validationArguments {
            let result = try runCLI(arguments)
            #expect(result.exitCode == 3)
            #expect(result.stderr.contains("[graph.ambiguous-container-reference] CHost -> SessionContainer"))
        }
    }
}

private func sessionSource(access: String, imports: Bool = true) -> String {
    (imports ? "import InnoDI\n\n" : "") + """
    @DIContainer
    \(access)struct SessionContainer {
        @Provide(.shared, factory: 1)
        var value: Int
    }
    """
}

private func filePrivateSessionSource(host: String, member: String) -> String {
    """
    import InnoDI

    @DIContainer
    fileprivate struct SessionContainer {
        @Provide(.shared, factory: 1)
        var \(member): Int
    }

    @DIContainer
    fileprivate struct \(host) {
        @SubContainer(scope: .shared)
        var session: SessionContainer
    }
    """
}

private func ownershipTargets(_ graph: DependencyGraphAnalysis) -> [String: String] {
    Dictionary(
        graph.edges.filter(\.isOwnership).map { ($0.fromID, $0.toID) },
        uniquingKeysWith: { first, _ in first }
    )
}

/// One SwiftPM target `App` in package `pkg`, analyzed with `--root` and with
/// a build-plugin-shaped manifest.
private struct SingleTargetFixture {
    let root: URL
    let manifestURL: URL

    init(files: [String: String]) throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InnoDI-FilePrivate-\(UUID().uuidString)", isDirectory: true)
        self.root = root
        for (path, contents) in files {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try contents.write(to: url, atomically: true, encoding: .utf8)
        }
        let rootPath = root.path(percentEncoded: false)
        let targetID = WorkspaceTargetID.swiftPM(packageIdentity: "pkg", moduleName: "App")
        let manifest = WorkspaceAnalysisManifest(
            rootPackageIdentity: "pkg",
            rootPackageDirectory: rootPath,
            primaryTargetID: targetID,
            targets: [
                WorkspaceAnalysisTarget(
                    id: targetID,
                    packageIdentity: "pkg",
                    packageDisplayName: "Pkg",
                    packageDirectory: rootPath,
                    targetName: "App",
                    moduleName: "App",
                    kind: .generic,
                    role: .primary,
                    sources: files.keys.sorted().map {
                        WorkspaceAnalysisSource(
                            filePath: root.appendingPathComponent($0).path(percentEncoded: false),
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

    var validationArguments: [[String]] {
        [
            ["--analysis-manifest", manifestURL.path, "--validate-dag"],
            ["--root", root.path, "--validate-dag"],
        ]
    }

    func collectManifestGraph() throws -> DependencyGraphAnalysis {
        collectDependencyGraph(
            snapshot: try loadWorkspaceSourceSnapshot(
                manifest: try loadWorkspaceAnalysisManifest(at: manifestURL)
            ),
            validateDAG: true
        )
    }

    func collectRootGraph() throws -> DependencyGraphAnalysis {
        collectDependencyGraph(
            snapshot: try loadWorkspaceSourceSnapshot(rootPath: root.path),
            validateDAG: true
        )
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
