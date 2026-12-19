import Foundation
import Testing

/// Pins two documented build-plugin behaviors in English and Korean:
/// a native Xcode target's gate sees only its own sources, because Xcode
/// reports no target dependencies to the plugin, and a recovery file left by
/// a recoverer that died is taken over by the lock's own rule
/// (`RecoveryTokenTakeoverTests`).
@Suite("Build plugin limit guides")
struct BuildPluginLimitGuideTests {
    private static func read(_ path: String) throws -> String {
        try String(
            contentsOf: packageRootURL().appendingPathComponent(path),
            encoding: .utf8
        )
    }

    @Test("The integration guide states the native Xcode dependency limit and its remedies")
    func integrationGuideStatesNativeXcodeLimit() throws {
        for path in [
            "Sources/InnoDI/InnoDI.docc/IntegrationGuide.md",
            "Sources/InnoDI/InnoDI.docc/ko.lproj/IntegrationGuide.md",
        ] {
            let guide = try Self.read(path)
            for token in [
                "`XcodeTarget.dependencies`",
                "`graph.unresolved-container-reference`",
                "`hierarchy.unresolved-child-reference`",
                "`Workspace.swift`",
                "`@DIContainer(validateDAG: false)`",
                "<doc:DAGValidation>",
            ] {
                #expect(guide.contains(token), "\(path) lacks \(token)")
            }
        }
    }

    @Test("Both unresolved-reference entries point at the integration guide")
    func diagnosticsGuidePointsAtLimit() throws {
        for path in [
            "Sources/InnoDI/InnoDI.docc/DiagnosticsGuide.md",
            "Sources/InnoDI/InnoDI.docc/ko.lproj/DiagnosticsGuide.md",
        ] {
            let guide = try Self.read(path)
            for code in [
                "graph.unresolved-container-reference",
                "hierarchy.unresolved-child-reference",
            ] {
                let entry = try #require(
                    guide.components(separatedBy: "\n- `\(code)`").dropFirst().first,
                    "\(path) lacks \(code)"
                )
                let body = entry.components(separatedBy: "\n- ").first ?? entry
                #expect(body.contains("<doc:IntegrationGuide>"), "\(path): \(code)")
            }
        }
    }

    @Test("Lock safety describes taking over a dead recoverer's file")
    func lockSafetyDescribesRecoveryFile() throws {
        for path in [
            "Sources/InnoDI/InnoDI.docc/lock-safety.md",
            "Sources/InnoDI/InnoDI.docc/ko.lproj/lock-safety.md",
        ] {
            let guide = try Self.read(path)
            #expect(guide.contains("`<lock>.recovering`"), "\(path)")
        }
    }
}
