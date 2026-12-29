import InnoDITesting
import Testing

// A type named `Result` at file scope hides `Swift.Result` in this whole
// file, including the peer mocks expanded here. `fileprivate` keeps the
// shadow out of the target's other files.
fileprivate enum Result {
    case ok
}

fileprivate enum FileScopeResultFailure: Swift.Error, Equatable {
    case offline
}

@GenerateMock
fileprivate protocol FileScopeResultAPI {
    func send() throws -> Int
    func load() throws(FileScopeResultFailure) -> Int
    func clear() throws(FileScopeResultFailure)
}

@GenerateMock
fileprivate protocol SharedFileScopeResultAPI: Sendable {
    func send() throws -> Int
    func load() async throws(FileScopeResultFailure) -> Int
}

@Suite("GenerateMock next to a file-scope Result type")
struct GenerateMockFileScopeResultTests {
    private struct Failure: Swift.Error {}

    @Test("Throwing stubs keep Swift's Result")
    func throwingStubsUseSwiftResult() async throws {
        #expect(Result.ok == .ok)
        let mock = FileScopeResultAPIMock()
        mock.sendResult = .success(2)
        #expect(try mock.send() == 2)
        let slot: Swift.Result<Int, any Swift.Error> = mock.sendResult
        #expect(try slot.get() == 2)
        mock.loadResult = .failure(.offline)
        #expect(throws: FileScopeResultFailure.offline) { try mock.load() }
        mock.clearResult = .success(())
        try mock.clear()

        let shared = SharedFileScopeResultAPIMock()
        shared.sendResult = .failure(Failure())
        #expect(throws: Failure.self) { try shared.send() }
        shared.loadResult = .success(3)
        #expect(try await shared.load() == 3)
    }
}
