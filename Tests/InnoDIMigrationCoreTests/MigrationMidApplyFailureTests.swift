import Foundation
import Testing

@testable import InnoDIMigrationCore

/// `InnoDI-Migrate --write` failing at its Nth file write, driven through the
/// command's own entry point: every earlier write is restored, the command
/// exits 2 with one `Error:` line that names the failed file and every
/// retained recovery file, and the next run starts from the original tree.
@Suite("Migration mid-apply failure", .serialized)
struct MigrationMidApplyFailureTests {
    private struct InjectedWriteFailure: LocalizedError {
        var errorDescription: String? { "Injected write failure." }
    }

    private static let names = ["A.swift", "B.swift", "C.swift", "D.swift"]

    private static func legacySource(_ name: String) -> String {
        "import InnoDI\n@DIContainer struct \(name)Container {\n    @Provide(.input) var value: Int\n}\n"
    }

    @Test("A failure at the third write rolls back the first two and the rerun is clean")
    func failureAtThirdWriteRollsBack() throws {
        let root = try makeTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = try contents(of: root)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o640],
            ofItemAtPath: root.appendingPathComponent("B.swift").path
        )

        var attempted: [String] = []
        var stderrText = ""
        let exitCode = MigrationCLI.run(
            arguments: ["--root", root.path, "--write"],
            beforeWritingChange: { change, index in
                attempted.append(change.path)
                if index == 2 { throw InjectedWriteFailure() }
            },
            standardError: { stderrText += $0 }
        )

        #expect(exitCode == 2)
        #expect(attempted == ["A.swift", "B.swift", "C.swift"])
        // Every source is byte-for-byte the original, and B keeps its mode.
        #expect(try contents(of: root) == original)
        #expect(try permissions(of: root.appendingPathComponent("B.swift")) == 0o640)

        // A and B each leave the displaced original from publication and the
        // displaced tool output from rollback; C and D were never touched.
        let recoveryFiles = try recoveries(in: root)
        #expect(recoveryFiles.count == 4)
        for name in ["A.swift", "B.swift"] {
            let kept = try recoveryFiles
                .filter { $0.hasPrefix(".innodi-migrate-recovery-\(name)-") }
                .map { try String(contentsOf: root.appendingPathComponent($0), encoding: .utf8) }
            #expect(kept.count == 2, "\(name)")
            #expect(kept.contains(original[name] ?? ""), "\(name)")
            #expect(kept.contains { $0.contains("@Input") }, "\(name)")
        }
        #expect(!recoveryFiles.contains { $0.contains("C.swift") || $0.contains("D.swift") })

        let lines = stderrText.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines.count == 2 && lines.last == "", "\(stderrText)")
        let message = String(lines.first ?? "")
        #expect(message.hasPrefix(
            "Error: Could not write C.swift: Injected write failure. All earlier writes were rolled back. Retained recovery files: "
        ))
        for file in recoveryFiles {
            #expect(message.contains(file), "\(file)")
        }

        // The next run sees the original tree: the same four changes, no
        // diagnostic, and the recovery files are not Swift inputs.
        let rerunPlan = try InnoDIMigrator().plan(root: root)
        #expect(rerunPlan.diagnostics.isEmpty)
        #expect(rerunPlan.scannedFileCount == Self.names.count)
        #expect(rerunPlan.changes.map(\.path) == Self.names)
        #expect(MigrationCLI.run(
            arguments: ["--root", root.path, "--write"],
            beforeWritingChange: nil,
            standardError: { _ in }
        ) == 0)

        // Control: the same tree migrated without a failure.
        let control = try makeTree()
        defer { try? FileManager.default.removeItem(at: control) }
        #expect(MigrationCLI.run(arguments: ["--root", control.path, "--write"]) == 0)
        #expect(try contents(of: root) == contents(of: control))
        #expect(MigrationCLI.run(arguments: ["--root", root.path, "--check"]) == 0)
    }

    @Test("A failure before the first write reports that no earlier file was written")
    func failureBeforeFirstWrite() throws {
        let root = try makeTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = try contents(of: root)

        var stderrText = ""
        let exitCode = MigrationCLI.run(
            arguments: ["--root", root.path, "--write"],
            beforeWritingChange: { _, index in
                if index == 0 { throw InjectedWriteFailure() }
            },
            standardError: { stderrText += $0 }
        )

        #expect(exitCode == 2)
        #expect(try contents(of: root) == original)
        #expect(try recoveries(in: root).isEmpty)
        #expect(stderrText
            == "Error: Could not write A.swift: Injected write failure. No earlier file was written.\n")
        #expect(try InnoDIMigrator().plan(root: root).changes.map(\.path) == Self.names)
    }

    @Test("A publication conflict at the first file keeps its recovery note and claims no rollback")
    func publicationConflictAtFirstFile() throws {
        let root = try makeTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let editorSource = "// saved by editor\nstruct EditorChange {}\n"

        do {
            try InnoDIMigrator().run(
                root: root,
                mode: .write,
                beforeWritingChange: nil,
                beforePublishingChange: { change, _ in
                    try editorSource.write(
                        to: root.appendingPathComponent(change.path),
                        atomically: true,
                        encoding: .utf8
                    )
                }
            )
            Issue.record("A publication conflict must fail the run")
        } catch let error as MigrationError {
            let recovery = try #require(try recoveries(in: root).first)
            #expect(error.description.contains("The displaced entry is preserved at \(recovery)."))
            #expect(error.description.hasSuffix(
                "No automatic conflict overwrite was attempted. No earlier file was written."
            ))
            #expect(!error.description.contains("rolled back"))
        }
    }

    private func makeTree() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InnoDI-MidApply-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for name in Self.names {
            let stem = String(name.dropLast(".swift".count))
            try Data(Self.legacySource(stem).utf8).write(to: root.appendingPathComponent(name))
        }
        return root
    }

    private func contents(of root: URL) throws -> [String: String] {
        var result: [String: String] = [:]
        for name in Self.names {
            result[name] = try String(
                contentsOf: root.appendingPathComponent(name),
                encoding: .utf8
            )
        }
        return result
    }

    private func recoveries(in root: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: root.path)
            .filter { $0.hasPrefix(".innodi-migrate-recovery-") }
            .sorted()
    }

    private func permissions(of url: URL) throws -> Int? {
        (try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)?
            .intValue
    }
}
