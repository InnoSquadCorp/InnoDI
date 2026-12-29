
protocol Store {
    @discardableResult func save(_ value: Int) -> Int
    @discardableResult func load() async throws -> Int
    @discardableResult func fetch() throws(Failure) -> Int
    @discardableResult func make<T>(_ value: T) -> T
    @preconcurrency func run(_ body: @escaping @Sendable () -> Void)
    @_disfavoredOverload func pick(_ value: Int) -> Int
    func pick(_ value: Int) -> String
    @available(*, deprecated) func old() -> Int
    @available(*, noasync) func blocking()
}

/// Auto-generated mock for `Store` (RFC 0001 stage 2).
final class StoreMock: Store {
    init() {
    }

    private var __innodiMockGeneration: UInt64 = 0

    struct _InnoDIMockNotStubbed: _InnoDIMockError, CustomStringConvertible {
        let selector: String
        var description: String {
            "InnoDI mock selector '\(selector)' was not stubbed before invocation."
        }
    }

    struct SaveCall {
        let generation: UInt64
        let value: Int
    }
    private(set) var saveCalls: [SaveCall] = []
    private var __innodi_saveIsStubbed = false
    private var __innodi_saveReturnValueStorage: Int?
    var saveReturnValue: Int? {
        get {
            __innodi_saveReturnValueStorage
        }
        set {
            __innodi_saveReturnValueStorage = newValue
            __innodi_saveIsStubbed = newValue != nil
        }
    }
    @discardableResult func save(_ value: Int) -> Int {
        saveCalls.append(.init(generation: __innodiMockGeneration, value: value))
        guard __innodi_saveIsStubbed else {
            preconditionFailure("saveReturnValue was not set on \(Self.self) before save was invoked")
        }
        guard let value = saveReturnValue else {
            preconditionFailure("Stub storage for Int was unexpectedly empty")
        }
        return value
    }

    struct LoadCall {
        let generation: UInt64
    }
    private(set) var loadCalls: [LoadCall] = []
    private var __innodi_loadIsStubbed = false
    private var __innodi_loadResultStorage: _InnoDIMockResult<Int, _InnoDIMockError> = .failure(_InnoDIMockNotStubbed(selector: "loadResult"))
    var loadResult: _InnoDIMockResult<Int, _InnoDIMockError> {
        get {
            __innodi_loadResultStorage
        }
        set {
            __innodi_loadResultStorage = newValue
            __innodi_loadIsStubbed = true
        }
    }
    @discardableResult func load() async throws -> Int {
        loadCalls.append(.init(generation: __innodiMockGeneration))
        return try loadResult.get()
    }

    struct FetchCall {
        let generation: UInt64
    }
    private(set) var fetchCalls: [FetchCall] = []
    private var __innodi_fetchIsStubbed = false
    private var __innodi_fetchResultStorage: _InnoDIMockResult<Int, Failure>?
    var fetchResult: _InnoDIMockResult<Int, Failure>? {
        get {
            __innodi_fetchResultStorage
        }
        set {
            __innodi_fetchResultStorage = newValue
            __innodi_fetchIsStubbed = newValue != nil
        }
    }
    @discardableResult func fetch() throws(Failure) -> Int {
        fetchCalls.append(.init(generation: __innodiMockGeneration))
        guard let result = fetchResult else {
            preconditionFailure("fetchResult was not set on \(Self.self) before fetch was invoked")
        }
        return try result.get()
    }

    struct MakeUnlabeledTCall {
        let generation: UInt64
        let value: Any
    }
    private(set) var makeUnlabeledTCalls: [MakeUnlabeledTCall] = []
    private var __innodi_makeUnlabeledTHandlerStorage: (([Any]) -> Any)?
    private var __innodi_makeUnlabeledTIsStubbed = false
    var makeUnlabeledTHandler: (([Any]) -> Any)? {
        get {
            __innodi_makeUnlabeledTHandlerStorage
        }
        set {
            __innodi_makeUnlabeledTHandlerStorage = newValue
            __innodi_makeUnlabeledTIsStubbed = newValue != nil
        }
    }
    @discardableResult func make<T>(_ value: T) -> T {
        makeUnlabeledTCalls.append(.init(generation: __innodiMockGeneration, value: value))
        guard let handler = makeUnlabeledTHandler else {
            preconditionFailure("makeUnlabeledTHandler was not set on \(Self.self) before make was invoked")
        }
        let rawValue = handler([value])
        guard let value2 = rawValue as? T else {
            preconditionFailure("makeUnlabeledTHandler returned a value that cannot be cast to T")
        }
        return value2
    }

    struct RunCall {
        let generation: UInt64
        let body: @Sendable () -> Void
    }
    private(set) var runCalls: [RunCall] = []
    @preconcurrency func run(_ body: @escaping @Sendable () -> Void) {
        runCalls.append(.init(generation: __innodiMockGeneration, body: body))
    }

    struct PickUnlabeledIntHa43bfe650a2a3ebcCall {
        let generation: UInt64
        let value: Int
    }
    private(set) var pickUnlabeledIntHa43bfe650a2a3ebcCalls: [PickUnlabeledIntHa43bfe650a2a3ebcCall] = []
    private var __innodi_pickUnlabeledIntHa43bfe650a2a3ebcIsStubbed = false
    private var __innodi_pickUnlabeledIntHa43bfe650a2a3ebcReturnValueStorage: Int?
    var pickUnlabeledIntHa43bfe650a2a3ebcReturnValue: Int? {
        get {
            __innodi_pickUnlabeledIntHa43bfe650a2a3ebcReturnValueStorage
        }
        set {
            __innodi_pickUnlabeledIntHa43bfe650a2a3ebcReturnValueStorage = newValue
            __innodi_pickUnlabeledIntHa43bfe650a2a3ebcIsStubbed = newValue != nil
        }
    }
    @_disfavoredOverload func pick(_ value: Int) -> Int {
        pickUnlabeledIntHa43bfe650a2a3ebcCalls.append(.init(generation: __innodiMockGeneration, value: value))
        guard __innodi_pickUnlabeledIntHa43bfe650a2a3ebcIsStubbed else {
            preconditionFailure("pickUnlabeledIntHa43bfe650a2a3ebcReturnValue was not set on \(Self.self) before pick was invoked")
        }
        guard let value = pickUnlabeledIntHa43bfe650a2a3ebcReturnValue else {
            preconditionFailure("Stub storage for Int was unexpectedly empty")
        }
        return value
    }

    struct PickUnlabeledIntH1359f704511cc9eaCall {
        let generation: UInt64
        let value: Int
    }
    private(set) var pickUnlabeledIntH1359f704511cc9eaCalls: [PickUnlabeledIntH1359f704511cc9eaCall] = []
    private var __innodi_pickUnlabeledIntH1359f704511cc9eaIsStubbed = false
    private var __innodi_pickUnlabeledIntH1359f704511cc9eaReturnValueStorage: String?
    var pickUnlabeledIntH1359f704511cc9eaReturnValue: String? {
        get {
            __innodi_pickUnlabeledIntH1359f704511cc9eaReturnValueStorage
        }
        set {
            __innodi_pickUnlabeledIntH1359f704511cc9eaReturnValueStorage = newValue
            __innodi_pickUnlabeledIntH1359f704511cc9eaIsStubbed = newValue != nil
        }
    }
    func pick(_ value: Int) -> String {
        pickUnlabeledIntH1359f704511cc9eaCalls.append(.init(generation: __innodiMockGeneration, value: value))
        guard __innodi_pickUnlabeledIntH1359f704511cc9eaIsStubbed else {
            preconditionFailure("pickUnlabeledIntH1359f704511cc9eaReturnValue was not set on \(Self.self) before pick was invoked")
        }
        guard let value = pickUnlabeledIntH1359f704511cc9eaReturnValue else {
            preconditionFailure("Stub storage for String was unexpectedly empty")
        }
        return value
    }

    struct OldCall {
        let generation: UInt64
    }
    private(set) var oldCalls: [OldCall] = []
    private var __innodi_oldIsStubbed = false
    private var __innodi_oldReturnValueStorage: Int?
    var oldReturnValue: Int? {
        get {
            __innodi_oldReturnValueStorage
        }
        set {
            __innodi_oldReturnValueStorage = newValue
            __innodi_oldIsStubbed = newValue != nil
        }
    }
    func old() -> Int {
        oldCalls.append(.init(generation: __innodiMockGeneration))
        guard __innodi_oldIsStubbed else {
            preconditionFailure("oldReturnValue was not set on \(Self.self) before old was invoked")
        }
        guard let value = oldReturnValue else {
            preconditionFailure("Stub storage for Int was unexpectedly empty")
        }
        return value
    }

    struct BlockingCall {
        let generation: UInt64
    }
    private(set) var blockingCalls: [BlockingCall] = []
    func blocking() {
        blockingCalls.append(.init(generation: __innodiMockGeneration))
    }

    var missingStubSelectors: [String] {
        [
            !__innodi_saveIsStubbed ? "save" : nil,
            !__innodi_loadIsStubbed ? "load" : nil,
            !__innodi_fetchIsStubbed ? "fetch" : nil,
            !__innodi_makeUnlabeledTIsStubbed ? "makeUnlabeledT" : nil,
            !__innodi_pickUnlabeledIntHa43bfe650a2a3ebcIsStubbed ? "pickUnlabeledIntHa43bfe650a2a3ebc" : nil,
            !__innodi_pickUnlabeledIntH1359f704511cc9eaIsStubbed ? "pickUnlabeledIntH1359f704511cc9ea" : nil,
            !__innodi_oldIsStubbed ? "old" : nil
        ].compactMap {
            $0
        }
    }

    var recordedCallCounts: [String: Int] {
        [
            "save": saveCalls.count,
            "load": loadCalls.count,
            "fetch": fetchCalls.count,
            "makeUnlabeledT": makeUnlabeledTCalls.count,
            "run": runCalls.count,
            "pickUnlabeledIntHa43bfe650a2a3ebc": pickUnlabeledIntHa43bfe650a2a3ebcCalls.count,
            "pickUnlabeledIntH1359f704511cc9ea": pickUnlabeledIntH1359f704511cc9eaCalls.count,
            "old": oldCalls.count,
            "blocking": blockingCalls.count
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
                "save": saveCalls.count,
                "load": loadCalls.count,
                "fetch": fetchCalls.count,
                "makeUnlabeledT": makeUnlabeledTCalls.count,
                "run": runCalls.count,
                "pickUnlabeledIntHa43bfe650a2a3ebc": pickUnlabeledIntHa43bfe650a2a3ebcCalls.count,
                "pickUnlabeledIntH1359f704511cc9ea": pickUnlabeledIntH1359f704511cc9eaCalls.count,
                "old": oldCalls.count,
                "blocking": blockingCalls.count
            ]
        )
    }

    @discardableResult
    func innoDIReset(_ scope: InnoDIResetScope) -> InnoDICallHistorySnapshot {
        let snapshot = innoDICallHistorySnapshot
        saveCalls.removeAll(keepingCapacity: false)
        loadCalls.removeAll(keepingCapacity: false)
        fetchCalls.removeAll(keepingCapacity: false)
        makeUnlabeledTCalls.removeAll(keepingCapacity: false)
        runCalls.removeAll(keepingCapacity: false)
        pickUnlabeledIntHa43bfe650a2a3ebcCalls.removeAll(keepingCapacity: false)
        pickUnlabeledIntH1359f704511cc9eaCalls.removeAll(keepingCapacity: false)
        oldCalls.removeAll(keepingCapacity: false)
        blockingCalls.removeAll(keepingCapacity: false)
        if scope == .all {
            __innodi_saveReturnValueStorage = nil
            __innodi_saveIsStubbed = false
            __innodi_loadResultStorage = .failure(_InnoDIMockNotStubbed(selector: "loadResult"))
            __innodi_loadIsStubbed = false
            __innodi_fetchResultStorage = nil
            __innodi_fetchIsStubbed = false
            __innodi_makeUnlabeledTHandlerStorage = nil
            __innodi_makeUnlabeledTIsStubbed = false
            __innodi_pickUnlabeledIntHa43bfe650a2a3ebcReturnValueStorage = nil
            __innodi_pickUnlabeledIntHa43bfe650a2a3ebcIsStubbed = false
            __innodi_pickUnlabeledIntH1359f704511cc9eaReturnValueStorage = nil
            __innodi_pickUnlabeledIntH1359f704511cc9eaIsStubbed = false
            __innodi_oldReturnValueStorage = nil
            __innodi_oldIsStubbed = false
        }
        __innodiMockGeneration &+= 1
        return snapshot
    }
}
protocol SharedStore: Sendable {
    @discardableResult func save(_ value: Int) -> Int
    @discardableResult func fetch() throws(Failure) -> Int
    @preconcurrency func run(_ body: @escaping @Sendable () -> Void)
    func touch()
}

/// Auto-generated mock for `SharedStore` (RFC 0001 stage 2).
final class SharedStoreMock: SharedStore {
    init() {
    }

    private let __innodiMockState = InnoDITesting.DIConcurrentMockState()

    struct SaveCall: Sendable {
        let generation: UInt64
        let value: Int
    }
    private let __innodi_saveCallsBox = InnoDITesting.DIConcurrentValueBox<[SaveCall]>([])
    var saveCalls: [SaveCall] {
        __innodiMockState.withCriticalRegion { _ in
            __innodi_saveCallsBox.snapshot()
        }
    }
    private let __innodi_saveReturnValueBox = InnoDITesting.DIConcurrentValueBox<Int?>(nil)
    private let __innodi_saveStubbedBox = InnoDITesting.DIConcurrentValueBox(false)
    var saveReturnValue: Int? {
        get {
            __innodiMockState.withCriticalRegion { _ in
                __innodi_saveReturnValueBox.snapshot()
            }
        }
        set {
            __innodiMockState.withCriticalRegion { _ in
                __innodi_saveReturnValueBox.replace(with: newValue)
                __innodi_saveStubbedBox.replace(with: newValue != nil)
            }
        }
    }
    @discardableResult func save(_ value: Int) -> Int {
        return __innodiMockState.withCriticalRegion { generation in
            __innodi_saveCallsBox.update {
                $0.append(.init(generation: generation, value: value))
            }
            guard __innodi_saveStubbedBox.snapshot() else {
                preconditionFailure("saveReturnValue was not set on \(Self.self) before save was invoked")
            }
            guard let value = __innodi_saveReturnValueBox.snapshot() else {
                preconditionFailure("Stub storage for Int was unexpectedly empty")
            }
            return value
        }
    }

    struct FetchCall: Sendable {
        let generation: UInt64
    }
    private let __innodi_fetchCallsBox = InnoDITesting.DIConcurrentValueBox<[FetchCall]>([])
    var fetchCalls: [FetchCall] {
        __innodiMockState.withCriticalRegion { _ in
            __innodi_fetchCallsBox.snapshot()
        }
    }
    private let __innodi_fetchResultBox = InnoDITesting.DIConcurrentValueBox<_InnoDIMockResult<Int, Failure>?>(nil)
    private let __innodi_fetchStubbedBox = InnoDITesting.DIConcurrentValueBox(false)
    var fetchResult: _InnoDIMockResult<Int, Failure>? {
        get {
            __innodiMockState.withCriticalRegion { _ in
                __innodi_fetchResultBox.snapshot()
            }
        }
        set {
            __innodiMockState.withCriticalRegion { _ in
                __innodi_fetchResultBox.replace(with: newValue)
                __innodi_fetchStubbedBox.replace(with: newValue != nil)
            }
        }
    }
    @discardableResult func fetch() throws(Failure) -> Int {
        let result = __innodiMockState.withCriticalRegion { generation in
            __innodi_fetchCallsBox.update {
                $0.append(.init(generation: generation))
            }
            return __innodi_fetchResultBox.snapshot()
        }
        guard let result else {
            preconditionFailure("fetchResult was not set on \(Self.self) before fetch was invoked")
        }
        return try result.get()
    }

    struct RunCall: Sendable {
        let generation: UInt64
        let body: @Sendable () -> Void
    }
    private let __innodi_runCallsBox = InnoDITesting.DIConcurrentValueBox<[RunCall]>([])
    var runCalls: [RunCall] {
        __innodiMockState.withCriticalRegion { _ in
            __innodi_runCallsBox.snapshot()
        }
    }
    @preconcurrency func run(_ body: @escaping @Sendable () -> Void) {
        __innodiMockState.withCriticalRegion { generation in
            __innodi_runCallsBox.update {
                $0.append(.init(generation: generation, body: body))
            }
        }
    }

    struct TouchCall: Sendable {
        let generation: UInt64
    }
    private let __innodi_touchCallsBox = InnoDITesting.DIConcurrentValueBox<[TouchCall]>([])
    var touchCalls: [TouchCall] {
        __innodiMockState.withCriticalRegion { _ in
            __innodi_touchCallsBox.snapshot()
        }
    }
    func touch() {
        __innodiMockState.withCriticalRegion { generation in
            __innodi_touchCallsBox.update {
                $0.append(.init(generation: generation))
            }
        }
    }

    var missingStubSelectors: [String] {
        __innodiMockState.withCriticalRegion { _ in
            [
                !__innodi_saveStubbedBox.snapshot() ? "save" : nil,
                !__innodi_fetchStubbedBox.snapshot() ? "fetch" : nil
            ].compactMap {
                $0
            }
        }
    }

    var recordedCallCounts: [String: Int] {
        __innodiMockState.withCriticalRegion { _ in
            [
                "save": __innodi_saveCallsBox.snapshot().count,
                "fetch": __innodi_fetchCallsBox.snapshot().count,
                "run": __innodi_runCallsBox.snapshot().count,
                "touch": __innodi_touchCallsBox.snapshot().count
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
                "save": __innodi_saveCallsBox.snapshot().count,
                "fetch": __innodi_fetchCallsBox.snapshot().count,
                "run": __innodi_runCallsBox.snapshot().count,
                "touch": __innodi_touchCallsBox.snapshot().count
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
                "save": __innodi_saveCallsBox.snapshot().count,
                "fetch": __innodi_fetchCallsBox.snapshot().count,
                "run": __innodi_runCallsBox.snapshot().count,
                "touch": __innodi_touchCallsBox.snapshot().count
                ]
            )
            __innodi_saveCallsBox.replace(with: [])
            __innodi_fetchCallsBox.replace(with: [])
            __innodi_runCallsBox.replace(with: [])
            __innodi_touchCallsBox.replace(with: [])
            if scope == .all {
                __innodi_saveReturnValueBox.replace(with: nil)
                __innodi_saveStubbedBox.replace(with: false)
                __innodi_fetchResultBox.replace(with: nil)
                __innodi_fetchStubbedBox.replace(with: false)
            }
            return snapshot
        }
    }
}