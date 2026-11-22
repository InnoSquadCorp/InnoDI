import Foundation
import InnoDIWorkspaceAnalysis
import Testing

/// The graph CLI runs without a compiler. A declaration with two container
/// macros never compiles, so the full-source declaration preflight reports it
/// the way it reports an unsupported declaration kind, instead of graphing it
/// as the container its first attribute describes.
@Suite("Stacked container macro preflight")
struct StackedContainerMacroPreflightTests {
    private static let feature = """

        @DIContainer
        struct FeatureContainer {
            @Provide(.shared, factory: 1)
            var value: Int
        }
        """

    @Test(
        "A declaration with two container macros fails the preflight in both modes",
        arguments: [
            "@DIContainer\n@DIContainerRole(role: ContainerRole.root)",
            "@DIContainerRole(role: ContainerRole.root)\n@DIContainer",
            "@DIContainer\n@DIContainer(validateDAG: false)",
            "@DIContainerRole(role: ContainerRole.root)\n@DIContainerRole(role: ContainerRole.component)",
        ]
    )
    func stackedDeclarationFailsPreflight(attributes: String) throws {
        let fixture = try PreflightFixture(
            appSource: """
            import InnoDI

            \(attributes)
            struct AppContainer {
                @SubContainer(scope: .shared)
                var feature: FeatureContainer
            }
            """ + Self.feature
        )
        defer { fixture.remove() }

        for input in fixture.inputs {
            for mode in [["--validate-dag"], ["--root-pruning", "all"], ["--unused"]] {
                let result = try runCLI(input + mode)
                #expect(result.exitCode == 1)
                #expect(result.stdout.isEmpty)
                // Anchored at the second container attribute, on line 4.
                #expect(result.stderr.contains(
                    "App.swift:4:1: error: [container.multiple-container-macros] 'AppContainer' "
                ))
                #expect(!result.stderr.contains("graph."))
            }
        }
    }

    @Test("Control: one container macro passes the preflight in both modes")
    func singleContainerMacroPasses() throws {
        let fixture = try PreflightFixture(
            appSource: """
            import InnoDI

            @DIContainerRole(role: ContainerRole.root)
            struct AppContainer {
                @SubContainer(scope: .shared)
                var feature: FeatureContainer
            }
            """ + Self.feature
        )
        defer { fixture.remove() }

        for input in fixture.inputs {
            let validation = try runCLI(input + ["--validate-dag"])
            #expect(validation.exitCode == 0)
            #expect(validation.stdout == "DAG validation passed.\n")
            let rendered = try runCLI(input + ["--root-pruning", "roots"])
            #expect(rendered.exitCode == 0)
            #expect(rendered.stdout.contains("AppContainer [root]"))
        }
    }
}

private struct PreflightFixture {
    let root: URL
    let manifestURL: URL

    var inputs: [[String]] {
        [["--root", root.path], ["--analysis-manifest", manifestURL.path]]
    }

    init(appSource: String) throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InnoDI-StackedPreflight-\(UUID().uuidString)", isDirectory: true)
        let sourceURL = root.appendingPathComponent("Sources/App/App.swift")
        try FileManager.default.createDirectory(
            at: sourceURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try appSource.write(to: sourceURL, atomically: true, encoding: .utf8)
        manifestURL = try writeCLIAnalysisManifest(for: root).url
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
