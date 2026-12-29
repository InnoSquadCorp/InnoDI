//
//  ValidationCoordinator+Caching.swift
//  InnoDIBuildSupport
//
//  Filesystem IO for the shared-run cache that the coordinator relies on to
//  reuse one live validation across parallel build-plugin invocations. These
//  helpers read/write the JSON artifacts inside the shared-run directory
//  (`result.json`, `validation-metrics.json`, `validation-summary.md`) and
//  prune stale signature subdirectories so state doesn't grow unbounded.
//
//  Splitting them out keeps `ValidationCoordinator.swift` focused on the
//  orchestration pipeline (coordinate → lock → execute).
//

import Foundation
import InnoDIWorkspaceAnalysis

internal func validationResultSignature(_ result: ValidationCommandResult) -> String {
    var hasher = StableHasher()
    hasher.combine("exit:\(result.exitCode)")
    hasher.combine("stdout[\(result.stdout.utf8.count)]:")
    hasher.combine(result.stdout)
    hasher.combine("stderr[\(result.stderr.utf8.count)]:")
    hasher.combine(result.stderr)
    return hasher.finalize()
}

internal func loadCachedSharedRun(
    resultURL: URL,
    sharedRunRecordURL: URL
) -> (result: ValidationCommandResult, record: SharedValidationRunRecord)? {
    guard
        let result = loadCachedResult(at: resultURL),
        let record = loadSharedRunRecord(at: sharedRunRecordURL),
        record.resultSignature == validationResultSignature(result)
    else {
        return nil
    }

    // Writers replace the two files independently. A digest mismatch means
    // this reader observed a mixed publication and must perform validation
    // rather than pairing old text with new issues/content coordinates.
    return (result, record)
}

internal func loadCachedResult(at url: URL) -> ValidationCommandResult? {
    guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
        return nil
    }

    guard
        let data = try? Data(contentsOf: url),
        let result = try? JSONDecoder().decode(ValidationCommandResult.self, from: data)
    else {
        return nil
    }

    return result
}

internal func persistResult(_ result: ValidationCommandResult, to url: URL) throws {
    let data = try JSONEncoder().encode(result)
    try data.write(to: url, options: .atomic)
}

internal func writeStamp(signature: String, result: ValidationCommandResult, to outputDirectoryURL: URL) throws {
    let stampURL = outputDirectoryURL.appendingPathComponent("dag-validation-stamp.txt")
    let content = "signature=\(signature)\nexitCode=\(result.exitCode)\n"
    try content.write(to: stampURL, atomically: true, encoding: .utf8)
}

internal func writeSwiftOrderingSource(signature: String, result: ValidationCommandResult, to outputDirectoryURL: URL) throws {
    // Comment-only source orders SwiftPM consumer compilation after validation
    // without adding runtime code or a declaration to the consumer's module.
    let sourceURL = outputDirectoryURL.appendingPathComponent("_InnoDIDAGValidation.generated.swift")
    let source = "// InnoDI DAG validation: \(signature) (exit \(result.exitCode)).\n"
    if (try? String(contentsOf: sourceURL, encoding: .utf8)) != source {
        try source.write(to: sourceURL, atomically: true, encoding: .utf8)
    }
}

package func writeXcodeValidationOrderingInput(
    kind: XcodeValidationSourceKind,
    signature: String,
    result: ValidationCommandResult,
    to outputDirectory: URL
) throws {
    if kind == .swift {
        try writeSwiftOrderingSource(signature: signature, result: result, to: outputDirectory)
    } else {
        let headerURL = outputDirectory.appendingPathComponent("_InnoDIDAGValidation.generated.h")
        let header = "// InnoDI DAG validation: \(signature) (exit \(result.exitCode)).\n"
        if (try? String(contentsOf: headerURL, encoding: .utf8)) != header {
            try header.write(to: headerURL, atomically: true, encoding: .utf8)
        }
    }
}

internal func persistMetricsArtifact(_ artifact: ValidationMetricsArtifact, to url: URL) throws {
    let data = try JSONEncoder().encode(artifact)
    try data.write(to: url, options: .atomic)
}

internal func loadSharedRunRecord(at url: URL) -> SharedValidationRunRecord? {
    guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
        return nil
    }

    guard
        let data = try? Data(contentsOf: url),
        let record = try? JSONDecoder().decode(SharedValidationRunRecord.self, from: data)
    else {
        return nil
    }

    return record
}

internal func persistSharedRunRecord(_ record: SharedValidationRunRecord, to url: URL) throws {
    let data = try JSONEncoder().encode(record)
    try data.write(to: url, options: .atomic)
}

internal func persistSummaryReport(_ content: String, to url: URL) throws {
    try content.write(to: url, atomically: true, encoding: .utf8)
}

/// Prefix of a shared-run directory that a prune has moved out of place and
/// not yet deleted. The leading dot keeps it out of every listing that
/// looks for shared-run directories; a later prune deletes a leftover.
let prunedSharedRunDirectoryPrefix = ".innodi-pruned-"

/// Removes the shared-run directories of other signatures.
///
/// A directory is pruned only by a process that holds its `lock` the way a
/// validation run does (`acquireLock(at:)`, after the same stale-lock
/// recovery a waiting run performs), and it is moved out of place by one
/// atomic rename before it is deleted. A run that holds the lock, is
/// creating it, or is recovering a dead holder's lock therefore keeps its
/// directory, and a run whose directory was moved away finds no directory
/// rather than a lock that no longer protects anything: it recreates the
/// directory and validates (see `ValidationLockedRunExecutor`).
internal func pruneSharedRunDirectories(
    keepingDirectoryName directoryName: String,
    in stateDirectoryURL: URL,
    staleLockAgeSeconds: TimeInterval,
    runtime: ValidationCoordinatorRuntime
) async throws {
    let fileManager = FileManager.default
    let entries = try fileManager.contentsOfDirectory(
        at: stateDirectoryURL,
        includingPropertiesForKeys: [.isDirectoryKey],
        options: []
    )

    for entry in entries {
        let name = entry.lastPathComponent
        if name.hasPrefix(prunedSharedRunDirectoryPrefix) {
            // Left behind by a prune that stopped between the rename and
            // the removal. Nothing addresses a moved directory any more.
            try? fileManager.removeItem(at: entry)
            continue
        }
        let values = try? entry.resourceValues(forKeys: [.isDirectoryKey])
        guard values?.isDirectory == true,
              name != directoryName,
              isPrunableSharedRunDirectoryName(name) else {
            continue
        }
        await pruneSharedRunDirectoryIfUnused(
            entry,
            stateDirectoryURL: stateDirectoryURL,
            staleLockAgeSeconds: staleLockAgeSeconds,
            runtime: runtime
        )
    }
}

private func pruneSharedRunDirectoryIfUnused(
    _ directoryURL: URL,
    stateDirectoryURL: URL,
    staleLockAgeSeconds: TimeInterval,
    runtime: ValidationCoordinatorRuntime
) async {
    let fileManager = FileManager.default
    let lockURL = directoryURL.appendingPathComponent("lock")
    // `nil` covers both contention and a directory that another prune
    // already moved away (`ENOENT`); neither leaves anything to do here.
    var acquired = try? acquireLock(at: lockURL)
    if acquired == nil {
        // A live holder, a run creating its lock, or a run recovering a dead
        // holder keeps the directory. Only a lock that recovery itself would
        // remove is taken over.
        guard (try? await recoverStaleLockIfNeeded(
            at: lockURL,
            staleLockAgeSeconds: staleLockAgeSeconds,
            runtime: runtime
        )) == true else {
            return
        }
        acquired = try? acquireLock(at: lockURL)
    }
    guard let descriptor = acquired else {
        return
    }
    // Metadata lets a run recover this lock at once if the prune stops
    // before the rename.
    try? persistLockMetadata(
        ValidationCoordinatorLockMetadata(
            pid: runtime.currentProcessID(),
            createdAt: runtime.currentDate().timeIntervalSince1970,
            bootID: runtime.currentBootID()
        ),
        descriptor: descriptor,
        path: lockURL.path(percentEncoded: false)
    )
    let prunedURL = stateDirectoryURL.appendingPathComponent(
        prunedSharedRunDirectoryPrefix + UUID().uuidString,
        isDirectory: true
    )
    do {
        try fileManager.moveItem(at: directoryURL, to: prunedURL)
    } catch {
        releaseLock(descriptor: descriptor, at: lockURL)
        return
    }
    // The lock file moved with the directory; nothing is left to unlink.
    close(descriptor)
    try? fileManager.removeItem(at: prunedURL)
}

private func isPrunableSharedRunDirectoryName(_ name: String) -> Bool {
    if isStableValidationHash(name) {
        return true
    }

    let prefix = "shared-run-v"
    guard name.hasPrefix(prefix) else {
        return false
    }
    let components = name.dropFirst(prefix.count).split(
        separator: "-",
        maxSplits: 1,
        omittingEmptySubsequences: false
    )
    guard components.count == 2,
          !components[0].isEmpty,
          components[0].utf8.allSatisfy({ (48...57).contains($0) }) else {
        return false
    }
    return isStableValidationHash(String(components[1]))
}

private func isStableValidationHash(_ value: String) -> Bool {
    value.utf8.count == 32 && value.utf8.allSatisfy { byte in
        (48...57).contains(byte) || (97...102).contains(byte)
    }
}
