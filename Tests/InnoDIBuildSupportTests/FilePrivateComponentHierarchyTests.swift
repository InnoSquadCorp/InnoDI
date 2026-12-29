import Foundation
import InnoDIWorkspaceAnalysis
import Testing

@testable import InnoDIBuildSupport

/// Hierarchy validation reads same-named components the way the graph does:
/// Swift lets `fileprivate` (or `private`-nested) namesakes live in different
/// files of one module, and a reference sees the one in its own file. Each
/// case runs the build gate in SwiftPM manifest mode, the way the plugin
/// does, and the coordinator's root-path mode.
@Suite("File-private component namesakes in hierarchy validation")
struct FilePrivateComponentHierarchyTests {
    enum Mode: CaseIterable, Sendable {
        case manifest
        case rootPath
    }

    private static func component(_ access: String = "fileprivate ", name: String = "SessionContainer") -> String {
        """
        @DIContainerRole(role: ContainerRole.component)
        \(access)struct \(name) {
            @Provide(.shared, factory: 1)
            var value: Int
        }
        """
    }

    private static func root(_ name: String, mounting child: String = "SessionContainer") -> String {
        """
        @DIContainerRole(role: ContainerRole.root)
        fileprivate struct \(name) {
            @SubContainer(scope: .shared)
            var session: \(child)
        }
        """
    }

    private static func file(_ declarations: String...) -> String {
        (["import InnoDI"] + declarations).joined(separator: "\n\n") + "\n"
    }

    private static func run(
        _ files: [String: String],
        mode: Mode
    ) async throws -> ValidationExecutionOutcome {
        let workspace = try makeTemporaryWorkspaceRoot()
        defer { try? FileManager.default.removeItem(at: workspace) }
        let packageDirectory = workspace.appendingPathComponent("app", isDirectory: true)
        // Root-path mode reads the module from the manifest; without one,
        // every file would be a module of its own.
        try writeSource(
            """
            // swift-tools-version: 6.2
            import PackageDescription

            let package = Package(name: "app", targets: [.target(name: "App")])

            """,
            to: packageDirectory.appendingPathComponent("Package.swift")
        )
        var sources: [WorkspaceAnalysisSource] = []
        for (fileName, contents) in files.sorted(by: { $0.key < $1.key }) {
            let logicalPath = "Sources/App/\(fileName)"
            let fileURL = packageDirectory.appendingPathComponent(logicalPath)
            try writeSource(contents, to: fileURL)
            sources.append(
                WorkspaceAnalysisSource(filePath: fileURL.path, logicalPath: logicalPath, origin: .declared)
            )
        }
        let stateDirectoryPath = workspace.appendingPathComponent("state").path
        let outputDirectoryPath = workspace.appendingPathComponent("out").path

        switch mode {
        case .manifest:
            let appID = WorkspaceTargetID.swiftPM(packageIdentity: "app", moduleName: "App")
            return try await ValidationCoordinator.coordinate(
                manifest: WorkspaceAnalysisManifest(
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
                ),
                stateDirectoryPath: stateDirectoryPath,
                outputDirectoryPath: outputDirectoryPath,
                runner: InProcessValidationCommandRunner(),
                verboseLoggingEnabled: false
            )
        case .rootPath:
            return try await ValidationCoordinator.coordinate(
                rootPath: packageDirectory.path(percentEncoded: false),
                toolPath: nil,
                stateDirectoryPath: stateDirectoryPath,
                outputDirectoryPath: outputDirectoryPath,
                runner: InProcessValidationCommandRunner(),
                verboseLoggingEnabled: false
            )
        }
    }

    private static func issues(_ outcome: ValidationExecutionOutcome) -> [String] {
        outcome.metricsArtifact.issues
            .map { "\($0.code) \(URL(fileURLWithPath: $0.location.filePath).lastPathComponent)" }
            .sorted()
    }

    @Test("Each root mounts the file-private component of its own file", arguments: [Mode.manifest, .rootPath])
    func eachRootMountsItsOwnFilesComponent(mode: Mode) async throws {
        let outcome = try await Self.run([
            "A.swift": Self.file(Self.component(), Self.root("RootA")),
            "B.swift": Self.file(Self.component(), Self.root("RootB")),
        ], mode: mode)
        #expect(outcome.result.exitCode == 0, Comment(rawValue: outcome.result.stderr))
        #expect(Self.issues(outcome).isEmpty)
    }

    @Test("Control: components with distinct names pass", arguments: [Mode.manifest, .rootPath])
    func distinctNamesPass(mode: Mode) async throws {
        let outcome = try await Self.run([
            "A.swift": Self.file(Self.component(name: "SessionA"), Self.root("RootA", mounting: "SessionA")),
            "B.swift": Self.file(Self.component(name: "SessionB"), Self.root("RootB", mounting: "SessionB")),
        ], mode: mode)
        #expect(outcome.result.exitCode == 0, Comment(rawValue: outcome.result.stderr))
        #expect(Self.issues(outcome).isEmpty)
    }

    @Test("A file-private namesake no root can mount is still an orphan", arguments: [Mode.manifest, .rootPath])
    func unmountedNamesakeIsOrphan(mode: Mode) async throws {
        let outcome = try await Self.run([
            "A.swift": Self.file(Self.component(), Self.root("RootA")),
            "B.swift": Self.file(Self.component()),
        ], mode: mode)
        #expect(outcome.result.exitCode != 0)
        #expect(Self.issues(outcome) == ["hierarchy.orphan-component B.swift"], Comment(rawValue: outcome.result.stderr))
    }

    @Test("A root in a third file still cannot pick a file-private namesake, and the others still can", arguments: [Mode.manifest, .rootPath])
    func thirdFileStaysAmbiguous(mode: Mode) async throws {
        let outcome = try await Self.run([
            "A.swift": Self.file(Self.component(), Self.root("RootA")),
            "B.swift": Self.file(Self.component(), Self.root("RootB")),
            "C.swift": Self.file(Self.root("RootC")),
        ], mode: mode)
        #expect(outcome.result.exitCode != 0)
        #expect(Self.issues(outcome).contains("hierarchy.ambiguous-child-reference C.swift"), Comment(rawValue: outcome.result.stderr))
        #expect(!Self.issues(outcome).contains("hierarchy.ambiguous-child-reference A.swift"))
    }

    @Test("Control: internal namesakes, which Swift rejects, stay ambiguous", arguments: [Mode.manifest, .rootPath])
    func internalNamesakesStayAmbiguous(mode: Mode) async throws {
        let outcome = try await Self.run([
            "A.swift": Self.file(Self.component(""), Self.root("RootA")),
            "B.swift": Self.file(Self.component(""), Self.root("RootB")),
        ], mode: mode)
        #expect(outcome.result.exitCode != 0)
        #expect(Self.issues(outcome).contains("hierarchy.ambiguous-child-reference A.swift"), Comment(rawValue: outcome.result.stderr))
        #expect(Self.issues(outcome).contains("hierarchy.ambiguous-child-reference B.swift"))
    }
}
