import Foundation
import SwiftParser
import SwiftSyntax

enum TuistModuleGraphProvider {
    static func modules(
        from manifestURL: URL
    ) throws -> [WorkspaceModuleRecord] {
        let source = try String(contentsOf: manifestURL, encoding: .utf8)
        let syntax = Parser.parse(source: source)
        return modules(from: manifestURL, syntax: syntax)
    }

    static func modules(from manifestURL: URL, syntax: SourceFileSyntax) -> [WorkspaceModuleRecord] {
        let collector = TuistManifestCollector(manifestURL: manifestURL)
        collector.walk(syntax)
        return collector.modules
    }

    /// Targets whose `sources:` argument is a string literal or an array of
    /// string literals. A target that omits `sources:`, or spells any element
    /// another way (`.glob(_:excluding:)`, a helper, a variable), is left
    /// out: its files cannot be told apart from its excluded paths.
    static func explicitSourceTargets(
        from manifestURL: URL,
        syntax: SourceFileSyntax
    ) -> [TuistExplicitSourceTarget] {
        let collector = TuistManifestCollector(manifestURL: manifestURL)
        collector.walk(syntax)
        return collector.explicitSourceTargets
    }
}

/// A Tuist target with a literal source list; see
/// `TuistModuleGraphProvider.explicitSourceTargets(from:syntax:)`.
struct TuistExplicitSourceTarget: Equatable, Sendable {
    /// Same form as the hierarchy module graph's Tuist module IDs.
    let moduleID: String
    let name: String
    /// `productName:` when it is a string literal, otherwise `name`.
    let productName: String
    /// The literal globs, relative to `manifestDirectoryURL`.
    let sourceGlobs: [String]
    let manifestDirectoryURL: URL
}

private final class TuistManifestCollector: SyntaxVisitor {
    private let manifestDirectoryURL: URL
    private let manifestPath: String
    private(set) var modules: [WorkspaceModuleRecord] = []
    private(set) var explicitSourceTargets: [TuistExplicitSourceTarget] = []

    init(manifestURL: URL) {
        manifestDirectoryURL = manifestURL.deletingLastPathComponent()
        manifestPath = NSString(
            string: manifestURL.path(percentEncoded: false)
        ).standardizingPath
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(
        _ node: FunctionCallExprSyntax
    ) -> SyntaxVisitorContinueKind {
        guard isTuistTargetCall(node) else {
            return .visitChildren
        }
        guard let name = labeledStringArgument(
            "name",
            in: node.arguments
        ) else {
            return .visitChildren
        }

        let sources = parseStringArray(
            from: labeledExpression("sources", in: node.arguments)
        )
        let dependencies = parseTuistDependencyRefs(
            from: labeledExpression("dependencies", in: node.arguments),
            manifestDirectoryURL: manifestDirectoryURL,
            manifestPath: manifestPath
        )
        let sourcePatterns = (sources.isEmpty ? ["Sources/**"] : sources)
            .map {
                normalizeGlobPath($0, baseURL: manifestDirectoryURL)
            }

        let moduleID = workspaceModuleID(
            buildSystem: "tuist",
            manifestPath: manifestPath,
            targetName: name
        )
        if let literalSources = literalSourceGlobs(
            labeledExpression("sources", in: node.arguments)
        ) {
            explicitSourceTargets.append(
                TuistExplicitSourceTarget(
                    moduleID: moduleID,
                    name: name,
                    productName: labeledStringArgument(
                        "productName",
                        in: node.arguments
                    ) ?? name,
                    sourceGlobs: literalSources,
                    manifestDirectoryURL: manifestDirectoryURL
                )
            )
        }
        modules.append(
            WorkspaceModuleRecord(
                moduleID: moduleID,
                name: name,
                manifestPath: manifestPath,
                packageDisplayName: nil,
                packageIdentity: nil,
                sourcePatterns: sourcePatterns,
                dependencyRefs: dependencies,
                swiftPMPackageDependencies: [],
                buildSystem: "tuist"
            )
        )
        return .skipChildren
    }
}

/// `"Sources/**"` or `["A/**", "B/**"]`; `nil` for anything else.
private func literalSourceGlobs(_ expression: ExprSyntax?) -> [String]? {
    guard let expression else {
        return nil
    }
    if let literal = plainStringLiteral(expression) {
        return [literal]
    }
    guard let array = expression.as(ArrayExprSyntax.self),
          !array.elements.isEmpty else {
        return nil
    }
    var globs: [String] = []
    for element in array.elements {
        guard let literal = plainStringLiteral(element.expression) else {
            return nil
        }
        globs.append(literal)
    }
    return globs
}

private func plainStringLiteral(_ expression: ExprSyntax) -> String? {
    guard let literal = expression.as(StringLiteralExprSyntax.self),
          literal.segments.count == 1,
          let segment = literal.segments.first?.as(StringSegmentSyntax.self)
    else {
        return nil
    }
    return segment.content.text
}

private func parseTuistDependencyRefs(
    from expression: ExprSyntax?,
    manifestDirectoryURL: URL,
    manifestPath: String
) -> [WorkspaceModuleDependencyRef] {
    guard let arrayExpr = expression?.as(ArrayExprSyntax.self) else {
        return []
    }

    return arrayExpr.elements.compactMap { element in
        guard let call = element.expression.as(
            FunctionCallExprSyntax.self
        ) else {
            return nil
        }

        let calledName: String?
        if let memberAccess = call.calledExpression.as(
            MemberAccessExprSyntax.self
        ) {
            calledName = memberAccess.declName.baseName.text
        } else if let declReference = call.calledExpression.as(
            DeclReferenceExprSyntax.self
        ) {
            calledName = declReference.baseName.text
        } else {
            calledName = nil
        }

        switch calledName {
        case "target":
            guard let targetName = labeledStringArgument(
                "name",
                in: call.arguments
            ) else {
                return nil
            }
            return WorkspaceModuleDependencyRef(
                kind: .localTarget,
                targetName: targetName,
                packageReference: nil,
                manifestPath: manifestPath
            )

        case "project":
            guard let targetName = labeledStringArgument(
                "target",
                in: call.arguments
            ) ?? labeledStringArgument("name", in: call.arguments),
                  let projectPath = labeledStringArgument(
                    "path",
                    in: call.arguments
                  ) else {
                return nil
            }
            let resolvedManifestPath = NSString(
                string: manifestDirectoryURL
                    .appendingPathComponent(projectPath)
                    .appendingPathComponent("Project.swift")
                    .path(percentEncoded: false)
            ).standardizingPath
            return WorkspaceModuleDependencyRef(
                kind: .tuistProject,
                targetName: targetName,
                packageReference: nil,
                manifestPath: resolvedManifestPath
            )

        default:
            return nil
        }
    }
}

private func isTuistTargetCall(_ node: FunctionCallExprSyntax) -> Bool {
    if let memberAccess = node.calledExpression.as(
        MemberAccessExprSyntax.self
    ),
       memberAccess.declName.baseName.text == "target" {
        return true
    }
    if let declReference = node.calledExpression.as(
        DeclReferenceExprSyntax.self
    ),
       declReference.baseName.text == "Target" {
        return true
    }
    return false
}
