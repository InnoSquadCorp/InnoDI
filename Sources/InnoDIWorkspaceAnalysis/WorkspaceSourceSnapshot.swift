import Dispatch
import Foundation
import SwiftParser
import SwiftSyntax

package let workspaceSourceSkipTokens = [
    "/.build/",
    "/Derived/",
    // Xcode's derived-data and package-checkout directories when a project
    // keeps them inside the repository (`-derivedDataPath`,
    // `-clonedSourcePackagesDirPath`). Their checkouts include dependency
    // sources, InnoDI's own examples among them.
    "/DerivedData/",
    "/SourcePackages/",
    "/Tuist/Dependencies/",
    "/.tuist/",
    "/.git/",
    "/Pods/",
    "/Carthage/",
    "/.swiftpm/"
]

// Xcode bundle names include project-specific prefixes, such as Sample.xcodeproj.
private let workspaceSourceSkippedPathComponentSuffixes = [
    ".xcodeproj",
    ".xcworkspace"
]

/// The Swift module that declares a source when the snapshot's target holds
/// the sources of several modules: the Tuist fallback, where the Xcode plugin
/// validates every production source of the workspace as one target.
/// `Project.swift` supplies it; a source it does not assign has none.
package struct WorkspaceSourceModuleScope: Hashable, Sendable {
    /// Unique per declaring target across the workspace.
    package let id: String
    /// The Swift module name a qualified reference or an `import` spells.
    package let moduleName: String

    package init(id: String, moduleName: String) {
        self.id = id
        self.moduleName = moduleName
    }
}

package struct WorkspaceSourceFile {
    package let relativePath: String
    package let fileURL: URL
    package let syntax: SourceFileSyntax
    package let targetID: WorkspaceTargetID?
    package let origin: WorkspaceAnalysisSourceOrigin?
    package let moduleScope: WorkspaceSourceModuleScope?

    package var filePath: String {
        fileURL.path(percentEncoded: false)
    }

    /// Stable target-qualified identity for manifest-backed analysis.
    ///
    /// Root-path callers retain their historical relative-path identity.
    package var sourceIdentity: String {
        guard let targetID else {
            return relativePath
        }
        return "\(targetID.rawValue)::\(relativePath)"
    }

    package init(
        relativePath: String,
        fileURL: URL,
        syntax: SourceFileSyntax,
        targetID: WorkspaceTargetID? = nil,
        origin: WorkspaceAnalysisSourceOrigin? = nil,
        moduleScope: WorkspaceSourceModuleScope? = nil
    ) {
        self.relativePath = relativePath
        self.fileURL = fileURL
        self.syntax = syntax
        self.targetID = targetID
        self.origin = origin
        self.moduleScope = moduleScope
    }

    package func withModuleScope(
        _ moduleScope: WorkspaceSourceModuleScope?
    ) -> Self {
        Self(
            relativePath: relativePath,
            fileURL: fileURL,
            syntax: syntax,
            targetID: targetID,
            origin: origin,
            moduleScope: moduleScope
        )
    }
}

/// A Swift source symbolic link under a workspace root whose destination
/// lies outside that root. Root-path discovery does not analyze the
/// destination; callers report the omission instead of dropping it silently.
package struct WorkspaceExternalSourceLink: Equatable, Sendable {
    /// Location of the link itself, relative to the workspace root.
    package let relativePath: String
    /// Fully resolved destination path.
    package let destinationPath: String

    package init(relativePath: String, destinationPath: String) {
        self.relativePath = relativePath
        self.destinationPath = destinationPath
    }

    /// One-line stderr warning shared by the root-path command-line tools.
    package var warningMessage: String {
        "warning: skipped '\(relativePath)': the symbolic link resolves "
            + "outside the workspace root to '\(destinationPath)', so its "
            + "declarations are not analyzed."
    }
}

/// A Swift source symbolic link under a workspace root whose destination does
/// not exist. Root-path discovery does not load it and reports it the same way
/// as an external link, whatever the root's spelling: Foundation resolves a
/// missing path under `/private` differently from any other path, so the link
/// is classified before its destination is resolved.
package struct WorkspaceDanglingSourceLink: Equatable, Sendable {
    /// Location of the link itself, relative to the workspace root.
    package let relativePath: String
    /// The link's destination, made absolute against the link's directory.
    package let destinationPath: String

    package init(relativePath: String, destinationPath: String) {
        self.relativePath = relativePath
        self.destinationPath = destinationPath
    }

    /// One-line stderr warning shared by the root-path command-line tools.
    package var warningMessage: String {
        "warning: skipped '\(relativePath)': the symbolic link's destination "
            + "'\(destinationPath)' does not exist, so it is not analyzed."
    }
}

/// Root-path discovery result.
package struct WorkspaceSourceDiscovery: Equatable, Sendable {
    /// Sorted, unique root-relative paths of the analyzed sources. A file
    /// reached through a symbolic link inside the root appears once, at its
    /// resolved path.
    package let relativePaths: [String]
    /// Swift source links whose destinations lie outside the root, sorted by
    /// link location.
    package let externalSourceLinks: [WorkspaceExternalSourceLink]
    /// Swift source links whose destinations do not exist, sorted by link
    /// location.
    package let danglingSourceLinks: [WorkspaceDanglingSourceLink]
}

package struct WorkspaceSourceSnapshot {
    package let rootPath: String
    package let rootURL: URL
    package let files: [WorkspaceSourceFile]
    /// Root-path discovery only: Swift source links that resolve outside the
    /// root and were therefore not loaded. Always empty for manifest-backed
    /// and captured-source snapshots.
    package let externalSourceLinks: [WorkspaceExternalSourceLink]
    /// Root-path discovery only: Swift source links whose destinations do not
    /// exist. Always empty for manifest-backed and captured-source snapshots.
    package let danglingSourceLinks: [WorkspaceDanglingSourceLink]
    package let primaryTargetID: WorkspaceTargetID?
    /// Authoritative target topology for manifest-backed analysis.
    ///
    /// Root-path callers intentionally keep this `nil` so their historical
    /// workspace-wide resolution behavior remains unchanged.
    package let analysisManifest: WorkspaceAnalysisManifest?
    package let analysisTargetIndex: WorkspaceAnalysisTargetIndex?

    private let filesBySourceIdentity: [String: WorkspaceSourceFile]
    private let filesByRelativePath: [String: WorkspaceSourceFile]

    package init(
        rootPath: String,
        rootURL: URL,
        files: [WorkspaceSourceFile],
        primaryTargetID: WorkspaceTargetID? = nil,
        analysisManifest: WorkspaceAnalysisManifest? = nil,
        analysisTargetIndex: WorkspaceAnalysisTargetIndex? = nil,
        externalSourceLinks: [WorkspaceExternalSourceLink] = [],
        danglingSourceLinks: [WorkspaceDanglingSourceLink] = []
    ) {
        self.rootPath = rootPath
        self.rootURL = rootURL
        self.files = files
        self.externalSourceLinks = externalSourceLinks
        self.danglingSourceLinks = danglingSourceLinks
        self.primaryTargetID = primaryTargetID
        self.analysisManifest = analysisManifest
        self.analysisTargetIndex = analysisTargetIndex
        self.filesBySourceIdentity = Dictionary(
            grouping: files,
            by: \.sourceIdentity
        ).compactMapValues { matches in
            matches.count == 1 ? matches[0] : nil
        }
        self.filesByRelativePath = Dictionary(grouping: files, by: \.relativePath)
            .compactMapValues { matches in
                matches.count == 1 ? matches[0] : nil
            }
    }

    /// Returns a source only when its logical path is unambiguous.
    ///
    /// Manifest-backed snapshots can contain the same package-relative path
    /// in multiple targets, so callers that need exact lookup should use
    /// `sourceFile(sourceIdentity:)`.
    package func sourceFile(relativePath: String) -> WorkspaceSourceFile? {
        filesByRelativePath[relativePath]
    }

    package func sourceFile(
        sourceIdentity: String
    ) -> WorkspaceSourceFile? {
        filesBySourceIdentity[sourceIdentity]
    }

    /// The stderr warnings for every Swift source link root-path discovery
    /// skipped, external or dangling, ordered by link location. Callers
    /// print them and leave stdout and the exit code unchanged.
    package var skippedSourceLinkWarnings: [String] {
        (
            externalSourceLinks.map { ($0.relativePath, $0.warningMessage) }
                + danglingSourceLinks.map { ($0.relativePath, $0.warningMessage) }
        )
        .sorted { $0.0 < $1.0 }
        .map(\.1)
    }
}

package enum WorkspaceSourceSnapshotError: LocalizedError {
    case missingRoot(rootPath: String, rootURL: URL)
    case rootIsNotDirectory(rootPath: String, rootURL: URL)
    case unreadableRoot(rootPath: String, rootURL: URL)
    case failedToCreateEnumerator(rootPath: String, rootURL: URL)
    case enumerationFailed(rootPath: String, rootURL: URL, underlying: Error)
    case inconsistentCapturedSources

    package var errorDescription: String? {
        switch self {
        case .missingRoot(let rootPath, let rootURL):
            return "Workspace root does not exist: '\(rootPath)' (\(rootURL.path(percentEncoded: false)))."
        case .rootIsNotDirectory(let rootPath, let rootURL):
            return "Workspace root is not a directory: '\(rootPath)' (\(rootURL.path(percentEncoded: false)))."
        case .unreadableRoot(let rootPath, let rootURL):
            return "Workspace root is not readable: '\(rootPath)' (\(rootURL.path(percentEncoded: false)))."
        case .failedToCreateEnumerator(let rootPath, let rootURL):
            return "Failed to enumerate workspace root: '\(rootPath)' (\(rootURL.path(percentEncoded: false)))."
        case .enumerationFailed(let rootPath, let rootURL, let underlying):
            return "Failed to enumerate workspace source path '\(rootURL.path(percentEncoded: false))' under root '\(rootPath)': \(underlying)."
        case .inconsistentCapturedSources:
            return "Captured validation sources do not match the declared source set; retry the build."
        }
    }
}

/// Decodes the signature collector's retained bytes without reopening a live
/// path. The nil form preserves ordinary, non-coordinator snapshot loading.
private func snapshotSourceText(fileURL: URL, capturedBytes: Data?) throws -> String {
    guard let capturedBytes else {
        return try String(contentsOf: fileURL, encoding: .utf8)
    }
    guard let text = String(data: capturedBytes, encoding: .utf8) else {
        throw CocoaError(.fileReadInapplicableStringEncoding, userInfo: [NSFilePathErrorKey: fileURL.path])
    }
    return text
}

package func loadWorkspaceSourceSnapshot(
    rootPath: String,
    onFileReadError: ((String, URL, Error) -> Void)? = nil,
    reusingParsedSources: [String: SourceFileSyntax] = [:],
    capturedSourceBytes: [String: Data]? = nil
) throws -> WorkspaceSourceSnapshot {
    let rootURL = try validatedWorkspaceRootURL(rootPath: rootPath)
    let sourceFiles: [String]
    let externalSourceLinks: [WorkspaceExternalSourceLink]
    let danglingSourceLinks: [WorkspaceDanglingSourceLink]
    if let capturedSourceBytes {
        guard Set(capturedSourceBytes.keys).isDisjoint(with: reusingParsedSources.keys) else {
            throw WorkspaceSourceSnapshotError.inconsistentCapturedSources
        }
        sourceFiles = (Array(capturedSourceBytes.keys) + Array(reusingParsedSources.keys)).sorted()
        externalSourceLinks = []
        danglingSourceLinks = []
    } else {
        let discovery = try discoverWorkspaceSources(rootPath: rootPath)
        sourceFiles = discovery.relativePaths
        externalSourceLinks = discovery.externalSourceLinks
        danglingSourceLinks = discovery.danglingSourceLinks
    }

    // Trees the signature collector already parsed (keyed by the same
    // workspace-relative path) are assembled serially; only the remainder
    // pays read + parse, in parallel.
    var slots = [WorkspaceSourceFile?](repeating: nil, count: sourceFiles.count)
    var pendingIndices: [Int] = []
    for (index, relativePath) in sourceFiles.enumerated() {
        if let syntax = reusingParsedSources[relativePath] {
            slots[index] = WorkspaceSourceFile(
                relativePath: relativePath,
                fileURL: rootURL.appendingPathComponent(relativePath),
                syntax: syntax
            )
        } else {
            pendingIndices.append(index)
        }
    }

    let frozenPendingIndices = pendingIndices
    let outcomes = try loadWorkspaceSourcesInParallel(count: frozenPendingIndices.count) { pendingIndex in
        let relativePath = sourceFiles[frozenPendingIndices[pendingIndex]]
        let fileURL = rootURL.appendingPathComponent(relativePath)
        do {
            let source = try snapshotSourceText(
                fileURL: fileURL, capturedBytes: capturedSourceBytes?[relativePath]
            )
            return .parsed(
                WorkspaceSourceFile(
                    relativePath: relativePath,
                    fileURL: fileURL,
                    syntax: Parser.parse(source: source)
                )
            )
        } catch {
            return .readFailed(error)
        }
    }

    // Read-error callbacks replay serially in discovery order so callers
    // never observe them from a concurrent context.
    var failedIndices: Set<Int> = []
    for (pendingIndex, outcome) in outcomes.enumerated() {
        let index = pendingIndices[pendingIndex]
        switch outcome {
        case .parsed(let file):
            slots[index] = file
        case .readFailed(let error):
            guard let onFileReadError else {
                throw error
            }
            failedIndices.insert(index)
            let relativePath = sourceFiles[index]
            onFileReadError(relativePath, rootURL.appendingPathComponent(relativePath), error)
        }
    }

    var files: [WorkspaceSourceFile] = []
    files.reserveCapacity(sourceFiles.count)
    for (index, slot) in slots.enumerated() {
        if let slot {
            files.append(slot)
        } else if !failedIndices.contains(index) {
            throw WorkspaceParallelSourceLoadError()
        }
    }

    return WorkspaceSourceSnapshot(
        rootPath: rootPath,
        rootURL: rootURL,
        files: files,
        externalSourceLinks: externalSourceLinks,
        danglingSourceLinks: danglingSourceLinks
    )
}

/// Loads exactly the sources SwiftPM declared visible to one primary target.
///
/// Unlike root-path discovery, this mode never skips unreadable files and
/// never broadens the scope when the manifest is incomplete or malformed.
package func loadWorkspaceSourceSnapshot(
    manifest: WorkspaceAnalysisManifest
) throws -> WorkspaceSourceSnapshot {
    try loadWorkspaceSourceSnapshot(
        validated: ValidatedWorkspaceAnalysisManifest(validating: manifest)
    )
}

/// `ValidatedWorkspaceAnalysisManifest` overload used by callers that already
/// proved the manifest contract, so the per-source availability stats in
/// `validated()` are not repeated per pipeline stage.
///
/// `reusingParsedSources` carries trees an earlier pipeline stage (signature
/// collection) already parsed, keyed by target-qualified source identity.
/// Matching sources skip both the file read and the parse, which also means
/// the live run validates exactly the content the signature was computed
/// from.
package func loadWorkspaceSourceSnapshot(
    validated: ValidatedWorkspaceAnalysisManifest,
    reusingParsedSources: [String: SourceFileSyntax] = [:],
    capturedSourceBytes: [String: Data]? = nil
) throws -> WorkspaceSourceSnapshot {
    let manifest = validated.manifest
    let rootURL = URL(fileURLWithPath: manifest.rootPackageDirectory)
        .resolvingSymlinksInPath()
        .standardizedFileURL
    let jobs = manifest.targets.flatMap { target in
        target.sources.map { source in (targetID: target.id, source: source) }
    }
    if let capturedSourceBytes {
        let parsed = Set(reusingParsedSources.keys)
        let captured = Set(capturedSourceBytes.keys)
        let declared = Set(jobs.map { $0.source.identity(in: $0.targetID) })
        guard parsed.isDisjoint(with: captured), parsed.union(captured) == declared else {
            throw WorkspaceSourceSnapshotError.inconsistentCapturedSources
        }
    }

    var slots = [WorkspaceSourceFile?](repeating: nil, count: jobs.count)
    var pendingIndices: [Int] = []
    for (index, job) in jobs.enumerated() {
        let identity = job.source.identity(in: job.targetID)
        if let syntax = reusingParsedSources[identity] {
            slots[index] = WorkspaceSourceFile(
                relativePath: job.source.logicalPath,
                fileURL: URL(fileURLWithPath: job.source.filePath),
                syntax: syntax,
                targetID: job.targetID,
                origin: job.source.origin
            )
        } else {
            pendingIndices.append(index)
        }
    }

    let frozenPendingIndices = pendingIndices
    let outcomes = try loadWorkspaceSourcesInParallel(count: frozenPendingIndices.count) { pendingIndex in
        let job = jobs[frozenPendingIndices[pendingIndex]]
        let fileURL = URL(fileURLWithPath: job.source.filePath)
        do {
            let contents = try snapshotSourceText(
                fileURL: fileURL,
                capturedBytes: capturedSourceBytes?[job.source.identity(in: job.targetID)]
            )
            return .parsed(
                WorkspaceSourceFile(
                    relativePath: job.source.logicalPath,
                    fileURL: fileURL,
                    syntax: Parser.parse(source: contents),
                    targetID: job.targetID,
                    origin: job.source.origin
                )
            )
        } catch {
            return .readFailed(error)
        }
    }

    for (pendingIndex, outcome) in outcomes.enumerated() {
        switch outcome {
        case .parsed(let file):
            slots[pendingIndices[pendingIndex]] = file
        case .readFailed(let error):
            throw error
        }
    }

    var files: [WorkspaceSourceFile] = []
    files.reserveCapacity(jobs.count)
    for slot in slots {
        guard let slot else {
            throw WorkspaceParallelSourceLoadError()
        }
        files.append(slot)
    }

    return WorkspaceSourceSnapshot(
        rootPath: manifest.rootPackageDirectory,
        rootURL: rootURL,
        files: files,
        primaryTargetID: manifest.primaryTargetID,
        analysisManifest: manifest,
        analysisTargetIndex: validated.targetIndex
    )
}

private enum WorkspaceSourceLoadOutcome {
    case parsed(WorkspaceSourceFile)
    case readFailed(Error)
}

private struct WorkspaceParallelSourceLoadError: LocalizedError {
    var errorDescription: String? {
        "Parallel workspace source loading finished without an outcome for every file; " +
        "this is an InnoDI internal inconsistency — please file a bug."
    }
}

/// Lock-isolated result storage shared by `concurrentPerform` workers.
///
/// `@unchecked Sendable` is intentionally confined to this one synchronization
/// boundary: every read and write of `slots` holds `lock`, and the array is
/// returned only after `concurrentPerform` has joined every worker. No caller
/// receives the mutable storage itself.
private final class WorkspaceSourceOutcomeBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var slots: [WorkspaceSourceLoadOutcome?]

    init(count: Int) {
        slots = [WorkspaceSourceLoadOutcome?](repeating: nil, count: count)
    }

    func store(_ outcome: WorkspaceSourceLoadOutcome, at index: Int) {
        lock.withLock {
            slots[index] = outcome
        }
    }

    func outcomes() throws -> [WorkspaceSourceLoadOutcome] {
        try lock.withLock {
            let outcomes = slots.compactMap { $0 }
            guard outcomes.count == slots.count else {
                throw WorkspaceParallelSourceLoadError()
            }
            return outcomes
        }
    }
}

/// Runs `load` for every index concurrently and returns outcomes in input
/// order.
///
/// Reading and parsing workspace sources is per-file independent and
/// CPU-bound, so cold snapshot loads scale with core count instead of running
/// serially. Determinism is preserved because callers consume outcomes by
/// input index: the surfaced error is always the first failing input, exactly
/// as the previous serial loop reported it.
private func loadWorkspaceSourcesInParallel(
    count: Int,
    load: @Sendable (Int) -> WorkspaceSourceLoadOutcome
) throws -> [WorkspaceSourceLoadOutcome] {
    guard count > 0 else {
        return []
    }

    let buffer = WorkspaceSourceOutcomeBuffer(count: count)
    DispatchQueue.concurrentPerform(iterations: count) { index in
        buffer.store(load(index), at: index)
    }
    return try buffer.outcomes()
}

/// Discovers Swift source files that participate in workspace-wide validation.
///
/// The returned paths are relative to `rootPath`, unique, and sorted so
/// callers can build deterministic signatures or diagnostics independent of
/// filesystem enumeration order.
package func discoverWorkspaceSourceFiles(rootPath: String) throws -> [String] {
    try discoverWorkspaceSources(rootPath: rootPath).relativePaths
}

/// Discovers workspace sources and the Swift source links it cannot analyze.
///
/// Every item is resolved through symbolic links before it is classified, so
/// a file linked from another directory inside the root is analyzed once, at
/// its real path. A `.swift` link whose existing destination lies outside the
/// root is not analyzed and is returned in `externalSourceLinks`; a `.swift`
/// link whose destination does not exist is not analyzed and is returned in
/// `danglingSourceLinks`, under every root.
package func discoverWorkspaceSources(rootPath: String) throws -> WorkspaceSourceDiscovery {
    let fileManager = FileManager.default
    let rootURL = try validatedWorkspaceRootURL(rootPath: rootPath)
    let rootPrefix = rootURL.path(percentEncoded: false).hasSuffix("/")
        ? rootURL.path(percentEncoded: false)
        : rootURL.path(percentEncoded: false) + "/"
    var enumerationError: WorkspaceSourceSnapshotError?

    guard let enumerator = fileManager.enumerator(
        at: rootURL,
        includingPropertiesForKeys: [.isSymbolicLinkKey],
        options: [],
        errorHandler: { url, error in
            enumerationError = .enumerationFailed(rootPath: rootPath, rootURL: url, underlying: error)
            return false
        }
    ) else {
        throw WorkspaceSourceSnapshotError.failedToCreateEnumerator(rootPath: rootPath, rootURL: rootURL)
    }

    var sourceFiles: Set<String> = []
    var externalSourceLinks: [WorkspaceExternalSourceLink] = []
    var danglingSourceLinks: [WorkspaceDanglingSourceLink] = []

    while let itemURL = enumerator.nextObject() as? URL {
        if let enumerationError {
            throw enumerationError
        }

        // Classify a link whose destination is missing before resolving it.
        // Foundation strips a `/private` prefix only from paths that exist,
        // so resolving first would skip the link silently under `/tmp` and
        // try to read it under any other root.
        if let missingDestination = danglingLinkDestination(
            itemURL: itemURL,
            fileManager: fileManager
        ) {
            if let link = danglingWorkspaceSourceLink(
                itemURL: itemURL,
                destinationPath: missingDestination,
                rootPrefix: rootPrefix
            ) {
                danglingSourceLinks.append(link)
            }
            continue
        }

        let itemPath = itemURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path(percentEncoded: false)
        guard itemPath.hasPrefix(rootPrefix) else {
            if let link = externalWorkspaceSourceLink(
                itemURL: itemURL,
                resolvedPath: itemPath,
                rootPrefix: rootPrefix,
                fileManager: fileManager
            ) {
                externalSourceLinks.append(link)
            }
            continue
        }
        let relativePath = String(itemPath.dropFirst(rootPrefix.count))

        if workspacePathShouldPruneDescendants(relativePath) {
            var isDirectory = ObjCBool(false)
            if fileManager.fileExists(
                atPath: itemURL.path(percentEncoded: false),
                isDirectory: &isDirectory
            ), isDirectory.boolValue {
                enumerator.skipDescendants()
            }
            continue
        }
        guard relativePath.hasSuffix(".swift") else { continue }
        // A file enumerated directly and again through an in-root link
        // resolves to the same path; keep one entry so every consumer keyed by
        // path sees each file once.
        sourceFiles.insert(relativePath)
    }

    if let enumerationError {
        throw enumerationError
    }

    return WorkspaceSourceDiscovery(
        relativePaths: sourceFiles.sorted(),
        externalSourceLinks: externalSourceLinks.sorted {
            $0.relativePath < $1.relativePath
        },
        danglingSourceLinks: danglingSourceLinks.sorted {
            $0.relativePath < $1.relativePath
        }
    )
}

/// Returns the absolute destination of a symbolic link whose destination does
/// not exist, or `nil` for anything else (a regular item, or a link that
/// resolves, inside or outside the root).
private func danglingLinkDestination(
    itemURL: URL,
    fileManager: FileManager
) -> String? {
    guard (try? itemURL.resourceValues(forKeys: [.isSymbolicLinkKey]))?
        .isSymbolicLink == true else {
        return nil
    }
    let itemPath = itemURL.path(percentEncoded: false)
    // `fileExists(atPath:)` follows every link in the chain.
    guard !fileManager.fileExists(atPath: itemPath),
          let rawDestination = try? fileManager.destinationOfSymbolicLink(
            atPath: itemPath
          ) else {
        return nil
    }
    let destinationURL = rawDestination.hasPrefix("/")
        ? URL(fileURLWithPath: rawDestination)
        : itemURL.deletingLastPathComponent()
            .appendingPathComponent(rawDestination)
    return destinationURL.standardizedFileURL.path(percentEncoded: false)
}

/// Builds the report for a dangling link that names a Swift source, located
/// the same way as an external link: only the containing directory is
/// resolved, so the link keeps its own name and root-relative spelling.
private func danglingWorkspaceSourceLink(
    itemURL: URL,
    destinationPath: String,
    rootPrefix: String
) -> WorkspaceDanglingSourceLink? {
    guard itemURL.pathExtension == "swift"
        || URL(fileURLWithPath: destinationPath).pathExtension == "swift",
          let relativePath = rootRelativeLinkPath(
            itemURL: itemURL,
            rootPrefix: rootPrefix
          ) else {
        return nil
    }
    return WorkspaceDanglingSourceLink(
        relativePath: relativePath,
        destinationPath: destinationPath
    )
}

/// The root-relative location of a link found by the enumerator, or `nil`
/// when its directory resolves outside the root or into a skipped directory.
private func rootRelativeLinkPath(
    itemURL: URL,
    rootPrefix: String
) -> String? {
    let parentPath = itemURL
        .deletingLastPathComponent()
        .resolvingSymlinksInPath()
        .standardizedFileURL
        .path(percentEncoded: false)
    let parentPrefix = parentPath.hasSuffix("/") ? parentPath : parentPath + "/"
    guard parentPrefix.hasPrefix(rootPrefix) else {
        return nil
    }
    let relativePath = String(parentPrefix.dropFirst(rootPrefix.count))
        + itemURL.lastPathComponent
    guard !workspacePathShouldPruneDescendants(relativePath) else {
        return nil
    }
    return relativePath
}

/// Classifies an enumerated item whose resolved path left the root.
///
/// Only a Swift source link with an existing, non-directory destination is
/// reported here. A dangling link was already classified before resolution,
/// and a directory link is never descended into by the enumerator.
private func externalWorkspaceSourceLink(
    itemURL: URL,
    resolvedPath: String,
    rootPrefix: String,
    fileManager: FileManager
) -> WorkspaceExternalSourceLink? {
    let resolvedURL = URL(fileURLWithPath: resolvedPath)
    guard itemURL.pathExtension == "swift"
        || resolvedURL.pathExtension == "swift" else {
        return nil
    }
    var isDirectory = ObjCBool(false)
    guard fileManager.fileExists(atPath: resolvedPath, isDirectory: &isDirectory),
          !isDirectory.boolValue,
          let relativePath = rootRelativeLinkPath(
            itemURL: itemURL,
            rootPrefix: rootPrefix
          ) else {
        return nil
    }
    return WorkspaceExternalSourceLink(
        relativePath: relativePath,
        destinationPath: resolvedPath
    )
}

package func workspacePathShouldPruneDescendants(_ path: String) -> Bool {
    workspacePathHasHiddenRootComponent(path) || workspacePathMatchesSkipToken(path)
}

package func workspaceRelativePath(of path: String, fromRoot rootPath: String) -> String {
    let rootURL = URL(fileURLWithPath: rootPath).resolvingSymlinksInPath().standardizedFileURL
    let pathURL = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL

    let root = rootURL.path(percentEncoded: false)
    let fullPath = pathURL.path(percentEncoded: false)

    if fullPath == root {
        return (fullPath as NSString).lastPathComponent
    }

    let rootPrefix = root.hasSuffix("/") ? root : root + "/"
    if fullPath.hasPrefix(rootPrefix) {
        return String(fullPath.dropFirst(rootPrefix.count))
    }

    let hash = stableWorkspacePathHash(fullPath)
    let parentName = pathURL.deletingLastPathComponent().lastPathComponent
    let fileName = pathURL.lastPathComponent
    if parentName.isEmpty {
        return "__external__/\(hash)/\(fileName)"
    }
    return "__external__/\(hash)/\(parentName)/\(fileName)"
}

package func parseWorkspaceSourceFile(at path: String) throws -> SourceFileSyntax {
    let source = try String(contentsOfFile: path, encoding: .utf8)
    return Parser.parse(source: source)
}

private func validatedWorkspaceRootURL(rootPath: String) throws -> URL {
    let fileManager = FileManager.default
    let rootURL = URL(fileURLWithPath: rootPath).standardizedFileURL
    let rootFilePath = rootURL.path(percentEncoded: false)
    var isDirectory = ObjCBool(false)

    guard fileManager.fileExists(atPath: rootFilePath, isDirectory: &isDirectory) else {
        throw WorkspaceSourceSnapshotError.missingRoot(rootPath: rootPath, rootURL: rootURL)
    }
    guard isDirectory.boolValue else {
        throw WorkspaceSourceSnapshotError.rootIsNotDirectory(rootPath: rootPath, rootURL: rootURL)
    }
    guard fileManager.isReadableFile(atPath: rootFilePath) else {
        throw WorkspaceSourceSnapshotError.unreadableRoot(rootPath: rootPath, rootURL: rootURL)
    }

    return rootURL.resolvingSymlinksInPath().standardizedFileURL
}

private func workspacePathHasHiddenRootComponent(_ path: String) -> Bool {
    guard let firstComponent = path.split(separator: "/").first else {
        return false
    }
    return firstComponent.hasPrefix(".")
}

private func workspacePathMatchesSkipToken(_ path: String) -> Bool {
    let trimmedPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    let normalizedPath = "/\(trimmedPath)/"
    for token in workspaceSourceSkipTokens where normalizedPath.contains(token) {
        return true
    }
    let pathComponents = trimmedPath.split(separator: "/")
    for component in pathComponents {
        if workspaceSourceSkippedPathComponentSuffixes.contains(where: { component.hasSuffix($0) }) {
            return true
        }
    }
    return false
}

/// External-path identities are display/cache labels, not persisted contract
/// artifacts, so routing them through the shared `StableHasher` (a one-time
/// respelling of `__external__/<hash>/` prefixes) is safe.
private func stableWorkspacePathHash(_ path: String) -> String {
    var hasher = StableHasher()
    hasher.combine(path)
    return hasher.finalize()
}
