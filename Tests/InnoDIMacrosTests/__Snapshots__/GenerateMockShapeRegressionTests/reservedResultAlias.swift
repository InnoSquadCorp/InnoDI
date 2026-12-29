enum Search {
    struct Result { let id: Int 
}
    enum Failure: Swift.Error { case offline 
}
    protocol Engine {
        func count() -> Int
        func find() throws -> Int
        func first() throws(Failure) -> Int
        func clear() throws(Failure)
    }

    /// Auto-generated mock for `Engine` (RFC 0001 stage 2).
    final class EngineMock: Engine {
        init() {
        }

        private var __innodiMockGeneration: UInt64 = 0

        struct _InnoDIMockNotStubbed: _InnoDIMockError, CustomStringConvertible {
            let selector: String
            var description: String {
                "InnoDI mock selector '\(selector)' was not stubbed before invocation."
            }
        }

        struct CountCall {
            let generation: UInt64
        }
        private(set) var countCalls: [CountCall] = []
        private var __innodi_countIsStubbed = false
        private var __innodi_countReturnValueStorage: Int?
        var countReturnValue: Int? {
            get {
                __innodi_countReturnValueStorage
            }
            set {
                __innodi_countReturnValueStorage = newValue
                __innodi_countIsStubbed = newValue != nil
            }
        }
        func count() -> Int {
            countCalls.append(.init(generation: __innodiMockGeneration))
            guard __innodi_countIsStubbed else {
                preconditionFailure("countReturnValue was not set on \(Self.self) before count was invoked")
            }
            guard let value = countReturnValue else {
                preconditionFailure("Stub storage for Int was unexpectedly empty")
            }
            return value
        }

        struct FindCall {
            let generation: UInt64
        }
        private(set) var findCalls: [FindCall] = []
        private var __innodi_findIsStubbed = false
        private var __innodi_findResultStorage: _InnoDIMockResult<Int, _InnoDIMockError> = .failure(_InnoDIMockNotStubbed(selector: "findResult"))
        var findResult: _InnoDIMockResult<Int, _InnoDIMockError> {
            get {
                __innodi_findResultStorage
            }
            set {
                __innodi_findResultStorage = newValue
                __innodi_findIsStubbed = true
            }
        }
        func find() throws -> Int {
            findCalls.append(.init(generation: __innodiMockGeneration))
            return try findResult.get()
        }

        struct FirstCall {
            let generation: UInt64
        }
        private(set) var firstCalls: [FirstCall] = []
        private var __innodi_firstIsStubbed = false
        private var __innodi_firstResultStorage: _InnoDIMockResult<Int, Failure>?
        var firstResult: _InnoDIMockResult<Int, Failure>? {
            get {
                __innodi_firstResultStorage
            }
            set {
                __innodi_firstResultStorage = newValue
                __innodi_firstIsStubbed = newValue != nil
            }
        }
        func first() throws(Failure) -> Int {
            firstCalls.append(.init(generation: __innodiMockGeneration))
            guard let result = firstResult else {
                preconditionFailure("firstResult was not set on \(Self.self) before first was invoked")
            }
            return try result.get()
        }

        struct ClearCall {
            let generation: UInt64
        }
        private(set) var clearCalls: [ClearCall] = []
        private var __innodi_clearIsStubbed = false
        private var __innodi_clearResultStorage: _InnoDIMockResult<Void, Failure>?
        var clearResult: _InnoDIMockResult<Void, Failure>? {
            get {
                __innodi_clearResultStorage
            }
            set {
                __innodi_clearResultStorage = newValue
                __innodi_clearIsStubbed = newValue != nil
            }
        }
        func clear() throws(Failure) {
            clearCalls.append(.init(generation: __innodiMockGeneration))
            guard let result = clearResult else {
                preconditionFailure("clearResult was not set on \(Self.self) before clear was invoked")
            }
            return try result.get()
        }

        var missingStubSelectors: [String] {
            [
                !__innodi_countIsStubbed ? "count" : nil,
                !__innodi_findIsStubbed ? "find" : nil,
                !__innodi_firstIsStubbed ? "first" : nil,
                !__innodi_clearIsStubbed ? "clear" : nil
            ].compactMap {
                $0
            }
        }

        var recordedCallCounts: [String: Int] {
            [
                "count": countCalls.count,
                "find": findCalls.count,
                "first": firstCalls.count,
                "clear": clearCalls.count
            ]
        }

        enum InnoDIResetScope: Sendable {
            case calls
            case all
        }

        struct InnoDICallHistorySnapshot: Equatable, Sendable {
            let generation: UInt64
            let recordedCallCounts: [String: Int]
        }

        var innoDICallHistoryGeneration: UInt64 {
            __innodiMockGeneration
        }

        var innoDICallHistorySnapshot: InnoDICallHistorySnapshot {
            .init(
                generation: __innodiMockGeneration,
                recordedCallCounts: [
                    "count": countCalls.count,
                    "find": findCalls.count,
                    "first": firstCalls.count,
                    "clear": clearCalls.count
                ]
            )
        }

        @discardableResult
        func innoDIReset(_ scope: InnoDIResetScope) -> InnoDICallHistorySnapshot {
            let snapshot = innoDICallHistorySnapshot
            countCalls.removeAll(keepingCapacity: false)
            findCalls.removeAll(keepingCapacity: false)
            firstCalls.removeAll(keepingCapacity: false)
            clearCalls.removeAll(keepingCapacity: false)
            if scope == .all {
                __innodi_countReturnValueStorage = nil
                __innodi_countIsStubbed = false
                __innodi_findResultStorage = .failure(_InnoDIMockNotStubbed(selector: "findResult"))
                __innodi_findIsStubbed = false
                __innodi_firstResultStorage = nil
                __innodi_firstIsStubbed = false
                __innodi_clearResultStorage = nil
                __innodi_clearIsStubbed = false
            }
            __innodiMockGeneration &+= 1
            return snapshot
        }
    }
    protocol SharedEngine: Sendable {
        func count() -> Int
        func find() throws -> Int
        func first() throws(Failure) -> Int
        func clear() throws(Failure)
    }

    /// Auto-generated mock for `SharedEngine` (RFC 0001 stage 2).
    final class SharedEngineMock: SharedEngine {
        init() {
        }

        private let __innodiMockState = InnoDITesting.DIConcurrentMockState()

        struct _InnoDIMockNotStubbed: _InnoDIMockError, CustomStringConvertible {
            let selector: String
            var description: String {
                "InnoDI mock selector '\(selector)' was not stubbed before invocation."
            }
        }

        struct CountCall: Sendable {
            let generation: UInt64
        }
        private let __innodi_countCallsBox = InnoDITesting.DIConcurrentValueBox<[CountCall]>([])
        var countCalls: [CountCall] {
            __innodiMockState.withCriticalRegion { _ in
                __innodi_countCallsBox.snapshot()
            }
        }
        private let __innodi_countReturnValueBox = InnoDITesting.DIConcurrentValueBox<Int?>(nil)
        private let __innodi_countStubbedBox = InnoDITesting.DIConcurrentValueBox(false)
        var countReturnValue: Int? {
            get {
                __innodiMockState.withCriticalRegion { _ in
                    __innodi_countReturnValueBox.snapshot()
                }
            }
            set {
                __innodiMockState.withCriticalRegion { _ in
                    __innodi_countReturnValueBox.replace(with: newValue)
                    __innodi_countStubbedBox.replace(with: newValue != nil)
                }
            }
        }
        func count() -> Int {
            return __innodiMockState.withCriticalRegion { generation in
                __innodi_countCallsBox.update {
                    $0.append(.init(generation: generation))
                }
                guard __innodi_countStubbedBox.snapshot() else {
                    preconditionFailure("countReturnValue was not set on \(Self.self) before count was invoked")
                }
                guard let value = __innodi_countReturnValueBox.snapshot() else {
                    preconditionFailure("Stub storage for Int was unexpectedly empty")
                }
                return value
            }
        }

        struct FindCall: Sendable {
            let generation: UInt64
        }
        private let __innodi_findCallsBox = InnoDITesting.DIConcurrentValueBox<[FindCall]>([])
        var findCalls: [FindCall] {
            __innodiMockState.withCriticalRegion { _ in
                __innodi_findCallsBox.snapshot()
            }
        }
        private let __innodi_findResultBox = InnoDITesting.DIConcurrentValueBox<_InnoDIMockResult<Int, _InnoDIMockError>>(.failure(_InnoDIMockNotStubbed(selector: "findResult")))
        private let __innodi_findStubbedBox = InnoDITesting.DIConcurrentValueBox(false)
        var findResult: _InnoDIMockResult<Int, _InnoDIMockError> {
            get {
                __innodiMockState.withCriticalRegion { _ in
                    __innodi_findResultBox.snapshot()
                }
            }
            set {
                __innodiMockState.withCriticalRegion { _ in
                    __innodi_findResultBox.replace(with: newValue)
                    __innodi_findStubbedBox.replace(with: true)
                }
            }
        }
        func find() throws -> Int {
            let result = __innodiMockState.withCriticalRegion { generation in
                __innodi_findCallsBox.update {
                    $0.append(.init(generation: generation))
                }
                return __innodi_findResultBox.snapshot()
            }
            return try result.get()
        }

        struct FirstCall: Sendable {
            let generation: UInt64
        }
        private let __innodi_firstCallsBox = InnoDITesting.DIConcurrentValueBox<[FirstCall]>([])
        var firstCalls: [FirstCall] {
            __innodiMockState.withCriticalRegion { _ in
                __innodi_firstCallsBox.snapshot()
            }
        }
        private let __innodi_firstResultBox = InnoDITesting.DIConcurrentValueBox<_InnoDIMockResult<Int, Failure>?>(nil)
        private let __innodi_firstStubbedBox = InnoDITesting.DIConcurrentValueBox(false)
        var firstResult: _InnoDIMockResult<Int, Failure>? {
            get {
                __innodiMockState.withCriticalRegion { _ in
                    __innodi_firstResultBox.snapshot()
                }
            }
            set {
                __innodiMockState.withCriticalRegion { _ in
                    __innodi_firstResultBox.replace(with: newValue)
                    __innodi_firstStubbedBox.replace(with: newValue != nil)
                }
            }
        }
        func first() throws(Failure) -> Int {
            let result = __innodiMockState.withCriticalRegion { generation in
                __innodi_firstCallsBox.update {
                    $0.append(.init(generation: generation))
                }
                return __innodi_firstResultBox.snapshot()
            }
            guard let result else {
                preconditionFailure("firstResult was not set on \(Self.self) before first was invoked")
            }
            return try result.get()
        }

        struct ClearCall: Sendable {
            let generation: UInt64
        }
        private let __innodi_clearCallsBox = InnoDITesting.DIConcurrentValueBox<[ClearCall]>([])
        var clearCalls: [ClearCall] {
            __innodiMockState.withCriticalRegion { _ in
                __innodi_clearCallsBox.snapshot()
            }
        }
        private let __innodi_clearResultBox = InnoDITesting.DIConcurrentValueBox<_InnoDIMockResult<Void, Failure>?>(nil)
        private let __innodi_clearStubbedBox = InnoDITesting.DIConcurrentValueBox(false)
        var clearResult: _InnoDIMockResult<Void, Failure>? {
            get {
                __innodiMockState.withCriticalRegion { _ in
                    __innodi_clearResultBox.snapshot()
                }
            }
            set {
                __innodiMockState.withCriticalRegion { _ in
                    __innodi_clearResultBox.replace(with: newValue)
                    __innodi_clearStubbedBox.replace(with: newValue != nil)
                }
            }
        }
        func clear() throws(Failure) {
            let result = __innodiMockState.withCriticalRegion { generation in
                __innodi_clearCallsBox.update {
                    $0.append(.init(generation: generation))
                }
                return __innodi_clearResultBox.snapshot()
            }
            guard let result else {
                preconditionFailure("clearResult was not set on \(Self.self) before clear was invoked")
            }
            return try result.get()
        }

        var missingStubSelectors: [String] {
            __innodiMockState.withCriticalRegion { _ in
                [
                    !__innodi_countStubbedBox.snapshot() ? "count" : nil,
                    !__innodi_findStubbedBox.snapshot() ? "find" : nil,
                    !__innodi_firstStubbedBox.snapshot() ? "first" : nil,
                    !__innodi_clearStubbedBox.snapshot() ? "clear" : nil
                ].compactMap {
                    $0
                }
            }
        }

        var recordedCallCounts: [String: Int] {
            __innodiMockState.withCriticalRegion { _ in
                [
                    "count": __innodi_countCallsBox.snapshot().count,
                    "find": __innodi_findCallsBox.snapshot().count,
                    "first": __innodi_firstCallsBox.snapshot().count,
                    "clear": __innodi_clearCallsBox.snapshot().count
                ]
            }
        }

        enum InnoDIResetScope: Sendable {
            case calls
            case all
        }

        struct InnoDICallHistorySnapshot: Equatable, Sendable {
            let generation: UInt64
            let recordedCallCounts: [String: Int]
        }

        var innoDICallHistoryGeneration: UInt64 {
            __innodiMockState.withCriticalRegion {
                $0
            }
        }

        var innoDICallHistorySnapshot: InnoDICallHistorySnapshot {
            __innodiMockState.withCriticalRegion { generation in
                .init(
                    generation: generation,
                    recordedCallCounts: [
                    "count": __innodi_countCallsBox.snapshot().count,
                    "find": __innodi_findCallsBox.snapshot().count,
                    "first": __innodi_firstCallsBox.snapshot().count,
                    "clear": __innodi_clearCallsBox.snapshot().count
                    ]
                )
            }
        }

        @discardableResult
        func innoDIReset(_ scope: InnoDIResetScope) -> InnoDICallHistorySnapshot {
            __innodiMockState.reset { generation in
                let snapshot: InnoDICallHistorySnapshot = .init(
                    generation: generation,
                    recordedCallCounts: [
                    "count": __innodi_countCallsBox.snapshot().count,
                    "find": __innodi_findCallsBox.snapshot().count,
                    "first": __innodi_firstCallsBox.snapshot().count,
                    "clear": __innodi_clearCallsBox.snapshot().count
                    ]
                )
                __innodi_countCallsBox.replace(with: [])
                __innodi_findCallsBox.replace(with: [])
                __innodi_firstCallsBox.replace(with: [])
                __innodi_clearCallsBox.replace(with: [])
                if scope == .all {
                    __innodi_countReturnValueBox.replace(with: nil)
                    __innodi_countStubbedBox.replace(with: false)
                    __innodi_findResultBox.replace(with: .failure(_InnoDIMockNotStubbed(selector: "findResult")))
                    __innodi_findStubbedBox.replace(with: false)
                    __innodi_firstResultBox.replace(with: nil)
                    __innodi_firstStubbedBox.replace(with: false)
                    __innodi_clearResultBox.replace(with: nil)
                    __innodi_clearStubbedBox.replace(with: false)
                }
                return snapshot
            }
        }
    }
}