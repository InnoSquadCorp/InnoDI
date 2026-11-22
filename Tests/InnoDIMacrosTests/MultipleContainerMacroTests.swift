import InnoDITestSupport
import SwiftDiagnostics
import SwiftSyntaxMacros
import Testing

@testable import InnoDIMacros

/// A declaration uses exactly one container macro. Every stacked container
/// attribute expands every role over the same declaration, so each role must
/// stay silent and exactly one expansion, the second container attribute's
/// member role, reports `container.multiple-container-macros`.
@Suite("Multiple container macros")
struct MultipleContainerMacroTests {
    private static let macros: [String: any Macro.Type] = [
        "DIContainer": DIContainerMacro.self,
        "DIContainerRole": DIContainerRoleMacro.self,
        "InnoDI.DIContainer": DIContainerMacro.self,
        "Input": ProvideMacro.self,
        "Provide": ProvideMacro.self,
        "Multibinding": ProvideMacro.self,
        "_InnoDIProvideAccessor": InnoDIProvideAccessorMacro.self,
        "SubContainer": SubContainerMacro.self,
        "SubContainerFactory": SubContainerMacro.self,
        "_InnoDISubContainerAccessor": InnoDISubContainerAccessorMacro.self,
        "AssistedFactory": AssistedFactoryMacro.self,
    ]

    /// Every companion macro that otherwise reads its enclosing container.
    private static let members = """
            @Input var seed: Int
            @Input(.assisted) var request: Int
            @Provide(.shared, factory: { (seed: Int) in seed + 1 }) var plus: Int
            @Provide(.transient, factory: { (seed: Int) in seed + 2 }) var fresh: Int
            @Multibinding([\\Self.plus, \\Self.fresh]) var all: [Int]
            @SubContainer(scope: .shared, with: [\\Self.seed]) var child: Child
            @SubContainerFactory(Assisted.self, bindings: [(child: \\Assisted.seed, parent: \\Self.seed)])
            var make: Assisted.AssistedFactory
            @AssistedFactory(Me.self, static: [\\Me.seed], assisted: [\\Me.request])
            struct AssistedFactory {}
        """

    @Test(
        "Each stacked shape reports one diagnostic and generates nothing",
        arguments: [
            "@DIContainer\n@DIContainerRole(role: ContainerRole.root)",
            "@DIContainerRole(role: ContainerRole.component)\n@DIContainer",
            "@DIContainer\n@DIContainer",
            "@DIContainerRole(role: ContainerRole.local, mainActor: true)\n@DIContainerRole(role: ContainerRole.root)",
            "@DIContainer(validateDAG: false)\n@DIContainerRole(role: ContainerRole.root, generateOwned: true)\n@InnoDI.DIContainer",
        ]
    )
    func stackedContainerMacrosReportOnce(attributes: String) {
        let source = """
            \(attributes)
            struct Me {
            \(Self.members)
            }
            """
        assertMacroExpansionDiagnosticCodes(
            source,
            expectedCodes: [messageID(.containerMultipleContainerMacros)],
            macros: Self.macros
        )

        let expanded = expandMacroSource(source, macros: Self.macros).expansion
        #expect(!expanded.contains("init("), Comment(rawValue: expanded))
        #expect(!expanded.contains("Overrides"), Comment(rawValue: expanded))
        #expect(!expanded.contains("_InnoDIProvideAccessor"), Comment(rawValue: expanded))
        #expect(!expanded.contains("_InnoDISubContainerAccessor"), Comment(rawValue: expanded))
        #expect(!expanded.contains("MeDependencies"), Comment(rawValue: expanded))
        #expect(!expanded.contains("extension Me"), Comment(rawValue: expanded))
    }

    @Test(
        "A single container macro on the same members stays valid",
        arguments: [
            "@DIContainer",
            "@DIContainerRole(role: ContainerRole.root)",
            "@DIContainerRole(role: ContainerRole.local, mainActor: true)",
        ]
    )
    func singleContainerMacroControl(attributes: String) {
        let source = """
            \(attributes)
            struct Me {
            \(Self.members)
            }
            """
        let result = expandMacroSource(source, macros: Self.macros)
        #expect(result.diagnostics.isEmpty, Comment(rawValue: "\(result.diagnostics)"))
        #expect(result.expansion.contains("struct Overrides"))
    }

    @Test("The second container attribute anchors the diagnostic and names both macros")
    func diagnosticAnchorAndMessage() {
        assertMacroExpansionInline(
            """
            @DIContainer(validateDAG: false)
            @DIContainerRole(role: ContainerRole.root)
            struct AppContainer {
                @Input var seed: Int
            }
            """,
            expandedSource: """
            struct AppContainer {
                var seed: Int
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    id: messageID(.containerMultipleContainerMacros),
                    message: "'AppContainer' declares more than one container macro (@DIContainer and @DIContainerRole). A container uses exactly one container macro: keep @DIContainer for an ordinary container, or @DIContainerRole(role: ...) for a component, a root, or main-actor isolation, and move every argument onto that attribute.",
                    line: 2,
                    column: 1,
                    fixIts: []
                )
            ],
            macros: Self.macros
        )
    }

    @Test("Two differently configured roles get no fix-it")
    func conflictingRolesHaveNoFixIt() {
        assertMacroExpansionInline(
            """
            @DIContainerRole(role: ContainerRole.local, mainActor: true)
            @DIContainerRole(role: ContainerRole.root)
            struct AppContainer {}
            """,
            expandedSource: """
            struct AppContainer {}
            """,
            diagnostics: [
                DiagnosticSpec(
                    id: messageID(.containerMultipleContainerMacros),
                    message: "'AppContainer' declares @DIContainerRole more than once. A container uses exactly one container macro: keep @DIContainer for an ordinary container, or @DIContainerRole(role: ...) for a component, a root, or main-actor isolation, and move every argument onto that attribute.",
                    line: 2,
                    column: 1,
                    fixIts: []
                )
            ],
            macros: Self.macros
        )
    }

    @Test("An identical repeated attribute is removed and the repair re-expands cleanly")
    func identicalDuplicateRepair() {
        assertRepair(
            originalSource: """
                @DIContainer
                @DIContainer
                struct AppContainer {
                    @Input var seed: Int
                }
                """,
            expandedSource: """
                struct AppContainer {
                    var seed: Int
                }
                """,
            message: "'AppContainer' declares @DIContainer more than once. A container uses exactly one container macro: keep @DIContainer for an ordinary container, or @DIContainerRole(role: ...) for a component, a root, or main-actor isolation, and move every argument onto that attribute.",
            fixIt: "Keep only @DIContainer",
            fixedSource: """
                @DIContainer
                struct AppContainer {
                    @Input var seed: Int
                }
                """
        )
    }

    @Test("A bare @DIContainer next to a role is removed and the repair re-expands cleanly")
    func bareContainerBesideRoleRepair() {
        assertRepair(
            originalSource: """
                @DIContainer
                @DIContainerRole(role: ContainerRole.root)
                struct AppContainer {
                    @Input var seed: Int
                }
                """,
            expandedSource: """
                struct AppContainer {
                    var seed: Int
                }
                """,
            message: "'AppContainer' declares more than one container macro (@DIContainer and @DIContainerRole). A container uses exactly one container macro: keep @DIContainer for an ordinary container, or @DIContainerRole(role: ...) for a component, a root, or main-actor isolation, and move every argument onto that attribute.",
            fixIt: "Keep only @DIContainerRole(role: ContainerRole.root)",
            fixedSource: """
                @DIContainerRole(role: ContainerRole.root)
                struct AppContainer {
                    @Input var seed: Int
                }
                """
        )
    }

    private func assertRepair(
        originalSource: String,
        expandedSource: String,
        message: String,
        fixIt: String,
        fixedSource: String,
        fileID: StaticString = #fileID,
        filePath: StaticString = #filePath,
        line: UInt = #line,
        column: UInt = #column
    ) {
        assertMacroExpansionInline(
            originalSource,
            expandedSource: expandedSource,
            diagnostics: [
                DiagnosticSpec(
                    id: messageID(.containerMultipleContainerMacros),
                    message: message,
                    line: 2,
                    column: 1,
                    fixIts: [FixItSpec(message: fixIt)]
                )
            ],
            macros: Self.macros,
            applyFixIts: [fixIt],
            fixedSource: fixedSource,
            fileID: fileID,
            filePath: filePath,
            line: line,
            column: column
        )

        let repaired = expandMacroSource(fixedSource, macros: Self.macros)
        #expect(
            repaired.diagnostics.isEmpty,
            "Repaired source emitted diagnostics: \(repaired.diagnostics)"
        )
    }

    private func messageID(_ code: InnoDIDiagnosticCode) -> MessageID {
        MessageID(
            domain: "InnoDI.\(code.category.rawValue)",
            id: code.rawValue
        )
    }
}
