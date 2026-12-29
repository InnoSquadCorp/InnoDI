import Foundation
import Testing

/// The `doctor.*` and `migrate.*` codes that `InnoDI-Doctor` and
/// `InnoDI-Migrate` print are listed in the DocC `DiagnosticsGuide`, in
/// English and Korean, exactly: a code in the sources without an entry fails,
/// and so does an entry, or a mention in the migration guide or README, for a
/// code the sources no longer print. The macro codes follow the same contract
/// in `InnoDIMacrosTests.DiagnosticsGuideSyncTests`.
@Suite("Tool diagnostics guide sync")
struct ToolDiagnosticsGuideSyncTests {
    private static let sourceDirectories = [
        "Sources/InnoDIDoctorCore",
        "Sources/InnoDIMigrationCore",
        "Sources/InnoDI-Doctor",
        "Sources/InnoDI-Migrate",
    ]

    private static let guides = [
        "Sources/InnoDI/InnoDI.docc/DiagnosticsGuide.md",
        "Sources/InnoDI/InnoDI.docc/ko.lproj/DiagnosticsGuide.md",
    ]

    private static let otherReferences = [
        "Sources/InnoDI/InnoDI.docc/MigrationGuide.md",
        "Sources/InnoDI/InnoDI.docc/ko.lproj/MigrationGuide.md",
        "Sources/InnoDI/InnoDI.docc/DocumentationGuide.md",
        "Sources/InnoDI/InnoDI.docc/ko.lproj/DocumentationGuide.md",
        "README.md",
        "README.ko.md",
    ]

    /// A code the tools print, written in a string literal (`"migrate.x"`)
    /// or in a printed record tag (`[migrate.x]`).
    private static let sourceCodePattern =
        #"(?<=["\[])(?:doctor|migrate)\.[a-z][a-z0-9-]*(?:\.[a-z][a-z0-9-]*)*"#

    /// A code written in Markdown code spans. `migrate.*` is a family name,
    /// not a code.
    private static let documentedCodePattern =
        #"(?<=`)(?:doctor|migrate)\.[a-z][a-z0-9-]*(?:\.[a-z][a-z0-9-]*)*(?=`)"#

    @Test("Every tool code is listed in both guides, and every listed code exists")
    func guidesMatchSources() throws {
        let sourceCodes = try Self.printedCodes()
        // Guard against a pattern that silently matches nothing.
        #expect(sourceCodes.isSuperset(of: [
            "doctor.plugin.missing", "doctor.graph.incomplete",
            "migrate.source-update", "migrate.preserved-source",
            "migrate.swiftui-import-access-ambiguous",
        ]))
        #expect(sourceCodes.filter { $0.hasPrefix("doctor.") }.count == 7)

        for guide in Self.guides {
            let text = try Self.read(guide)
            let documented = Self.matches(Self.documentedCodePattern, in: text)
            let missing = sourceCodes.subtracting(documented).sorted()
            let stale = documented.subtracting(sourceCodes).sorted()
            #expect(missing.isEmpty, "\(guide) does not list: \(missing.joined(separator: ", "))")
            #expect(stale.isEmpty, "\(guide) lists codes no tool prints: \(stale.joined(separator: ", "))")
            // Each code has its own entry, not only a passing mention.
            let withoutEntry = sourceCodes.filter { !text.contains("- `\($0)`") }.sorted()
            #expect(withoutEntry.isEmpty, "\(guide) has no entry for: \(withoutEntry.joined(separator: ", "))")
        }
    }

    @Test("Every tool code the migration guide and READMEs mention exists")
    func otherReferencesNameExistingCodes() throws {
        let sourceCodes = try Self.printedCodes()
        for path in Self.otherReferences {
            let mentioned = Self.matches(Self.documentedCodePattern, in: try Self.read(path))
            let stale = mentioned.subtracting(sourceCodes).sorted()
            #expect(stale.isEmpty, "\(path) mentions codes no tool prints: \(stale.joined(separator: ", "))")
        }
    }

    private static func printedCodes() throws -> Set<String> {
        let root = packageRootURL()
        var codes: Set<String> = []
        for directory in sourceDirectories {
            let url = root.appendingPathComponent(directory, isDirectory: true)
            let enumerator = try #require(FileManager.default.enumerator(
                at: url,
                includingPropertiesForKeys: nil
            ))
            for case let file as URL in enumerator where file.pathExtension == "swift" {
                let text = try String(contentsOf: file, encoding: .utf8)
                codes.formUnion(matches(sourceCodePattern, in: text))
            }
        }
        return codes
    }

    private static func read(_ path: String) throws -> String {
        try String(
            contentsOf: packageRootURL().appendingPathComponent(path),
            encoding: .utf8
        )
    }

    private static func matches(_ pattern: String, in text: String) -> Set<String> {
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            Issue.record("Invalid pattern \(pattern)")
            return []
        }
        let range = NSRange(text.startIndex..., in: text)
        return Set(expression.matches(in: text, range: range).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        })
    }
}
