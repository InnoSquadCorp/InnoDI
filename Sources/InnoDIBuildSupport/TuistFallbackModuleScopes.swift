import Foundation
import InnoDIWorkspaceAnalysis
import SwiftSyntax

/// Module information for the Xcode plugin's Tuist fallback snapshot.
///
/// In a Tuist workspace the Xcode plugin API does not expose the
/// cross-project target graph, so the plugin validates one primary target
/// that holds every production source of the workspace, plus the
/// workspace's `Project.swift` manifests. This step reads those manifests,
/// records which Tuist module declares each source, and removes the
/// manifests from the analyzed sources again, so validators see the same
/// production sources as before. Graph analysis uses the recorded modules
/// to keep same-named containers of different modules apart.
///
/// A source gets a module only when exactly one target whose `sources:` is a
/// list of string literals matches it (see
/// `TuistModuleGraphProvider.explicitSourceTargets`). Nothing is inferred
/// from directory names; an unmatched or doubly matched source keeps the
/// previous whole-workspace behavior.
package enum TuistFallbackModuleScopes {
    package static func assign(
        to snapshot: WorkspaceSourceSnapshot,
        fileManager: FileManager = .default
    ) -> WorkspaceSourceSnapshot {
        guard let manifest = snapshot.analysisManifest,
              isTuistFallback(manifest, fileManager: fileManager),
              let target = manifest.targets.first else {
            return snapshot
        }

        let projectManifests = snapshot.files.filter(isProjectManifest)
        guard !projectManifests.isEmpty else {
            return snapshot
        }
        let explicitTargets = projectManifests
            .filter { importsProjectDescription($0.syntax) }
            .flatMap {
                TuistModuleGraphProvider.explicitSourceTargets(
                    from: $0.fileURL,
                    syntax: $0.syntax
                )
            }
            .map { target in
                (
                    target: target,
                    globs: target.sourceGlobs.compactMap {
                        tuistGlob($0, relativeTo: target.manifestDirectoryURL)
                    }
                )
            }

        let files = snapshot.files
            .filter { !isProjectManifest($0) }
            .map { file in
                file.withModuleScope(
                    moduleScope(for: file, targets: explicitTargets)
                )
            }
        let strippedTarget = WorkspaceAnalysisTarget(
            id: target.id,
            packageIdentity: target.packageIdentity,
            packageDisplayName: target.packageDisplayName,
            packageDirectory: target.packageDirectory,
            targetName: target.targetName,
            moduleName: target.moduleName,
            kind: target.kind,
            role: target.role,
            sources: target.sources.filter {
                URL(fileURLWithPath: $0.filePath).lastPathComponent
                    != projectManifestName
            },
            dependencies: target.dependencies
        )
        let strippedManifest = WorkspaceAnalysisManifest(
            schemaVersion: manifest.schemaVersion,
            buildSystem: manifest.buildSystem,
            analysisScope: manifest.analysisScope,
            rootPackageIdentity: manifest.rootPackageIdentity,
            rootPackageDirectory: manifest.rootPackageDirectory,
            primaryTargetID: manifest.primaryTargetID,
            targets: [strippedTarget]
        )
        return WorkspaceSourceSnapshot(
            rootPath: snapshot.rootPath,
            rootURL: snapshot.rootURL,
            files: files,
            primaryTargetID: snapshot.primaryTargetID,
            analysisManifest: strippedManifest,
            analysisTargetIndex: WorkspaceAnalysisTargetIndex(
                targets: strippedManifest.targets
            ),
            externalSourceLinks: snapshot.externalSourceLinks,
            danglingSourceLinks: snapshot.danglingSourceLinks
        )
    }

    /// The plugin's own test: an Xcode manifest of one target without
    /// dependencies, rooted where `Workspace.swift` and `Tuist.swift` live.
    private static func isTuistFallback(
        _ manifest: WorkspaceAnalysisManifest,
        fileManager: FileManager
    ) -> Bool {
        guard manifest.buildSystem == WorkspaceAnalysisManifest.xcodeBuildSystem,
              manifest.targets.count == 1,
              manifest.targets[0].dependencies.isEmpty else {
            return false
        }
        let root = URL(
            fileURLWithPath: manifest.rootPackageDirectory,
            isDirectory: true
        )
        return ["Workspace.swift", "Tuist.swift"].allSatisfy {
            fileManager.fileExists(
                atPath: root.appendingPathComponent($0)
                    .path(percentEncoded: false)
            )
        }
    }

    private static func moduleScope(
        for file: WorkspaceSourceFile,
        targets: [(target: TuistExplicitSourceTarget, globs: [Regex<AnyRegexOutput>])]
    ) -> WorkspaceSourceModuleScope? {
        let filePath = lexicallyNormalizedPath(
            file.fileURL.path(percentEncoded: false)
        )
        let matches = targets.filter { candidate in
            candidate.globs.contains { (try? $0.wholeMatch(in: filePath)) != nil }
        }
        guard matches.count == 1, let match = matches.first?.target else {
            return nil
        }
        return WorkspaceSourceModuleScope(
            id: match.moduleID,
            moduleName: swiftModuleName(forProductName: match.productName)
        )
    }
}

private let projectManifestName = "Project.swift"

/// A Tuist source glob, resolved against its manifest's directory, as an
/// anchored expression: `**/` matches zero or more directories, `**` any
/// path, `*` one path component's characters, `?` one character. A path without `*` that does
/// not name a `.swift` file is a directory and matches everything below it,
/// as in the hierarchy module graph. Paths are compared as the manifest
/// spells them, without resolving `/private` or symbolic links, because the
/// sources and the `Project.swift` files share that spelling. Brace and
/// bracket patterns are not interpreted: such a glob matches nothing, so its
/// files keep no module.
private func tuistGlob(
    _ glob: String,
    relativeTo manifestDirectoryURL: URL
) -> Regex<AnyRegexOutput>? {
    guard !glob.contains("{"), !glob.contains("[") else {
        return nil
    }
    var relative = glob
    if !relative.contains("*"), !relative.hasSuffix(".swift") {
        relative += relative.hasSuffix("/") ? "**" : "/**"
    }
    let absolute = lexicallyNormalizedPath(
        manifestDirectoryURL.path(percentEncoded: false) + "/" + relative
    )
    let pattern = "^"
        + NSRegularExpression.escapedPattern(for: absolute)
            .replacingOccurrences(of: "\\*\\*\\/", with: "(?:.*/)?")
            .replacingOccurrences(of: "\\*\\*", with: ".*")
            .replacingOccurrences(of: "\\*", with: "[^/]*")
            .replacingOccurrences(of: "\\?", with: "[^/]")
        + "$"
    return try? Regex(pattern)
}

private func isProjectManifest(_ file: WorkspaceSourceFile) -> Bool {
    file.fileURL.lastPathComponent == projectManifestName
}

private func importsProjectDescription(_ syntax: SourceFileSyntax) -> Bool {
    syntax.statements.contains { statement in
        statement.item.as(ImportDeclSyntax.self)?.path.first?.name.text
            == "ProjectDescription"
    }
}

/// Resolves `.` and `..` without consulting the file system, which would
/// drop `/private` from an existing source but not from a glob.
private func lexicallyNormalizedPath(_ path: String) -> String {
    var components: [Substring] = []
    for component in path.split(separator: "/", omittingEmptySubsequences: true) {
        switch component {
        case ".":
            continue
        case "..":
            _ = components.popLast()
        default:
            components.append(component)
        }
    }
    return "/" + components.joined(separator: "/")
}

/// Xcode's module name for a product name, as the plugin derives it:
/// every character that is not a letter, digit or underscore becomes `_`,
/// and a leading digit gains a `_` prefix.
private func swiftModuleName(forProductName productName: String) -> String {
    var moduleName = productName.unicodeScalars.map { scalar -> String in
        CharacterSet.alphanumerics.contains(scalar) || scalar == "_"
            ? String(scalar)
            : "_"
    }
    .joined()
    if moduleName.isEmpty {
        moduleName = "_"
    }
    if let first = moduleName.unicodeScalars.first,
       CharacterSet.decimalDigits.contains(first) {
        moduleName.insert("_", at: moduleName.startIndex)
    }
    return moduleName
}
