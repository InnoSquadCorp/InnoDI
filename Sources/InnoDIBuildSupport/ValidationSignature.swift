import Foundation
import InnoDIWorkspaceAnalysis
import SwiftParser
import SwiftSyntax

/// Minimal parsing abstraction so signature tests can inject deterministic
/// syntax parsers without touching the filesystem cache behavior.
protocol ValidationSyntaxParsing: Sendable {
    func parse(source: String) -> SourceFileSyntax
}

/// Live parser used by build-support signature collection.
struct LiveValidationSyntaxParser: ValidationSyntaxParsing {
    func parse(source: String) -> SourceFileSyntax {
        Parser.parse(source: source)
    }
}

/// File metadata for diagnostics and detecting changes during a read.
/// Metadata equality alone is never proof of unchanged source bytes.
struct ValidationFileFingerprint: Codable, Equatable, Sendable {
    let fileSize: Int
    let modifiedAt: TimeInterval
    /// Canonical source path, not an inode or proof of unchanged contents.
    ///
    /// It is intentionally excluded from the final semantic signature so a
    /// checkout move can reuse the same shared-run key after content proof.
    let fileIdentity: String?

    init(
        fileSize: Int,
        modifiedAt: TimeInterval,
        fileIdentity: String? = nil
    ) {
        self.fileSize = fileSize
        self.modifiedAt = modifiedAt
        self.fileIdentity = fileIdentity
    }
}

/// Cached digest entry for one Swift source file.
///
/// The collector verifies `contentHash` on every invocation and only reparses
/// the AST when the bytes differ. Fingerprints classify already-proven hits.
struct ValidationFileDigestRecord: Codable, Equatable, Sendable {
    let fingerprint: ValidationFileFingerprint
    let contentHash: String
    let digest: String
}

/// Manifest persisted under `.build/innodi-ast-digest-cache`.
///
/// Raw content proof precedes reuse of the normalized AST digest.
struct ValidationDigestManifest: Codable, Equatable, Sendable {
    static let currentVersion = 7

    let version: Int
    let files: [String: ValidationFileDigestRecord]

    init(version: Int = currentVersion, files: [String: ValidationFileDigestRecord]) {
        self.version = version
        self.files = files
    }
}

package struct LoadedValidationDigestManifest {
    let manifest: ValidationDigestManifest
    let invalidatedByCorruption: Bool
    let invalidatedByVersion: Bool
}

private struct ValidationSignatureSource {
    let cacheKey: String
    let fileURL: URL
}

/// Collects the normalized package signature that keys shared validation runs.
///
/// The collector intentionally ignores whitespace/comments through the
/// normalized AST digest, skips dependency/build directories listed in
/// `validationSkipTokens`, and uses a stable hasher so equivalent source trees
/// produce the same signature regardless of file creation order.
struct ValidationSignatureCollector<Parser: ValidationSyntaxParsing> {
    let stateDirectoryPath: String
    let parser: Parser

    /// Returns only the final signature string while still updating the
    /// manifest cache on disk.
    func collect(rootPath: String) throws -> String {
        try collectWithMetrics(rootPath: rootPath).signature
    }

    func collect(manifest: WorkspaceAnalysisManifest) throws -> String {
        try collectWithMetrics(manifest: manifest).signature
    }

    /// Returns the signature plus cache-hit diagnostics used by coordinator
    /// metrics artifacts and release tooling.
    func collectWithMetrics(
        rootPath: String,
        persistManifestUpdates: Bool = true,
        useManifestCache: Bool = true
    ) throws -> ValidationSignatureCollectionResult {
        try collectOutput(
            rootPath: rootPath,
            persistManifestUpdates: persistManifestUpdates,
            useManifestCache: useManifestCache
        ).result
    }

    func collectWithMetrics(
        manifest: WorkspaceAnalysisManifest,
        persistManifestUpdates: Bool = true,
        useManifestCache: Bool = true
    ) throws -> ValidationSignatureCollectionResult {
        try collectWithMetrics(
            validated: ValidatedWorkspaceAnalysisManifest(validating: manifest),
            persistManifestUpdates: persistManifestUpdates,
            useManifestCache: useManifestCache
        )
    }

    /// `ValidatedWorkspaceAnalysisManifest` overload used by callers that
    /// already proved the manifest contract once for this invocation.
    func collectWithMetrics(
        validated: ValidatedWorkspaceAnalysisManifest,
        persistManifestUpdates: Bool = true,
        useManifestCache: Bool = true
    ) throws -> ValidationSignatureCollectionResult {
        try collectOutput(
            validated: validated,
            persistManifestUpdates: persistManifestUpdates,
            useManifestCache: useManifestCache
        ).result
    }

    /// Retaining variant used by the coordinator so a live validation run can
    /// reuse the trees this collection already parsed.
    func collectOutput(
        rootPath: String,
        persistManifestUpdates: Bool = true,
        useManifestCache: Bool = true
    ) throws -> ValidationSignatureCollectionOutput {
        let rootURL = URL(fileURLWithPath: rootPath)
        let discovery = try discoverWorkspaceSources(rootPath: rootPath)
        let sources = discovery.relativePaths
            .map { relativePath in
                ValidationSignatureSource(
                    cacheKey: relativePath,
                    fileURL: rootURL.appendingPathComponent(relativePath)
                )
            }
        let output = try collectOutput(
            sources: sources,
            signatureScopeRecords: skippedSourceLinkSignatureRecords(discovery),
            persistManifestUpdates: persistManifestUpdates,
            useManifestCache: useManifestCache
        )
        return output.withSkippedSourceLinks(
            external: discovery.externalSourceLinks,
            dangling: discovery.danglingSourceLinks
        )
    }

    /// Retaining variant used by the coordinator so a live validation run can
    /// reuse the trees this collection already parsed.
    func collectOutput(
        validated: ValidatedWorkspaceAnalysisManifest,
        persistManifestUpdates: Bool = true,
        useManifestCache: Bool = true
    ) throws -> ValidationSignatureCollectionOutput {
        let manifest = validated.manifest
        let sources = manifest.targets.flatMap { target in
            target.sources.map { source in
                ValidationSignatureSource(
                    cacheKey: source.identity(in: target.id),
                    fileURL: URL(fileURLWithPath: source.filePath)
                )
            }
        }
        return try collectOutput(
            sources: sources,
            signatureScopeRecords: manifestSignatureScopeRecords(manifest),
            persistManifestUpdates: persistManifestUpdates,
            useManifestCache: useManifestCache
        )
    }

    private func collectWithMetrics(
        sources: [ValidationSignatureSource],
        signatureScopeRecords: [String],
        persistManifestUpdates: Bool,
        useManifestCache: Bool
    ) throws -> ValidationSignatureCollectionResult {
        try collectOutput(
            sources: sources,
            signatureScopeRecords: signatureScopeRecords,
            persistManifestUpdates: persistManifestUpdates,
            useManifestCache: useManifestCache
        ).result
    }

    private func collectOutput(
        sources: [ValidationSignatureSource],
        signatureScopeRecords: [String],
        persistManifestUpdates: Bool,
        useManifestCache: Bool
    ) throws -> ValidationSignatureCollectionOutput {
        let fileManager = FileManager.default
        let stateDirectoryURL = URL(fileURLWithPath: stateDirectoryPath, isDirectory: true)
        if persistManifestUpdates {
            try fileManager.createDirectory(at: stateDirectoryURL, withIntermediateDirectories: true)
        }

        let manifestURL = stateDirectoryURL.appendingPathComponent("ast-digest-cache.json")
        let loadedManifest: LoadedValidationDigestManifest
        if useManifestCache {
            loadedManifest = try loadManifest(at: manifestURL)
        } else {
            loadedManifest = LoadedValidationDigestManifest(
                manifest: ValidationDigestManifest(files: [:]),
                invalidatedByCorruption: false,
                invalidatedByVersion: false
            )
        }
        let existingManifest = loadedManifest.manifest
        let sourceKeys = sources.map(\.cacheKey)
        var capturedSourceBytes: [String: Data] = [:]
        var updatedRecords: [String: ValidationFileDigestRecord] = [:]
        var metadataCacheHitCount = 0
        var contentHashReuseCount = 0
        var astReparseCount = 0
        var parsedSources: [String: SourceFileSyntax] = [:]
        var reasonCodes: Set<ValidationReasonCode> = []
        var newFiles: [String] = []
        var deletedFiles: [String] = []
        var reparsedFiles: [String] = []
        var contentHashReusedFiles: [String] = []

        if loadedManifest.invalidatedByVersion {
            reasonCodes.insert(.cacheMissManifestVersion)
        }
        if loadedManifest.invalidatedByCorruption {
            reasonCodes.insert(.cacheMissManifestCorrupted)
        }

        let deletedFileSet = Set(existingManifest.files.keys)
            .subtracting(sourceKeys)
        if !deletedFileSet.isEmpty {
            reasonCodes.insert(.cacheMissDeletedFile)
        }
        deletedFiles = deletedFileSet.sorted()

        for source in sources {
            let cacheKey = source.cacheKey
            let fingerprint = try makeFingerprint(for: source.fileURL)
            let wasCached = existingManifest.files[cacheKey] != nil

            if !wasCached {
                reasonCodes.insert(.cacheMissNewFile)
                newFiles.append(cacheKey)
            }

            let data = try Data(contentsOf: source.fileURL)
            guard try makeFingerprint(for: source.fileURL) == fingerprint else {
                throw CocoaError(.fileReadUnknown, userInfo: [
                    NSFilePathErrorKey: source.fileURL.path,
                    NSLocalizedDescriptionKey: "Source changed during validation signature collection; retry the build.",
                ])
            }
            let contentHash = rawContentHash(for: data)

            if let cached = existingManifest.files[cacheKey],
               cached.contentHash == contentHash {
                // A later live run must validate these bytes, not reopen the
                // path after the signature has already been fixed. Changed
                // sources retain their parsed tree below instead.
                capturedSourceBytes[cacheKey] = data
                updatedRecords[cacheKey] = ValidationFileDigestRecord(
                    fingerprint: fingerprint,
                    contentHash: contentHash,
                    digest: cached.digest
                )
                if cached.fingerprint == fingerprint {
                    // Preserve the metrics shape, but only after content proof.
                    metadataCacheHitCount += 1
                    reasonCodes.insert(.cacheHitMetadata)
                } else {
                    contentHashReuseCount += 1
                    contentHashReusedFiles.append(cacheKey)
                    reasonCodes.insert(.cacheHitContentHash)
                }
                continue
            }

            let sourceText = String(decoding: data, as: UTF8.self)
            let syntax = parser.parse(source: sourceText)
            let digest = normalizedDigest(for: syntax)
            parsedSources[cacheKey] = syntax
            astReparseCount += 1
            reparsedFiles.append(cacheKey)
            reasonCodes.insert(.cacheMissContentChanged)
            updatedRecords[cacheKey] = ValidationFileDigestRecord(
                fingerprint: fingerprint,
                contentHash: contentHash,
                digest: digest
            )
        }

        if persistManifestUpdates {
            let manifest = ValidationDigestManifest(files: updatedRecords)
            try persistManifest(manifest, to: manifestURL)
        }

        var hasher = StableHasher()
        if !signatureScopeRecords.isEmpty {
            hasher.combine("scope-record-count:\(signatureScopeRecords.count)")
            for record in signatureScopeRecords {
                hasher.combine("scope-record[\(record.utf8.count)]:")
                hasher.combine(record)
            }
        }
        hasher.combine("count:\(sourceKeys.count)")

        for cacheKey in sourceKeys {
            hasher.combine("file:\(cacheKey)")
            hasher.combine(
                "digest:\(updatedRecords[cacheKey]?.digest ?? "missing")"
            )
        }

        var contentHasher = StableHasher()
        contentHasher.combine("count:\(sourceKeys.count)")
        for source in sources {
            let cacheKey = source.cacheKey
            let diagnosticPath = source.fileURL.path(percentEncoded: false)
            contentHasher.combine("file[\(cacheKey.utf8.count)]:\(cacheKey)")
            contentHasher.combine("path[\(diagnosticPath.utf8.count)]:\(diagnosticPath)")
            contentHasher.combine("content:\(updatedRecords[cacheKey]?.contentHash ?? "missing")")
        }

        return ValidationSignatureCollectionOutput(
            result: ValidationSignatureCollectionResult(
                signature: hasher.finalize(),
                metrics: ValidationSignatureMetrics(
                    scannedFileCount: sourceKeys.count,
                    metadataCacheHitCount: metadataCacheHitCount,
                    contentHashReuseCount: contentHashReuseCount,
                    astReparseCount: astReparseCount
                ),
                reasonCodes: reasonCodes.sorted { $0.rawValue < $1.rawValue },
                fileChanges: ValidationFileChangeDetails(
                    newFiles: newFiles.sorted(),
                    deletedFiles: deletedFiles,
                    reparsedFiles: reparsedFiles.sorted(),
                    contentHashReusedFiles: contentHashReusedFiles.sorted()
                )
            ),
            parsedSources: parsedSources,
            capturedSourceBytes: capturedSourceBytes,
            sourceContentSignature: contentHasher.finalize()
        )
    }
}

/// Signature-collection result plus the syntax trees the collector had to
/// parse to compute AST digests.
///
/// The trees exist so a subsequent live validation run can reuse them instead
/// of re-reading and re-parsing the same files — on a cold cache that is
/// every workspace source. This wrapper stays outside the Codable metrics
/// contract because syntax trees are in-memory state, not artifact data.
struct ValidationSignatureCollectionOutput {
    let result: ValidationSignatureCollectionResult
    /// Trees keyed by the collector's cache key: the target-qualified source
    /// identity in manifest mode, or the workspace-relative path in root
    /// mode. Only files on the reparse path appear here; metadata and
    /// content-hash cache hits never parse.
    let parsedSources: [String: SourceFileSyntax]
    /// Cache-hit files whose bytes were hashed but did not need parsing. The
    /// union with parsedSources is the closed source set for this signature.
    let capturedSourceBytes: [String: Data]
    /// Exact bytes, including trivia, and displayed source paths bind cached
    /// diagnostics to their positions even when a checkout and cache move.
    let sourceContentSignature: String
    /// Root-path collection only: Swift source links that discovery did not
    /// analyze because they resolve outside the root.
    var externalSourceLinks: [WorkspaceExternalSourceLink] = []
    /// Root-path collection only: Swift source links whose destinations do
    /// not exist.
    var danglingSourceLinks: [WorkspaceDanglingSourceLink] = []

    func withSkippedSourceLinks(
        external: [WorkspaceExternalSourceLink],
        dangling: [WorkspaceDanglingSourceLink]
    ) -> Self {
        var output = self
        output.externalSourceLinks = external
        output.danglingSourceLinks = dangling
        return output
    }
}

/// Signature records for the Swift source links root-path discovery
/// skipped. Each one becomes a `workspace.skipped-source-link` warning in
/// the validation record, so a link added, removed or retargeted must change
/// the key of that record. A workspace without such links adds no record and
/// keeps its signature.
private func skippedSourceLinkSignatureRecords(
    _ discovery: WorkspaceSourceDiscovery
) -> [String] {
    discovery.externalSourceLinks.map {
        "skipped-source-link.outside-root:\($0.relativePath.utf8.count):\($0.relativePath)->\($0.destinationPath)"
    } + discovery.danglingSourceLinks.map {
        "skipped-source-link.missing-destination:\($0.relativePath.utf8.count):\($0.relativePath)->\($0.destinationPath)"
    }
}

/// Convenience entry point used by callers that only need the final signature.
func collectValidationSignature(
    rootPath: String,
    stateDirectoryPath: String? = nil
) throws -> String {
    try collectValidationSignatureWithMetrics(
        rootPath: rootPath,
        stateDirectoryPath: stateDirectoryPath
    ).signature
}

/// Computes the current package signature and the cache metrics that explain
/// why it was reused or rebuilt.
func collectValidationSignatureWithMetrics(
    rootPath: String,
    stateDirectoryPath: String? = nil,
    persistManifestUpdates: Bool = true,
    useManifestCache: Bool = true
) throws -> ValidationSignatureCollectionResult {
    let resolvedStateDirectoryPath: String
    if let stateDirectoryPath {
        resolvedStateDirectoryPath = stateDirectoryPath
    } else {
        resolvedStateDirectoryPath = URL(fileURLWithPath: rootPath)
            .appendingPathComponent(".build", isDirectory: true)
            .appendingPathComponent("innodi-ast-digest-cache", isDirectory: true)
            .path(percentEncoded: false)
    }

    return try ValidationSignatureCollector(
        stateDirectoryPath: resolvedStateDirectoryPath,
        parser: LiveValidationSyntaxParser()
    )
    .collectWithMetrics(
        rootPath: rootPath,
        persistManifestUpdates: persistManifestUpdates,
        useManifestCache: useManifestCache
    )
}

/// Computes a target-scoped signature from the authoritative SwiftPM
/// manifest. Callers must provide a target-scoped state directory so two
/// plugin invocations can never share digest records accidentally.
func collectValidationSignature(
    manifest: WorkspaceAnalysisManifest,
    stateDirectoryPath: String
) throws -> String {
    try collectValidationSignatureWithMetrics(
        manifest: manifest,
        stateDirectoryPath: stateDirectoryPath
    ).signature
}

func collectValidationSignatureWithMetrics(
    manifest: WorkspaceAnalysisManifest,
    stateDirectoryPath: String,
    persistManifestUpdates: Bool = true,
    useManifestCache: Bool = true
) throws -> ValidationSignatureCollectionResult {
    try ValidationSignatureCollector(
        stateDirectoryPath: stateDirectoryPath,
        parser: LiveValidationSyntaxParser()
    )
    .collectWithMetrics(
        manifest: manifest,
        persistManifestUpdates: persistManifestUpdates,
        useManifestCache: useManifestCache
    )
}

func collectValidationSignatureWithMetrics(
    validated: ValidatedWorkspaceAnalysisManifest,
    stateDirectoryPath: String,
    persistManifestUpdates: Bool = true,
    useManifestCache: Bool = true
) throws -> ValidationSignatureCollectionResult {
    try ValidationSignatureCollector(
        stateDirectoryPath: stateDirectoryPath,
        parser: LiveValidationSyntaxParser()
    )
    .collectWithMetrics(
        validated: validated,
        persistManifestUpdates: persistManifestUpdates,
        useManifestCache: useManifestCache
    )
}

func collectValidationSignatureOutput(
    rootPath: String,
    stateDirectoryPath: String,
    persistManifestUpdates: Bool = true,
    useManifestCache: Bool = true
) throws -> ValidationSignatureCollectionOutput {
    try ValidationSignatureCollector(
        stateDirectoryPath: stateDirectoryPath,
        parser: LiveValidationSyntaxParser()
    )
    .collectOutput(
        rootPath: rootPath,
        persistManifestUpdates: persistManifestUpdates,
        useManifestCache: useManifestCache
    )
}

func collectValidationSignatureOutput(
    validated: ValidatedWorkspaceAnalysisManifest,
    stateDirectoryPath: String,
    persistManifestUpdates: Bool = true,
    useManifestCache: Bool = true
) throws -> ValidationSignatureCollectionOutput {
    try ValidationSignatureCollector(
        stateDirectoryPath: stateDirectoryPath,
        parser: LiveValidationSyntaxParser()
    )
    .collectOutput(
        validated: validated,
        persistManifestUpdates: persistManifestUpdates,
        useManifestCache: useManifestCache
    )
}

private func manifestSignatureScopeRecords(
    _ manifest: WorkspaceAnalysisManifest
) -> [String] {
    var records: [String] = [
        "manifest-signature-v1",
        "schema-version=\(manifest.schemaVersion)",
        "build-system=\(manifest.buildSystem)",
        "analysis-scope=\(manifest.analysisScope)",
        "root-package-identity=\(manifest.rootPackageIdentity)",
        "primary-target-id=\(manifest.primaryTargetID.rawValue)",
        "target-count=\(manifest.targets.count)",
    ]

    for target in manifest.targets {
        records.append("target.begin")
        records.append("target.id=\(target.id.rawValue)")
        records.append("target.package-identity=\(target.packageIdentity)")
        records.append("target.package-display-name=\(target.packageDisplayName)")
        records.append("target.name=\(target.targetName)")
        records.append("target.module-name=\(target.moduleName)")
        records.append("target.kind=\(target.kind.rawValue)")
        records.append("target.role=\(target.role.rawValue)")
        records.append("target.source-count=\(target.sources.count)")
        for source in target.sources {
            records.append("source.begin")
            records.append("source.id=\(source.identity(in: target.id))")
            records.append("source.origin=\(source.origin.rawValue)")
            records.append("source.end")
        }
        records.append("target.dependency-count=\(target.dependencies.count)")
        for dependency in target.dependencies {
            records.append("dependency.begin")
            records.append("dependency.kind=\(dependency.kind.rawValue)")
            records.append("dependency.name=\(dependency.name)")
            if let packageIdentity = dependency.packageIdentity {
                records.append("dependency.package-identity.present=true")
                records.append(
                    "dependency.package-identity=\(packageIdentity)"
                )
            } else {
                records.append("dependency.package-identity.present=false")
            }
            records.append(
                "dependency.target-count=\(dependency.targetIDs.count)"
            )
            for targetID in dependency.targetIDs {
                records.append("dependency.target-id=\(targetID.rawValue)")
            }
            records.append("dependency.end")
        }
        records.append("target.end")
    }

    return records
}

func validationPathShouldPruneDescendants(_ path: String) -> Bool {
    workspacePathShouldPruneDescendants(path)
}

private func makeFingerprint(for fileURL: URL) throws -> ValidationFileFingerprint {
    let resourceValues = try fileURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
    return ValidationFileFingerprint(
        fileSize: resourceValues.fileSize ?? 0,
        modifiedAt: resourceValues.contentModificationDate?.timeIntervalSince1970 ?? 0,
        fileIdentity: fileURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path(percentEncoded: false)
    )
}

private func normalizedDigest(for syntax: SourceFileSyntax) -> String {
    var hasher = StableHasher()
    appendNormalizedSyntax(Syntax(syntax), to: &hasher)
    return hasher.finalize()
}

private func rawContentHash(for data: Data) -> String {
    var hasher = StableHasher()
    hasher.combine(data)
    return hasher.finalize()
}

private func appendNormalizedSyntax(_ node: Syntax, to hasher: inout StableHasher) {
    hasher.combine("(\(String(describing: node.kind))")

    if let token = node.as(TokenSyntax.self) {
        hasher.combine("|\(String(describing: token.tokenKind))")
        hasher.combine("|\(token.text)")
    }

    for child in node.children(viewMode: .all) {
        appendNormalizedSyntax(child, to: &hasher)
    }

    hasher.combine(")")
}

package func loadManifest(at url: URL) throws -> LoadedValidationDigestManifest {
    guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
        return LoadedValidationDigestManifest(
            manifest: ValidationDigestManifest(files: [:]),
            invalidatedByCorruption: false,
            invalidatedByVersion: false
        )
    }

    let data: Data
    do {
        data = try Data(contentsOf: url)
    } catch {
        return LoadedValidationDigestManifest(
            manifest: ValidationDigestManifest(files: [:]),
            invalidatedByCorruption: false,
            invalidatedByVersion: false
        )
    }

    do {
        let manifest = try JSONDecoder().decode(ValidationDigestManifest.self, from: data)
        if manifest.version == ValidationDigestManifest.currentVersion {
            return LoadedValidationDigestManifest(
                manifest: manifest,
                invalidatedByCorruption: false,
                invalidatedByVersion: false
            )
        }
        return LoadedValidationDigestManifest(
            manifest: ValidationDigestManifest(files: [:]),
            invalidatedByCorruption: false,
            invalidatedByVersion: true
        )
    } catch {
        return LoadedValidationDigestManifest(
            manifest: ValidationDigestManifest(files: [:]),
            invalidatedByCorruption: true,
            invalidatedByVersion: false
        )
    }
}

private func persistManifest(_ manifest: ValidationDigestManifest, to url: URL) throws {
    let data = try JSONEncoder().encode(manifest)
    try data.write(to: url, options: .atomic)
}

// `StableHasher` moved to `InnoDIWorkspaceAnalysis/StableHasher.swift` so the
// signature pipeline and external-path identities share one implementation.
