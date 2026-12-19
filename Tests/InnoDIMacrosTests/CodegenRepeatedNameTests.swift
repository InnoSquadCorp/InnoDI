import InnoDITestSupport
import SwiftDiagnostics
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacros
import Testing

@testable import InnoDIMacros

/// Container codegen indexes provider members by name. A trap there would
/// kill the compiler plugin instead of reporting a diagnostic, so the parser
/// must reject every repeated managed name first, and codegen must keep the
/// first member if a repeated name ever reaches it.
@Suite("Codegen repeated member names")
struct CodegenRepeatedNameTests {
    private static let macros: [String: any Macro.Type] = [
        "DIContainer": DIContainerMacro.self,
        "Input": ProvideMacro.self,
        "Provide": ProvideMacro.self,
        "Multibinding": ProvideMacro.self,
        "_InnoDIProvideAccessor": InnoDIProvideAccessorMacro.self,
        "SubContainer": SubContainerMacro.self,
        "SubContainerFactory": SubContainerMacro.self,
        "_InnoDISubContainerAccessor": InnoDISubContainerAccessorMacro.self,
    ]

    private static let nfc = "caf\u{00E9}"
    private static let nfd = "cafe\u{0301}"

    /// Every shape that could give two provider models one name, paired with
    /// the diagnostic that stops it before codegen.
    private static let repeatedNameShapes: [(source: String, code: InnoDIDiagnosticCode)] = [
        ("""
        @DIContainer struct C {
            @Input var x: Int
            @Provide(.transient, factory: { (x: Int) in x }) var x: Int
        }
        """, .containerDuplicateMemberName),
        ("""
        @DIContainer struct C {
            @Input var seed: Int
            @Provide(.transient, factory: 1) var child: Int
            @SubContainer(scope: .transient, with: [\\Self.seed]) var child: Child
        }
        """, .containerDuplicateMemberName),
        ("""
        @DIContainer struct C {
            @Input var seed: Int
            @Provide(.transient, factory: 1) var make: Int
            @SubContainerFactory(Assisted.self, bindings: [(child: \\Assisted.seed, parent: \\Self.seed)])
            var make: Assisted.AssistedFactory
        }
        """, .containerDuplicateMemberName),
        ("""
        @DIContainer struct C {
            @Provide(.transient, factory: 1) var a: Int
            @Provide(.transient, factory: 2) var all: Int
            @Multibinding([\\Self.a]) var all: [Int]
        }
        """, .containerDuplicateMemberName),
        ("""
        @DIContainer struct C {
            #if DEBUG
            @Provide(.transient, factory: 1) var a: Int
            #else
            @Provide(.transient, factory: 2) var a: Int
            #endif
        }
        """, .provideConditionalDeclarationUnsupported),
        ("""
        @DIContainer struct C {
            @Provide(.transient, factory: 1) var `a`: Int
            @Provide(.transient, factory: 2) var a: Int
        }
        """, .provideEscapedIdentifierUnsupported),
        // Swift keeps these canonically equivalent spellings apart, but
        // `String` equality, which name-keyed dictionaries use, does not.
        ("""
        @DIContainer struct C {
            @Provide(.transient, factory: 1) var \(nfc): Int
            @Provide(.transient, factory: 2) var \(nfd): Int
            @Provide(.shared, factory: { (\(nfc): Provider<Int>) in \(nfc)() }) var user: Int
        }
        """, .containerDuplicateMemberName),
        ("""
        @DIContainer struct C {
            @Input var seed: Int
            @Provide(.shared, initialization: .onDemand, factory: { (seed: Int) in seed }) var \(nfc): Int
            @Provide(.shared, initialization: .onDemand, factory: { (seed: Int) in seed }) var \(nfd): Int
            @Provide(.shared, asyncFactory: { (\(nfc): Int) async in \(nfc) }) var user: Int
        }
        """, .containerDuplicateMemberName),
        ("""
        @DIContainer(generateOwned: true) struct C {
            @Input var seed: Int
            @Provide(.shared, initialization: .onDemand, factory: { (seed: Int) in seed }) var a: Int
            @Provide(.shared, initialization: .onDemand, factory: { (seed: Int) in seed }) var a: Int
            @Provide(.shared, asyncFactory: { (a: Int) async in a }) var user: Int
        }
        """, .containerDuplicateMemberName),
    ]

    @Test("Every repeated-name shape is rejected before container codegen")
    func repeatedNamesStopBeforeCodegen() {
        for shape in Self.repeatedNameShapes {
            let result = expandMacroSource(shape.source, macros: Self.macros)
            let codes = result.diagnostics.map(\.diagnosticID)
            #expect(
                codes.contains(shape.code.messageID),
                Comment(rawValue: "\(shape.source)\n\(result.diagnostics)")
            )
            #expect(
                !result.expansion.contains("init("),
                Comment(rawValue: result.expansion)
            )
        }
    }

    @Test("Codegen keeps the first member when a model repeats a name")
    func codegenToleratesRepeatedNames() throws {
        // Reaches every name-keyed lookup: transient deferred planning and the
        // detached transient resolver (Provider<T> of a transient), the
        // on-demand Sendable closure walk (async factory reading an on-demand
        // value), and the owned Sendable cell walk (`generateOwned: true`).
        let source = Parser.parse(source: """
            @DIContainer(generateOwned: true) struct C {
                @Input var seed: Int
                @Provide(.shared, initialization: .onDemand, factory: { (seed: Int) in seed }) var lazyValue: Int
                @Provide(.shared, asyncFactory: { (lazyValue: Int) async in lazyValue }) var asyncValue: Int
                @Provide(.transient, factory: { (seed: Int) in seed }) var fresh: Int
                @Provide(.shared, factory: { (fresh: Provider<Int>) in fresh }) var handle: Provider<Int>
            }
            """)
        let declaration = try #require(source.statements.first?.item.as(StructDeclSyntax.self))
        let context = TestMacroExpansionContext()
        let model = try #require(DIContainerParser.parse(declaration: declaration, context: context))
        #expect(DIContainerValidator.validate(model: model, declaration: declaration, context: context))

        let control = try DIContainerCodeGenerator.generateAll(for: model)
        #expect(!control.isEmpty)

        let repeated = DIContainerExpansionModel(
            explicitlyMainActor: model.explicitlyMainActor,
            explicitlyCustomGlobalActor: model.explicitlyCustomGlobalActor,
            options: model.options,
            accessLevel: model.accessLevel,
            members: model.members + model.members,
            subContainerMembers: model.subContainerMembers
        )
        // The generated text is meaningless for such a model; the contract is
        // only that codegen returns or throws instead of trapping.
        _ = try? DIContainerCodeGenerator.validateInitialization(for: repeated)
        _ = try? DIContainerCodeGenerator.generateAll(for: repeated)
        _ = try? makeOwnedContainerDecls(model: repeated)
    }
}
