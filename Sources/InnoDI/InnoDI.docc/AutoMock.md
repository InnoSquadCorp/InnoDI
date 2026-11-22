# Auto Mock Generation

`@GenerateMock` (RFC 0001) synthesizes a call-recording mock peer for a
protocol so tests can plug into the existing `Overrides` builder without
hand-writing the mock body. The attribute is generally available from
InnoDI 7.1.0, and semantic versioning covers the shape it generates.

## Usage

Add the `InnoDITesting` product to the test or preview-support target and
import it for the validation helpers below. It re-exports `InnoDI`, including
`@GenerateMock`. Keep this test support out of production targets.

Attach `@GenerateMock` directly to a protocol declaration:

```swift
import InnoDITesting

@GenerateMock
protocol UserService {
    var prefix: String { get set }
    func fetch(id: String) async throws -> String
    func reset()
}
```

The macro emits a peer mock class next to the protocol. The generated class
conforms to the protocol. Tests instantiate the mock, populate the stubs, and
read recorded calls back:

```swift
let mock = UserServiceMock()
mock.prefix = "test"
mock.fetchResult = .success("hello")
try DIStubValidation.requireAllStubbed(mock.missingStubSelectors)

let value = try await mock.fetch(id: "42")
#expect(value == "hello")
#expect(mock.fetchCalls.last?.id == "42")

mock.reset()
#expect(mock.resetCalls.count == 1)

let completed = mock.innoDIReset(.calls)
#expect(completed.generation == 0)
#expect(completed.recordedCallCounts["reset"] == 1)
```

## Generated shape

For each supported protocol member the macro emits the following:

* **`var prop: T { get set }`** — an exact-typed computed `var prop: T`
  backed by private optional stub storage; populate before reading.
* **`func name(args)` (sync, non-throwing)** — a `struct NameCall`
  capturing the arguments, a `private(set) var nameCalls: [NameCall]`
  list, an optional `var nameReturnValue: ReturnType?` slot, and the
  conforming method which appends to `nameCalls` and unwraps the stub. When
  a requirement already spells a type named `NameCall`, the record becomes
  `NameCall2` (or the next free suffix) so that type keeps its meaning inside
  the mock.
* **`func name(args) async`** — same as the sync case but with the
  `async` effect on the generated method.
* **`func name(args) throws -> T`** — replaces the optional return
  slot with `var nameResult: Result<T, Error> = .failure(...)` so
  tests choose between `.success(value)` and `.failure(error)` with
  one assignment. The default failure surfaces a nested
  `_InnoDIMockNotStubbed` error that prints the unstubbed selector
  name. Generated code spells the untyped error `_InnoDIMockError` and the
  slot's result `_InnoDIMockResult`, InnoDI's reserved aliases of `Error` and
  `Result`, so a type named `Error`, `Result`, or `Swift` next to the
  protocol, or a `Result` that an imported module declares, cannot capture
  them; the slot is still a `Result<T, any Error>`.
* **`func name(args) throws` (Void return)** — adds a single
  `var nameThrownError: Error?` hook the generated body re-throws when
  set. Assign `nil` explicitly to mark the success behavior as configured.
* **`func name(args) async throws -> T`** — combines the two cases.
* **`func name(args) throws(Failure) -> T`** — preserves the typed error in
  `Result<T, Failure>?`. Because the macro cannot invent an arbitrary
  `Failure`, validate `missingStubSelectors` before running the operation.
  The macro reads the clause from its syntax, so `throws (Failure)` with a
  space, a clause split across lines, and a comment inside it declare the
  same requirement, and the witness spells it `throws(Failure)`.
  `throws(any Error)` keeps a typed `Result<T, any Error>?` slot. A failure
  spelled `Never` or `Swift.Never` cannot be thrown, so the witness returns
  the stored result without `try`; a typealias of `Never` looks like any
  other type, and Swift then warns about that `try` inside the expansion.
* **Requirement attributes** — the witness repeats `@discardableResult`,
  `@preconcurrency`, and `@_disfavoredOverload` from a function requirement.
  A call on the mock then does not warn about an unused result, reports a
  non-`Sendable` capture with the same severity as a call through the
  protocol, and is not ambiguous where the protocol's overloads are not.
  `@discardableResult` on a `Void` requirement is not repeated because Swift
  already warns about it there. Deprecation, renaming, and `noasync` are not
  repeated either: tests can call the mock directly without those
  diagnostics, while calls through the protocol keep them. Actor isolation
  and platform availability follow the rules below.
* **Overloaded functions** — helper names include selector labels and parameter
  type stems so `fetch(id:)` and `fetch(page:)` do not collide.
* **Generic functions** — the generated method preserves generic clauses and
  stores an erased `([Any]) -> Any` handler, with matching `async` / `throws`
  effects when needed. Tests cast through the generic return type at the call
  boundary. Generic typed-throws requirements remain unsupported because
  erasing their handler would lose the declared failure type.
  The handler receives the caller's arguments in declaration order; a variadic
  parameter occupies one array element containing its array of values. It must
  return a value of the type requested by that particular invocation. Returning
  a different type still triggers the documented cast precondition; a handler
  cannot promise arbitrary generic results merely by returning `Any`.
  Generic requirements on a `Sendable` protocol, and requirements with a
  parameter pack (`each T`), are rejected.
* **`mutating` requirements** — supported through the generated `final class`
  mock; the synthesized method does not need to be marked `mutating`.
* **Access level** — mocks for `private` and `fileprivate` protocols inherit
  that narrow access so the generated conformance remains legal. Mocks for
  internal, package, and public protocols are internal; attaching the macro
  never expands a package's public API.
* **Escaping closure arguments** — recorded with property-safe function types
  (`@escaping` / `@autoclosure` are removed from the call-record field while
  the conforming method keeps the original parameter spelling). An
  `@autoclosure @escaping` argument stays unevaluated until the test calls the
  recorded closure. Nonescaping closures, including plain `@autoclosure`
  arguments, cannot be retained and receive an unsupported-shape diagnostic.
  Optional closures, variadic closure arrays, and C function pointers
  (`@convention(c)`) remain storable. The macro recognizes a closure only from
  the parameter's written type. A function type behind a typealias
  (`typealias Visitor = (Int) -> Void`) looks like any other named type, so
  the macro cannot tell that `_ visit: Visitor` is a nonescaping closure: it
  emits the mock, and Swift reports the escape inside the expansion. Spell the
  function type in the requirement, or write `@escaping Visitor` when
  retaining the closure is part of the contract.
* **Variadic arguments** — the requirement keeps its variadic call syntax and
  the call record stores an array, including an empty array for no arguments.
* **Ownership parameters** — `consuming`, `borrowing`, and `sending` parameter
  spellings are preserved on the witness and removed from its record field.
  Borrowing and consuming parameters are explicitly copied into call history
  and generic handler arguments. A `Sendable` mock copies `sending`
  arguments the same way before it enters its lock. Recorded values must be
  `Copyable` and `Escapable`; transfer-only results and noncopyable generic
  inputs require a hand-written mock.
* **Protocol `Self`** — witness and stored types bind to the concrete final
  mock class, including arguments stored in nested call records. This also
  permits configuring a `Self` return or property with another mock instance.
* **Concurrency** — a protocol inheriting `Sendable`, in its inheritance
  clause or as `where Self: Sendable`, receives lock-backed call and stub
  storage from the `InnoDITesting` product. Snapshots and reset-safe
  support types do not use unchecked conformance. The compiler still rejects
  non-`Sendable` arguments, results, and stored properties. Ordinary protocols
  remain single-executor mocks.
* **Actor isolation** — a protocol-level `@MainActor` annotation is copied to
  the generated mock class, keeping all mutable test state on the main actor.
  Explicit `nonisolated` protocols likewise produce `nonisolated` mocks,
  including in targets using default MainActor isolation. An unannotated
  protocol and mock in such a target remain on MainActor.
* **Availability** — the mock inherits the `@available` of the protocol and of
  its enclosing declarations. A requirement's own `@available` that only
  deprecates or renames it, or marks it `noasync`, is accepted. A platform
  version it introduces is accepted when InnoDI's minimum platforms (iOS 17,
  macOS 14, Mac Catalyst 17, tvOS 17, watchOS 10, visionOS 1), the protocol,
  or an enclosing declaration already guarantee it, since no consumer deploys
  below those. A later version, `obsoleted:`, or `unavailable` is rejected:
  the mock keeps the requirement's stubs in stored properties, which Swift
  cannot make potentially unavailable, and a macro cannot see the deployment
  target. Put that availability on the protocol instead.
* **Optional results** — optionality comes from the written type. `T?`, `T!`,
  `Optional<T>`, and `Swift.Optional<T>` are optional: `nil` assigned to their
  `nameReturnValue` slot is a configured stub, and the method returns it. `T!`
  is stored and stubbed as `T?`. A function type with an optional result, such
  as `() -> Int?`, is not optional. For a non-optional result, assigning `nil`
  leaves the stub missing. A macro cannot resolve a typealias, so a result
  spelled through one (`typealias MaybeInt = Int?`) is non-optional: assign
  `.some(nil)` to stub its `nil` result. A property setter accepts `nil` for
  every optional type, including one behind a typealias.
* **Interaction validation** — every generated mock with functions exposes
  `recordedCallCounts`. Every property, value-returning function, throwing
  function, and generic handler contributes to `missingStubSelectors` until
  its generated slot is assigned. The setup flag is separate from optional
  storage, so assigning a legitimate `nil` property or optional return marks
  that stub as configured (see the optional results above). Run
  `DIStubValidation.requireAllStubbed` before the operation, then pass the
  same selectors and `recordedCallCounts` to `DIInteractionValidation` for
  strict or recording-only verification.
* **Reset** — every non-empty generated mock exposes
  `innoDIReset(_:)`, `innoDICallHistoryGeneration`, and
  `innoDICallHistorySnapshot`. Use `.calls` to clear call history while
  retaining configured stubs, or `.all` to clear calls and return every stub
  to the missing state. Each call record includes its generation.
  `generation` is reserved for this metadata: a same-named input uses
  `generation2`, or the next available numeric suffix if that field already
  exists. The method's external argument labels stay unchanged.

## Reset and generation semantics

`innoDIReset(_:)` returns the atomic snapshot of the generation it closes,
then advances the mock to the next generation. This makes a racing call
deterministic: it appears either in the returned old-generation count or in
the new generation, never both. `innoDICallHistorySnapshot` reads the current
generation and every selector count as one aggregate operation.

For `Sendable` mocks, call recording, aggregate snapshots, stub access, and
reset share one `DIConcurrentMockState` critical region. For `@MainActor`
mocks, MainActor serialization supplies the same ordering. Ordinary mocks keep
their documented single-executor contract; callers must not access them from
multiple executors concurrently.

A method is assigned to the generation active when its call record and stub
value are captured. Work performed after that point remains part of the
invocation that already started; reset does not cancel arbitrary user work.
`.calls` preserves every stub and setup flag. `.all` resets the backing value
and setup flag together, so `missingStubSelectors` reports the member again
after reset. Method helpers and private storage are disambiguated from protocol
requirements, and call records from the types that requirements spell.
Collisions with the fixed aggregate API (`recordedCallCounts`,
`missingStubSelectors`, and the public reset/history members) fail closed.
Parameter names such as `handler` and `generation` remain valid; generated
locals cannot replace their values. Inspect the expansion when referring to a
disambiguated helper; its name is part of the generated shape.

## Currently unsupported

The macro intentionally rejects the following requirements with a
`mock.unsupported-member` warning. InnoDI does not synthesize a partial mock
when any of these appear, because that would generate a broken conformance:

* `static` and `class` requirements (RFC 0001 stage 4).
* Custom global-actor protocols and individually actor-isolated requirements.
  Protocol-level `@MainActor` is supported. A macro sees attribute names, not
  their declarations, so it recognizes a custom global actor by a name that
  ends in `Actor` (`@DatabaseActor`, `@Feature.SessionActor`). A global actor
  named otherwise is not recognized: the mock is emitted without that
  attribute, and Swift infers the mock's isolation from the conformance, so
  test code must reach the mock on that actor.
* `init` requirements, `typealias` members, and members inside `#if` blocks.
  The diagnostic names a `#if` block by its first requirement and its
  condition, such as `debugOnly (inside #if DEBUG)`.
* Function requirement modifiers other than `mutating`, including
  `nonisolated`, `borrowing`, and `consuming`.
* `subscript` requirements (no stable lowering yet).
* `inout` parameters (call-record storage would need a copy policy).
* Nonescaping closure parameters, including nonescaping `@autoclosure`.
  Do not change a protocol to `@escaping` unless retaining that closure is
  actually part of its intended contract; use a hand-written mock otherwise.
* `sending` results: retained stubs cannot promise a fresh disconnected value
  on every call. Explicitly noncopyable or nonescapable generic parameters
  cannot be stored in the generated call history either.
* `rethrows` requirements. Typed `throws(ErrorType)` is supported for
  non-generic requirements; generic typed-throws requirements fail at the
  source attribute instead of emitting a partial conformance.
* Generic requirements on a `Sendable` protocol, and parameter packs
  (`each T`).
* Opaque `some` return types, and `some` anywhere in a non-generic
  requirement's parameter types, such as `[some Sequence<Int>]`.
* A requirement's own platform `@available` beyond InnoDI's minimum platforms
  and the protocol's availability (see Availability above).
* Associated types — hand-roll those mocks. RFC 0010 tracks the pinning and
  cross-module resolution path.
* Protocol inheritance other than `AnyObject` and `Sendable`, whether written
  in the inheritance clause or as `where Self: Parent`, and any other protocol
  `where` requirement. Attached peer macros cannot inspect inherited
  requirements across files or modules, so InnoDI fails closed instead of
  emitting a mock with a potentially incomplete conformance.

Generated code spells the other standard types it uses, `String`, `Int`,
`UInt64`, `Void`, `Sendable`, `Equatable`, and `CustomStringConvertible`,
without a module prefix, because `Swift.` breaks next to a type named `Swift`.
A type with one of these names that is visible where the protocol is
declared, such as a nested `struct String`, captures that spelling, and the
mock fails to compile inside the expansion. Rename the type or declare the
protocol outside its scope. `Error` and `Result` go through the reserved
aliases described above and are not affected.

If the protocol declares no members at all, the macro emits the
informational `mock.experimental-skeleton` note so adopters can confirm
the macro plugin saw the attribute.

## Diagnostics

| Code | Severity | Cause |
|---|---|---|
| `mock.requires-protocol` | error | `@GenerateMock` was attached to something other than a protocol declaration. |
| `mock.experimental-skeleton` | note | The protocol has no members; the macro emits an empty mock skeleton. |
| `mock.unsupported-member` | warning | One or more protocol members prevent synthesis; the listed names appear in the diagnostic message. |

The DiagnosticsGuide article lists every InnoDI diagnostic with the same
codes and links back to the recovery action.

## When InnoDI's mock isn't enough

`@GenerateMock` deliberately covers only the protocol shapes that InnoDI can
synthesize without leaving the call site ambiguous. When a test case lands on
one of the unsupported requirements above — associated types, `subscript`,
`inout`, `rethrows`, opaque returns, `static`/`class` members — the recommended
path is to reach for an external mocking framework rather than to extend the
generated shape inline.

A few starting points that work well alongside InnoDI:

* Third-party libraries supporting protocol-witness or partial-mock patterns
  are a good fit when the protocol needs `static` requirements,
  custom global actors, or associated-type binding.
* Hand-written conforming structs/classes remain the lightest option for
  small protocols; the macro is meant to remove repetitive boilerplate, not
  to replace one-off conformances.
* For rapidly evolving protocols still under design, prefer a hand-rolled mock
  until the API stabilizes; once the shape settles, swapping in
  `@GenerateMock` is mechanical.

The InnoDI overrides builder accepts any conforming instance, so the choice
of mock library is independent of the container surface. Keep external mocks
in test targets only and pin the version separately from `InnoDI`; the
generated and hand-written paths can coexist without affecting graph
validation.

## Stability

* `@GenerateMock` is generally available from InnoDI 7.1.0. Semantic
  versioning covers the attribute and the *generated* member shape: storage
  names, helper struct names, and the recorded-call members. A change to that
  shape needs a major version.
* The diagnostic code `mock.experimental-skeleton` keeps its name, because
  diagnostic codes are stable identifiers.
* A requirement listed under "Currently unsupported" stays rejected. Supporting
  one later is additive.
* The `bundleWithOverrides:` parameter from RFC 0001 remains reserved for a
  later stage. `Sendable` behavior is inferred from protocol inheritance so
  isolation cannot drift from the production contract.

## See Also

- [RFC 0001 — Macro-driven mock generation](https://github.com/InnoSquadCorp/InnoDI/blob/main/docs/rfcs/0001-macro-mock-generation.md)
- <doc:DiagnosticsGuide>
- <doc:Validation>
