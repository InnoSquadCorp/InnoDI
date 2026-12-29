import Foundation
import Testing

@testable import InnoDIBuildSupport
@testable import InnoDIWorkspaceAnalysis

/// The build gate shares the graph collector and resolver. Same-named
/// containers that Swift accepts, file-private namesakes in one target and
/// namesakes in different modules of the Xcode plugin's Tuist fallback, must
/// pass the coordinator the plugin runs; the namesakes Swift rejects must
/// still fail it.
extension CrossTargetLookupScopeTests {
    @Test("Build gate: file-private namesakes in two files of one target pass")
    func gateAcceptsFilePrivateNamesakes() async throws {
        let outcome = try await runSingleTargetGate(files: [
            "A.swift": namesakeSource(access: "fileprivate ", host: "AHost"),
            "B.swift": namesakeSource(access: "fileprivate ", host: "BHost"),
        ])
        #expect(outcome.exitCode == 0, Comment(rawValue: outcome.stderr))
    }

    @Test("Build gate control: internal namesakes in one target still fail")
    func gateRejectsInternalNamesakes() async throws {
        let outcome = try await runSingleTargetGate(files: [
            "A.swift": namesakeSource(access: "", host: "AHost"),
            "B.swift": namesakeSource(access: "", host: "BHost"),
        ])
        #expect(outcome.exitCode == 3)
        #expect(outcome.stderr.contains(
            "- [graph.duplicate-semantic-identity] swiftpm:app:App::SessionContainer declarations: 2"
        ), Comment(rawValue: outcome.stderr))
    }

    @Test("Build gate: Tuist-module namesakes pass when Project.swift assigns their sources")
    func gateAcceptsTuistModuleNamesakes() async throws {
        let workspace = try TuistGateWorkspace()
        defer { workspace.remove() }

        let outcome = try await workspace.run()
        #expect(outcome.exitCode == 0, Comment(rawValue: outcome.stderr))
    }

    @Test("Build gate control: without Project.swift the Tuist fallback still fails")
    func gateRejectsTuistNamesakesWithoutProjectManifest() async throws {
        let workspace = try TuistGateWorkspace(listsProjectManifest: false)
        defer { workspace.remove() }

        let outcome = try await workspace.run()
        #expect(outcome.exitCode == 3)
        #expect(outcome.stderr.contains(
            "[graph.duplicate-semantic-identity] xcode:Demo:App::SessionContainer"
        ), Comment(rawValue: outcome.stderr))
    }

    @Test("Build gate: a Project.swift edit invalidates the cached result")
    func projectManifestEditInvalidatesCachedResult() async throws {
        let workspace = try TuistGateWorkspace()
        defer { workspace.remove() }

        let first = try await workspace.run()
        #expect(first.exitCode == 0, Comment(rawValue: first.stderr))
        let cached = try await workspace.run()
        #expect(cached.exitCode == 0)
        #expect(cached.wasCached)

        // FeatureB no longer lists its sources, so its namesake has no module.
        try workspace.writeProjectManifest(
            TuistGateWorkspace.projectManifest.replacingOccurrences(
                of: ", sources: [\"FeatureB/Sources/**\"]",
                with: ""
            )
        )
        let edited = try await workspace.run()
        #expect(!edited.wasCached)
        #expect(edited.exitCode == 3)
        #expect(edited.stderr.contains("[graph.duplicate-semantic-identity]"))
    }
}

private struct NamesakeGateOutcome {
    let exitCode: Int32
    let stderr: String
    let wasCached: Bool
}

private func namesakeSource(access: String, host: String) -> String {
    """
    import InnoDI

    @DIContainer
    \(access)struct SessionContainer {
        @Provide(.shared, factory: 1)
        var value: Int
    }

    @DIContainer
    \(access)struct \(host) {
        @SubContainer(scope: .shared)
        var session: SessionContainer
    }
    """
}

private func runSingleTargetGate(files: [String: String]) async throws -> NamesakeGateOutcome {
    let root = try makeTemporaryWorkspaceRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let packageDirectory = root.appendingPathComponent("app", isDirectory: true)
    let sources = try files.sorted(by: { $0.key < $1.key }).map { fileName, contents in
        let logicalPath = "Sources/App/\(fileName)"
        let fileURL = packageDirectory.appendingPathComponent(logicalPath)
        try writeSource(contents, to: fileURL)
        return WorkspaceAnalysisSource(filePath: fileURL.path, logicalPath: logicalPath, origin: .declared)
    }
    let appID = WorkspaceTargetID.swiftPM(packageIdentity: "app", moduleName: "App")
    let manifest = WorkspaceAnalysisManifest(
        rootPackageIdentity: "app",
        rootPackageDirectory: packageDirectory.path,
        primaryTargetID: appID,
        targets: [
            WorkspaceAnalysisTarget(
                id: appID,
                packageIdentity: "app",
                packageDisplayName: "app",
                packageDirectory: packageDirectory.path,
                targetName: "App",
                moduleName: "App",
                kind: .generic,
                role: .primary,
                sources: sources,
                dependencies: []
            ),
        ]
    )
    return try await coordinateNamesakeGate(manifest: manifest, root: root)
}

private func coordinateNamesakeGate(
    manifest: WorkspaceAnalysisManifest,
    root: URL
) async throws -> NamesakeGateOutcome {
    let outcome = try await ValidationCoordinator.coordinate(
        manifest: manifest,
        stateDirectoryPath: root.appendingPathComponent("state").path,
        outputDirectoryPath: root.appendingPathComponent("out").path,
        runner: InProcessValidationCommandRunner(),
        verboseLoggingEnabled: false
    )
    return NamesakeGateOutcome(
        exitCode: outcome.result.exitCode,
        stderr: outcome.result.stderr,
        wasCached: outcome.wasCached
    )
}

/// The Xcode plugin's Tuist fallback manifest: one primary target holding
/// every production source of the workspace and its `Project.swift`.
private struct TuistGateWorkspace {
    static let projectManifest = """
        import ProjectDescription

        let project = Project(
            name: "Demo",
            targets: [
                .target(name: "FeatureA", destinations: .macOS, product: .staticFramework, bundleId: "a", sources: ["FeatureA/Sources/**"]),
                .target(name: "FeatureB", destinations: .macOS, product: .staticFramework, bundleId: "b", sources: ["FeatureB/Sources/**"]),
            ]
        )
        """

    let root: URL
    let manifest: WorkspaceAnalysisManifest

    init(listsProjectManifest: Bool = true) throws {
        root = try makeTemporaryWorkspaceRoot()
        let workspace = root.appendingPathComponent("workspace", isDirectory: true)
        let files = [
            "Workspace.swift": "import ProjectDescription\n\nlet workspace = Workspace(name: \"Demo\")\n",
            "Tuist.swift": "import ProjectDescription\n\nlet tuist = Tuist()\n",
            "Projects/Demo/Project.swift": Self.projectManifest,
            "Projects/Demo/FeatureA/Sources/Session.swift": namesakeSource(access: "", host: "FeatureAContainer"),
            "Projects/Demo/FeatureB/Sources/Session.swift": namesakeSource(access: "", host: "FeatureBContainer"),
        ]
        for (path, contents) in files {
            try writeSource(contents, to: workspace.appendingPathComponent(path))
        }
        let listed = files.keys
            .filter { !["Workspace.swift", "Tuist.swift"].contains($0) }
            .filter { listsProjectManifest || !$0.hasSuffix("Project.swift") }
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

    func writeProjectManifest(_ contents: String) throws {
        try writeSource(
            contents,
            to: root.appendingPathComponent("workspace/Projects/Demo/Project.swift")
        )
    }

    func run() async throws -> NamesakeGateOutcome {
        try await coordinateNamesakeGate(manifest: manifest, root: root)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
