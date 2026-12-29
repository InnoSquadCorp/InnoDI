import Foundation
import Testing

@testable import InnoDIBuildSupport

/// A coordinator run given a workspace root reads a module-qualified child
/// type, such as `Feature.ChildContainer`, the way
/// `InnoDI-DependencyGraph --root` does: only when the reference resolves to
/// nothing as written, the leading component names no type or typealias in
/// the workspace, and the rest names a container.
@Suite("Root-path hierarchy module qualifier")
struct RootModuleQualifiedHierarchyTests {
    private static let root = """
        import InnoDI

        @DIContainerRole(role: ContainerRole.root)
        struct AppRoot {
            @SubContainer(scope: .shared)
            var child: Feature.ChildContainer
        }
        """

    private static let component = """
        import InnoDI

        @DIContainerRole(role: ContainerRole.component)
        struct ChildContainer {
            @Provide(.shared, factory: 1)
            var value: Int
        }
        """

    private static func run(_ files: [String: String]) async throws -> ValidationExecutionOutcome {
        let workspace = try makeTemporaryWorkspaceRoot()
        defer { try? FileManager.default.removeItem(at: workspace) }
        let rootURL = workspace.appendingPathComponent("root", isDirectory: true)
        for (path, contents) in files {
            try writeSource(contents, to: rootURL.appendingPathComponent(path))
        }
        return try await ValidationCoordinator.coordinate(
            rootPath: rootURL.path(percentEncoded: false),
            toolPath: nil,
            stateDirectoryPath: workspace.appendingPathComponent("state").path(percentEncoded: false),
            outputDirectoryPath: workspace.appendingPathComponent("out").path(percentEncoded: false),
            runner: InProcessValidationCommandRunner(),
            verboseLoggingEnabled: false
        )
    }

    private static func codes(_ outcome: ValidationExecutionOutcome) -> [String] {
        outcome.metricsArtifact.issues.map(\.code)
    }

    @Test("A module-qualified child resolves to the one container of that path")
    func qualifiedChildResolves() async throws {
        let outcome = try await Self.run([
            "Sources/App/Root.swift": Self.root,
            "Sources/Feature/Child.swift": Self.component,
        ])
        #expect(outcome.result.exitCode == 0, Comment(rawValue: outcome.result.stderr))
        #expect(Self.codes(outcome).isEmpty)
    }

    @Test("Control: two containers of that path stay ambiguous")
    func qualifiedChildWithTwoCandidatesIsAmbiguous() async throws {
        let outcome = try await Self.run([
            "Sources/App/Root.swift": Self.root,
            "Sources/Feature/Child.swift": Self.component,
            "Sources/Other/Child.swift": Self.component,
        ])
        #expect(outcome.result.exitCode != 0)
        #expect(Self.codes(outcome).contains("hierarchy.ambiguous-child-reference"), Comment(rawValue: outcome.result.stderr))
    }

    @Test("Control: a leading component that names a workspace type, or no container, stays unresolved")
    func qualifierThatIsATypeStaysUnresolved() async throws {
        let typeNamedFeature = try await Self.run([
            "Sources/App/Root.swift": Self.root,
            "Sources/Feature/Child.swift": Self.component,
            "Sources/App/Feature.swift": "enum Feature {}\n",
        ])
        #expect(typeNamedFeature.result.exitCode != 0)
        #expect(Self.codes(typeNamedFeature).contains("hierarchy.unresolved-child-reference"), Comment(rawValue: typeNamedFeature.result.stderr))

        let missingContainer = try await Self.run([
            "Sources/App/Root.swift": Self.root,
        ])
        #expect(missingContainer.result.exitCode != 0)
        #expect(Self.codes(missingContainer).contains("hierarchy.unresolved-child-reference"), Comment(rawValue: missingContainer.result.stderr))
    }
}
