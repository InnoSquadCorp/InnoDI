# Owned Asynchronous Preparation

Use ``DIAsyncScope`` when asynchronous construction needs an explicit owner,
observable status, cancellation, and retry. A scope coalesces concurrent
waiters into one operation. Cancelling a waiter cancels only that wait;
calling ``DIAsyncScope/close()`` cancels the owned operation, resumes all
waiters, and permanently prevents new work.

```swift
let profile = DIAsyncScope(providerID: "App.profile") {
    try await loadProfile()
}

let status = await profile.prepare()
try Task.checkCancellation()
guard status.state == .ready else { return }
```

``DIAsyncPreparationPlan`` validates an explicit provider dependency graph
and prepares only a requested provider plus its transitive dependencies. If a
dependency fails, downstream nodes stay idle and appear as `blocked` with the
provider IDs that blocked them. Unrelated providers do not start.

```swift
let plan = try DIAsyncPreparationPlan(nodes: [
    DIAsyncPreparationNode(provider: session),
    DIAsyncPreparationNode(
        provider: profile,
        dependencies: ["App.session"]
    ),
])
let report = try await plan.prepare(["App.profile"])
```

Use ``DIAsyncPreparationPlan/retry(_:)`` after a selected preparation reports
`failed` or `cancelled`. The plan advances the failed provider and its selected
downstream dependants together, while preserving ready parent dependencies.
It rejects a retry before changing anything when an affected provider is still
running or has been closed. That includes a downstream provider whose operation
still awaits a provider you just cancelled: ``DIAsyncScope/cancel()`` moves only
its own scope to `cancelled` before it returns, and the downstream scope becomes
`cancelled` when its own operation returns. Before retrying, cancel the running
downstream scopes as well, or await a `value()` read of each, which throws
`CancellationError` once that scope has settled. Call ``DIAsyncScope/retry()``
directly only after that individual scope fails or its owned operation is
cancelled.

Retry reserves every selected `DIAsyncScope` in stable provider-ID order before
reading its state. All affected generations commit before reservations are
released. Competing `value`, `status`, standalone reset/retry, completion, and
`close` operations respect that boundary. Cancellation before commit releases
the reservations without resetting anything; cancellation during commit cannot
leave only part of the set advanced. Preparation after commit is still ordinary
cancellable work and can report failure, cancellation, or closure.

Custom `DIAsyncPreparing` implementations still support plan preparation and
close. They must cooperate with cancellation: the plan can check cancellation
only after an awaited custom method returns. Plan retry rejects a selected custom implementation with
`nonTransactionalProvider` before mutation; a custom throwing reset cannot
provide the library's atomic generation contract. Wrap owned work in
`DIAsyncScope` to participate in transactional retry.

`DIAsyncScope.resetForSubgraphRetry()` is explicitly `async throws`, including
concrete, existential, and generic calls. It resets idle, ready, failed, or
cancelled scopes, but rejects running/closed scopes. It is distinct from the
failure-only `retry()`. Status, retry, reset, and close are asynchronous even
inside actor-isolated code because they may await a reservation.

A task that is already cancelled does not start a factory. Cancelling one
waiter or preparation request does not cancel shared owner work. The nonthrowing
scope `prepare()` returns the actual provider state, which may remain idle,
running, or ready. The throwing plan `prepare(_:)` instead throws
`CancellationError` for a cancelled caller, even if a provider became ready at
the same time. Rejoin that work with a later read or preparation; caller
cancellation alone does not make retry valid. An owned operation that throws
`CancellationError` moves the scope to `cancelled` and can be retried. Each
retry advances to a clean generation; previously returned child values are not
mixed into the replacement subgraph.

InnoDI owns only the task created from the supplied operation. Tasks created
internally by an application service remain that service's responsibility, and
cancellation remains cooperative.

The status report records only a provider ID, generation, state, and reflected
error *type*. Direct waiters still receive the original application error, but
the report never serializes error values, input values, tokens, or other
application payloads. Cancellation is reported without an error payload.

## Choosing a Container Provider or a Scope

A container member declared with
`@Provide(.shared, initialization: .onDemand, asyncFactory:)` already owns a
scope-backed provider. It starts on the first read, coalesces concurrent
readers, and closes through the generated `closeAsyncProviders()`. Choose it
when a container member only needs lazy construction that its owner can
close. See <doc:Provide> for the provider lifetime.

For a supported container graph that also needs selected preparation, status,
cancellation, or retry, opt in with `@DIContainer(generateOwned: true)` and use
`makeOwned`. Its generated owner exposes `prepare`, `requireReady`, `status`,
`cancel`, `retry`, and `close`; `withPrepared` checks readiness and awaits cleanup
for one operation. Creating the owner does not wait for eager providers to become
ready. See <doc:OwnedContainers> for supported shapes and borrowing boundaries.

Inject a ``DIAsyncScope`` as an `@Input` when the application needs to manage
a scope directly or compose a manual ``DIAsyncPreparationPlan``. An injected
scope remains borrowed: closing a generated owner does not close that input.
The application that created the scope must arrange its cleanup.
