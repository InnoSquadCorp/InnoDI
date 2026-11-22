import Foundation
import InnoDITestSupport
import SwiftDiagnostics
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacros
import Testing

@testable import InnoDIMacros

/// Shapes that `@GenerateMock` once accepted and then expanded to a mock that
/// did not compile, or compiled and misbehaved. Each snapshot holds the shape
/// next to a control that always expanded correctly;
/// `Tests/InnoDITestingTests/GenerateMockShapeTests.swift` compiles and runs
/// the same shapes against the real macro.
@Suite("GenerateMock shape regressions")
struct GenerateMockShapeRegressionTests {
    private static let macros: [String: any Macro.Type] = [
        "GenerateMock": GenerateMockMacro.self,
    ]

    private static let unsupportedMember = MessageID(
        domain: "InnoDI.validation",
        id: "mock.unsupported-member"
    )

    // MARK: - G1 `where Self:` refinements

    @Test("A where-clause Sendable refinement selects lock-backed storage")
    func whereSendableSnapshot() {
        assertMacroExpansionSnapshot(
            """
            @GenerateMock
            protocol WhereShared where Self: Sendable {
                func ping() -> Int
            }
            @GenerateMock
            protocol WhereClassBound where Self: AnyObject {
                func ping() -> Int
            }
            """,
            matches: "whereSelfRefinements",
            macros: Self.macros
        )
    }

    @Test("A where-clause refinement of another protocol or class fails closed", arguments: [
        ("protocol Child where Self: Parent { func childWork() }", "Parent inheritance"),
        ("protocol Presentable where Self: Base { func present() }", "Base inheritance"),
        ("protocol Both where Self: Sendable & Parent { func work() }", "Sendable & Parent inheritance"),
        ("protocol Element where Self.Element: Hashable { func work() }", "where Self.Element: Hashable requirement"),
    ])
    func whereRefinementFailsClosed(_ declaration: String, reason: String) throws {
        assertMacroExpansionDiagnosticCodes(
            "@GenerateMock\n\(declaration)",
            expectedCodes: [Self.unsupportedMember],
            macros: Self.macros
        )
        let (peer, diagnostics) = try expand("@GenerateMock\n\(declaration)")
        #expect(peer.isEmpty)
        #expect(diagnostics.first?.message.contains(reason) == true)
    }

    @Test("Inheritance controls keep their behavior")
    func inheritanceControls() throws {
        let (sendablePeer, sendableDiagnostics) = try expand("""
            @GenerateMock
            protocol Shared: Sendable { func ping() -> Int }
            """)
        #expect(sendableDiagnostics.isEmpty)
        #expect(sendablePeer.contains("InnoDITesting.DIConcurrentMockState()"))

        let (parentPeer, parentDiagnostics) = try expand("""
            @GenerateMock
            protocol Child: Parent { func childWork() }
            """)
        #expect(parentPeer.isEmpty)
        #expect(parentDiagnostics.first?.message.contains("Parent inheritance") == true)
    }

    // MARK: - G2 / G3 captured ownership and `sending` arguments

    @Test("Sendable mocks capture each ownership and sending argument on its own line")
    func sendableCapturesSnapshot() {
        assertMacroExpansionSnapshot(
            """
            @GenerateMock
            protocol SharedMover: Sendable {
                func move(_ from: borrowing String, _ to: consuming String)
                func send(_ value: sending String)
                func single(_ from: borrowing String, _ to: String)
                func plain(_ value: String)
            }
            @GenerateMock
            protocol Mover {
                func move(_ from: borrowing String, _ to: consuming String)
                func send(_ value: sending String)
            }
            """,
            matches: "sendableOwnershipCaptures",
            macros: Self.macros
        )
    }

    // MARK: - G4 call records and signature types

    @Test("Call records yield to same-named types spelled in any requirement")
    func callRecordTypeNamesSnapshot() {
        assertMacroExpansionSnapshot(
            """
            @GenerateMock
            protocol ToolRunner {
                func tool(named name: String) -> ToolCall
                func start(_ call: StartCall)
                func fetch()
                func log(_ entry: FetchCall.Kind)
                func scoped<LoadCall>(_ value: LoadCall)
                func load()
            }
            @GenerateMock
            protocol ToolInvocations {
                func tool(named name: String) -> ToolInvocation
            }
            """,
            matches: "callRecordTypeNames",
            macros: Self.macros
        )
    }

    // MARK: - G5 / G7 / G8 optional spellings

    @Test("Stubs follow the syntax of optional, function, and implicitly unwrapped types")
    func optionalSpellingsSnapshot() {
        assertMacroExpansionSnapshot(
            """
            @GenerateMock
            protocol Spellings {
                func loader() -> () -> Int?
                var parse: (String) -> Int? { get set }
                func plain() -> () -> Int
                func optionalLoader() -> (() -> Int)?
                var name: String! { get set }
                func find() -> String!
                func lookup() throws -> String!
                func accept(_ value: String!)
                func sugar() -> Int?
                func named() -> Optional<Int>
                func qualified() -> Swift.Optional<Int>
                func parenthesized() -> (Int?)
                func aliased() -> MaybeInt
                var optionalName: Optional<String> { get set }
            }
            @GenerateMock
            protocol SharedSpellings: Sendable {
                func loader() -> @Sendable () -> Int?
                var parse: @Sendable (String) -> Int? { get set }
                func named() -> Optional<Int>
                func aliased() -> MaybeInt
            }
            """,
            matches: "optionalSpellings",
            macros: Self.macros
        )
    }

    // MARK: - G6 multi-line types

    @Test("Multi-line types stay out of string literals")
    func multiLineTypesSnapshot() {
        assertMacroExpansionSnapshot(
            """
            @GenerateMock
            protocol Pager {
                func page() -> (
                    items: [Int], // first page
                    next: Int?
                )
                var cursor: (
                    offset: Int,
                    limit: Int
                ) { get set }
                func decode<T>(_ type: T.Type) -> (
                    value: T,
                    count: Int
                )
                func optionalPage() -> (
                    items: [Int],
                    next: Int?
                )?
                func single() -> (items: [Int], next: Int?)
            }
            """,
            matches: "multiLineTypes",
            macros: Self.macros
        )
    }

    // MARK: - G9 the untyped error existential

    @Test("Untyped errors use InnoDI's reserved Error alias")
    func reservedErrorAliasSnapshot() {
        assertMacroExpansionSnapshot(
            """
            enum Networking {
                enum Error: Swift.Error { case offline }
                @GenerateMock
                protocol Client {
                    func send() throws -> Int
                    func ping() throws
                }
                @GenerateMock
                protocol SharedClient: Sendable {
                    func send() throws -> Int
                    func ping() throws
                }
            }
            """,
            matches: "reservedErrorAlias",
            macros: Self.macros
        )
    }

    // MARK: - G10 member availability

    @Test("Member availability beyond InnoDI's platforms and the protocol fails closed", arguments: [
        "@available(macOS 99, *) func make() -> NewThing",
        "@available(iOS 18, *) func make() -> NewThing",
        "@available(macOS, introduced: 15) var thing: NewThing { get }",
        "@available(macOS, obsoleted: 15) func make() -> Int",
        "@available(*, unavailable) func make() -> Int",
        "@available(macOSApplicationExtension 15, *) func make() -> Int",
        "@available(driverOS 1, *) func make() -> Int",
    ])
    func memberAvailabilityFailsClosed(_ requirement: String) throws {
        let source = "@GenerateMock\nprotocol Uses {\n\(requirement)\n}"
        assertMacroExpansionDiagnosticCodes(
            source,
            expectedCodes: [Self.unsupportedMember],
            macros: Self.macros
        )
        let (peer, diagnostics) = try expand(source)
        #expect(peer.isEmpty)
        #expect(diagnostics.first?.message.contains("platform @available cannot guard the mock's stored stubs") == true)
    }

    @Test("Availability guaranteed by InnoDI or an enclosing declaration keeps the mock")
    func guaranteedAvailabilityIsAccepted() throws {
        let accepted = [
            """
            @GenerateMock
            protocol Uses {
                @available(macOS 13, iOS 16, tvOS 17, watchOS 10, visionOS 1, *) func run() -> Int
                @available(macOS, introduced: 14) var title: String { get }
                @available(OSX 10.15, macCatalyst 17, *) func legacy()
                @available(swift 5.9) func modern()
                @available(*, deprecated, message: "Use run()") func old()
                @available(*, noasync) func blocking()
            }
            """,
            """
            @available(macOS 99, *)
            @GenerateMock
            protocol Uses {
                @available(macOS 99, *) func make() -> NewThing
            }
            """,
            """
            @GenerateMock
            @available(macOS, introduced: 99)
            protocol Uses {
                @available(macOS 98, *) func make() -> NewThing
            }
            """,
        ]
        for source in accepted {
            let (peer, diagnostics) = try expand(source)
            #expect(diagnostics.isEmpty, "\(source)")
            #expect(peer.contains("final class UsesMock: Uses"))
        }
    }

    @Test("An enclosing declaration's availability implies a member's")
    func enclosingAvailabilityIsAccepted() throws {
        assertMacroExpansionDiagnosticCodes(
            """
            @available(macOS 99, *)
            enum Future {
                @GenerateMock
                protocol Uses {
                    @available(macOS 99, *) func make() -> NewThing
                }
            }
            """,
            expectedCodes: [],
            macros: Self.macros
        )
    }

    @Test("InnoDI's availability floor matches Package.swift's platforms")
    func availabilityFloorMatchesPackage() throws {
        let manifest = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Package.swift"),
            encoding: .utf8
        )
        let platforms = try #require(
            manifest.range(of: "platforms: [").map { start in
                manifest[start.upperBound...].prefix { $0 != "]" }
            }
        )
        var declared: [String: [Int]] = [:]
        for entry in platforms.split(separator: ",") {
            let parts = entry.trimmingCharacters(in: .whitespacesAndNewlines)
                .dropFirst()
                .split(separator: "(")
            guard parts.count == 2 else { continue }
            let version = parts[1].dropFirst(2).prefix { $0 != ")" }
                .split(separator: "_")
                .compactMap { Int($0) }
            declared[String(parts[0])] = version
        }
        #expect(!declared.isEmpty)
        for (platform, version) in declared {
            #expect(innoDIMinimumPlatformVersions[platform] == version, "\(platform)")
        }
        #expect(innoDIMinimumPlatformVersions["macCatalyst"] == declared["iOS"])
        #expect(Set(innoDIMinimumPlatformVersions.keys) == Set(declared.keys).union(["macCatalyst"]))
    }

    // MARK: - G11 rare spellings

    @Test("Digit-leading stems and keyword-named arguments expand to valid helpers")
    func rareSpellingsSnapshot() {
        assertMacroExpansionSnapshot(
            """
            @GenerateMock
            protocol RareSpellings {
                func _2fa() -> Bool
                func check(_1: Int)
                func schedule(await: Bool, `inout`: Int, copy: borrowing String)
            }
            @GenerateMock
            protocol SharedRareSpellings: Sendable {
                func schedule(await: Bool, `inout`: Int, copy: borrowing String)
            }
            """,
            matches: "rareSpellings",
            macros: Self.macros
        )
    }

    @Test("Parameter packs and structural opaque parameters fail closed", arguments: [
        ("func f<each T>(_ value: repeat each T)", "parameter packs"),
        ("func f<each T>() -> (repeat each T)", "parameter packs"),
        ("func consume(_ items: [some Sequence<Int>])", "consume"),
        ("func consume(_ items: (some Sequence<Int>)?)", "consume"),
    ])
    func unsupportedRareSpellings(_ requirement: String, reason: String) throws {
        let source = "@GenerateMock\nprotocol Rare {\n\(requirement)\n}"
        assertMacroExpansionDiagnosticCodes(
            source,
            expectedCodes: [Self.unsupportedMember],
            macros: Self.macros
        )
        let (peer, diagnostics) = try expand(source)
        #expect(peer.isEmpty)
        #expect(diagnostics.first?.message.contains(reason) == true)
    }

    @Test("A generic requirement keeps its erased opaque argument")
    func genericOpaqueArgumentControl() throws {
        let (peer, diagnostics) = try expand("""
            @GenerateMock
            protocol Rare { func u<T>(_ x: [some Sequence<Int>], _ y: T) -> Int }
            """)
        #expect(diagnostics.isEmpty)
        #expect(peer.contains("func u<T>(_ x: [some Sequence<Int>], _ y: T) -> Int"))
    }

    // MARK: - Reserved Result alias

    @Test("Throwing stub slots use InnoDI's reserved Result alias")
    func reservedResultAliasSnapshot() {
        assertMacroExpansionSnapshot(
            """
            enum Search {
                struct Result { let id: Int }
                enum Failure: Swift.Error { case offline }
                @GenerateMock
                protocol Engine {
                    func count() -> Int
                    func find() throws -> Int
                    func first() throws(Failure) -> Int
                    func clear() throws(Failure)
                }
                @GenerateMock
                protocol SharedEngine: Sendable {
                    func count() -> Int
                    func find() throws -> Int
                    func first() throws(Failure) -> Int
                    func clear() throws(Failure)
                }
            }
            """,
            matches: "reservedResultAlias",
            macros: Self.macros
        )
    }

    @Test("No generated slot spells the standard Result by name", arguments: [
        "",
        ": Sendable",
    ])
    func noBareResultSpelling(_ inheritance: String) throws {
        let (peer, diagnostics) = try expand("""
            @GenerateMock
            protocol Slots\(inheritance) {
                func value() -> Int
                func find() throws -> Int
                func ping() throws
                func first() throws(Failure) -> Int
                func clear() async throws(Failure)
            }
            """)
        #expect(diagnostics.isEmpty)
        #expect(peer.contains("_InnoDIMockResult<Int, _InnoDIMockError>"))
        #expect(peer.contains("_InnoDIMockResult<Int, Failure>?"))
        #expect(peer.contains("_InnoDIMockResult<Void, Failure>?"))
        #expect(peer.range(of: #"(?<![A-Za-z_])Result<"#, options: .regularExpression) == nil)
    }

    // MARK: - Requirement attributes on the witness

    @Test("The witness repeats attributes that change how a call is diagnosed")
    func witnessAttributesSnapshot() {
        assertMacroExpansionSnapshot(
            """
            @GenerateMock
            protocol Store {
                @discardableResult func save(_ value: Int) -> Int
                @discardableResult func load() async throws -> Int
                @discardableResult func fetch() throws(Failure) -> Int
                @discardableResult func make<T>(_ value: T) -> T
                @preconcurrency func run(_ body: @escaping @Sendable () -> Void)
                @_disfavoredOverload func pick(_ value: Int) -> Int
                func pick(_ value: Int) -> String
                @available(*, deprecated) func old() -> Int
                @available(*, noasync) func blocking()
            }
            @GenerateMock
            protocol SharedStore: Sendable {
                @discardableResult func save(_ value: Int) -> Int
                @discardableResult func fetch() throws(Failure) -> Int
                @preconcurrency func run(_ body: @escaping @Sendable () -> Void)
                func touch()
            }
            """,
            matches: "witnessAttributes",
            macros: Self.macros
        )
    }

    @Test("Attributes that only add diagnostics, or that Void makes redundant, stay on the requirement")
    func witnessAttributesLeftOnRequirement() throws {
        let (peer, diagnostics) = try expand("""
            @GenerateMock
            protocol Store {
                @discardableResult func touch()
                @available(*, deprecated) @discardableResult func old() -> Int
                @available(*, noasync) func blocking()
            }
            """)
        #expect(diagnostics.isEmpty)
        #expect(peer.contains("    func touch() {"))
        #expect(peer.contains("@discardableResult func old() -> Int {"))
        #expect(peer.contains("    func blocking() {"))
        #expect(!peer.contains("@available"))
    }

    // MARK: - Throws clauses read from syntax

    @Test("A typed throws clause means the same with a space, a line break, or a comment", arguments: [
        ("", "throws (Failure)"),
        ("", "throws(\n        Failure\n    )"),
        ("", "throws /* typed */ (Failure)"),
        (": Sendable", "throws (Failure)"),
        (": Sendable", "throws(\n        Failure\n    )"),
    ])
    func typedThrowsSpellings(_ inheritance: String, _ clause: String) throws {
        func source(_ clause: String) -> String {
            """
            @GenerateMock
            protocol Loader\(inheritance) {
                func load() async \(clause) -> Int
                func clear() \(clause)
            }
            """
        }
        let (peer, diagnostics) = try expand(source(clause))
        let (control, controlDiagnostics) = try expand(source("throws(Failure)"))
        #expect(diagnostics.isEmpty)
        #expect(controlDiagnostics.isEmpty)
        #expect(peer == control)
        #expect(peer.contains("func load() async throws(Failure) -> Int {"))
        #expect(peer.contains("_InnoDIMockResult<Int, Failure>?"))
    }

    @Test("throws(any Error) keeps a typed slot", arguments: ["", ": Sendable"])
    func typedAnyErrorThrows(_ inheritance: String) throws {
        let (peer, diagnostics) = try expand("""
            @GenerateMock
            protocol Loader\(inheritance) { func load() throws(any Error) -> Int }
            """)
        #expect(diagnostics.isEmpty)
        #expect(peer.contains("func load() throws(any Error) -> Int {"))
        #expect(peer.contains("_InnoDIMockResult<Int, any Error>?"))
        #expect(peer.contains("try result.get()"))
    }

    @Test("throws(Never) reads its stored result without try", arguments: [
        ("", "Never"),
        ("", "Swift.Never"),
        (": Sendable", "Never"),
        (": Sendable", "Swift.Never"),
    ])
    func typedNeverThrows(_ inheritance: String, _ never: String) throws {
        let (peer, diagnostics) = try expand("""
            @GenerateMock
            protocol Loader\(inheritance) {
                func load() throws(\(never)) -> Int
                func clear() async throws(\(never))
            }
            """)
        #expect(diagnostics.isEmpty)
        #expect(peer.contains("func load() throws(\(never)) -> Int {"))
        #expect(peer.contains("_InnoDIMockResult<Int, \(never)>?"))
        #expect(peer.contains("return result.get()"))
        #expect(!peer.contains("try result.get()"))
    }

    @Test("rethrows and generic typed throws still fail closed", arguments: [
        "func run(_ body: @escaping () throws -> Void) rethrows",
        "func decode<T>(_ type: T.Type) throws (Failure) -> T",
        "func decode<T>(_ type: T.Type) throws(Failure) -> T",
    ])
    func unsupportedThrowsClauses(_ requirement: String) throws {
        let source = "@GenerateMock\nprotocol Loader {\n\(requirement)\n}"
        assertMacroExpansionDiagnosticCodes(
            source,
            expectedCodes: [Self.unsupportedMember],
            macros: Self.macros
        )
        let (peer, _) = try expand(source)
        #expect(peer.isEmpty)
    }

    // MARK: - One-line names for rejected members

    @Test("A rejected #if block or multi-line member is named on one line", arguments: [
        (
            """
            func a() -> Int
            #if DEBUG
            func debugOnly() -> Int
            var flag: Bool { get }
            #else
            func releaseOnly()
            #endif
            """,
            "unsupported: debugOnly (inside #if DEBUG). "
        ),
        (
            """
            #if os(macOS) && DEBUG
            #if canImport(AppKit)
            var window: Int { get }
            #endif
            #elseif os(iOS)
            func phone()
            #endif
            #if canImport(UIKit)
            #endif
            """,
            "unsupported: window (inside #if os(macOS) && DEBUG), #if canImport(UIKit). "
        ),
        (
            """
            init(
                a: Int,
                b: Int
            )
            """,
            "unsupported: init(a: Int, b: Int). "
        ),
    ])
    func rejectedMemberNamesAreOneLine(_ members: String, _ listed: String) throws {
        let source = "@GenerateMock\nprotocol Gated {\n\(members)\n}"
        assertMacroExpansionDiagnosticCodes(
            source,
            expectedCodes: [Self.unsupportedMember],
            macros: Self.macros
        )
        let (peer, diagnostics) = try expand(source)
        let message = try #require(diagnostics.first?.message)
        #expect(peer.isEmpty)
        #expect(message.contains(listed))
        #expect(!message.contains("\n"))
    }

    private func expand(_ source: String) throws -> (String, [Diagnostic]) {
        let parsed = Parser.parse(source: source)
        let declaration = try #require(parsed.statements.compactMap {
            $0.item.as(ProtocolDeclSyntax.self)
        }.first)
        let attribute = try #require(declaration.attributes.compactMap {
            $0.as(AttributeSyntax.self)
        }.first { $0.attributeName.trimmedDescription == "GenerateMock" })
        let context = TestMacroExpansionContext()
        let peers = try GenerateMockMacro.expansion(
            of: attribute,
            providingPeersOf: declaration,
            in: context
        )
        return (peers.map(\.description).joined(), context.diagnostics)
    }
}
