# Diagnostics Guide

Reference for the diagnostic codes emitted by InnoDI's macros and build-time
validators.

## Overview

Every error, warning, or note the InnoDI macros produce carries a stable code
of the form `InnoDI.<category>.<id>` (for example, `InnoDI.validation.container.dependency-cycle`).
This page groups the codes by category, explains what triggers each one, and
links to the recovery path. Code IDs are intended to be grep-able; message
text may be refined between releases without changing the ID.

The category prefix reflects the stage that emits the diagnostic:

- `InnoDI.usage.*` — structural errors about *how* the macro is attached
  (wrong declaration kind, missing type annotation, conflicting attributes).
- `InnoDI.validation.*` — semantic errors detected by the validator that
  runs after parsing (missing factories, cycles, unknown dependencies,
  hierarchy violations).

## Assisted factory diagnostics

- `assisted-factory.invalid-declaration`: `@AssistedFactory` must annotate an
  empty, non-generic nested struct named `AssistedFactory`.
- `assisted-factory.missing-declaration`: an assisted input exists without the
  source-visible nested factory bridge.
- `assisted-factory.invalid-arguments`: the child type or literal static and
  assisted key-path lists are missing or malformed.
- `assisted-factory.duplicate-input`: an input appears more than once across
  the static and assisted lists.
- `assisted-factory.input-partition-mismatch`: the factory lists omit,
  misclassify, or add an input compared with the child declaration.
- `assisted-factory.access-level-mismatch`: the factory is more visible than
  its child container or at least one child input bridge.

The build plugin checks each `@SubContainerFactory` against its child
container:

- `assisted-factory.invalid-bindings`: `bindings:` is not a literal array of
  `(child:, parent:)` key-path tuples.
- `assisted-factory.child-has-no-assisted-input`: the child declares no
  `@Input(.assisted)` member; use `@SubContainer` for a fixed child.
- `assisted-factory.duplicate-static-binding`: an ordinary child input is bound
  more than once.
- `assisted-factory.assisted-input-bound-as-static`: `bindings:` captures an
  assisted child input; pass that value to `callAsFunction` instead.
- `assisted-factory.unknown-static-input`: a binding's child key path does not
  name an ordinary child `@Input`.
- `assisted-factory.missing-static-binding`: at least one ordinary child input
  has no binding.

## Multibinding diagnostics

- `multibinding.invalid-contributors`: the argument is not one literal array
  of canonical `\Self.member` key paths.
- `multibinding.empty-contributors`: the contributor list is empty.
- `multibinding.duplicate-contributor`: a contributor appears more than once.
- `multibinding.collection-type-required`: the annotated member does not use
  an array type.
- `multibinding.unknown-contributor`: a key path does not name a direct managed
  dependency on the same container.
- `multibinding.async-contributor`: a synchronous collection references an
  asynchronous provider.
- `multibinding.type-mismatch`: a contributor's written type differs from the
  collection element type.

## Explicit collection metadata diagnostics

- `provide.invalid-collection-metadata`: `collection:` is not one of the
  closed literal forms `.ordered([\Self.member])`,
  `.providers([\Self.member])`,
  `.keyed([.init(key: "id", contributor: \Self.member)])`, or
  `.keyedProviders(...)`. Runtime variables, foreign factories, qualified
  entry initializers, escaped/interpolated keys, and computed key paths are
  rejected because the macro never evaluates code or factory bodies.
- `provide.duplicate-collection-key`: a keyed metadata contract declares the
  same literal key more than once. Rename or remove the duplicate; InnoDI has
  no implicit last-wins behavior.
- `provide.unknown-collection-contributor`: a metadata entry does not name a
  different direct managed provider on the same container.
- `provide.async-collection-contributor`: synchronous collection metadata
  references an async provider. Introduce an explicit async aggregation
  boundary instead of hiding async construction behind a synchronous group.

## Common recovery patterns

Factory-name candidates respect the requested hard, Lazy or Provider edge. A
unique eligible candidate receives a parameter-only rename fix-it only when
the closure signature/body cannot make that edit change or break a binding. If
the old or replacement name appears in the body, InnoDI instead asks you to
rename the parameter and its bound uses manually, checking nested scopes. It
never guesses between multiple candidates or silently rewrites a closure body.

Unavailable hard references underline the factory parameter or `with:` key path
and retain a note at the provider's declaration. A forward shared reference can
be repaired by moving the provider earlier or selecting
`initializationOrder: ContainerInitializationOrder.dependency`. A shared
consumer's hard reference to a transient provider is a scope error under either
policy, even when the transient is declared first. Reordering cannot repair it.
Nearby-name suggestions explain each candidate's own scope, order, or effect
constraint; they do not offer automatic scope or order changes.

For a transient provider, choose a transient consumer, explicit manual wiring,
or a supported deferred handle. This standalone example retains `Provider<Int>`
and calls it after container construction. Calling the handle immediately inside
the shared factory is still invalid; deferred targets must satisfy their existing
synchronous construction requirements.

<!-- diagnostic-recovery: Provider-repaired -->
```swift
import InnoDI

struct Consumer {
    let requests: Provider<Int>
    func next() -> Int { requests() }
}

@DIContainer
struct App {
    @Provide(.transient, factory: 1)
    var request: Int
    @Provide(.shared, factory: { (request: Provider<Int>) in Consumer(requests: request) })
    var consumer: Consumer
}

@main enum Check {
    static func main() { precondition(App().consumer.next() == 1) }
}
```
<!-- /diagnostic-recovery -->

Most diagnostics embed the fix directly in the message. Patterns you'll see
repeatedly:

- **"Use `@Provide(.shared, …)`, `@Provide(.transient, …)`, or `@Input`."** —
  the declaration does not match the intended lifetime.
- **"Spell `Lazy<T>` directly."** — a `typealias` was used for a deferred
  wrapper; the macro reads syntax, so aliased forms silently become hard
  edges.
- **"Restructure the graph to remove the cycle."** — `Lazy<T>` and
  `Provider<T>` defer resolution, not ownership; cyclic graphs are rejected.
- **"Remove the user-defined `Overrides` type."** — the container's nested
  type collides with the synthesized overrides builder.
- **"Use named parameters on the root factory closure."** — sibling DI edges
  are not inferred from non-closure expressions, property initializers, nested
  closures, or arbitrary identifiers.

## Provide-scope diagnostics

Most frequently-hit codes:

- `provide.single-binding` — `@Provide` supports one variable per declaration.
- `provide.duplicate-attribute` — a property carries more than one `@Provide`.
  Keep exactly one provider attribute; InnoDI suppresses peer storage and
  accessor generation for the ambiguous declaration.
- `provide.escaped-identifier-unsupported` — a direct provider property or a
  root factory dependency parameter uses a backtick-escaped identifier. Rename
  it to an unescaped identifier. InnoDI 6.0 derives storage and lookup identities
  only from unescaped spellings and fails closed before peer generation.
- `provide.named-property-required` — the binding must have a name.
- `provide.explicit-type-required` — the binding must have a type annotation.
- `provide.opaque-type-unsupported` — the explicit property type uses
  `some Protocol`. Generated storage and overrides need a stable type; expose
  the existential as `any Protocol` instead.
- `provide.iuo-type-unsupported` — the explicit property type is an implicitly
  unwrapped optional `T!`. Replace it with explicit `T` or `T?` so storage and
  sibling wiring have one optionality contract.
- `provide.unknown-scope` — `@Provide` accepts only `.shared` or `.transient`;
  declare external values with `@Input`.
- `provide.unknown-initialization` — `initialization:` is not `.eager` or
  `.onDemand`.
- `provide.unknown-effect` — `effect:` is not `.none` or `.sideEffect`.
  Use a literal supported classification; arbitrary expressions are not
  evaluated or inferred by the macro.
- `provide.initialization-invalid-scope` — `.onDemand` was used with a scope
  other than `.shared`.
- `provide.input-invalid-configuration` — `@Input` members cannot carry
  factory, type, async factory, or dependency wiring configuration.
- `provide.escaping-invalid-scope` — `escaping: true` was used outside
  `@Input`. Remove it from `.shared` / `.transient`; escaping input storage is
  the only supported use.
- `provide.escaping-nonfunction-type` — `@Input(escaping: true)` was
  applied to an obvious nonfunction or optional-function type shape. Use it
  only for a non-optional function type hidden behind an alias. Identifier and
  member types are accepted conservatively because macros cannot resolve
  aliases; Swift may add its own diagnostic if such an alias does not actually
  resolve to a non-optional function type.
- `provide.shared-factory-required` — `.shared` needs `factory:`, `type:`, or
  a property initializer.
- `provide.transient-factory-required` — `.transient` needs `factory:`,
  `asyncFactory:`, `Type.self`, or a property initializer.
- `provide.factory-conflict` — `factory:` and `asyncFactory:` both supplied.
- `provide.construction-source-conflict` — more than one of `factory:`,
  `asyncFactory:`, `Type.self`, and a property initializer was supplied. Keep
  exactly one construction source.
- `provide.with-requires-type-construction` — `with:` was combined with a
  factory or property initializer. `with:` belongs only to `Type.self` wiring;
  factory closures declare edges with named parameters.
- `provide.async-factory-invalid-scope` — `asyncFactory:` is valid for
  `.shared` and `.transient`, but not `@Input`.
- `provide.async-factory-must-be-async` — the supplied closure is not `async`.
- `provide.factory-must-be-sync` — `factory:` was given an `async` closure;
  move async construction to `asyncFactory:`.
- `provide.factory-must-not-throw` — `factory:` was given a throwing closure;
  handle errors inside the factory or move asynchronous throwing work to
  `asyncFactory:`.
- `provide.bool-literal-required` — the `@Provide` Boolean option `escaping:`
  must be literal `true` or `false`.
- `provide.invalid-with-dependencies` — `with:` is not a literal array made
  only of canonical direct-member key paths spelled exactly `\Self.member`, or
  `[]`. Named container, module-qualified, and typealias roots are rejected,
  as are nested components, optional chaining, subscripts, runtime arrays, and
  computed elements.
- `provide.requires-direct-container-member` — `@Provide` was attached outside
  a direct, plain, stored instance `var` in a supported `@DIContainer` struct,
  or used an unsupported accessor/storage modifier. Move the dependency into
  that container and remove `let`, computed/observer accessor blocks, `lazy`,
  `weak`, `unowned`, `static`/`class`, setter-access modifiers, property
  wrappers, and conditional/unknown attributes. Besides `@Provide` itself, no
  source-written property-level attribute is supported. This prohibition
  includes `@MainActor`; request isolation with
  `@DIContainerRole(role: ContainerRole.local, mainActor: true)`. Isolation attributes InnoDI generates on
  provider declarations and accessors are internal compiler support.
- `provide.conditional-declaration-unsupported` — the complete `@Provide`
  declaration appears inside `#if`. Move the declaration outside conditional
  compilation and branch inside its factory or injected implementation; this
  prevents peer and accessor macro phases from generating a partial provider.
- `provide.generated-accessor-manual-attachment` — InnoDI's internal provider
  accessor macro (`_InnoDIProvideAccessor`) was attached manually. Remove it
  and use `@Provide` on a direct container member; accessors are compiler-owned.
  A deliberately forged combination with another property wrapper may also
  trigger Swift's own structural diagnostics; those compiler diagnostics are
  expected in addition to this stable InnoDI code.
- `provide.duplicate-factory-parameter` — the root factory closure declares
  the same effective parameter name more than once, including across ordinary,
  `Lazy<T>`, and `Provider<T>` parameters. Give every dependency parameter a
  unique name. InnoDI rejects the provider before constructing its dependency
  lookup tables or generating peer storage.
- `provide.unresolved-factory-parameter` — a named parameter on the root
  factory closure doesn't match any container member or `with:` key path.
- `provide.unavailable-dependency-reference` — a factory parameter or `with:`
  key path references a member unavailable under the selected initialization
  policy or construction scope. The message distinguishes the target's actual
  constraint: move a forward shared provider earlier or opt in to dependency
  order; a hard transient dependency is unavailable to a shared consumer under
  either policy and in either declaration order. Use a transient consumer or
  supported deferred/manual wiring for that scope error.
- `provide.async-dependency-requires-async-consumer` — a synchronous factory
  consumes an async provider through an explicit sibling edge. Move the
  consumer to `asyncFactory:`. This check also runs with `validateDAG: false`.
- `provide.throwing-dependency-requires-throwing-consumer` — a nonthrowing
  factory consumes an `async throws` provider. Make the consumer's
  `asyncFactory:` closure `async throws`. This check also runs with
  `validateDAG: false`.
- `provide.with-dependency-requires-synchronous-provider` — `Type.self` plus
  `with:` targets an async or async-throwing provider. Swift key paths require
  synchronous properties; rewrite the consumer as `asyncFactory:` with a named
  closure parameter.
- `provide.unresolved-with-dependency` — a `with:` key path doesn't refer to
  a container member.
- `provide.lazy-unsupported-target` — `Lazy<T>` points at a member produced by
  `asyncFactory:`; lazy resolvers are synchronous.
- `provide.lazy-eager-call` — `Lazy<T>` invoked during `.shared`
  construction, which turns the soft edge back into an eager edge.
- `provide.provider-non-transient-target` — `Provider<T>` resolved to a
  `.shared` or `@Input` member; providers require `.transient` targets.
- `provide.provider-unsupported-target` — `Provider<T>` points at an async
  transient member; provider handles are synchronous.
- `provide.provider-eager-call` — `Provider<T>` invoked at construction
  time, which defeats its purpose. Both eager-call checks read only the
  factory body. A handle that the factory passes to code that calls it during
  construction, such as the initializer of the value the factory builds,
  compiles and traps at runtime with
  `InnoDI: '<member>' was resolved through a Lazy or Provider handle while its container was still initializing`.
  Store the handle and call it only after the container's initializer returns.
- `provide.lazy-aliased` / `provide.provider-aliased` — a `typealias` for
  `Lazy<T>` / `Provider<T>` was used; rewrite as the direct spelling. The
  macro sees only the source it is expanded with, and a real compiler passes
  the attached declaration alone, so these warnings do not fire for a
  file-scope alias outside unit tests.
- `deferred-alias.workspace-finding` (build plugin, warning) — a file-scope,
  type-member, or extension-member `typealias` renames `Lazy<T>` or
  `Provider<T>`, directly, through parentheses, or through another such alias.
  InnoDI never resolves aliases, so a factory parameter typed with it is a
  hard edge. Spell the wrapper directly at the factory parameter.
- `provide.deferred-wrapper-alias-unsupported` (build plugin) — a factory
  parameter is spelled through a generic alias of `Lazy` or `Provider`, such as
  `Deferred<Service>`. Spell `InnoDI.Lazy<T>` or `InnoDI.Provider<T>`.
- `provide.deferred-wrapper-qualification-required` (build plugin) — a
  factory parameter spells `Lazy<T>` or `Provider<T>` while its own module
  declares a type with that name, so the name no longer means InnoDI's
  wrapper. Spell `InnoDI.Lazy<T>` or `InnoDI.Provider<T>`. A type with that
  name in another module does not trigger it.
- `transient-factory.unnamed-parameters` — a transient factory closure used
  shorthand or wildcard parameters; name parameters so InnoDI can inject them.

## Container-level diagnostics

- `container.unsupported-declaration-kind` — `@DIContainer` is attached to a
  class, actor, enum, protocol, extension, or another non-struct declaration.
  Move the boundary to a non-generic struct and inject runtime state through
  `@Input` members.
- `container.private-access-unsupported` — the container is explicitly
  `private`, so sibling containers cannot access its generated mount surface.
  Use `fileprivate` for file-local mounting, or nest a default-access container
  inside a private namespace.
- `container.generic-unsupported` — the container declares generic parameters
  or is nested in an enclosing generic nominal declaration. Move type-specific
  behavior behind an injected dependency.
- `container.unverifiable-enclosing-context` — the container is declared inside
  an extension, where a syntax-only macro cannot prove whether the extended
  type is generic. Move the declaration to file scope or a non-generic nominal.
- `container.local-declaration-unsupported` — the container is declared in an
  executable scope such as a function, closure, initializer, accessor, switch
  case, or local block. Move it to file scope or a non-generic nominal
  declaration. Swift can also emit its own language diagnostic for inherently
  invalid placements such as a type nested in a generic function or a local
  container using a component or root `@DIContainerRole`.
  Current Swift toolchains omit accessor ancestry from the attached-macro
  context for a type inside a computed-property body; the build-validation
  plugin and graph CLI full-source preflight emit this diagnostic for that
  shape. Without full-source preflight, Swift or stacked companion macros can
  emit additional diagnostics for an accessor-local component.
- `container.multiple-container-macros` — one declaration carries more than
  one container macro: `@DIContainer` together with `@DIContainerRole`, or the
  same macro written twice. A container uses exactly one. Keep `@DIContainer`
  for an ordinary container, or `@DIContainerRole(role: ...)` for a component,
  a root, or main-actor isolation, and move every argument onto that
  attribute. The second container attribute reports the error and no
  attribute generates code, so no redeclaration errors follow. A fix-it
  removes an attribute only when that cannot change meaning: an exact repeat,
  or an argument-free `@DIContainer` next to another container attribute.
  The build-validation plugin and graph CLI full-source preflight report the
  same error at the same attribute, without a fix-it.
- `container.unknown-dependency` — a referenced name doesn't map to any
  container member.
- `container.dependency-cycle` — ownership cycle detected, including deferred
  `Lazy<T>` / `Provider<T>` edges. Restructure ownership; `validateDAG: false`
  does not suppress this safety check.
- `container.custom-init-unsupported` — `@DIContainer` already synthesizes
  an initializer; remove the user-written one. An initializer in the annotated
  body is diagnosed by the macro. Initializers in same-file or cross-file
  extensions are owned by the required `InnoDIDAGValidationPlugin` full-source
  pass because compiler-plugin macro input does not contain sibling extensions.
- `container.unmanaged-stored-property` — a stored instance member has neither
  `@Provide` nor `@SubContainer`. InnoDI 6.0 owns the complete container
  initializer, including for empty containers; annotate the member or make it
  computed/static.
- `container.overrides-name-conflict` — the user's nested `Overrides` type
  collides with the required synthesized builder. InnoDI 6.0 treats this as
  an error; rename the custom declaration. A diagnostic-only recovery
  initializer prevents mounted child containers from producing unrelated
  Swift argument errors.
- `container.owned-name-conflict` — `generateOwned: true` would introduce
  `makeOwned(...)` or `makeOwnedWithOverrides(...)`, but a direct declaration
  already uses that name. Rename
  the authored declaration or remove the owned opt-in.
- `container.owned-unsupported` — the owned prototype cannot reproduce the
  annotated shape: async transient providers, assisted inputs/factories,
  collection providers, transient children, feature-root helpers, and custom
  global actors or per-member actor isolation are not supported yet. Synchronous
  transients and eligible synchronous Lazy/Provider edges are supported. See
  <doc:OwnedContainers> for the non-Sendable deferred-capture boundary, or retain
  the legacy API by removing `generateOwned: true`.
- `container.owned-requires-dag` — owned construction requires
  `validateDAG: true`; its lifecycle graph must have validated dependencies.
- `container.prewarm-name-conflict` — an on-demand container already has a
  direct value or function named `prewarm`. Rename it so the generated
  selective prewarm API remains unambiguous.
- `container.close-async-providers-name-conflict` — a container with an
  asynchronous on-demand provider already has a direct value or function named
  `closeAsyncProviders`. Rename it so the generated close API remains
  unambiguous.
- `container.missing-effect-overrides-name-conflict` — a container with an
  effect-marked provider makes its `Overrides` builder conform to
  `DIOverrideEffectValidating`, whose `missingEffectOverrides` requirement
  cannot be renamed, but a provider, a child, or a child's `<name>Overrides`
  slot would also be named `missingEffectOverrides` (a child named
  `missingEffect` claims that slot). Rename the member. Providers named
  `requiredEffectOverrides`, `missing`, `set`, or `useDefault` are unaffected.
- `container.mainactor-conflict` — a main-actor `@DIContainerRole` is combined
  with another global actor on the container or a dependency member. Remove
  the custom actor or disable `mainActor` generation. Without `mainActor:`, a
  container type annotated with a custom global actor keeps that actor's
  isolation; see <doc:DIContainer>. InnoDI recognizes a custom global actor
  only by an attribute name that ends in `Actor`. With another name, such as
  `@Session`, no InnoDI diagnostic fires and Swift reports
  `global actor 'Session'-isolated initializer 'init(...)' cannot be called from outside of the actor`
  in the generated async `withOverrides` overloads. Spell the actor through a
  typealias ending in `Actor`, such as `typealias SessionActor = Session`, or
  rename it.
- `container.mainactor-nonisolated-member` — a `@Provide` or `@SubContainer`
  member opts out with `nonisolated`, which contradicts the container's
  `mainActor: true` contract.
- `container.role-token-required` — `@DIContainerRole role:` is not one of
  `ContainerRole.local`, `ContainerRole.component`, or `ContainerRole.root`.
  Use the named token rather than a string literal or variable.
- `container.initialization-order-token-required` — `initializationOrder:` is
  not exactly `ContainerInitializationOrder.declaration` or
  `ContainerInitializationOrder.dependency` (optionally qualified by `InnoDI`),
  or the argument occurs more than once. Use one named token; string literals,
  shorthand members, aliases and computed expressions are unsupported.
- `container.bool-literal-required` — `root:`, `validateDAG:`, `mainActor:`, or `generateOwned:`
  was not literal `true` or `false`; use conditional compilation to choose
  different attribute spellings.
- `container.duplicate-member-name` — two direct managed instance members use
  the same property name, including `@Provide`/`@SubContainer` combinations.
  Rename one property. InnoDI diagnoses the later declaration, notes the
  first, and suppresses support for the ambiguous identity.
- `container.generated-symbol-collision` — distinct managed property names
  map to the same hidden storage, override, or child-builder symbol. Rename
  one `@Provide` or `@SubContainer` property. InnoDI uses source-order
  first-claim-wins diagnostics and puts every managed accessor in recovery so
  no invalid-redeclaration or wrong-storage-type errors cascade from Swift.
- `container.reserved-name-prefix` — a direct container declaration starts
  with one of the prefixes the macro reserves for generated storage and
  support declarations (`_storage_`, `_override_`, `_innoDI`, or `_InnoDI`).
  Rename the declaration. This includes plain variables, functions, nested
  nominal types, typealiases, and declarations inside a top-level `#if`.
  The typed-prewarm selection name `_InnoDIPrewarmProvider` uses this existing
  compiler-owned namespace; ordinary payload types named `PrewarmProvider`
  are not reserved.
- `container.reserved-module-name` — the container, an enclosing nominal, or a
  direct declaration named `InnoDI`, or a direct nested type/typealias named
  `Swift` or `_Concurrency`, shadows a module qualifier used by generated
  support. Rename the declaration. Value members named `Swift` or
  `_Concurrency` remain available. The target-scoped full-source preflight
  extends the same diagnostic to visible declarations in sibling files,
  enclosing members, matching extensions, and imported dependency targets.
- `generated-qualifier.inheritance-unverifiable` — a class that is itself a
  generated site, or lexically encloses one, has a first inherited type that
  the target-scoped source index cannot resolve uniquely. The first inherited
  position can name the superclass, so the validator follows source-visible
  classes and typealiases before generating container or bridge support. A
  known source-visible protocol in that position ends the superclass scan, but
  an SDK-only, binary-only, unresolved, or ambiguous declaration fails closed.
  Move the generated site to a struct/enum or a source-visible adapter, or make
  the inheritance chain available as indexed source. This validator is a
  conservative syntactic index and does not type-check external modules. For a
  class bridge, inherited type members named `Swift` or `SwiftUI` receive the
  corresponding reserved-module diagnostic; inherited `InnoDISwiftUI` is safe,
  although a direct or lexically visible declaration with that name remains
  reserved.

## SubContainer diagnostics

- `sub.single-binding`, `sub.named-property-required`,
  `sub.explicit-type-required` — structural rules mirroring `@Provide`.
- `sub.scope-required` — `@SubContainer` requires an explicit
  `scope: .shared` or `.transient`.
- `sub.escaped-identifier-unsupported` — an `@SubContainer` property uses a
  backtick-escaped identifier. Rename it to an unescaped identifier so child
  storage, override, and SwiftUI helper identities remain canonical.
- `sub.requires-direct-container-member` — `@SubContainer` is not a direct,
  plain, stored instance `var` in a supported `@DIContainer` struct. Move it
  into that container and remove accessors, storage modifiers, wrappers, and
  unknown attributes.
- `sub.conditional-declaration-unsupported` — the complete child declaration
  appears inside `#if`. Move it outside conditional compilation so storage,
  accessor, and parent-init macro phases cannot expand only part of the child.
- `sub.duplicate-attribute` — the property declares `@SubContainer` more than
  once. Keep exactly one child-container attribute.
- `sub.generated-accessor-manual-attachment` — InnoDI's hidden
  `_InnoDISubContainerAccessor` was attached manually. Remove it; the parent
  container owns this compiler support.
- `sub.unknown-scope` — the `scope:` value is not `.shared` or `.transient`.
- `sub.conflicts-with-provide` — a property can't carry both attributes.
- `sub.overrides-name-conflict` — generated child override helper storage
  would collide with an existing parent member name.
- `sub.unknown-parent-member` — `with:` key path doesn't map to a parent
  container member.
- `sub.unknown-child-input` — `bindings:` child key path doesn't map to a
  child input.
- `sub.binding-order` — `bindings:` contains valid child inputs but not in the
  child's source `@Input` declaration order. Reorder the tuples starting at the
  reported child key path; Swift requires labeled arguments in declaration
  order.
- `sub.bindings-conflicts-with-with` — `bindings:` and `with:` appear on the
  same `@SubContainer` (the wiring forms are mutually exclusive).
- `sub.invalid-same-name-wiring` — `with:` is not a literal key-path array the
  macro can read (runtime variables and computed elements are rejected).
- `sub.invalid-bindings` — `bindings:` is not a literal array of
  `(child:parent:)` key-path tuples, or a `parent:` key path has more than
  one component.
- `sub.noncanonical-parent-key-path` — a parent key path in `with:` or on the
  `parent:` side of `bindings:` uses a named root such as
  `\AppContainer.config`. InnoDI reads only the member name, so the root was
  never checked. The fix-it rewrites it to `\Self.config`; `InnoDI-Migrate`
  applies the same rewrite. `@SubContainerFactory(bindings:)` follows the same
  rule.
- `sub.auto-wiring-ambiguous` — implicit same-name wiring cannot be
  inferred because the parent has multiple `@Provide` candidates. Add
  explicit `with:` / `bindings:`, or use `with: []` if the child takes no
  parent inputs.
- `sub.duplicate-child-binding` — the same child input is bound twice.
- `sub.shared-parent-must-not-be-transient` — `.shared` sub-container
  cannot read a `.transient` parent.
- `sub.async-parent-member` — a sub-container input is wired to an
  asynchronous parent member. Child inputs are synchronous values in both
  child scopes; wire a synchronous parent member, or construct the child after
  awaiting the parent member. `@SubContainerFactory(bindings:)` reports the
  same code; make that child input `@Input(.assisted)` and pass the awaited
  value to the factory instead.

An actor-isolated child mounted by a nonisolated parent has no InnoDI code,
because `@SubContainer` cannot see the child's declaration. Swift reports
`call to main actor-isolated initializer 'init(...)' in a synchronous nonisolated context`,
or `call to global actor '<Name>'-isolated initializer 'init(...)' in a synchronous nonisolated context`,
in the parent's generated code. A `.transient` main-actor child can instead
report
`converting non-Sendable function value to '@MainActor @Sendable (inout Child.Overrides) -> Void' may introduce data races`.
Isolate the parent to the child's actor, or take the child as an `@Input`
constructed on that actor; see <doc:DIContainer>.

## Graph-level diagnostics (build plugin)

- `graph.dependency-cycle` — global DAG (across the component-role graph)
  detected a cycle.
- `graph.ambiguous-container-reference` — a name matched multiple
  containers.
- `graph.unresolved-container-reference` — a container reference resolves to
  no analyzed container. `--root` has no module names and reads a leading
  component as a module only where the Container Edges section of
  <doc:Validation> says it does. In a native Xcode project, the build plugin
  sees only the built target's sources, so a container declared in another
  target or Swift package also reports this code; the Build Plugin section of
  <doc:IntegrationGuide> lists the remedies.
- `graph.excluded-container-reference` — a container reference uses a shape
  the semantic resolver does not support; the line names the reason.
- `graph.duplicate-semantic-identity` — two unconditional declarations share
  one container identity. File-private namesakes in different files, and
  namesakes in different modules of the Xcode plugin's Tuist fallback, do not
  collide; see <doc:Validation>.
- `graph.conditional-identity-unresolved` — declarations of one container
  identity collide only through `#if` branches the analysis cannot evaluate.
- `graph.root-pruning-no-roots` — `--root-pruning roots` was requested, but no
  container declares `@DIContainerRole(role: ContainerRole.root)`.
- `workspace.skipped-source-link` (build coordinator with `--root`, warning) —
  a Swift source link under the root resolves outside it, or its destination
  does not exist, so the run did not validate it. The graph CLI prints the same
  link on stderr. Restore or remove the link, or validate the package that owns
  its destination.

## SwiftUI diagnostics

- `swiftui.feature-root-duplicate-default` — a `@SubContainer` declares more
  than one default feature root.
- `swiftui.feature-root-helper-name-conflict` — generated helper name
  collides with an existing member.
- `swiftui.feature-root-invalid-alias` — the feature-root alias argument
  cannot be parsed as a valid Swift identifier.
- `swiftui.feature-root-hosting-requires-bool` — `FeatureRoot(..., hosted:)`
  requires a literal `true` or `false`. For `true`, import SwiftUI and InnoDISwiftUI
  in the container source file.
- `swiftui.feature-root-invalid-root` — a `featureRoot:` or `featureRoots:`
  entry does not use a root view type expression such as `RootView.self`.
- `swiftui.environment-bridge-unknown-member` — `@DIEnvironmentBridge`
  key path doesn't resolve to a container member.
- `swiftui.environment-bridge-duplicate-member` — the same key path is
  listed twice.
- `swiftui.environment-bridge-duplicate-environment` (warning) — two
  mappings set the same `EnvironmentValues` key path. The generated modifier
  applies mappings in order, so views under the bridge read the first member
  and the later mapping has no effect. Remove one of the two mappings.
- `swiftui.environment-bridge-async-member` — an `asyncFactory`-backed
  container member was mapped into `EnvironmentValues`; expose a synchronous
  value or inject a service that performs async work internally.
- `swiftui.environment-bridge-invalid-keypath` — `environment:` is not a
  single direct-property key-path literal rooted at `EnvironmentValues` or
  `SwiftUI.EnvironmentValues`. Aliases, other roots, chains, and subscripts
  are rejected so generated code can preserve the key path without lexical
  capture.
- `swiftui.environment-bridge-invalid-arguments` — the bridge macro received
  arguments outside its supported key-path list shape, or a mapping tuple
  lacks a `member` or `environment` element. Unlabeled tuples such as
  `("service", \EnvironmentValues.service)` are read by position, like the
  macro parameter's tuple type.
- `swiftui.environment-bridge-reserved-module-name` — the bridge target, an
  enclosing nominal or generic parameter, or a direct nested type/typealias in
  the target named `Swift`, `SwiftUI`, or `InnoDISwiftUI` shadows a qualifier
  used by its generated modifier. Rename the type declaration or generic
  parameter. Value members with those names remain available. The required
  target-scoped full-source preflight extends the same diagnostic to visible
  declarations in sibling files, enclosing members, matching extensions, and
  imported dependency targets that an attached macro cannot inspect.
- `swiftui.environment-bridge-generated-name-conflict` — the bridge target
  redeclares a generated member. `_InnoDIEnvironmentBridgeModifier` conflicts
  with a direct nested nominal type, protocol, typealias, static/class
  variable or function, or enum case;
  `_innoDIEnvironmentBridgeModifier` conflicts only with a direct instance
  variable or zero-parameter instance function. Top-level `#if` branches are
  inspected recursively. Uppercase instance values/functions, lowercase
  static/class members, lowercase parameterized overloads, target and
  generic-parameter names, declarations in the opposite namespace, and
  declarations inside nested bodies remain available.
- `swiftui.environment-bridge-extension-context-unsupported` — the bridge
  target is an extension or is nested in an extension. Move it into file or
  nominal scope; an attached syntax macro cannot prove extension-member lookup
  across files before generating qualified SwiftUI support. The target-scoped
  full-source preflight emits this diagnostic for both forms before source
  compilation; without the required plugin, Swift may reject a direct
  extension attachment first.
- `swiftui.environment-bridge-local-declaration-unsupported` — the bridge
  target is declared inside a function, initializer, deinitializer, subscript,
  accessor, or closure. Move it to file or nominal scope so the generated
  conformance has a stable lookup path. This is a build/CLI full-source
  diagnostic because attached macros cannot reliably own that boundary before
  Swift diagnoses the local declaration.
- `swiftui.environment-bridge-unsupported-declaration-kind` — the bridge
  target is an actor, protocol, or another unsupported declaration kind. Move
  it to a struct, class, or enum.
- `swiftui.environment-bridge-private-nested-target` — the generated
  conformance path contains a `private` target or enclosing nominal nested in
  another type. Change that private lookup component to `fileprivate` or
  default access. A file-scope private target remains supported; its generated
  protocol witnesses are widened to `fileprivate`.
- `swiftui.environment-bridge-parameter-pack-unsupported` — the bridge target
  declares a generic parameter pack. Use ordinary generic parameters or put
  the bridge on a non-generic adapter type; InnoDI 6.0 fails closed instead of
  emitting a modifier that can trap in the Swift variadic-generics runtime.

## Component / Hierarchy diagnostics

- `component.escaped-target-unsupported` — a component-role target uses a
  backtick-escaped identifier. Rename the type to an unescaped identifier so
  its generated `<Container>Dependencies` peer has one canonical Swift name.
  The peer macro owns this diagnostic; member and extension roles fail closed
  without emitting copies or malformed support declarations.
- `component.requires-container` — legacy `@DIComponent` must migrate to a
  supported component `@DIContainerRole` type.
- `component.overrides-builder-required` — a component role requires the
  synthesized overrides builder.
- `component.custom-global-actor-unsupported` — a component-role container is
  annotated with a custom global actor. Its generated mounting conformance is
  nonisolated, so no initializer isolated to that actor can witness it. Remove
  the actor, use `mainActor: true` for main-actor isolation, or use a local or
  root role. Like `container.mainactor-conflict`, this check recognizes the
  actor only by a name that ends in `Actor`.
- `hierarchy-root.requires-container` — legacy `@DIHierarchyRoot` must migrate
  to a supported root `@DIContainerRole` type.

The build plugin validates cross-module `@SubContainer` edges with these
codes:

- `hierarchy.unresolved-child-reference` — the child type resolves to no known
  container. In a native Xcode project this includes a component declared in
  another target or Swift package; see the Build Plugin section of
  <doc:IntegrationGuide>.
- `hierarchy.ambiguous-child-reference` — the child type resolves to more than
  one container. A file-private child, declared `fileprivate` or nested in a
  `private` or `fileprivate` type, wins over its namesakes in the parent's own
  file and is not a candidate in any other file.
- `hierarchy.child-not-in-workspace` (warning) — no container record exists for
  the child, so the cross-module checks for that edge are skipped.
- `hierarchy.child-not-component` — the edge crosses modules, but the child
  does not declare `ContainerRole.component`.
- `hierarchy.module-edge-missing` — the parent's module mounts a child from a
  module it does not declare as a dependency.
- `hierarchy.invalid-same-name-wiring` — `with:` is not a fully parseable
  literal array.
- `hierarchy.invalid-bindings` — `bindings:` is not a fully parseable literal
  child-to-parent key-path tuple array.
- `hierarchy.bindings-conflicts-with-with` — one edge uses both `with:` and
  `bindings:`.
- `hierarchy.duplicate-with-dependency` — `with:` lists a dependency more than
  once.
- `hierarchy.duplicate-binding-mapping` — `bindings:` maps a child input more
  than once.
- `hierarchy.unknown-child-input` — the parent forwards a name that the child
  does not declare as an `@Input`.
- `hierarchy.unsatisfied-dependency` — the parent cannot supply a component
  input, or supplies a member of a different type.
- `hierarchy.duplicate-parent` — a component is mounted from more than one
  parent.
- `hierarchy.component-cycle` — `@SubContainer` ownership forms a cycle in the
  rooted hierarchy.
- `hierarchy.orphan-component` — a component is not reachable from any
  `ContainerRole.root` container that could mount it.

## Mock generation diagnostics

- `mock.requires-protocol` — `@GenerateMock` was attached to something
  other than a protocol declaration. Move the attribute to a protocol or
  remove it from a struct/class/enum.
- `mock.experimental-skeleton` — emitted as a note when the protocol
  declares no members. Confirms the macro plugin saw the attribute and
  produced the empty mock skeleton.
- `mock.unsupported-member` — one or more protocol requirements or protocol
  features prevent synthesis: `static`/`class`, `init`, and `subscript`
  requirements, associated types, `typealias` members, members inside `#if`,
  protocol inheritance other than `AnyObject` and `Sendable` (including
  `where Self:` clauses), custom global actors and individually isolated
  requirements, a requirement's own platform `@available` beyond InnoDI's
  minimum platforms and the protocol's availability, `inout` and nonescaping
  closure parameters, parameter packs, `rethrows`, generic typed `throws`,
  generic requirements on `Sendable` protocols, and opaque `some` types. The
  message lists up to five members on one line, with the reason where one
  applies; a `#if` block appears as its first requirement and its condition,
  such as `debugOnly (inside #if DEBUG)`. The macro emits no mock; write
  those mocks by hand.

See <doc:AutoMock> for the supported member shapes and the generated
storage layout.

## Preview macro diagnostics

- `swiftui.preview-with-container-missing-container` — `#PreviewWithContainer`
  was invoked without a container expression as its first argument.
- `swiftui.preview-with-container-missing-closure` — `#PreviewWithContainer`
  was invoked without a preview body closure.
- `swiftui.preview-with-container-missing-parameter` — the
  `#PreviewWithContainer` body closure did not declare the container
  parameter that the macro passes into the body.

## Doctor and migration tool diagnostics

`InnoDI-Doctor` and `InnoDI-Migrate` print these codes without the `InnoDI.`
prefix. Doctor prints each one as `[ERROR]` or `[WARNING]` followed by the
code and a path, or `<workspace>` for a code without one, and its schema-v3
JSON report lists it under `diagnostics[].id`. Doctor exits `0` for a healthy
report; `1` when it reports a diagnostic, a migration change still pending
after any `--apply`, or a failed or unverified build; `2` when it stops with an
`Error:` line instead of a report, such as for a Swift source link, which the
error names, a source it cannot read or decode as UTF-8, or an `--apply` write
that fails; and `64` for invalid options. Its
plugin and graph checks leave out the Swift files of a DocC catalog (a `*.docc`
directory), which SwiftPM does not compile, and nested Git repositories, which
`InnoDI-Migrate` also skips.

- `doctor.package-manifest.missing` (error) — the root has no readable
  `Package.swift` or `Tuist/Package.swift` and no Tuist `Workspace.swift` or
  `Project.swift` (`Tuist.swift` alone does not count), or the manifest Doctor
  chose is not UTF-8. Run Doctor at a Swift package or Tuist workspace root.
- `doctor.toolchain.minimum` (error) — the `swift-tools-version` line, or a
  Tuist `swiftVersion` or `SWIFT_VERSION` value, is below Swift 6.2. Raise it
  deliberately before adopting InnoDI.
- `doctor.toolchain.unknown` (error) — that declaration is missing, or Doctor
  cannot read a version from it. Declare Swift 6.2 or newer in `Package.swift`
  or `Tuist.swift`.
- `doctor.analysis.empty-scope` (warning) — the migration check found no Swift
  file under the root, and Doctor does not call an unanalyzed root healthy.
  Check `--root` and the target source paths.
- `doctor.plugin.missing` (warning) — a target that owns a `@DIContainer` or
  `@DIContainerRole` source does not list `InnoDIDAGValidationPlugin` in its
  literal `plugins:` array. The path is the manifest that declares the target:
  a nested package's own `Package.swift` for a container inside it. Attach the
  plugin to that target.
- `doctor.plugin.analysis-incomplete` (error) — Doctor cannot prove which
  target owns a container source or whether that target attaches the plugin.
  No literal target `name:` or `path:` covers the source, two targets cover it
  equally, a `plugins:` argument is not a literal array, the root's or a
  nested package's `Package.swift` cannot be read, or the root is a Tuist
  workspace, whose target mapping Doctor does not read. A directory that no target declares,
  such as a leftover example, looks the same as a target whose path is
  computed. Declare a target for the source or remove it when nothing builds
  it; otherwise check that target's plugin by hand.
- `doctor.graph.incomplete` (warning) — Doctor could not build the provider
  graph of the sources it checks, for example because two declarations share
  one container identity, so it makes no
  `unchanged` claim about `--apply`. Run `InnoDI-DependencyGraph` for the
  target and review its preflight diagnostics.

Doctor also reports `container.dependency-cycle` (error) for a provider cycle
in the sources it checks, and each blocking `migrate.*` diagnostic below as an
error.

`InnoDI-Migrate` prints a blocking diagnostic as `[<code>] <path>: <message>`
on standard error and lists it under `diagnostics` in the `--report` JSON. A
blocking diagnostic stops the run before its first write: `--check` and
`--write` exit `2`, and `--report` reports the status `blocked` and exits `2`.
Two codes record work instead of blocking it:

- `migrate.source-update` — a file the run would change (a `MIGRATE` line from
  `--check`, which then exits `1`) or changed (a `MIGRATED` line from
  `--write`); it is also the `code` of each `changes` entry in the `--report`
  JSON. Review the change, then run `--write`.
- `migrate.preserved-source` — a `RECOVERY` line naming the displaced file the
  tool keeps beside a rewritten source as
  `.innodi-migrate-recovery-<name>-<UUID>`; `InnoDI-Doctor --apply` prints the
  same line. Review it after closing editors, then remove the copies you no
  longer need.

Each change lists the rules that rewrote the file after `rules:`, and the
`--report` JSON lists them under `changes[].rules`:

- `migrate.feature-root` — 4.3: `@DIFeatureRoot` moves into
  `@SubContainer(featureRoot:)`.
- `migrate.concrete-argument` — 5.0: the removed `concrete:` argument is
  dropped.
- `migrate.container-role` — 6.0: `@DIContainer(root:mainActor:)` options and
  the `@DIComponent` and `@DIHierarchyRoot` markers become `@DIContainerRole`.
- `migrate.input-attribute` — 6.0: `@Provide(.input)` becomes `@Input`.
- `migrate.parent-key-path` — 7.0: a parent key path with a named root becomes
  `\Self.member`.
- `migrate.swiftui-import` — 7.0: a file that relied on the `InnoDISwiftUI`
  re-export of SwiftUI imports SwiftUI itself.

These diagnostics block every write:

- `migrate.parse-error` — a source under the root is not valid Swift. Fix it
  before rerunning.
- `migrate.output-parse-error` — a rewrite would produce invalid Swift. This is
  an `InnoDI-Migrate` defect; report it with the file and migrate that file by
  hand.
- `migrate.unqualified-ownership-ambiguous` — an unqualified InnoDI-named
  attribute could belong to another module that the file imports or the root
  declares. Module-qualify it as <doc:MigrationGuide> describes, or pass
  `--trust-module <name>` for a module that declares no such attribute.
- `migrate.rewrite-target-ambiguous` — the rewrite would spell `Input`,
  `DIContainerRole`, or `ContainerRole`, but the scanned sources or an import
  declare another declaration with that name. Write `@InnoDI.Provide(.input)`
  or `@InnoDI.DIContainer`, or rename that declaration.
- `migrate.legacy-form-unsupported` — a legacy spelling sits where the rewrite
  cannot reach it, such as inside an `#if` clause of an attribute list or in a
  macro argument. Migrate it by hand.
- `migrate.input-argument-unsupported` — the argument list of
  `@Provide(.input)` has a comment or a labeled argument other than
  `escaping:`. Rewrite it to `@Input` by hand.
- `migrate.concrete-argument-unsupported` — a `concrete:` argument is not a
  comment-free `true` or `false` literal. Remove it by hand.
- `migrate.concrete-placement-ambiguous` — a `@Provide(concrete:)` remains
  that is not on a direct `@DIContainer` member. Move it to one, or remove the
  argument by hand.
- `migrate.feature-root-ambiguous` — a `@DIFeatureRoot` remains that the 4.3
  rewrite cannot move. Move it into `@SubContainer(featureRoot:)` by hand.
- `migrate.parent-key-path-unsupported` — a parent key path in `@SubContainer`
  or `@SubContainerFactory` has a nested component or another spelling that
  names no single member, or a comment inside a named root such as
  `\Parent.member`. Spell each one as `\Self.member`.
- `migrate.container-role-duplicate` — one container carries two `@DIComponent`
  or two `@DIHierarchyRoot` markers. Remove the duplicate.
- `migrate.container-role-conflict` — one container is marked as both a
  component and a root. Choose one role.
- `migrate.container-option-comment` — a comment sits inside the legacy
  container options or on a marker the rewrite removes. Migrate that
  declaration by hand.
- `migrate.container-option-nonliteral` — `root:` or `mainActor:` is not a
  `true` or `false` literal. Use a literal, or migrate the declaration by hand.
- `migrate.swiftui-import-access-ambiguous` — the access of the SwiftUI import
  a file needs cannot be chosen from source alone. Pass
  `--swiftui-import-access <internal|package|public>`, and give the same
  choice to the later `--check` and to `InnoDI-Doctor`; see
  <doc:MigrationGuide>.

A `--write` that fails after it starts writing, because a source changed during
the run or a write failed, prints one `Error:` line and exits `2`. The line
names the file, says whether earlier writes were rolled back, and lists every
retained recovery file.

## Internal diagnostics

- `internal.codegen-invariant` — the code generator encountered a case
  validation should have rejected. The message embeds the internal
  description; please file a bug with the full diagnostic text.
