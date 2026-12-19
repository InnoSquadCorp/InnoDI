//
//  ValidationCoordinator+Locking.swift
//  InnoDIBuildSupport
//
//  POSIX-level cross-process locking + stale-lock recovery used by the
//  coordinator to serialize live DAG validation runs per signature. Also
//  hosts the small lock-adjacent utilities (process existence check, duration
//  formatter) and the two `LocalizedError` wrappers the lock path throws.
//
//  These helpers are strictly infrastructure — the orchestration logic in
//  `ValidationCoordinator.swift` composes them.
//
// MARK: - Filesystem requirements
//
//  The lock relies on `O_CREAT | O_EXCL` for atomic creation. Local
//  filesystems (APFS, HFS+, ext4, btrfs, xfs) implement this correctly. On
//  network filesystems the story is different:
//
//  - NFS mounts are classified as unsafe because mount versions and lock
//    semantics cannot be reliably distinguished by the detector. Use a local
//    scratch directory, or opt in explicitly with INNODI_ALLOW_UNSAFE_LOCK=1.
//  - SMB/CIFS shares do not provide reliable O_EXCL atomicity at all and
//    are not supported.
//  - Docker/Kubernetes bind mounts inherit the semantics of the host
//    filesystem — if the host is local, they are safe.
//
//  If InnoDI's build plugin must run where the derived-data directory is
//  backed by a network share, set DERIVED_DATA / SPM's `--scratch-path` to
//  a local path, or accept that concurrent builds may report spurious
//  "could not acquire validation lock" errors.
//

import Foundation

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

// MARK: - Lock primitives

/// Acquires the validation coordinator lock at `url`.
///
/// The lock is layered:
///   1. `open(O_CREAT | O_EXCL | O_RDWR)` — atomic creation on local
///      filesystems; the primary single-holder gate.
///   2. `flock(LOCK_EX | LOCK_NB)` — advisory exclusive lock on the
///      descriptor we just opened. Defense-in-depth on filesystems with
///      advisory-lock support, but it does not make filesystems classified
///      as unsafe supported by default. On safe filesystems the advisory lock
///      is redundant but cheap.
///
/// Returns:
/// - `nil` when either layer reports contention (`EEXIST` from
///   `open`, `EWOULDBLOCK`/`EAGAIN` from `flock`). The caller is
///   expected to retry with backoff or recover a stale lock.
/// - the file descriptor on success — the caller must release it
///   via `releaseLock(descriptor:at:)`.
///
/// Throws `POSIXLockError` for any other failure (`EACCES`,
/// `ENOSPC`, etc.) — see `errnoActionHint` for user-facing
/// suggestions per code.
internal func acquireLock(at url: URL) throws -> Int32? {
    let path = url.path(percentEncoded: false)
    let descriptor = open(path, O_CREAT | O_EXCL | O_RDWR, S_IRUSR | S_IWUSR | S_IRGRP | S_IROTH)

    if descriptor < 0 {
        if errno == EEXIST {
            return nil
        }
        throw POSIXLockError(code: errno, path: path)
    }

    return try completeLockAcquisition(descriptor: descriptor, path: path)
}

/// The second half of `acquireLock(at:)`, on the descriptor its
/// `open(O_CREAT | O_EXCL)` returned: takes the advisory exclusive lock and
/// confirms the path still names the file. Closes the descriptor and returns
/// `nil` on contention.
///
/// A file stays at its path between those two steps unless another run
/// judged it stale (no metadata, older than the stale age), took it over and
/// released it, or a prune moved its directory away. The flock then succeeds
/// on a file no longer at the path, so the identity check keeps a second
/// holder out.
internal func completeLockAcquisition(descriptor: Int32, path: String) throws -> Int32? {
    // Layer 2: advisory exclusive lock. Non-blocking so we can fold
    // contention into the same `nil` retry path the O_EXCL branch
    // uses — the caller's poll loop is the right place to retry.
    let flockResult = flock(descriptor, LOCK_EX | LOCK_NB)
    if flockResult != 0 {
        let flockErrno = errno
        close(descriptor)
        if flockErrno == EWOULDBLOCK || flockErrno == EAGAIN {
            return nil
        }
        throw POSIXLockError(code: flockErrno, path: path)
    }

    guard lockFile(at: path, isOpenAs: descriptor) else {
        close(descriptor)
        return nil
    }
    return descriptor
}

/// Whether `path` names the file `descriptor` has open.
private func lockFile(at path: String, isOpenAs descriptor: Int32) -> Bool {
    var descriptorInfo = stat()
    var pathInfo = stat()
    guard fstat(descriptor, &descriptorInfo) == 0 else {
        return false
    }
    return path.withCString { cPath in
        stat(cPath, &pathInfo) == 0
            && descriptorInfo.st_dev == pathInfo.st_dev
            && descriptorInfo.st_ino == pathInfo.st_ino
    }
}

internal func persistLockMetadata(
    _ metadata: ValidationCoordinatorLockMetadata,
    descriptor: Int32,
    path: String
) throws {
    let data = try JSONEncoder().encode(metadata)
    let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
    do {
        try handle.truncate(atOffset: 0)
        try handle.seek(toOffset: 0)
        try handle.write(contentsOf: data)
        try handle.synchronize()
    } catch {
        throw ValidationCoordinatorIOError(path: path, operation: "write lock metadata", underlying: error)
    }
}

package func loadLockMetadata(at url: URL) -> ValidationCoordinatorLockMetadata? {
    guard
        let data = try? Data(contentsOf: url),
        let metadata = try? JSONDecoder().decode(ValidationCoordinatorLockMetadata.self, from: data),
        metadata.pid > 0
    else {
        return nil
    }

    return metadata
}

internal func releaseLock(descriptor: Int32, at url: URL) {
    if lockFile(at: url.path(percentEncoded: false), isOpenAs: descriptor) {
        try? FileManager.default.removeItem(at: url)
    }

    close(descriptor)
}

internal func recoverStaleLockIfNeeded(
    at url: URL,
    staleLockAgeSeconds: TimeInterval,
    runtime: ValidationCoordinatorRuntime
) async throws -> Bool {
    let fileManager = FileManager.default
    let path = url.path(percentEncoded: false)

    guard fileManager.fileExists(atPath: path) else {
        return false
    }

    // One recoverer at a time: the token `<lock>.recovering`, taken like
    // the lock itself, or taken over from a recoverer that died holding it.
    let recoveryTokenURL = url.appendingPathExtension("recovering")
    let acquiredRecoveryDescriptor: Int32?
    do {
        acquiredRecoveryDescriptor = try acquireLock(at: recoveryTokenURL)
            ?? takeOverAbandonedRecoveryToken(
                at: recoveryTokenURL,
                staleLockAgeSeconds: staleLockAgeSeconds,
                runtime: runtime
            )
    } catch let error as POSIXLockError where error.code == ENOENT {
        // Another run pruned the shared-run directory after the existence
        // check: there is no lock left to recover.
        return false
    }
    guard let recoveryDescriptor = acquiredRecoveryDescriptor else {
        return false
    }
    defer { releaseLock(descriptor: recoveryDescriptor, at: recoveryTokenURL) }
    // Name this recoverer in the token, as a holder names itself in the
    // lock: if this process dies before it releases the token, the next run
    // sees a dead owner and takes the token over at once. Without the
    // metadata the token only becomes stale with age, which is still safe.
    try? persistLockMetadata(
        ValidationCoordinatorLockMetadata(
            pid: runtime.currentProcessID(),
            createdAt: runtime.currentDate().timeIntervalSince1970,
            bootID: runtime.currentBootID()
        ),
        descriptor: recoveryDescriptor,
        path: recoveryTokenURL.path(percentEncoded: false)
    )

    guard fileManager.fileExists(atPath: path),
          lockIsStale(
              at: url,
              staleLockAgeSeconds: staleLockAgeSeconds,
              runtime: runtime
          ) else {
        return false
    }

    await runtime.beforeStaleLockRemoval(url)
    try? fileManager.removeItem(at: url)
    return fileManager.fileExists(atPath: path) == false
}

/// Whether the holder of the lock file at `url` is gone: its metadata names
/// an earlier boot or a dead PID, or, without readable metadata, the file is
/// at least `staleLockAgeSeconds` old. A known live PID is never stale.
private func lockIsStale(
    at url: URL,
    staleLockAgeSeconds: TimeInterval,
    runtime: ValidationCoordinatorRuntime
) -> Bool {
    if let metadata = loadLockMetadata(at: url) {
        // Boot-ID check wins over PID check whenever both sides have one:
        // a mismatching bootID means the holder belonged to an earlier
        // system session, so its PID is free to reuse regardless of
        // `processExists`. Legacy v1 metadata (bootID == nil) falls back
        // to PID-only liveness, identical to the old behavior.
        if let lockedBootID = metadata.bootID,
           let currentBootID = runtime.currentBootID(),
           lockedBootID != currentBootID
        {
            return true
        }
        return runtime.processExists(metadata.pid) == false
    }

    guard let ageSeconds = lockFileAgeSeconds(
        at: url.path(percentEncoded: false),
        now: runtime.currentDate()
    ) else {
        return false
    }
    return ageSeconds >= staleLockAgeSeconds
}

/// A recoverer that dies before it releases its token leaves the file
/// behind, and nothing else removes it. Takes such a token over when its
/// owner is gone by the lock's own rule (`lockIsStale`).
///
/// A live recoverer holds the token's flock from creation to release, so
/// the flock taken here excludes it, and every other run trying to take the
/// token over, for as long as this run holds it. The path must still name
/// the file that was locked: a token released and created again meanwhile
/// belongs to its new creator. A creator still between `open` and `flock`
/// leaves a young file without metadata, which is not stale; if it stalls
/// there past the stale age, its own `flock` fails while this run holds the
/// token, and its identity check fails once this run has released it.
private func takeOverAbandonedRecoveryToken(
    at url: URL,
    staleLockAgeSeconds: TimeInterval,
    runtime: ValidationCoordinatorRuntime
) -> Int32? {
    let path = url.path(percentEncoded: false)
    let descriptor = open(path, O_RDWR)
    guard descriptor >= 0 else {
        return nil
    }
    guard flock(descriptor, LOCK_EX | LOCK_NB) == 0,
          lockFile(at: path, isOpenAs: descriptor),
          lockIsStale(
              at: url,
              staleLockAgeSeconds: staleLockAgeSeconds,
              runtime: runtime
          ) else {
        close(descriptor)
        return nil
    }
    return descriptor
}

internal func lockFileAgeSeconds(at path: String, now: Date) -> TimeInterval? {
    guard let attributes = try? FileManager.default.attributesOfItem(atPath: path) else {
        return nil
    }

    let referenceDate = (attributes[.modificationDate] as? Date) ?? (attributes[.creationDate] as? Date)
    guard let referenceDate else {
        return nil
    }

    return max(0, now.timeIntervalSince(referenceDate))
}

// MARK: - Lock error types

internal struct POSIXLockError: LocalizedError {
    let code: Int32
    let path: String

    var errorDescription: String? {
        let name = errnoName(code)
        let base = "Failed to acquire validation lock at '\(path)' (errno: \(code) \(name))."
        if let hint = errnoActionHint(code) {
            return "\(base) \(hint)"
        }
        return base
    }
}

/// Maps a POSIX `errno` value to its symbolic name. Falls back to "unknown" so
/// the message stays informative even if Darwin/Glibc adds new codes.
internal func errnoName(_ code: Int32) -> String {
    switch code {
    case EACCES: return "EACCES"
    case EROFS:  return "EROFS"
    case ENOSPC: return "ENOSPC"
    case ENOENT: return "ENOENT"
    case EISDIR: return "EISDIR"
    case ENAMETOOLONG: return "ENAMETOOLONG"
    case ENOTDIR: return "ENOTDIR"
    case EEXIST: return "EEXIST"
    case EBUSY:  return "EBUSY"
    case EIO:    return "EIO"
    default:     return "unknown"
    }
}

/// Returns a one-line, actionable hint for a subset of well-known `errno`s
/// the lock-acquisition path can encounter. Returns `nil` for codes where a
/// generic message is already enough.
///
/// See `Sources/InnoDI/InnoDI.docc/lock-safety.md` for the full
/// troubleshooting guide.
internal func errnoActionHint(_ code: Int32) -> String? {
    switch code {
    case EACCES, EROFS:
        return "The directory is read-only or this process lacks write permission. " +
               "Set SPM `--scratch-path` (or DerivedData) to a writable, local filesystem."
    case ENOSPC:
        return "The filesystem is out of space. Free space on the lock directory's volume."
    case ENOENT, ENOTDIR:
        return "The lock directory does not exist. Re-run with a fresh build, or supply " +
               "`--scratch-path` to a directory that exists."
    default:
        return nil
    }
}

internal struct ValidationCoordinatorIOError: LocalizedError {
    let path: String
    let operation: String
    let underlying: Error

    var errorDescription: String? {
        "Failed to \(operation) at '\(path)': \(underlying.localizedDescription)"
    }
}

// MARK: - Filesystem safety guard

/// Bundle returned by `checkLockFilesystemSafety` when the
/// coordinator must refuse to run. The tuple shape mirrors the
/// shared-run-record path so the caller can hand it directly to
/// `finalizeOutcome` without case-by-case plumbing.
internal struct UnsafeLockFilesystemOutcome {
    let result: ValidationCommandResult
    let record: SharedValidationRunRecord
}

/// Inspects the filesystem under `lockDirectory` and decides whether
/// the coordinator should proceed.
///
/// - Returns: `nil` to mean "proceed" (safe filesystem, or operator
///   explicitly opted-in via `INNODI_ALLOW_UNSAFE_LOCK`, or the
///   detector returned `.unknown` — in the unknown case a stderr
///   warning is emitted but the run continues so we never block on a
///   filesystem we don't yet recognize). A non-`nil` value means
///   "refuse" — the bundled `result` carries an `exitCode == 1` and a
///   structured stderr block that points users at lock-safety.md.
internal func checkLockFilesystemSafety(
    lockDirectory: URL,
    allowUnsafe: Bool
) -> UnsafeLockFilesystemOutcome? {
    let classification = FilesystemTypeDetector.classify(directory: lockDirectory)

    switch classification.safetyClass {
    case .safe:
        return nil

    case .unknown:
        // We don't recognize this filesystem; emit a one-line
        // warning to stderr and proceed. The user can re-run with
        // `INNODI_ALLOW_UNSAFE_LOCK=1` to silence the warning if
        // they wish, but it never blocks.
        if !allowUnsafe {
            let identifier = classification.identifier.isEmpty
                ? "<unavailable>"
                : classification.identifier
            let message = "InnoDI: lock directory '\(lockDirectory.path(percentEncoded: false))' is on an unrecognized filesystem (\(identifier)); proceeding optimistically. See lock-safety.md.\n"
            FileHandle.standardError.write(Data(message.utf8))
        }
        return nil

    case .unsafe:
        if allowUnsafe {
            let identifier = classification.identifier.isEmpty
                ? "<unavailable>"
                : classification.identifier
            let message = "InnoDI: INNODI_ALLOW_UNSAFE_LOCK=1 set; proceeding on unsafe filesystem (\(identifier)). Concurrent builds may corrupt the shared-run cache.\n"
            FileHandle.standardError.write(Data(message.utf8))
            return nil
        }
        let stderr = unsafeFilesystemDiagnosticMessage(
            lockDirectory: lockDirectory,
            classification: classification
        )
        let result = ValidationCommandResult(exitCode: 1, stdout: "", stderr: stderr)
        let record = SharedValidationRunRecord(
            liveRunMetrics: ValidationLiveRunMetrics(
                customInitValidationMilliseconds: 0,
                semanticValidationMilliseconds: 0,
                hierarchyValidationMilliseconds: 0,
                dagValidationMilliseconds: 0
            ),
            reasonCodes: [.unsafeFilesystem],
            issues: []
        )
        return UnsafeLockFilesystemOutcome(result: result, record: record)
    }
}

internal func unsafeFilesystemDiagnosticMessage(
    lockDirectory: URL,
    classification: FilesystemClassification
) -> String {
    let identifier = classification.identifier.isEmpty
        ? "<unavailable>"
        : classification.identifier
    var lines: [String] = []
    lines.append("InnoDI refuses to acquire its validation coordinator lock on this filesystem.")
    lines.append("  path:        \(lockDirectory.path(percentEncoded: false))")
    lines.append("  filesystem:  \(identifier) (classified as unsafe)")
    lines.append("")
    lines.append("Reason:")
    lines.append("  `O_CREAT | O_EXCL` is not reliable on NFS, SMB/CIFS, and some FUSE-backed")
    lines.append("  filesystems. Two concurrent builds can both believe they own the lock,")
    lines.append("  which would corrupt the shared-run validation cache.")
    lines.append("")
    lines.append("Suggested actions:")
    lines.append("  1) Move SPM's scratch path to a local filesystem:")
    lines.append("       swift build --scratch-path /tmp/innodi-cache")
    lines.append("  2) If you understand the risk and want to proceed anyway:")
    lines.append("       INNODI_ALLOW_UNSAFE_LOCK=1 swift build")
    lines.append("")
    lines.append("Reference: https://github.com/InnoSquadCorp/InnoDI/blob/main/Sources/InnoDI/InnoDI.docc/lock-safety.md")
    return lines.joined(separator: "\n") + "\n"
}

// MARK: - Diagnostic rendering

/// Renders the stderr message used when the coordinator gives up waiting for
/// the validation lock. The previous version printed only the path and the
/// elapsed wait — users had to inspect lock files manually to find the
/// holder, the holder's age, and which env var to tune. This rendering folds
/// all of that into a single block, plus links to the lock-safety DocC
/// article.
internal func lockTimeoutDiagnosticMessage(
    lockURL: URL,
    lockPolicy: ValidationCoordinatorLockPolicy,
    recoveredStaleLock: Bool,
    runtime: ValidationCoordinatorRuntime
) -> String {
    let path = lockURL.path(percentEncoded: false)
    var lines: [String] = []
    lines.append("Timed out waiting for the InnoDI validation coordinator lock.")
    lines.append("  path:        \(path)")
    lines.append("  waited:      \(formatSeconds(lockPolicy.maxWaitSeconds))s")
    if recoveredStaleLock {
        lines.append("  note:        a stale lock was recovered during this run, but contention persisted afterwards.")
    }

    if let metadata = loadLockMetadata(at: lockURL) {
        lines.append("  holder pid:  \(metadata.pid)")
        if let age = lockFileAgeSeconds(at: path, now: runtime.currentDate()) {
            lines.append("  holder age:  \(formatSeconds(age))s")
        }
        if let bootID = metadata.bootID {
            lines.append("  boot id:     \(bootID)")
        }
    } else {
        lines.append("  holder:      <metadata unavailable — lock file missing or unreadable>")
    }

    lines.append("")
    lines.append("Suggested actions:")
    lines.append("  1) Re-run the build. Concurrent SPM/Xcode invocations are the most common cause.")
    lines.append("  2) Increase the wait window: INNODI_LOCK_TIMEOUT=<seconds> swift build  (default 30).")
    lines.append("  3) Lower the stale threshold only for locks with unreadable metadata: INNODI_STALE_LOCK_AGE=<seconds>.")
    lines.append("  4) Move SPM's scratch path off a network filesystem if the path above lives on NFS/SMB:")
    lines.append("     swift build --scratch-path /tmp/innodi-cache  (NFS and SMB are not safe by default — see lock-safety.md).")
    lines.append("")
    lines.append("Reference: https://github.com/InnoSquadCorp/InnoDI/blob/main/Sources/InnoDI/InnoDI.docc/lock-safety.md")

    return lines.joined(separator: "\n") + "\n"
}

internal func validationProcessExists(_ pid: Int32) -> Bool {
    guard pid > 0 else {
        return false
    }

    let result = kill(pid, 0)
    if result == 0 {
        return true
    }

    return errno == EPERM
}

internal func formatSeconds(_ value: TimeInterval) -> String {
    String(format: "%.2f", value)
}
