
struct AppContainer {
    @InnoDI._InnoDIProvideAccessor(recovery: false)
    var config: Config
    @InnoDI._InnoDIProvideAccessor(recovery: false)
    var request: Request
    @InnoDI._InnoDIProvideAccessor(recovery: false)
    var logger: RequestLogger

    // MARK: - Initialization
    init(config: Config, logger: RequestLogger? = nil, request: Request? = nil, _innoDITrace: DITraceContext = .disabled) {
        final class _InnoDIDeferredCell<T> {
            private let member: String
            private var value: T?
            private var resolver: (() -> T)?

            init(member: String) {
                self.member = member
            }

            func storeValue(_ value: T) {
                self.value = value
            }

            func bindResolver(_ resolver: @escaping () -> T) {
                self.resolver = resolver
            }

            func resolve() -> T {
                guard let value else {
                    if let resolver {
                        return resolver()
                    }
                    return InnoDI._innoDITrap("InnoDI: '\(member)' was resolved through a Lazy or Provider handle while its container was still initializing, before '\(member)' was available. Store the handle and call it only after the container's initializer returns, not in a factory or in code that a factory runs, such as the initializer of the value it constructs.")
                }
                return value
            }
        }
        let _innoDITraceOwner = _InnoDITraceOwner(
            context: _innoDITrace,
            containerType: Self.self
        )
        self._innoDITraceOwner_logger = _innoDITraceOwner
        self._innoDITraceOwner_request = _innoDITraceOwner
        let _innoDILazyCell_request = _InnoDIDeferredCell<Request>(member: "request")
        self._storage_config = config
        if let _innoDIOverride = logger {
            self._storage_logger = _innoDITraceOwner.overridden(
                member: "logger",
                value: _innoDIOverride
            )
        } else {
            let _innoDITraceSpan_logger = _innoDITraceOwner.start(
                member: "logger"
            )
            let _innoDIResolved_logger = { (request: InnoDI.Provider<Request>) in
                RequestLogger(requests: request)
            }(.init {
                    _innoDILazyCell_request.resolve()
                })
            _innoDITraceOwner.finish(.success, span: _innoDITraceSpan_logger)
            self._storage_logger = _innoDIResolved_logger
        }
        self._override_request = request
        let _innoDIResolver_request: () -> Request = {
            request ?? { (config: Config) in
                    Request(config: config)
                }(config)
        }
        _innoDILazyCell_request.bindResolver(_innoDIResolver_request)
    }

    // MARK: - Overrides Builder
    struct Overrides {
        var logger: RequestLogger? = nil
        var request: Request? = nil
        mutating func set<Value>(_ keyPath: Swift.WritableKeyPath<Self, Value?>, to value: Value) {
            self[keyPath: keyPath] = .some(value)
        }
        mutating func useDefault<Value>(_ keyPath: Swift.WritableKeyPath<Self, Value?>) {
            self[keyPath: keyPath] = .none
        }
    }

    typealias _InnoDIMountOverrides = Overrides

    // MARK: - Convenience Init with Overrides
    init(config: Config, _innoDITrace: DITraceContext = .disabled, _ _innoDIApplyOverrides: (inout Overrides) -> Void) {
        var _innoDIOverrides = Self.Overrides()
        _innoDIApplyOverrides(&_innoDIOverrides)
        self.init(config: config, logger: _innoDIOverrides.logger, request: _innoDIOverrides.request, _innoDITrace: _innoDITrace)
    }

    // MARK: - withOverrides
    static func withOverrides<_InnoDIOperationResult>(config: Config, _innoDITrace: DITraceContext = .disabled, _ _innoDIApplyOverrides: (inout Overrides) -> Void, operation _innoDIOperation: (Self) -> _InnoDIOperationResult) -> _InnoDIOperationResult {
        let _innoDIContainer = Self(config: config, _innoDITrace: _innoDITrace, _innoDIApplyOverrides)
        return _innoDIOperation(_innoDIContainer)
    }

    // MARK: - withOverrides (throws)
    static func withOverrides<_InnoDIOperationResult>(config: Config, _innoDITrace: DITraceContext = .disabled, _ _innoDIApplyOverrides: (inout Overrides) -> Void, operation _innoDIOperation: (Self) throws -> _InnoDIOperationResult) throws -> _InnoDIOperationResult {
        let _innoDIContainer = Self(config: config, _innoDITrace: _innoDITrace, _innoDIApplyOverrides)
        return try _innoDIOperation(_innoDIContainer)
    }

    // MARK: - withOverrides (async)
    nonisolated(nonsending) static func withOverrides<_InnoDIOperationResult>(config: Config, _innoDITrace: DITraceContext = .disabled, _ _innoDIApplyOverrides: (inout Overrides) -> Void, operation _innoDIOperation: nonisolated(nonsending) (Self) async -> _InnoDIOperationResult) async -> _InnoDIOperationResult {
        let _innoDIContainer = Self(config: config, _innoDITrace: _innoDITrace, _innoDIApplyOverrides)
        return await _innoDIOperation(_innoDIContainer)
    }

    // MARK: - withOverrides (async throws)
    nonisolated(nonsending) static func withOverrides<_InnoDIOperationResult>(config: Config, _innoDITrace: DITraceContext = .disabled, _ _innoDIApplyOverrides: (inout Overrides) -> Void, operation _innoDIOperation: nonisolated(nonsending) (Self) async throws -> _InnoDIOperationResult) async throws -> _InnoDIOperationResult {
        let _innoDIContainer = Self(config: config, _innoDITrace: _innoDITrace, _innoDIApplyOverrides)
        return try await _innoDIOperation(_innoDIContainer)
    }
}