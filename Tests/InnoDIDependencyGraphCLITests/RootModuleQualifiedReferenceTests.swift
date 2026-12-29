import Foundation
import InnoDIWorkspaceAnalysis
import Testing

@testable import InnoDIDependencyGraphCore

/// `--root` has no module names. A reference it would otherwise report as
/// unresolved reads its leading component as a module when no type or
/// typealias in the workspace has that name and the rest spells exactly one
/// container's declared path. `PluginOptOut.md` recommends
/// `--root . --validate-dag` when the build plugin is disabled, so a
/// module-qualified spelling must not fail it.
extension RootModeSourceDiscoveryTests {
    private static let childSource = """
        import InnoDI

        @DIContainer
        public struct ChildContainer {
            @Provide(.shared, factory: 1)
            public var value: Int
        }
        """

    private static func parent(_ members: String, prelude: String = "") -> String {
        """
        import Feature
        import InnoDI
        \(prelude)
        @DIContainerRole(role: ContainerRole.root)
        struct AppContainer {
        \(members)
        }
        """
    }

    @Test("A module-qualified @SubContainer type resolves under --root")
    func moduleQualifiedOwnershipResolves() throws {
        let root = try makeQualifiedRoot([
            "Sources/Feature/Child.swift": Self.childSource,
            "Sources/App/App.swift": Self.parent("""
                @SubContainer(scope: .shared)
                var child: Feature.ChildContainer
            """),
        ])
        defer { try? FileManager.default.removeItem(at: root) }

        let result = try runCLI(["--root", root.path, "--validate-dag"])
        #expect(result.exitCode == 0, Comment(rawValue: result.stderr))
        #expect(result.stdout == "DAG validation passed.\n")

        let graph = try collectRootGraph(root)
        // Identities are the same root-path identities as before.
        #expect(Set(graph.nodes.map(\.id)) == [
            "Sources/App/App.swift#AppContainer",
            "Sources/Feature/Child.swift#ChildContainer",
        ])
        #expect(graph.edges.contains {
            $0.fromID == "Sources/App/App.swift#AppContainer"
                && $0.toID == "Sources/Feature/Child.swift#ChildContainer"
                && $0.isOwnership
        })
    }

    @Test("Control: an unqualified @SubContainer type resolves as before")
    func unqualifiedOwnershipResolves() throws {
        let root = try makeQualifiedRoot([
            "Sources/Feature/Child.swift": Self.childSource,
            "Sources/App/App.swift": Self.parent("""
                @SubContainer(scope: .shared)
                var child: ChildContainer
            """),
        ])
        defer { try? FileManager.default.removeItem(at: root) }

        #expect(try runCLI(["--root", root.path, "--validate-dag"]).exitCode == 0)
    }

    @Test("Two containers the qualifier could name keep the ambiguity diagnostic")
    func twoCandidatesStayAmbiguous() throws {
        let root = try makeQualifiedRoot([
            "Sources/Feature/Child.swift": Self.childSource,
            "Sources/Other/Child.swift": Self.childSource,
            "Sources/App/App.swift": Self.parent("""
                @SubContainer(scope: .shared)
                var child: Feature.ChildContainer
            """),
        ])
        defer { try? FileManager.default.removeItem(at: root) }

        let result = try runCLI(["--root", root.path, "--validate-dag"])
        #expect(result.exitCode == 3)
        #expect(result.stderr.contains(
            "- [graph.ambiguous-container-reference] AppContainer -> Feature.ChildContainer candidates: "
                + "Sources/Feature/Child.swift#ChildContainer, Sources/Other/Child.swift#ChildContainer"
        ))
    }

    @Test(
        "A leading component that names a workspace type is not a module",
        arguments: ["enum Feature {}", "struct Feature {}", "typealias Feature = Int"]
    )
    func declaredTypeIsNotAModule(declaration: String) throws {
        let root = try makeQualifiedRoot([
            "Sources/Feature/Child.swift": Self.childSource,
            "Sources/App/App.swift": Self.parent("""
                @SubContainer(scope: .shared)
                var child: Feature.ChildContainer
            """, prelude: declaration),
        ])
        defer { try? FileManager.default.removeItem(at: root) }

        let result = try runCLI(["--root", root.path, "--validate-dag"])
        #expect(result.exitCode == 3)
        #expect(result.stderr.contains(
            "- [graph.unresolved-container-reference] AppContainer -> Feature.ChildContainer"
        ))
    }

    @Test("A qualified path that names no container stays unresolved")
    func qualifiedPathWithoutContainerStaysUnresolved() throws {
        let root = try makeQualifiedRoot([
            "Sources/Feature/Child.swift": Self.childSource,
            "Sources/App/App.swift": Self.parent("""
                @SubContainer(scope: .shared)
                var child: Feature.MissingContainer
            """),
        ])
        defer { try? FileManager.default.removeItem(at: root) }

        let result = try runCLI(["--root", root.path, "--validate-dag"])
        #expect(result.exitCode == 3)
        #expect(result.stderr.contains(
            "- [graph.unresolved-container-reference] AppContainer -> Feature.MissingContainer"
        ))
    }

    @Test("A qualified call that records nothing today stays silent, even when ambiguous")
    func unreportedQualifiedCallRecordsNothing() throws {
        // The property type differs from the call, so `--root` does not
        // report the call when it does not resolve; the module-qualifier
        // reading is not consulted and adds neither an edge nor a diagnostic.
        for extra in [[:], ["Sources/Other/Child.swift": Self.childSource]] {
            let root = try makeQualifiedRoot([
                "Sources/Feature/Child.swift": Self.childSource,
                "Sources/App/App.swift": Self.parent("""
                    @Provide(.shared, factory: { Feature.ChildContainer() })
                    var child: ChildContainer
                """),
            ].merging(extra) { first, _ in first })
            defer { try? FileManager.default.removeItem(at: root) }

            let result = try runCLI(["--root", root.path, "--validate-dag"])
            #expect(result.exitCode == 0, Comment(rawValue: result.stderr))
            #expect(try collectRootGraph(root).edges.isEmpty)
        }
    }

    @Test("A qualified call on a property of the same qualified type records its edge")
    func reportedQualifiedCallResolves() throws {
        let root = try makeQualifiedRoot([
            "Sources/Feature/Child.swift": Self.childSource,
            "Sources/App/App.swift": Self.parent("""
                @Provide(.shared, factory: { Feature.ChildContainer() })
                var child: Feature.ChildContainer
            """),
        ])
        defer { try? FileManager.default.removeItem(at: root) }

        let result = try runCLI(["--root", root.path, "--validate-dag"])
        #expect(result.exitCode == 0, Comment(rawValue: result.stderr))
        #expect(try collectRootGraph(root).edges.map(\.toID)
            == ["Sources/Feature/Child.swift#ChildContainer"])
    }

    @Test("A qualified Lazy argument records its soft edge")
    func qualifiedLazyResolves() throws {
        let root = try makeQualifiedRoot([
            "Sources/Feature/Child.swift": Self.childSource,
            "Sources/App/App.swift": Self.parent("""
                @Provide(.shared, Feature.ChildContainer.self, with: [])
                var child: Feature.ChildContainer
                @Provide(.shared, factory: { (child: Lazy<Feature.ChildContainer>) in Holder(child: child) })
                var holder: Holder
            """, prelude: "struct Holder { let child: Lazy<ChildContainer> }"),
        ])
        defer { try? FileManager.default.removeItem(at: root) }

        let result = try runCLI(["--root", root.path, "--validate-dag"])
        #expect(result.exitCode == 0, Comment(rawValue: result.stderr))
        let edges = try collectRootGraph(root).edges
        #expect(edges.count == 1)
        #expect(edges.first?.isSoft == true)
    }

    private func makeQualifiedRoot(_ files: [String: String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InnoDI-RootQualified-\(UUID().uuidString)", isDirectory: true)
        for (path, contents) in files {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try contents.write(to: url, atomically: true, encoding: .utf8)
        }
        return root
    }

    private func collectRootGraph(_ root: URL) throws -> DependencyGraphAnalysis {
        collectDependencyGraph(
            snapshot: try loadWorkspaceSourceSnapshot(rootPath: root.path),
            validateDAG: true
        )
    }
}
