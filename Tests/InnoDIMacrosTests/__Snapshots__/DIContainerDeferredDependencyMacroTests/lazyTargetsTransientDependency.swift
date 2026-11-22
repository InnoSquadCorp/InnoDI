
struct AppContainer {
    @InnoDI._InnoDIProvideAccessor(recovery: false)
    var holder: Holder
    @InnoDI._InnoDIProvideAccessor(recovery: false)
    var service: Service

    // MARK: - Initialization
    init(holder: Holder? = nil, service: Service? = nil, _innoDITrace: DITraceContext = .disabled) {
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
        self._innoDITraceOwner_holder = _innoDITraceOwner
        self._innoDITraceOwner_service = _innoDITraceOwner
        let _innoDILazyCell_service = _InnoDIDeferredCell<Service>(member: "service")
        if let _innoDIOverride = holder {
            self._storage_holder = _innoDITraceOwner.overridden(
                member: "holder",
                value: _innoDIOverride
            )
        } else {
            let _innoDITraceSpan_holder = _innoDITraceOwner.start(
                member: "holder"
            )
            let _innoDIResolved_holder = { (service: Lazy<Service>) in
                Holder(service: service)
            }(.init {
                    _innoDILazyCell_service.resolve()
                })
            _innoDITraceOwner.finish(.success, span: _innoDITraceSpan_holder)
            self._storage_holder = _innoDIResolved_holder
        }
        self._override_service = service
        let _innoDIResolver_service: () -> Service = {
            service ?? {
                Service()
            }()
        }
        _innoDILazyCell_service.bindResolver(_innoDIResolver_service)
    }

    // MARK: - Overrides Builder
    struct Overrides {
        var holder: Holder? = nil
        var service: Service? = nil
        mutating func set<Value>(_ keyPath: Swift.WritableKeyPath<Self, Value?>, to value: Value) {
            self[keyPath: keyPath] = .some(value)
        }
        mutating func useDefault<Value>(_ keyPath: Swift.WritableKeyPath<Self, Value?>) {
            self[keyPath: keyPath] = .none
        }
    }

    typealias _InnoDIMountOverrides = Overrides

    // MARK: - Convenience Init with Overrides
    init(_innoDITrace: DITraceContext = .disabled, _ _innoDIApplyOverrides: (inout Overrides) -> Void) {
        var _innoDIOverrides = Self.Overrides()
        _innoDIApplyOverrides(&_innoDIOverrides)
        self.init(holder: _innoDIOverrides.holder, service: _innoDIOverrides.service, _innoDITrace: _innoDITrace)
    }

    // MARK: - withOverrides
    static func withOverrides<_InnoDIOperationResult>(_innoDITrace: DITraceContext = .disabled, _ _innoDIApplyOverrides: (inout Overrides) -> Void, operation _innoDIOperation: (Self) -> _InnoDIOperationResult) -> _InnoDIOperationResult {
        let _innoDIContainer = Self(_innoDITrace: _innoDITrace, _innoDIApplyOverrides)
        return _innoDIOperation(_innoDIContainer)
    }

    // MARK: - withOverrides (throws)
    static func withOverrides<_InnoDIOperationResult>(_innoDITrace: DITraceContext = .disabled, _ _innoDIApplyOverrides: (inout Overrides) -> Void, operation _innoDIOperation: (Self) throws -> _InnoDIOperationResult) throws -> _InnoDIOperationResult {
        let _innoDIContainer = Self(_innoDITrace: _innoDITrace, _innoDIApplyOverrides)
        return try _innoDIOperation(_innoDIContainer)
    }

    // MARK: - withOverrides (async)
    nonisolated(nonsending) static func withOverrides<_InnoDIOperationResult>(_innoDITrace: DITraceContext = .disabled, _ _innoDIApplyOverrides: (inout Overrides) -> Void, operation _innoDIOperation: nonisolated(nonsending) (Self) async -> _InnoDIOperationResult) async -> _InnoDIOperationResult {
        let _innoDIContainer = Self(_innoDITrace: _innoDITrace, _innoDIApplyOverrides)
        return await _innoDIOperation(_innoDIContainer)
    }

    // MARK: - withOverrides (async throws)
    nonisolated(nonsending) static func withOverrides<_InnoDIOperationResult>(_innoDITrace: DITraceContext = .disabled, _ _innoDIApplyOverrides: (inout Overrides) -> Void, operation _innoDIOperation: nonisolated(nonsending) (Self) async throws -> _InnoDIOperationResult) async throws -> _InnoDIOperationResult {
        let _innoDIContainer = Self(_innoDITrace: _innoDITrace, _innoDIApplyOverrides)
        return try await _innoDIOperation(_innoDIContainer)
    }
}