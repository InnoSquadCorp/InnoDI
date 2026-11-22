import Foundation
import InnoDIWorkspaceAnalysis
import Testing

/// In a Tuist workspace the Xcode plugin cannot see the cross-project target
/// graph, so it validates one primary target that holds every production
/// source of the workspace. These tests pin the documented consequence in
/// `IntegrationGuide.md`: two same-named containers in different Tuist modules
/// share one identity in that snapshot. A change that gives the fallback real
/// target information must update the guide together with this suite.
@Suite("Tuist fallback snapshot")
struct TuistFallbackSnapshotTests {
    @Test("Same-named containers in two Tuist modules share one identity in the fallback")
    func sameNamedContainersCollide() throws {
        let fixture = try TuistFallbackFixture(featureBContainerName: "SessionContainer")
        defer { fixture.remove() }

        let result = try runCLI(["--analysis-manifest", fixture.manifestURL.path, "--validate-dag"])

        #expect(result.exitCode == 3)
        #expect(result.stderr.contains(
            "- [graph.duplicate-semantic-identity] xcode:Demo:App::SessionContainer declarations: 2"
        ))
        // `--root` has no target information either, but keeps file-qualified
        // identities, so the same tree passes there.
        let rootResult = try runCLI(["--root", fixture.root.path, "--validate-dag"])
        #expect(rootResult.exitCode == 0)
    }

    @Test("Control: distinct names validate in the fallback")
    func distinctNamesValidate() throws {
        let fixture = try TuistFallbackFixture(featureBContainerName: "SessionBContainer")
        defer { fixture.remove() }

        let result = try runCLI(["--analysis-manifest", fixture.manifestURL.path, "--validate-dag"])

        #expect(result.exitCode == 0)
        #expect(result.stdout == "DAG validation passed.\n")
    }

    @Test("The integration guide documents the collision in both languages")
    func guideDocumentsCollision() throws {
        for path in [
            "Sources/InnoDI/InnoDI.docc/IntegrationGuide.md",
            "Sources/InnoDI/InnoDI.docc/ko.lproj/IntegrationGuide.md",
        ] {
            let guide = try String(
                contentsOf: packageRootURL().appendingPathComponent(path),
                encoding: .utf8
            )
            #expect(guide.contains("`graph.duplicate-semantic-identity`"), "\(path)")
            #expect(guide.contains("`SessionContainer`"), "\(path)")
        }
    }
}

/// The manifest shape `XcodeWorkspaceAnalysisManifestProducer` builds for a
/// Tuist workspace: build system `xcode`, one primary target rooted at the
/// workspace, and every production source listed under it.
private struct TuistFallbackFixture {
    let root: URL
    let manifestURL: URL

    init(featureBContainerName: String) throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InnoDI-TuistFallback-\(UUID().uuidString)", isDirectory: true)
        let sources = [
            "Projects/Demo/App/Sources/App.swift": """
                import InnoDI

                @DIContainerRole(role: ContainerRole.root)
                struct AppContainer {
                    @Provide(.shared, factory: 0)
                    var seed: Int
                }
                """,
            "Projects/Demo/FeatureA/Sources/Session.swift": """
                import InnoDI

                @DIContainer
                struct SessionContainer {
                    @Provide(.shared, factory: 1)
                    var value: Int
                }
                """,
            "Projects/Demo/FeatureB/Sources/Session.swift": """
                import InnoDI

                @DIContainer
                struct \(featureBContainerName) {
                    @Provide(.shared, factory: "b")
                    var name: String
                }
                """,
        ]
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
                    sources: sources.keys.sorted().map {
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

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
