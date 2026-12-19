import Foundation
import InnoDICore
import InnoDIDependencyGraphCore
import InnoDIWorkspaceAnalysis
import Testing

/// An `--analysis-manifest` file is external input. A hand-edited or stale
/// manifest that repeats a target, source, or dependency must end with an
/// error message and exit code 1, never a trap (exit 133) in a keyed lookup.
@Suite("Analysis manifest repeated entries")
struct AnalysisManifestRepeatedEntryTests {
    enum Repetition: String, CaseIterable, CustomTestStringConvertible {
        case dependencyTarget
        case primaryTarget
        case source
        case physicalSourceInTwoTargets
        case physicalSourceTwoSpellings
        case directDependency
        case productTargetID

        var testDescription: String { rawValue }

        var expectedMessage: String {
            switch self {
            case .dependencyTarget:
                return "Workspace analysis manifest repeats target ID 'swiftpm:pkg:Feature'."
            case .primaryTarget:
                return "Workspace analysis manifest repeats target ID 'swiftpm:pkg:App'."
            case .source:
                return "Workspace analysis manifest repeats source identity 'swiftpm:pkg:App::Sources/App/App.swift'."
            case .physicalSourceInTwoTargets:
                return "is owned by both 'swiftpm:pkg:App' and 'swiftpm:pkg:Feature'."
            case .physicalSourceTwoSpellings:
                return "Workspace target 'swiftpm:pkg:App' repeats physical source"
            case .directDependency, .productTargetID:
                return "Workspace target 'swiftpm:pkg:App' repeats direct dependency 'swiftpm:pkg:Feature'."
            }
        }
    }

    @Test("A repeated manifest entry is an error with exit code 1", arguments: Repetition.allCases)
    func repeatedEntryFails(repetition: Repetition) throws {
        let fixture = try ManifestFixture()
        defer { fixture.remove() }
        var app = fixture.app
        var feature = fixture.feature
        var targets: [WorkspaceAnalysisTarget]
        switch repetition {
        case .dependencyTarget:
            targets = [app, feature, feature]
        case .primaryTarget:
            targets = [app, app, feature]
        case .source:
            app = app.replacing(sources: app.sources + app.sources)
            targets = [app, feature]
        case .physicalSourceInTwoTargets:
            feature = feature.replacing(sources: app.sources)
            targets = [app, feature]
        case .physicalSourceTwoSpellings:
            app = app.replacing(sources: app.sources + [
                WorkspaceAnalysisSource(
                    filePath: fixture.root.appendingPathComponent("Sources/App/./App.swift")
                        .path(percentEncoded: false),
                    logicalPath: "Sources/App/Generated.swift",
                    origin: .generated
                ),
            ])
            targets = [app, feature]
        case .directDependency:
            app = app.replacing(dependencies: app.dependencies + app.dependencies)
            targets = [app, feature]
        case .productTargetID:
            app = app.replacing(dependencies: [
                WorkspaceAnalysisDependency(
                    kind: .product,
                    name: "FeatureProduct",
                    packageIdentity: "pkg",
                    targetIDs: [feature.id, feature.id]
                ),
            ])
            targets = [app, feature]
        }
        let manifestURL = try fixture.writeUnvalidatedManifest(targets: targets)

        for mode in [["--validate-dag"], ["--root-pruning", "all", "--format", "json"], ["--unused"]] {
            let result = try runCLI(["--analysis-manifest", manifestURL.path] + mode)
            #expect(result.exitCode == 1)
            #expect(result.stdout.isEmpty)
            #expect(result.stderr.hasPrefix("Error loading Swift sources: "))
            #expect(result.stderr.contains(repetition.expectedMessage))
        }
    }

    @Test("Control: the same manifest without a repetition is accepted")
    func controlManifestIsAccepted() throws {
        let fixture = try ManifestFixture()
        defer { fixture.remove() }
        let manifestURL = try fixture.writeUnvalidatedManifest(
            targets: [fixture.app, fixture.feature]
        )

        let result = try runCLI(["--analysis-manifest", manifestURL.path, "--validate-dag"])

        #expect(result.exitCode == 0)
        #expect(result.stdout == "DAG validation passed.\n")
    }

    /// Two packages may each declare a module of the same name; their target
    /// IDs differ, so the manifest is accepted and a shared container name is
    /// reported as ambiguous rather than trapping a lookup keyed by module.
    @Test("Two visible targets with one module name are ambiguous, not a trap")
    func repeatedModuleNameIsDeterministic() throws {
        let fixture = try ManifestFixture(appReferencesFeature: true)
        defer { fixture.remove() }
        let otherDirectory = fixture.root.appendingPathComponent("Other", isDirectory: true)
        try writeManifestFixtureFile(
            ManifestFixture.featureSource,
            to: otherDirectory,
            "Sources/Feature/Feature.swift"
        )
        let otherID = WorkspaceTargetID.swiftPM(packageIdentity: "other", moduleName: "Feature")
        let other = WorkspaceAnalysisTarget(
            id: otherID,
            packageIdentity: "other",
            packageDisplayName: "Other",
            packageDirectory: otherDirectory.path(percentEncoded: false),
            targetName: "Feature",
            moduleName: "Feature",
            kind: .generic,
            role: .dependency,
            sources: [
                WorkspaceAnalysisSource(
                    filePath: otherDirectory.appendingPathComponent("Sources/Feature/Feature.swift")
                        .path(percentEncoded: false),
                    logicalPath: "Sources/Feature/Feature.swift",
                    origin: .declared
                ),
            ],
            dependencies: []
        )
        let app = fixture.app.replacing(dependencies: fixture.app.dependencies + [
            WorkspaceAnalysisDependency(kind: .target, name: "Feature", targetIDs: [otherID]),
        ])
        let manifestURL = try fixture.writeUnvalidatedManifest(
            targets: [app, fixture.feature, other]
        )

        let validation = try runCLI(["--analysis-manifest", manifestURL.path, "--validate-dag"])
        #expect(validation.exitCode == 3)
        #expect(validation.stderr.contains("[graph.ambiguous-container-reference]"))

        for mode in [["--root-pruning", "all"], ["--unused"]] {
            let result = try runCLI(["--analysis-manifest", manifestURL.path] + mode)
            #expect(result.exitCode == 0)
        }
        let query = try runCLI(["--analysis-manifest", manifestURL.path, "--why", "FeatureContainer"])
        #expect(query.exitCode == 1)
        #expect(query.stderr.contains("is ambiguous"))
    }

    /// The renderers, the analyzer, and the queries receive nodes that
    /// `normalizeNodes` already merged by ID, so a repeated ID cannot reach
    /// them. They still keep the first entry instead of trapping.
    @Test("Renderers keep the first of two nodes that share an ID")
    func renderersTolerateRepeatedNodeID() {
        let nodes = [
            DependencyGraphNode(
                id: "App.swift#AppContainer",
                displayName: "AppContainer",
                semanticPath: "AppContainer",
                isRoot: false,
                requiredInputs: []
            ),
            DependencyGraphNode(
                id: "App.swift#AppContainer",
                displayName: "AppContainer",
                semanticPath: "AppContainer",
                isRoot: false,
                requiredInputs: []
            ),
        ]

        #expect(renderASCII(nodes: nodes, edges: []).contains("AppContainer"))
        #expect(renderMermaid(nodes: nodes, edges: []).contains("AppContainer"))
        #expect(renderDOT(nodes: nodes, edges: []).contains("AppContainer"))
    }
}

private struct ManifestFixture {
    static let featureSource = """
        import InnoDI

        @DIContainer
        public struct FeatureContainer {
            @Provide(.shared, factory: 2)
            var value: Int
        }
        """

    let root: URL
    let app: WorkspaceAnalysisTarget
    let feature: WorkspaceAnalysisTarget

    init(appReferencesFeature: Bool = false) throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InnoDI-ManifestRepeat-\(UUID().uuidString)", isDirectory: true)
        let appSource = appReferencesFeature
            ? """
            import Feature
            import InnoDI

            @DIContainerRole(role: ContainerRole.root)
            struct AppContainer {
                @SubContainer(scope: .shared)
                var feature: FeatureContainer
            }
            """
            : """
            import InnoDI

            @DIContainer
            struct AppContainer {
                @Provide(.shared, factory: 1)
                var value: Int
            }
            """
        try writeManifestFixtureFile(appSource, to: root, "Sources/App/App.swift")
        try writeManifestFixtureFile(Self.featureSource, to: root, "Sources/Feature/Feature.swift")

        let rootPath = root.path(percentEncoded: false)
        let appID = WorkspaceTargetID.swiftPM(packageIdentity: "pkg", moduleName: "App")
        let featureID = WorkspaceTargetID.swiftPM(packageIdentity: "pkg", moduleName: "Feature")
        let source = { (path: String) in
            WorkspaceAnalysisSource(
                filePath: rootPath + "/" + path,
                logicalPath: path,
                origin: .declared
            )
        }
        app = WorkspaceAnalysisTarget(
            id: appID,
            packageIdentity: "pkg",
            packageDisplayName: "Package",
            packageDirectory: rootPath,
            targetName: "App",
            moduleName: "App",
            kind: .generic,
            role: .primary,
            sources: [source("Sources/App/App.swift")],
            dependencies: [
                WorkspaceAnalysisDependency(kind: .target, name: "Feature", targetIDs: [featureID]),
            ]
        )
        feature = WorkspaceAnalysisTarget(
            id: featureID,
            packageIdentity: "pkg",
            packageDisplayName: "Package",
            packageDirectory: rootPath,
            targetName: "Feature",
            moduleName: "Feature",
            kind: .generic,
            role: .dependency,
            sources: [source("Sources/Feature/Feature.swift")],
            dependencies: []
        )
    }

    /// Encodes the manifest as written, without `validated()`, as a
    /// hand-edited file would be.
    func writeUnvalidatedManifest(targets: [WorkspaceAnalysisTarget]) throws -> URL {
        let manifest = WorkspaceAnalysisManifest(
            rootPackageIdentity: "pkg",
            rootPackageDirectory: root.path(percentEncoded: false),
            primaryTargetID: app.id,
            targets: targets
        )
        let url = root.appendingPathComponent("manifest.json")
        try JSONEncoder().encode(manifest).write(to: url)
        return url
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}

private extension WorkspaceAnalysisTarget {
    func replacing(
        sources: [WorkspaceAnalysisSource]? = nil,
        dependencies: [WorkspaceAnalysisDependency]? = nil
    ) -> Self {
        Self(
            id: id,
            packageIdentity: packageIdentity,
            packageDisplayName: packageDisplayName,
            packageDirectory: packageDirectory,
            targetName: targetName,
            moduleName: moduleName,
            kind: kind,
            role: role,
            sources: sources ?? self.sources,
            dependencies: dependencies ?? self.dependencies
        )
    }
}

private func writeManifestFixtureFile(_ contents: String, to root: URL, _ relativePath: String) throws {
    let url = root.appendingPathComponent(relativePath)
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try contents.write(to: url, atomically: true, encoding: .utf8)
}
