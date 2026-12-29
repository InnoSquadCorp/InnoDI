import Foundation
import Testing

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

@testable import InnoDIBuildSupport

/// Interleavings of one run's cache prune with another run that holds,
/// creates, recovers or waits for the lock of the pruned directory. Every
/// test stops the second run at a seam (its backoff sleep, or a state built
/// with the same primitives) instead of racing two processes.
@Suite("Shared-run prune races")
struct SharedRunPruneRaceTests {
    private static let otherSignatureDirectory = sharedRunCacheKey(
        for: String(repeating: "f", count: 32)
    )

    private static func runtime(
        livePIDs: Set<Int32> = [],
        sleep: @escaping @Sendable (TimeInterval) async throws -> Void = validationSleep
    ) -> ValidationCoordinatorRuntime {
        ValidationCoordinatorRuntime(
            monotonicNow: validationNow,
            currentDate: Date.init,
            sleep: sleep,
            currentProcessID: { 9001 },
            processExists: { livePIDs.contains($0) || $0 == 9001 }
        )
    }

    private static func prune(
        keeping name: String = otherSignatureDirectory,
        in stateURL: URL,
        staleLockAgeSeconds: TimeInterval = 30,
        livePIDs: Set<Int32> = []
    ) async throws {
        try await pruneSharedRunDirectories(
            keepingDirectoryName: name,
            in: stateURL,
            staleLockAgeSeconds: staleLockAgeSeconds,
            runtime: runtime(livePIDs: livePIDs)
        )
    }

    private static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    private static func inode(atPath path: String) -> ino_t? {
        var info = stat()
        return stat(path, &info) == 0 ? info.st_ino : nil
    }

    private static func inode(of descriptor: Int32) -> ino_t? {
        var info = stat()
        return fstat(descriptor, &info) == 0 ? info.st_ino : nil
    }

    @Test("A run waiting for a holder validates after another signature prunes its directory")
    func waitingRunSurvivesPruneOfItsDirectory() async throws {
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
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let lockURL = directory.appendingPathComponent("lock")
        let holder = try #require(try acquireLock(at: lockURL))
        try persistLockMetadata(
            ValidationCoordinatorLockMetadata(pid: 4242, createdAt: Date().timeIntervalSince1970),
            descriptor: holder,
            path: lockURL.path(percentEncoded: false)
        )

        // At the waiting run's first backoff the holder finishes without
        // publishing a result, and a run with another signature prunes.
        let interleaving = FirstCallFlag()
        let stateURL = fixture.stateURL
        let runtime = Self.runtime(livePIDs: [4242]) { _ in
            guard interleaving.signalIfFirst() else { return }
            releaseLock(descriptor: holder, at: lockURL)
            try await Self.prune(in: stateURL, livePIDs: [4242])
        }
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
                maxWaitSeconds: 5,
                staleLockAgeSeconds: 30,
                initialBackoffSeconds: 0.01,
                maxBackoffSeconds: 0.01
            ),
            runtime: runtime
        )

        #expect(interleaving.isSignaled)
        #expect(outcome.result.exitCode == 0)
        #expect(!outcome.wasCached)
        #expect(runner.invocationCount == 1)
        #expect(Self.exists(directory.appendingPathComponent("result.json")))
        #expect(!Self.exists(lockURL))
    }

    @Test("Prune leaves a directory whose lock another run has created but not yet locked")
    func pruneLeavesLockBeingCreated() async throws {
        let stateURL = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: stateURL) }
        let directory = stateURL.appendingPathComponent(
            sharedRunCacheKey(for: String(repeating: "a", count: 32)),
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let lockPath = directory.appendingPathComponent("lock").path(percentEncoded: false)

        // The first half of `acquireLock(at:)`: the file exists, the flock
        // does not yet.
        let creator = open(lockPath, O_CREAT | O_EXCL | O_RDWR, S_IRUSR | S_IWUSR)
        try #require(creator >= 0)
        // Close exactly once: tests run in parallel, and a second close
        // would close whatever another test opened under the same number.
        var creatorReleased = false
        defer {
            if !creatorReleased { close(creator) }
        }

        try await Self.prune(in: stateURL)

        #expect(Self.exists(directory))
        #expect(Self.inode(atPath: lockPath) == Self.inode(of: creator))
        // The second half succeeds, and the creator is the only holder.
        #expect(flock(creator, LOCK_EX | LOCK_NB) == 0)
        let second = try acquireLock(at: URL(fileURLWithPath: lockPath))
        #expect(second == nil)
        if let second { close(second) }

        // Control: once the creator releases, the directory is pruned.
        releaseLock(descriptor: creator, at: URL(fileURLWithPath: lockPath))
        creatorReleased = true
        try await Self.prune(in: stateURL)
        #expect(!Self.exists(directory))
    }

    @Test("Prune leaves a directory while another run recovers its dead holder's lock")
    func pruneLeavesRecoveryInProgress() async throws {
        let stateURL = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: stateURL) }
        let directory = stateURL.appendingPathComponent(
            sharedRunCacheKey(for: String(repeating: "b", count: 32)),
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let lockURL = directory.appendingPathComponent("lock")
        try persistJSON(
            ValidationCoordinatorLockMetadata(pid: 1111, createdAt: Date().timeIntervalSince1970),
            to: lockURL
        )
        let tokenURL = lockURL.appendingPathExtension("recovering")
        let token = try #require(try acquireLock(at: tokenURL))

        try await Self.prune(in: stateURL)
        #expect(Self.exists(lockURL))

        // Control: with the recovery finished, the dead holder's directory
        // is pruned.
        releaseLock(descriptor: token, at: tokenURL)
        try await Self.prune(in: stateURL)
        #expect(!Self.exists(directory))
    }

    @Test("Prune keeps a recent lock without metadata and removes one past the stale age")
    func pruneAppliesStaleAgeToLocksWithoutMetadata() async throws {
        let stateURL = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: stateURL) }
        let directory = stateURL.appendingPathComponent(
            sharedRunCacheKey(for: String(repeating: "c", count: 32)),
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let lockURL = directory.appendingPathComponent("lock")
        try Data().write(to: lockURL)

        try await Self.prune(in: stateURL, staleLockAgeSeconds: 30)
        #expect(Self.exists(lockURL))

        try touch(lockURL, modifiedAt: Date().addingTimeInterval(-60))
        try await Self.prune(in: stateURL, staleLockAgeSeconds: 30)
        #expect(!Self.exists(directory))
    }

    @Test("Prune deletes a directory an earlier prune moved but did not delete")
    func pruneDeletesLeftoverMovedDirectory() async throws {
        let stateURL = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: stateURL) }
        let leftover = stateURL.appendingPathComponent(
            prunedSharedRunDirectoryPrefix + UUID().uuidString,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: leftover, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: leftover.appendingPathComponent("result.json"))
        let unrelated = stateURL.appendingPathComponent(".unrelated", isDirectory: true)
        try FileManager.default.createDirectory(at: unrelated, withIntermediateDirectories: true)

        try await Self.prune(in: stateURL)

        #expect(!Self.exists(leftover))
        #expect(Self.exists(unrelated))
    }
}

private final class FirstCallFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var signaled = false

    var isSignaled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return signaled
    }

    /// Returns `true` exactly once.
    func signalIfFirst() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !signaled else { return false }
        signaled = true
        return true
    }
}
