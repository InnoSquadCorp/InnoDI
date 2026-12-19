import Foundation
import InnoDIMigrationCore
import Testing

@testable import InnoDIDoctorCore

/// Which Swift files Doctor judges: the plugin check and the graph check
/// leave out a DocC catalog's Swift files, which SwiftPM never compiles, and
/// a nested Git repository, which `InnoDI-Migrate` also leaves out. Each case
/// sits beside a control that keeps its verdict.
@Suite("InnoDI doctor source scope", .serialized)
struct DoctorSourceScopeTests {
    private static let healthyContainer =
        "import InnoDI\n@DIContainer struct AppContainer { @Input var value: Int }\n"

    private static let cycleContainer = """
        import InnoDI
        struct A {}
        struct B {}
        @DIContainer struct CycleContainer {
            @Provide(.shared, factory: { (b: B) in A() }) var a: A
            @Provide(.shared, factory: { (a: A) in B() }) var b: B
        }

        """

    private static func manifest(name: String = "App", plugin: Bool = true) -> String {
        let plugins = plugin
            ? ",\n            plugins: [.plugin(name: \"InnoDIDAGValidationPlugin\", package: \"InnoDI\")]"
            : ""
        return """
        // swift-tools-version: 6.2
        import PackageDescription
        let package = Package(
            name: "\(name)",
            targets: [
                .target(
                    name: "\(name)"\(plugins)
                )
            ]
        )
        """
    }

    // MARK: DocC catalogs

    @Test("A container in a DocC catalog does not require the target's plugin")
    func docCatalogSourceIsNotATargetSource() throws {
        let root = try makeWorkspace([
            "Package.swift": Self.manifest(plugin: false),
            "Sources/App/App.swift": "struct App {}\n",
            "Sources/App/App.docc/GettingStartedContainer.swift": Self.healthyContainer,
        ])
        defer { try? FileManager.default.removeItem(at: root) }

        let report = try InnoDIDoctor().inspect(root: root)

        #expect(report.diagnostics.isEmpty)
        #expect(report.isHealthy)
    }

    @Test("Control: the same container in the target's sources still requires the plugin")
    func targetSourceStillRequiresPlugin() throws {
        let root = try makeWorkspace([
            "Package.swift": Self.manifest(plugin: false),
            "Sources/App/App.swift": "struct App {}\n",
            "Sources/App/GettingStartedContainer.swift": Self.healthyContainer,
        ])
        defer { try? FileManager.default.removeItem(at: root) }

        let report = try InnoDIDoctor().inspect(root: root)

        #expect(report.diagnostics.map(\.id) == ["doctor.plugin.missing"])
        #expect(!report.isHealthy)
    }

    @Test("A cycle in a DocC catalog snippet is not a graph failure")
    func docCatalogCycleIsNotJudged() throws {
        let root = try makeWorkspace([
            "Package.swift": Self.manifest(),
            "Sources/App/App.swift": Self.healthyContainer,
            "Sources/App/App.docc/Resources/Cycle.swift": Self.cycleContainer,
        ])
        defer { try? FileManager.default.removeItem(at: root) }

        let report = try InnoDIDoctor().inspect(root: root)

        #expect(report.diagnostics.isEmpty)
        #expect(report.graphVerification.status == .unchanged)
        #expect(report.isHealthy)
    }

    // MARK: Nested repositories and packages in the graph check

    @Test(
        "A cycle inside a nested Git repository is left to that repository",
        arguments: [true, false]
    )
    func nestedRepositoryCycleIsNotJudged(submoduleFile: Bool) throws {
        var files = [
            "Package.swift": Self.manifest(),
            "Sources/App/App.swift": Self.healthyContainer,
            "Vendor/Dependency/Package.swift": Self.manifest(name: "Dependency"),
            "Vendor/Dependency/Sources/Dependency/Cycle.swift": Self.cycleContainer,
        ]
        if submoduleFile {
            files["Vendor/Dependency/.git"] = "gitdir: ../../.git/modules/Dependency\n"
        } else {
            files["Vendor/Dependency/.git/HEAD"] = "ref: refs/heads/main\n"
        }
        let root = try makeWorkspace(files)
        defer { try? FileManager.default.removeItem(at: root) }

        let report = try InnoDIDoctor().inspect(root: root)

        #expect(report.diagnostics.isEmpty)
        #expect(report.graphVerification.status == .unchanged)
        #expect(report.isHealthy)
    }

    @Test("Control: a cycle in a nested package without its own repository is still reported")
    func nestedPackageCycleIsReported() throws {
        let root = try makeWorkspace([
            "Package.swift": Self.manifest(),
            "Sources/App/App.swift": Self.healthyContainer,
            "Examples/Demo/Package.swift": Self.manifest(name: "Demo"),
            "Examples/Demo/Sources/Demo/Cycle.swift": Self.cycleContainer,
        ])
        defer { try? FileManager.default.removeItem(at: root) }

        let report = try InnoDIDoctor().inspect(root: root)

        let cycle = try #require(report.diagnostics.first { $0.id == "container.dependency-cycle" })
        #expect(cycle.message.contains("Examples/Demo/Sources/Demo/Cycle.swift#CycleContainer.a"))
        #expect(report.diagnostics.count == 1)
        #expect(!report.isHealthy)
    }

    @Test("Control: a cycle in the root package's own sources is still reported")
    func rootCycleIsReported() throws {
        let root = try makeWorkspace([
            "Package.swift": Self.manifest(),
            "Sources/App/App.swift": Self.healthyContainer,
            "Sources/App/Cycle.swift": Self.cycleContainer,
        ])
        defer { try? FileManager.default.removeItem(at: root) }

        let report = try InnoDIDoctor().inspect(root: root)

        #expect(report.diagnostics.map(\.id) == ["container.dependency-cycle"])
    }

    // MARK: Source links

    @Test(
        "A Swift source link outside the root or without a destination stops Doctor and Migrate with exit 2",
        arguments: ["outside-root", "missing-destination"]
    )
    func swiftSourceLinkStopsDiagnosis(kind: String) throws {
        let root = try makeWorkspace([
            "Package.swift": Self.manifest(),
            "Sources/App/App.swift": Self.healthyContainer,
        ])
        let outside = try makeWorkspace(["Outside.swift": "struct Outside {}\n"])
        defer { try? FileManager.default.removeItem(at: root) }
        defer { try? FileManager.default.removeItem(at: outside) }
        let link = root.appendingPathComponent("Sources/App/Linked.swift")
        try FileManager.default.createSymbolicLink(
            atPath: link.path,
            withDestinationPath: kind == "outside-root"
                ? outside.appendingPathComponent("Outside.swift").path
                : "Missing.swift"
        )

        // The link is named in the error; no report claims the root healthy.
        do {
            _ = try InnoDIDoctor().inspect(root: root)
            Issue.record("Doctor must not report a root with a Swift source link")
        } catch let error as MigrationError {
            guard case .cannotEnumerateRoot(let path, _) = error else {
                Issue.record("Unexpected error: \(error)")
                return
            }
            #expect(path.hasSuffix("/Sources/App/Linked.swift"))
        }
        #expect(DoctorCLI.run(arguments: ["--root", root.path]) == 2)
        #expect(DoctorCLI.run(arguments: ["--root", root.path, "--json"]) == 2)
        for mode in ["--check", "--report", "--write"] {
            #expect(MigrationCLI.run(arguments: ["--root", root.path, mode]) == 2, "\(mode)")
        }
        #expect(try String(contentsOf: root.appendingPathComponent("Sources/App/App.swift"), encoding: .utf8)
            == Self.healthyContainer)
    }

    @Test("Control: the same source as a regular file is healthy")
    func regularSourceIsHealthy() throws {
        let root = try makeWorkspace([
            "Package.swift": Self.manifest(),
            "Sources/App/App.swift": Self.healthyContainer,
            "Sources/App/Linked.swift": "struct Outside {}\n",
        ])
        defer { try? FileManager.default.removeItem(at: root) }

        #expect(try InnoDIDoctor().inspect(root: root).isHealthy)
        #expect(DoctorCLI.run(arguments: ["--root", root.path]) == 0)
        #expect(MigrationCLI.run(arguments: ["--root", root.path, "--check"]) == 0)
    }

    private func makeWorkspace(_ files: [String: String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("innodi-doctor-scope-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for (path, contents) in files {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(contents.utf8).write(to: url)
        }
        return root
    }
}
