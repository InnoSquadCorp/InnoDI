import Foundation
import InnoDITestSupport
import Testing

@testable import InnoDIBuildSupport

/// A root-path coordinator run reports the Swift source links that discovery
/// skips, as `InnoDI-DependencyGraph --root` does on stderr, but as warnings
/// in its validation record: they never fail the run.
@Suite("Coordinator skipped source links")
struct CoordinatorSkippedSourceLinkTests {
    private static func coordinate(
        _ fixture: FixturePaths,
        output: URL
    ) async throws -> ValidationExecutionOutcome {
        try await ValidationCoordinator.coordinate(
            rootPath: fixture.rootURL.path(percentEncoded: false),
            toolPath: nil,
            stateDirectoryPath: fixture.stateURL.path(percentEncoded: false),
            outputDirectoryPath: output.path(percentEncoded: false),
            runner: InProcessValidationCommandRunner(),
            verboseLoggingEnabled: false
        )
    }

    private static func linkIssues(_ outcome: ValidationExecutionOutcome) -> [ValidationIssue] {
        outcome.metricsArtifact.issues.filter { $0.code == "workspace.skipped-source-link" }
    }

    @Test("Outside-root and dangling links are recorded as warnings and the run passes")
    func linksAreRecordedAsWarnings() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let outside = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: outside) }
        let outsideSource = outside.appendingPathComponent("Outside.swift")
        try "struct Outside {}\n".write(to: outsideSource, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(
            at: fixture.rootURL.appendingPathComponent("Linked.swift"),
            withDestinationURL: outsideSource
        )
        try FileManager.default.createSymbolicLink(
            atPath: fixture.rootURL.appendingPathComponent("Dangling.swift").path(percentEncoded: false),
            withDestinationPath: "missing.swift"
        )

        let outcome = try await Self.coordinate(fixture, output: fixture.outputAURL)

        #expect(outcome.result.exitCode == 0, Comment(rawValue: outcome.result.stderr))
        #expect(outcome.result.stderr.isEmpty)
        let issues = Self.linkIssues(outcome)
        try #require(issues.count == 2)
        #expect(issues.map(\.location.filePath) == ["Dangling.swift", "Linked.swift"])
        #expect(issues.allSatisfy { $0.severity == .warning })
        #expect(issues.map { $0.metadata["reason"] } == ["missing-destination", "outside-root"])
        #expect(issues[0].metadata["destinationPath"]?.hasSuffix("/missing.swift") == true)
        #expect(issues[1].metadata["destinationPath"]?.hasSuffix("/Outside.swift") == true)
        #expect(issues[0].message.contains("does not exist, so it is not validated"))
        #expect(issues[1].message.contains("resolves outside the workspace root"))
        let summary = try String(
            contentsOf: fixture.outputAURL.appendingPathComponent("dag-validation-summary.md"),
            encoding: .utf8
        )
        #expect(summary.contains("workspace.skipped-source-link"))

        // A cached run carries the same warnings.
        let cached = try await Self.coordinate(fixture, output: fixture.outputBURL)
        #expect(cached.wasCached)
        #expect(Self.linkIssues(cached) == issues)
    }

    @Test("Adding and removing a link changes the key; a root without links keeps it")
    func linksTakePartInTheSignature() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }

        let plain = try await Self.coordinate(fixture, output: fixture.outputAURL)
        #expect(Self.linkIssues(plain).isEmpty)

        let linkURL = fixture.rootURL.appendingPathComponent("Dangling.swift")
        try FileManager.default.createSymbolicLink(
            atPath: linkURL.path(percentEncoded: false),
            withDestinationPath: "missing.swift"
        )
        let linked = try await Self.coordinate(fixture, output: fixture.outputBURL)
        #expect(linked.signature != plain.signature)
        #expect(!linked.wasCached)
        #expect(Self.linkIssues(linked).count == 1)

        try FileManager.default.removeItem(at: linkURL)
        let restored = try await Self.coordinate(fixture, output: fixture.outputAURL)
        // The linked run pruned the plain run's directory, so this one
        // validates again under the original key.
        #expect(restored.signature == plain.signature)
        #expect(Self.linkIssues(restored).isEmpty)
    }

    @Test("The diagnostics guide documents the warning in English and Korean")
    func guideDocumentsTheWarning() throws {
        for article in ["DiagnosticsGuide.md", "ko.lproj/DiagnosticsGuide.md"] {
            let guide = try String(
                contentsOf: packageRootURL().appendingPathComponent(
                    "Sources/InnoDI/InnoDI.docc/\(article)"
                ),
                encoding: .utf8
            )
            #expect(guide.contains("`\(SkippedSourceLinkIssues.code)`"), Comment(rawValue: article))
        }
    }

    @Test("A manifest-backed run lists its sources and reports no link beside them")
    func manifestRunHasNoLinkIssues() async throws {
        let fixture = try ManifestFixture()
        defer { fixture.remove() }
        try FileManager.default.createSymbolicLink(
            atPath: fixture.appSourceURL.deletingLastPathComponent()
                .appendingPathComponent("Dangling.swift").path(percentEncoded: false),
            withDestinationPath: "missing.swift"
        )

        let outcome = try await ValidationCoordinator.coordinate(
            manifest: makeValidManifest(fixture: fixture),
            stateDirectoryPath: fixture.rootURL.appendingPathComponent("state").path,
            outputDirectoryPath: fixture.rootURL.appendingPathComponent("out").path,
            runner: InProcessValidationCommandRunner(),
            verboseLoggingEnabled: false
        )

        #expect(Self.linkIssues(outcome).isEmpty)
    }
}
