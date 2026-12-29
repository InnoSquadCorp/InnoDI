import Foundation
import Testing

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

@testable import InnoDIBuildSupport

/// A run recovering a dead holder's lock first takes `<lock>.recovering`.
/// A recoverer that dies before it releases that token leaves the file
/// behind. These tests build that state with the same primitives a real
/// recoverer uses (no flock holder, optionally the recoverer's metadata) and
/// pin which later runs may take the token over and which must not.
@Suite("Recovery token takeover")
struct RecoveryTokenTakeoverTests {
    private static let deadHolderPID: Int32 = 1111
    private static let deadRecovererPID: Int32 = 2222
    private static let currentPID: Int32 = 9001

    private static func runtime(
        livePIDs: Set<Int32> = [],
        beforeStaleLockRemoval: @escaping @Sendable (URL) async -> Void = { _ in }
    ) -> ValidationCoordinatorRuntime {
        ValidationCoordinatorRuntime(
            monotonicNow: validationNow,
            currentDate: Date.init,
            sleep: validationSleep,
            currentProcessID: { currentPID },
            processExists: { livePIDs.contains($0) || $0 == currentPID },
            beforeStaleLockRemoval: beforeStaleLockRemoval
        )
    }

    private static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    private static func inode(atPath path: String) -> ino_t? {
        var info = stat()
        return stat(path, &info) == 0 ? info.st_ino : nil
    }

    /// A lock whose holder died, as a crashed validating run leaves it.
    private static func makeDeadHolderLock(in directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let lockURL = directory.appendingPathComponent("lock")
        try persistJSON(
            ValidationCoordinatorLockMetadata(
                pid: deadHolderPID,
                createdAt: Date().timeIntervalSince1970
            ),
            to: lockURL
        )
        return lockURL
    }

    /// The token a recoverer leaves when it dies: the file exists, nobody
    /// holds its flock. `ownerPID == nil` is the token an InnoDI 7.0
    /// coordinator leaves, which never recorded an owner.
    private static func leaveRecoveryToken(
        for lockURL: URL,
        ownerPID: Int32?
    ) throws -> URL {
        let tokenURL = lockURL.appendingPathExtension("recovering")
        if let ownerPID {
            try persistJSON(
                ValidationCoordinatorLockMetadata(
                    pid: ownerPID,
                    createdAt: Date().timeIntervalSince1970
                ),
                to: tokenURL
            )
        } else {
            try Data().write(to: tokenURL)
        }
        return tokenURL
    }

    @Test("A later run takes over the token of a recoverer that died, recovers the lock and validates")
    func runRecoversThroughDeadRecoverersToken() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let signature = try collectValidationSignature(
            rootPath: fixture.rootURL.path(percentEncoded: false),
            stateDirectoryPath: fixture.stateURL.path(percentEncoded: false)
        )
        let directory = fixture.stateURL.appendingPathComponent(
            sharedRunCacheKey(for: signature),
            isDirectory: true
        )
        let lockURL = try Self.makeDeadHolderLock(in: directory)
        let tokenURL = try Self.leaveRecoveryToken(
            for: lockURL,
            ownerPID: Self.deadRecovererPID
        )
        let runner = MockValidationRunner(results: [
            ValidationCommandResult(exitCode: 0, stdout: "DAG validation passed.\n", stderr: "")
        ])

        let outcome = try await ValidationCoordinator.coordinate(
            rootPath: fixture.rootURL.path(percentEncoded: false),
            toolPath: nil,
            stateDirectoryPath: fixture.stateURL.path(percentEncoded: false),
            outputDirectoryPath: fixture.outputAURL.path(percentEncoded: false),
            runner: runner,
            lockPolicy: ValidationCoordinatorLockPolicy(
                maxWaitSeconds: 0.5,
                staleLockAgeSeconds: 30,
                initialBackoffSeconds: 0.01,
                maxBackoffSeconds: 0.05
            ),
            runtime: Self.runtime()
        )

        #expect(outcome.result.exitCode == 0)
        #expect(!outcome.result.stderr.contains("Timed out waiting"))
        #expect(outcome.metricsArtifact.reasonCodes.contains(.staleLockRecovered))
        #expect(runner.invocationCount == 1)
        #expect(!Self.exists(lockURL))
        #expect(!Self.exists(tokenURL))
    }

    @Test("A token without an owner is taken over only once it is older than the stale age")
    func ownerlessTokenFollowsStaleAge() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let lockURL = try Self.makeDeadHolderLock(in: root.appendingPathComponent("signature"))
        let tokenURL = try Self.leaveRecoveryToken(for: lockURL, ownerPID: nil)
        let tokenPath = tokenURL.path(percentEncoded: false)
        let tokenInode = Self.inode(atPath: tokenPath)

        // Control: a young token without an owner may still be a recoverer
        // between creating it and recording itself. Nothing changes.
        let young = try await recoverStaleLockIfNeeded(
            at: lockURL,
            staleLockAgeSeconds: 30,
            runtime: Self.runtime()
        )
        #expect(!young)
        #expect(Self.exists(lockURL))
        #expect(Self.inode(atPath: tokenPath) == tokenInode)

        try touch(tokenURL, modifiedAt: Date().addingTimeInterval(-60))
        let old = try await recoverStaleLockIfNeeded(
            at: lockURL,
            staleLockAgeSeconds: 30,
            runtime: Self.runtime()
        )
        #expect(old)
        #expect(!Self.exists(lockURL))
        #expect(!Self.exists(tokenURL))
    }

    @Test("A recoverer records itself in the token while it recovers")
    func recovererRecordsItselfInToken() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let lockURL = try Self.makeDeadHolderLock(in: root.appendingPathComponent("signature"))
        let tokenURL = lockURL.appendingPathExtension("recovering")
        let observed = ObservedTokenOwner()

        let recovered = try await recoverStaleLockIfNeeded(
            at: lockURL,
            staleLockAgeSeconds: 30,
            runtime: Self.runtime(beforeStaleLockRemoval: { _ in
                observed.record(loadLockMetadata(at: tokenURL)?.pid)
            })
        )

        #expect(recovered)
        #expect(observed.pids == [Self.currentPID])
        #expect(!Self.exists(tokenURL))
    }

    @Test("A token whose recoverer is alive is never taken over, however old")
    func liveRecoverersTokenIsKept() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let lockURL = try Self.makeDeadHolderLock(in: root.appendingPathComponent("signature"))
        let tokenURL = lockURL.appendingPathExtension("recovering")
        let tokenPath = tokenURL.path(percentEncoded: false)

        // A live recoverer holds the token's flock and names itself.
        let token = try #require(try acquireLock(at: tokenURL))
        try persistLockMetadata(
            ValidationCoordinatorLockMetadata(pid: 3333, createdAt: Date().timeIntervalSince1970),
            descriptor: token,
            path: tokenPath
        )
        try touch(tokenURL, modifiedAt: Date().addingTimeInterval(-600))
        let tokenInode = Self.inode(atPath: tokenPath)

        let whileHeld = try await recoverStaleLockIfNeeded(
            at: lockURL,
            staleLockAgeSeconds: 30,
            runtime: Self.runtime(livePIDs: [3333])
        )
        #expect(!whileHeld)
        #expect(Self.exists(lockURL))
        #expect(Self.inode(atPath: tokenPath) == tokenInode)

        // The flock alone keeps it: even metadata that names a dead PID
        // does not let a second recoverer in while the holder holds it.
        try persistLockMetadata(
            ValidationCoordinatorLockMetadata(pid: Self.deadRecovererPID, createdAt: Date().timeIntervalSince1970),
            descriptor: token,
            path: tokenPath
        )
        let whileFlocked = try await recoverStaleLockIfNeeded(
            at: lockURL,
            staleLockAgeSeconds: 30,
            runtime: Self.runtime()
        )
        #expect(!whileFlocked)
        #expect(Self.exists(lockURL))
        #expect(Self.inode(atPath: tokenPath) == tokenInode)

        // Without the flock, metadata that names a live process still
        // keeps the token, as for the lock itself.
        try persistLockMetadata(
            ValidationCoordinatorLockMetadata(pid: 3333, createdAt: Date().timeIntervalSince1970),
            descriptor: token,
            path: tokenPath
        )
        close(token)
        try touch(tokenURL, modifiedAt: Date().addingTimeInterval(-600))
        let liveOwner = try await recoverStaleLockIfNeeded(
            at: lockURL,
            staleLockAgeSeconds: 30,
            runtime: Self.runtime(livePIDs: [3333])
        )
        #expect(!liveOwner)
        #expect(Self.exists(lockURL))
        #expect(Self.exists(tokenURL))
    }

    @Test("A second recoverer stays out while the first holds a token it took over", arguments: [true, false])
    func recoverersNeverOverlap(tokenLeftByDeadRecoverer: Bool) async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let lockURL = try Self.makeDeadHolderLock(in: root.appendingPathComponent("signature"))
        let tokenURL = lockURL.appendingPathExtension("recovering")
        if tokenLeftByDeadRecoverer {
            _ = try Self.leaveRecoveryToken(for: lockURL, ownerPID: Self.deadRecovererPID)
        }
        let second = SecondRecoveryAttempt()

        // The seam runs inside the first recoverer's critical section,
        // after it took the token and before it removes the lock.
        let recovered = try await recoverStaleLockIfNeeded(
            at: lockURL,
            staleLockAgeSeconds: 30,
            runtime: Self.runtime(beforeStaleLockRemoval: { url in
                let result = try? await recoverStaleLockIfNeeded(
                    at: url,
                    staleLockAgeSeconds: 0,
                    runtime: Self.runtime()
                )
                second.record(
                    result: result,
                    lockExists: Self.exists(url),
                    tokenExists: Self.exists(tokenURL)
                )
            })
        )

        #expect(recovered)
        #expect(second.attempts.count == 1)
        #expect(second.attempts.first?.result == false)
        #expect(second.attempts.first?.lockExists == true)
        #expect(second.attempts.first?.tokenExists == true)
        #expect(!Self.exists(lockURL))
        #expect(!Self.exists(tokenURL))
    }

    @Test("A token another run has created but not yet locked is left to its creator")
    func tokenBeingCreatedIsLeftAlone() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let lockURL = try Self.makeDeadHolderLock(in: root.appendingPathComponent("signature"))
        let tokenURL = lockURL.appendingPathExtension("recovering")
        let tokenPath = tokenURL.path(percentEncoded: false)

        // The first half of `acquireLock(at:)`: the file exists, its flock
        // and metadata do not yet.
        let creator = open(tokenPath, O_CREAT | O_EXCL | O_RDWR, S_IRUSR | S_IWUSR)
        try #require(creator >= 0)
        // Close exactly once: tests run in parallel, and a second close
        // would close whatever another test opened under the same number.
        var creatorReleased = false
        defer {
            if !creatorReleased { close(creator) }
        }

        let recovered = try await recoverStaleLockIfNeeded(
            at: lockURL,
            staleLockAgeSeconds: 30,
            runtime: Self.runtime()
        )
        #expect(!recovered)
        #expect(Self.exists(lockURL))
        #expect(Self.inode(atPath: tokenPath) == {
            var info = stat()
            return fstat(creator, &info) == 0 ? info.st_ino : nil
        }())
        // The second half succeeds, and the creator is the only holder.
        #expect(try completeLockAcquisition(descriptor: creator, path: tokenPath) == creator)
        releaseLock(descriptor: creator, at: tokenURL)
        creatorReleased = true
    }

    @Test("A creator whose token was taken over and released meanwhile does not hold it")
    func creatorOfReplacedTokenBacksOff() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let lockURL = try Self.makeDeadHolderLock(in: root.appendingPathComponent("signature"))
        let tokenURL = lockURL.appendingPathExtension("recovering")
        let tokenPath = tokenURL.path(percentEncoded: false)

        // A creator stalled between `open` and `flock` for longer than the
        // stale age. Another run takes the token over, recovers, and
        // releases it.
        let creator = open(tokenPath, O_CREAT | O_EXCL | O_RDWR, S_IRUSR | S_IWUSR)
        try #require(creator >= 0)
        var creatorClosed = false
        defer {
            if !creatorClosed { close(creator) }
        }
        try touch(tokenURL, modifiedAt: Date().addingTimeInterval(-60))
        let recovered = try await recoverStaleLockIfNeeded(
            at: lockURL,
            staleLockAgeSeconds: 30,
            runtime: Self.runtime()
        )
        #expect(recovered)
        #expect(!Self.exists(tokenURL))

        // The creator's flock now succeeds on a file no longer at the path:
        // it must report contention instead of a second holder.
        #expect(try completeLockAcquisition(descriptor: creator, path: tokenPath) == nil)
        creatorClosed = true
        let next = try #require(try acquireLock(at: tokenURL))
        releaseLock(descriptor: next, at: tokenURL)
    }

    @Test("Prune removes a directory whose recoverer died, and keeps one under live recovery")
    func pruneTakesOverDeadRecoverersToken() async throws {
        let stateURL = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: stateURL) }
        let deadDirectory = stateURL.appendingPathComponent(
            sharedRunCacheKey(for: String(repeating: "d", count: 32)),
            isDirectory: true
        )
        let deadLock = try Self.makeDeadHolderLock(in: deadDirectory)
        _ = try Self.leaveRecoveryToken(for: deadLock, ownerPID: Self.deadRecovererPID)

        let liveDirectory = stateURL.appendingPathComponent(
            sharedRunCacheKey(for: String(repeating: "e", count: 32)),
            isDirectory: true
        )
        let liveLock = try Self.makeDeadHolderLock(in: liveDirectory)
        let liveTokenURL = liveLock.appendingPathExtension("recovering")
        let liveToken = try #require(try acquireLock(at: liveTokenURL))
        defer { releaseLock(descriptor: liveToken, at: liveTokenURL) }

        try await pruneSharedRunDirectories(
            keepingDirectoryName: sharedRunCacheKey(for: String(repeating: "f", count: 32)),
            in: stateURL,
            staleLockAgeSeconds: 30,
            runtime: Self.runtime()
        )

        #expect(!Self.exists(deadDirectory))
        #expect(Self.exists(liveLock))
    }
}

private final class ObservedTokenOwner: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Int32?] = []

    var pids: [Int32?] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func record(_ pid: Int32?) {
        lock.lock()
        storage.append(pid)
        lock.unlock()
    }
}

private final class SecondRecoveryAttempt: @unchecked Sendable {
    struct Attempt: Equatable {
        let result: Bool?
        let lockExists: Bool
        let tokenExists: Bool
    }

    private let lock = NSLock()
    private var storage: [Attempt] = []

    var attempts: [Attempt] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func record(result: Bool?, lockExists: Bool, tokenExists: Bool) {
        lock.lock()
        storage.append(Attempt(result: result, lockExists: lockExists, tokenExists: tokenExists))
        lock.unlock()
    }
}
