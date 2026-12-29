import Foundation
import Testing

@testable import InnoDIBuildSupport
@testable import InnoDIWorkspaceAnalysis

/// Hierarchy validation in the Xcode plugin's Tuist fallback, where one
/// primary target holds every production source of the workspace and each
/// source's Tuist module comes from the `Project.swift` that lists it.
@Suite("Tuist fallback hierarchy gate")
struct TuistFallbackHierarchyGateTests {
    static let projectManifest = """
        import ProjectDescription

        let project = Project(
            name: "Demo",
            targets: [
                .target(name: "FeatureA", destinations: .macOS, product: .staticFramework, bundleId: "a", sources: ["FeatureA/Sources/**"]),
                .target(name: "FeatureB", destinations: .macOS, product: .staticFramework, bundleId: "b", sources: ["FeatureB/Sources/**"]),
                .target(name: "App", destinations: .macOS, product: .app, bundleId: "app", sources: ["App/Sources/**"], dependencies: [.target(name: "FeatureA"), .target(name: "FeatureB")]),
            ]
        )
        """

    static func component(_ name: String) -> String {
        """
        import InnoDI

        @DIContainerRole(role: ContainerRole.component)
        struct \(name) {
            @Provide(.shared, factory: 1)
            var value: Int
        }
        """
    }

    static func root(_ name: String, mounting child: String, member: String = "session") -> String {
        """
        import InnoDI

        @DIContainerRole(role: ContainerRole.root)
        struct \(name) {
            @SubContainer(scope: .shared)
            var \(member): \(child)
        }
        """
    }

    @Test("Same-named components in two Tuist modules, each mounted by its module's root")
    func sameNamedComponentsInTwoModules() async throws {
        let outcome = try await TuistHierarchyWorkspace(files: [
            "FeatureA/Sources/Session.swift": Self.component("SessionContainer"),
            "FeatureA/Sources/Root.swift": Self.root("FeatureARoot", mounting: "SessionContainer"),
            "FeatureB/Sources/Session.swift": Self.component("SessionContainer"),
            "FeatureB/Sources/Root.swift": Self.root("FeatureBRoot", mounting: "SessionContainer"),
        ]).run()
        #expect(outcome.exitCode == 0, Comment(rawValue: outcome.stderr))
    }

    @Test("A root in one Tuist module mounts a component of another")
    func crossModuleMount() async throws {
        let outcome = try await TuistHierarchyWorkspace(files: [
            "FeatureA/Sources/Session.swift": Self.component("SessionContainer"),
            "App/Sources/Root.swift": "import FeatureA\n" + Self.root("AppRoot", mounting: "SessionContainer"),
        ]).run()
        #expect(outcome.exitCode == 0, Comment(rawValue: outcome.stderr))
    }

    @Test("A component mounted only by a plain container next to a root in another module")
    func componentBesideUnrelatedRoot() async throws {
        let outcome = try await TuistHierarchyWorkspace(files: [
            "FeatureA/Sources/Session.swift": Self.component("SessionContainer"),
            "FeatureA/Sources/Root.swift": Self.root("FeatureARoot", mounting: "SessionContainer"),
            "FeatureB/Sources/Profile.swift": Self.component("ProfileContainer"),
            "App/Sources/App.swift": """
                import FeatureB
                import InnoDI

                @DIContainer
                struct AppContainer {
                    @SubContainer(scope: .shared)
                    var profile: ProfileContainer
                }
                """,
        ]).run()
        #expect(outcome.exitCode == 0, Comment(rawValue: outcome.stderr))
    }
}

extension TuistFallbackHierarchyGateTests {
    @Test("Control: a component of an imported module that no root mounts is still an orphan")
    func importedOrphanIsReported() async throws {
        let outcome = try await TuistHierarchyWorkspace(files: [
            "FeatureA/Sources/Session.swift": Self.component("SessionContainer"),
            "FeatureB/Sources/Profile.swift": Self.component("ProfileContainer"),
            "App/Sources/Root.swift": "import FeatureA\nimport FeatureB\n"
                + Self.root("AppRoot", mounting: "SessionContainer"),
        ]).run()
        #expect(outcome.exitCode != 0)
        #expect(outcome.issueCodes == ["hierarchy.orphan-component"], Comment(rawValue: outcome.stderr))
        #expect(outcome.stderr.contains("Component 'ProfileContainer' is not reachable"))
    }

    @Test("Control: a component in a root's own module that the root does not mount is an orphan")
    func ownModuleOrphanIsReported() async throws {
        let outcome = try await TuistHierarchyWorkspace(files: [
            "FeatureA/Sources/Session.swift": Self.component("SessionContainer"),
            "FeatureA/Sources/Profile.swift": Self.component("ProfileContainer"),
            "FeatureA/Sources/Root.swift": Self.root("FeatureARoot", mounting: "SessionContainer"),
        ]).run()
        #expect(outcome.issueCodes == ["hierarchy.orphan-component"], Comment(rawValue: outcome.stderr))
    }

    @Test("Control: without assigned modules, same-named components stay ambiguous")
    func unassignedNamesakesStayAmbiguous() async throws {
        let outcome = try await TuistHierarchyWorkspace(
            files: [
                "FeatureA/Sources/Session.swift": Self.component("SessionContainer"),
                "FeatureA/Sources/Root.swift": Self.root("FeatureARoot", mounting: "SessionContainer"),
                "FeatureB/Sources/Session.swift": Self.component("SessionContainer"),
                "FeatureB/Sources/Root.swift": Self.root("FeatureBRoot", mounting: "SessionContainer"),
            ],
            projectManifest: Self.projectManifest.replacingOccurrences(
                of: ", sources: [\"FeatureB/Sources/**\"]",
                with: ""
            ).replacingOccurrences(
                of: ", sources: [\"FeatureA/Sources/**\"]",
                with: ""
            )
        ).run()
        #expect(outcome.exitCode != 0)
        #expect(outcome.issueCodes.contains("hierarchy.ambiguous-child-reference"), Comment(rawValue: outcome.stderr))
    }

    @Test("A module qualifier selects that module's component; unqualified with both imports stays ambiguous")
    func moduleQualifiedChild() async throws {
        let shared: [String: String] = [
            "FeatureA/Sources/Session.swift": Self.component("SessionContainer"),
            "FeatureB/Sources/Session.swift": Self.component("SessionContainer"),
            "FeatureA/Sources/Root.swift": Self.root("FeatureARoot", mounting: "SessionContainer"),
        ]
        func run(mounting child: String) async throws -> TuistHierarchyOutcome {
            var files = shared
            files["App/Sources/Root.swift"] = "import FeatureA\nimport FeatureB\n"
                + Self.root("AppRoot", mounting: child, member: "profile")
            return try await TuistHierarchyWorkspace(files: files).run()
        }

        let qualified = try await run(mounting: "FeatureB.SessionContainer")
        #expect(qualified.exitCode == 0, Comment(rawValue: qualified.stderr))

        let unqualified = try await run(mounting: "SessionContainer")
        #expect(unqualified.issueCodes.contains("hierarchy.ambiguous-child-reference"), Comment(rawValue: unqualified.stderr))

        let unknownModule = try await run(mounting: "FeatureC.SessionContainer")
        #expect(unknownModule.issueCodes.contains("hierarchy.unresolved-child-reference"), Comment(rawValue: unknownModule.stderr))
    }
}

struct TuistHierarchyOutcome {
    let exitCode: Int32
    let stderr: String
    let issueCodes: [String]
}

/// The Xcode plugin's Tuist fallback manifest: one primary target holding
/// every production source of the workspace and its `Project.swift`.
struct TuistHierarchyWorkspace {
    let root: URL
    let manifest: WorkspaceAnalysisManifest

    init(
        files sources: [String: String],
        projectManifest: String = TuistFallbackHierarchyGateTests.projectManifest
    ) throws {
        root = try makeTemporaryWorkspaceRoot()
        let workspace = root.appendingPathComponent("workspace", isDirectory: true)
        var files = [
            "Workspace.swift": "import ProjectDescription\n\nlet workspace = Workspace(name: \"Demo\")\n",
            "Tuist.swift": "import ProjectDescription\n\nlet tuist = Tuist()\n",
            "Projects/Demo/Project.swift": projectManifest,
        ]
        for (path, contents) in sources {
            files["Projects/Demo/\(path)"] = contents
        }
        for (path, contents) in files {
            try writeSource(contents, to: workspace.appendingPathComponent(path))
        }
        let listed = files.keys
            .filter { !["Workspace.swift", "Tuist.swift"].contains($0) }
            .sorted()
        let targetID = WorkspaceTargetID.xcode(projectIdentity: "Demo", moduleName: "App")
        manifest = WorkspaceAnalysisManifest(
            buildSystem: WorkspaceAnalysisManifest.xcodeBuildSystem,
            rootPackageIdentity: "Demo",
            rootPackageDirectory: workspace.path,
            primaryTargetID: targetID,
            targets: [
                WorkspaceAnalysisTarget(
                    id: targetID,
                    packageIdentity: "Demo",
                    packageDisplayName: "Demo",
                    packageDirectory: workspace.path,
                    targetName: "App",
                    moduleName: "App",
                    kind: .generic,
                    role: .primary,
                    sources: listed.map {
                        WorkspaceAnalysisSource(
                            filePath: workspace.appendingPathComponent($0).path,
                            logicalPath: $0,
                            origin: .declared
                        )
                    },
                    dependencies: []
                ),
            ]
        )
    }

    func run() async throws -> TuistHierarchyOutcome {
        defer { try? FileManager.default.removeItem(at: root) }
        let outcome = try await ValidationCoordinator.coordinate(
            manifest: manifest,
            stateDirectoryPath: root.appendingPathComponent("state").path,
            outputDirectoryPath: root.appendingPathComponent("out").path,
            runner: InProcessValidationCommandRunner(),
            verboseLoggingEnabled: false
        )
        return TuistHierarchyOutcome(
            exitCode: outcome.result.exitCode,
            stderr: outcome.result.stderr,
            issueCodes: outcome.metricsArtifact.issues.map(\.code)
        )
    }
}
