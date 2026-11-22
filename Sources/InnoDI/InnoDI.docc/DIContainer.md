# DIContainer

`@DIContainer` marks a supported, effectively non-generic struct at file scope
or in a non-generic nominal declaration as an InnoDI container and synthesizes
the container API surface.

InnoDI requires both the struct and every enclosing nominal declaration to
omit generic parameters and generic `where` clauses. Classes, actors, enums,
protocols, extension declarations, structs declared inside extensions, and
structs in executable scopes such as functions, closures, accessors, or switch
cases are rejected. The same boundary applies to `@DIContainerRole`. Move
runtime or type-specific state behind injected protocol dependencies or
`@Input` values.

An explicitly `private` container is also rejected because sibling containers
cannot access its generated mount surface. Use `fileprivate` for file-local
mounting, or put a default-access container inside a private namespace.

The Swift compiler currently omits accessor ancestry when it expands an
attached macro on a type declared inside a computed-property body. The
build-validation plugin and the dependency-graph CLI scan the full source tree
and reject that edge case. Attach the plugin to every target that declares
containers.

## Declaration

```swift
@DIContainer(
    validateDAG: Bool = true,
    initializationOrder: String = ContainerInitializationOrder.declaration,
    generateOwned: Bool = false
)
@DIContainerRole(
    role: String,
    mainActor: Bool = false,
    validateDAG: Bool = true,
    initializationOrder: String = ContainerInitializationOrder.declaration,
    generateOwned: Bool = false
)
```

Attach exactly one of these macros to a container: `@DIContainer` for an
ordinary container, or `@DIContainerRole` for a role or main-actor isolation.
Stacking the two, or writing either one twice, reports
`container.multiple-container-macros` and generates nothing.

## Generated Surface

`@DIContainer` synthesizes:

- a primary `init(...)`
- a nested `Overrides` type
- a convenience `init(<inputs...>, _ applyOverrides: ...)`
- four `withOverrides` effect overloads

For a container with neither explicit `@MainActor` nor `mainActor: true`, the generated `async` and
`async throws` `withOverrides` methods and their operation closure types are
`nonisolated(nonsending)`. They retain the caller's actor executor, so arbitrary
non-`Sendable` container and closure values do not cross an isolation boundary.
The synchronous overloads are unchanged. With explicit `@MainActor` or
`mainActor: true` on `@DIContainerRole`, every `withOverrides` overload and
operation closure remains on MainActor.

A container type annotated with another global actor, such as
`@SessionActor @DIContainer`, keeps that actor's isolation. Its async
`withOverrides` overloads inherit the type's actor instead of being
`nonisolated(nonsending)`, so their `nonisolated(nonsending)` operation
closures run on that actor; a caller outside it reaches the container's members
with `await`. A nested `@AssistedFactory` receives the same actor unless it
names one itself. A component-role container cannot use a custom global actor
(`component.custom-global-actor-unsupported`).

InnoDI recognizes a custom global actor only by its spelling: an attribute name
that ends in `Actor`, as for `container.mainactor-conflict`. Syntax cannot tell
a global-actor attribute from any other attribute, so a global actor named
otherwise, such as `@Session`, is treated as a plain container. Swift then
rejects the generated async `withOverrides` overloads with
`global actor 'Session'-isolated initializer 'init(...)' cannot be called from outside of the actor`,
a nested `@AssistedFactory` with
`call to global actor 'Session'-isolated initializer 'init(...)' in a synchronous nonisolated context`,
and a component role with
`conformance of '...' to protocol '_InnoDIComponentMountable' crosses into global actor 'Session'-isolated code`
instead of `component.custom-global-actor-unsupported`. Spell such an actor
through a typealias whose name ends in `Actor`, for example
`typealias SessionActor = Session` with `@SessionActor @DIContainer`, or rename
the actor.

Every supported container, including one with no managed members, synthesizes
the complete overrides scaffolding. A user-declared nested `Overrides` type is
unsupported and emits `container.overrides-name-conflict`; rename
it so the macro can own the mountable override ABI.

The macro also emits the reserved compiler-support alias
`_InnoDIMountOverrides = Overrides` for generated parent mounting code. Do not
declare or reference that underscored name directly.

Every stored instance member must use a supported managed-member attribute:
`@Input`, `@Provide`, `@Multibinding`, `@SubContainerFactory`, or `@SubContainer`.
Computed and type properties remain available. This lets the synthesized
initializer own all stored state and prevents memberwise-initializer ABI drift.

Every `@Provide` member must be a direct, plain, stored instance `var` in this
struct. InnoDI rejects `let`, computed/observed properties, storage modifiers
such as `lazy`, `weak`, and `unowned`, type properties, standalone providers,
and providers below an intervening declaration. Generated provider accessors
are internal compiler support and must not be attached manually.

The container graph reads sibling edges only from named parameters on root
`factory:`/`asyncFactory:` closure literals and from `Type.self` with literal
`with:` key paths. Non-closure factories and property initializers are opaque
zero-edge sources; they must not reference sibling members. Effect
compatibility on explicit edges is mandatory even with `validateDAG: false`.

## Targets with default MainActor isolation

A syntactic macro does not receive the target's implicit default actor setting.
When using `.defaultIsolation(MainActor.self)` or the corresponding compiler
flag, spell the container's boundary explicitly: `@MainActor @DIContainer`,
`@DIContainerRole(role: ContainerRole.local, mainActor: true)`, or
`@DIContainer nonisolated struct Services` for a caller-isolated container.
This also applies to `generateOwned: true` and async `withOverrides`.

Leaving the container implicitly MainActor currently makes its generated
nonisolated async helpers call an isolated initializer. The compiler rejects
that shape; provider-level `nonisolated(nonsending)` does not repair this
container-construction boundary. An explicit actor declaration is the supported
workaround, not automatic detection of the build setting.

## Mounting an Actor-Isolated Child

A parent constructs each `@SubContainer` child synchronously: a `.shared` child
in the parent's initializer, a `.transient` child in a synchronous builder.
When the child is isolated to an actor, through
`@DIContainerRole(role: ContainerRole.local, mainActor: true)`,
`@MainActor @DIContainer`, or a custom global actor such as
`@SessionActor @DIContainer`, and the parent is not, Swift rejects the parent's
generated code:

- `call to main actor-isolated initializer 'init(...)' in a synchronous nonisolated context`
  for a main-actor child;
- `call to global actor 'SessionActor'-isolated initializer 'init(...)' in a synchronous nonisolated context`
  for a child isolated to a custom global actor;
- `converting non-Sendable function value to '@MainActor @Sendable (inout Child.Overrides) -> Void' may introduce data races`
  for a `.transient` main-actor child.

`@SubContainer` cannot see the child's declaration, so InnoDI reports no
diagnostic of its own. Isolate the parent to the child's actor, with the same
spelling the child uses:

<!-- innodi:compile-library -->
```swift
import InnoDI

@DIContainerRole(role: ContainerRole.local, mainActor: true)
struct SettingsContainer {
    @Input var userID: String
}

@DIContainerRole(role: ContainerRole.local, mainActor: true)
struct AccountContainer {
    @Input var userID: String

    @SubContainer(scope: .shared, with: [\Self.userID])
    var settings: SettingsContainer
}
```

To keep the parent nonisolated, take the child as an `@Input` instead, and
construct it in a caller that runs on the child's actor.

## Parameters

- `role`: Required by `@DIContainerRole`. Use `ContainerRole.local` for an
  explicit local boundary, `.component` for a cross-module mount contract, or
  `.root` for the hierarchy and graph-reachability entry point. A component's
  `<Container>Dependencies` protocol is declared beside the container, so its
  requirements spell an input type that names a type nested directly in the
  container, or `Self`, through the container (`FeatureContainer.Mode`). The
  macro cannot see a nested type declared in an extension; spell such an input
  type qualified in the source.
- `validateDAG`: Enables global DAG validation plus the macro's local
  graph-derived checks. When set to `false`, global DAG and local availability checks
  are skipped, but local ownership-cycle validation, declaration validation and
  effect compatibility on explicit sibling edges remain active.
- `mainActor`: Available on `@DIContainerRole`; applies `@MainActor` isolation to dependency accessors, every
  generated initializer, `Overrides`, the `applyOverrides` function types used
  by convenience initializers, `withOverrides`, child overrides, and component
  mounting, assisted factories, all four `withOverrides` operation closures, and feature-root
  helpers. A source-written `@MainActor` on the container selects the same policy.
  With `ContainerRole.component`, the generated `<Container>Dependencies`
  protocol and `init(dependencies:_:)` receive the same isolation, and the
  component conforms to the dedicated
  `_InnoDIMainActorComponentMountable` protocol. Components with neither the annotation nor the option
  continue to use `_InnoDIComponentMountable`. Keep non-`Sendable` generated
  values on the main actor by using an `@MainActor` caller or constructing and
  consuming them inside `MainActor.run`. A direct `await` is appropriate for an
  isolated operation that returns a `Sendable` result, not for carrying the
  container itself off actor.

## Opt-in Dependency Ordering

The default `ContainerInitializationOrder.declaration` preserves the existing
construction rules. Select `ContainerInitializationOrder.dependency` to wire
acyclic shared providers without moving their declarations above their users.
Only these named tokens, optionally qualified with `InnoDI.`, are accepted;
string literals, variables, and shorthand `.dependency` are not supported.

```swift
@DIContainer(initializationOrder: ContainerInitializationOrder.dependency)
struct AppContainer {
    @Provide(.shared, factory: { (configuration: Configuration) in
        Client(configuration: configuration)
    }) var client: Client
    @Provide(.shared, factory: Configuration()) var configuration: Configuration
}
```

The macro orders synchronous shared construction first, then asynchronous
shared handle creation. Within each stage, a hard dependency precedes its
consumer; among ready providers the earliest source declaration wins. Already
valid declaration-ordered containers retain their construction order. Inputs,
initializer argument order, override fields and child mounting stay unchanged.

This is an explicit behavior choice: a forward dependency can move observable
factory side effects. Review initialization traces when adopting it; no factory
is assumed pure. Async completion order is still determined by execution, and
independent tasks are not serialized. On-demand providers remain on-demand;
ordering their capture/cell setup does not prewarm unused services.

`Lazy` and `Provider` edges remain deferred, but still count for ownership-cycle
validation. Cycles remain errors, including with `validateDAG: false`. The opt-in
does not permit a sync factory to consume async work, a shared hard edge to a
transient provider, or a provider to depend on a child container. It does not
change close, cancellation, retry, or container-copy lifetime contracts.

Existing containers need no migration. Adoption adds one argument; do not
mechanically reorder declarations or change the default across an app without
reviewing side effects. This API was introduced in 7.0;
use the documentation tagged for your installed version.

## See Also

- <doc:Validation>
- <doc:Provide>
