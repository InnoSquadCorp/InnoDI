# Migration Guide

Version-by-version upgrade notes. For full release-time
highlights and breaking-change tables, read
[`CHANGELOG.md`](https://github.com/InnoSquadCorp/InnoDI/blob/main/CHANGELOG.md);
this article reorganizes the same information by **what
changes a consumer must make**.

## Overview

| From → To | Change category | Required actions |
|---|---|---|
| 1.x → 2.x | Validation policy hardening | Re-run macro tests; resolve any new diagnostics raised by the stricter validator. |
| 2.x → 3.x | OSS baseline + governance | No code change required. Update internal release tooling to read version sections (in `CHANGELOG.md` since 7.0, `RELEASING.md` before) instead of legacy notes. |
| 3.x → 4.0 | Public-contract consolidation | Adopt the new `withNames:`/`with:`/`bindings:` matrix on `@SubContainer`. Stop importing `_LazyCell`. Rename any container member starting with one of the reserved `_storage_` / `_override_sub_` / `_innoDISubBuild_` prefixes. |
| 4.0 → 4.1 | DX hardening | No `@SubContainer(... withNames:)` migration is required. Continue using `withNames:` in stacked peer-macro contexts and prefer `with:` for new single-macro sites where Swift's type-checker accepts key paths. Update parsers of the lock-timeout stderr block to read structured fields. |
| 4.1 → 4.2 | `@SubContainer` wiring simplification | Replace every `withNames:` site with `with:` key paths or split stacked peer-macro helper generation into manual/root helper code. `withNames:` is no longer accepted by the public macro signature. |
| 4.2 → 4.3 | Feature-root helper integration | Move new SwiftUI feature root helpers from stacked `@DIFeatureRoot` usage into `@SubContainer(featureRoot:)` or `featureRoots:`. `@DIFeatureRoot` remains deprecated for compatibility. |
| 4.x → 4.x+1 (experimental) | `@GenerateMock` opt-in | RFC 0001 stage 1-3 ship as **experimental** — the attribute is stable, the generated mock shape may evolve. Adoption is opt-in. See <doc:AutoMock>. |
| 5.x → 6.0 | Explicit input and container-role vocabulary | Replace `@Provide(.input)` with `@Input`, and hierarchy/isolation markers with `@DIContainerRole`; see [5.x → 6.0](#5x--60-vocabulary). |
| 7.0 → 7.1 | `@GenerateMock` general availability | Most code needs no source change. Semantic versioning now covers the generated mock shape. `@GenerateMock` now rejects a requirement whose own platform `@available` is later than InnoDI's minimum platforms and a `where Self:` refinement other than `Sendable` or `AnyObject`; a hosted feature root on a `.shared` child deprecates `close:`; `InnoDI-Doctor` rejects options it used to ignore. The build plugin can now report a dependency cycle through a `Lazy` or `Provider` argument that a same-named `fileprivate` or Tuist-module container used to make ambiguous, and the trap for a `Lazy` or `Provider` handle resolved during initialization has new text. Renames and root roles that only worked around build-plugin failures can be reverted. `CHANGELOG.md` lists every upgrade action. See <doc:AutoMock>. |
| 6.x → 7.0 | Canonical parent key paths, explicit SwiftUI imports, typed prewarm, optional owned async lifecycle | Spell sub-container parent key paths as `\Self.member` and import SwiftUI wherever a file imports `InnoDISwiftUI`; `InnoDI-Migrate` does both. Raise macOS targets to 14 and move host-owner observation to Observation. Migrate key-path prewarm calls by hand. Owned preparation and override helpers are optional additions; see [6.x → 7.0](#6x--70). |
| 4.x → 5.0 | Contract hardening | Remove `concrete:` and deprecated `@DIFeatureRoot`; adopt the supported declaration matrix, actor-correct access, and graph JSON schema v2. `@GenerateMock` remains experimental until its independent GA criteria pass. |

These rows describe historical transitions, not interchangeable current API
recipes. When skipping releases, apply every relevant hop and finish with the
6.x → 7.0 section.

The rest of this article expands each row in the order users
historically need them: the 4.1 → 4.2 wiring simplification first, then 4.0
→ 4.1 operational hardening, then the 5.0 surface and older hops.

---

## 6.x → 7.0

InnoDI 7.0 includes the macro-first APIs described below. Each item lists a
source or dependency change and how to apply it. Run the read-only check first.
The migrator covers only the rules named
below; it does not perform the typed-prewarm or owned-lifecycle migrations.

### Parent key paths spell `\Self.member`

`@SubContainer(with:)` and the `parent:` side of `@SubContainer(bindings:)` and
`@SubContainerFactory(bindings:)` require `\Self.member`. InnoDI always read
only the member name, so a named root such as `\AppContainer.config` was
never checked against the declaring container. 7.0 rejects it with
`sub.noncanonical-parent-key-path` and a fix-it. A nested component such as
`\Self.config.baseURL` used to wire only its last component; 7.0 rejects it as
`sub.invalid-same-name-wiring` or `sub.invalid-bindings`.

`InnoDI-Migrate` rewrites named roots to `\Self` and blocks nested
components:

```bash
swift run InnoDI-Migrate --root /path/to/consumer --check
swift run InnoDI-Migrate --root /path/to/consumer --write
```

When the check reports `migrate.unqualified-ownership-ambiguous`, the file
imports a module that could declare an attribute with the same name, such as
another `SubContainer` or `Provide` macro. The message lists those modules.
Qualify the attribute, for example as `@InnoDI.SubContainer`, or rerun with
`--trust-module <name>` for each listed module that declares no InnoDI-named
attribute or macro. An application usually trusts its own modules this way:

```bash
swift run InnoDI-Migrate --root /path/to/consumer --check --trust-module Domain --trust-module Features
```

Trust never overrides a same-named declaration the migrator finds in the
scanned sources. `\Self.member` also compiles
with InnoDI 6.0, so the rewrite can land before the upgrade.

The migrator also blocks instead of guessing in two more cases. A legacy
spelling that no rewrite reaches, for example inside an `#if` clause of an
attribute list or inside a macro argument, reports
`migrate.legacy-form-unsupported`; migrate it by hand. A rewrite that would
produce a name the scanned sources declare themselves, such as `Input` or
`ContainerRole`, reports `migrate.rewrite-target-ambiguous`; qualify the
attribute with `InnoDI.` or rename the local declaration.

### Override builders require an unshadowed Swift type qualifier

Generated `Overrides` builders with provider or sub-container override slots
now include `set(_:to:)` and `useDefault(_:)`, whose signatures use
`Swift.WritableKeyPath`. This is a source-compatibility change even if the
application never calls those helpers: ordinary synchronous and
`validateDAG: false` containers with slots also require `Swift` to resolve to
the standard-library module in type position. Empty and input-only builders
have no slots, emit neither helper, and gain no qualifier requirement from them.

Rename a visible type or typealias named `Swift`, or move the container to a
scope that does not expose it. The full-source plugin reports
`container.reserved-module-name` for same-target, enclosing, inherited and
visible imported type shadows. A value named `Swift` remains safe for these
type-only helpers; unused `InnoDI` and `_Concurrency` qualifiers keep their
existing rules. Because inherited types can also shadow `Swift`, a slot-bearing container
nested in a class with an unverifiable SDK-only or binary-only superclass can
now report `generated-qualifier.inheritance-unverifiable`. Move that container
to file scope or a non-class namespace, or make its superclass chain available
as indexed source. `InnoDI-Migrate` does not perform these changes.

### InnoDISwiftUI no longer re-exports SwiftUI

`import InnoDISwiftUI` used to make every SwiftUI name visible. In 7.0 it
still re-exports InnoDI, but a file that uses SwiftUI must import SwiftUI
itself. That includes a file whose only SwiftUI use is generated code: a
`@SubContainer(featureRoot:)` helper or `@DIEnvironmentBridge` expands to
`SwiftUI.`-qualified names, which resolve only when the file imports
SwiftUI. Without the import, such a file fails with errors such as
`cannot find type 'Text' in scope`.

`InnoDI-Migrate` adds a full SwiftUI import in the matching conditional scope
and preserves import attributes, comments and indentation. A scoped import
such as `import struct SwiftUI.Text` does not provide every SwiftUI name.
An exported InnoDISwiftUI import gains `@_exported public import SwiftUI`, so
clients keep seeing SwiftUI under either import-default compiler setting.

Source syntax alone cannot always choose the right access level: implicit
access can conflict with an explicit import in another file, while an unused
`public import` can fail a warnings-as-errors build. In those cases the
`migrate.swiftui-import-access-ambiguous` diagnostic blocks every write.
Review the target's SwiftUI uses and select access explicitly for that root:

```bash
swift run InnoDI-Migrate --root /path/to/target-sources --write --swiftui-import-access internal
```

Use `package` or `public` instead when SwiftUI types appear in package or public API. Existing adequate
imports are not downgraded; exported imports always remain public. The choice
applies to that migration root, which has no authoritative target map, so use
a narrower root when different targets need different choices. Rebuild with
the consumer's normal import-default and warning settings after migration.
For mixed access within one target, first add explicit full `package`/`public`
SwiftUI imports in the files whose API needs them, then rerun with
`--swiftui-import-access internal` for the remaining files. Their existing
higher-access imports are retained.
Also normalize existing implicit SwiftUI imports in peer files before choosing
new explicit `internal` or `package` imports. The flag does not rewrite those
peer imports. A mixed implicit/non-public explicit plan is blocked, including
when the conflicting imports would both be introduced in the same run. No
partial writes occur; review target boundaries and import defaults rather than
promoting every import to public to bypass the diagnostic.
The rule remains idempotent for the same choice; a successful source rewrite is
not a substitute for the compiler's type and access checks.

Check a root migrated with a choice using that same choice, and pass it to
`InnoDI-Doctor` too:

```bash
swift run InnoDI-Migrate --root /path/to/target-sources --check --swiftui-import-access internal
swift run InnoDI-Doctor --root /path/to/package --swiftui-import-access internal
```

Without the choice, an explicit `internal` or `package` SwiftUI import below
the visibility of its `InnoDISwiftUI` import still reports
`migrate.swiftui-import-access-ambiguous`: source alone cannot tell it from an
unmigrated file whose public API relied on the removed re-export.

### Explicit feature-root hosting

The identity/close overload now requires
`featureRoots: [FeatureRoot(RootView.self, hosted: true)]`. Import `SwiftUI` and
`InnoDISwiftUI` in the same file as the parent container. The old
`featureRoot: RootView.self` and unhosted `FeatureRoot(...)` keep the direct
zero-argument helper. Previously the host overload appeared whenever modules
were discoverable, even in files that did not import them; unrelated build
order could therefore break a non-hosted consumer. No source rewrite guesses
whether the application wants host ownership.

### macOS 14 and an Observation-based host owner

The macOS floor rises from 13 to 14 so `InnoDISwiftUI` can use the
Observation framework on every platform. The other floors are unchanged:
iOS 17, tvOS 17, watchOS 10, and visionOS 1.

`DIContainerHostOwner` is now an `@Observable` class instead of an
`ObservableObject`. Its `phase` is still the only observed property, and
`DIContainerHost` keeps the owner in `@State` instead of `@StateObject`.
Apply these changes by hand; each depends on application settings:

- Raise every macOS deployment target below 14 that links InnoDI.
- Replace `owner.$phase` and `owner.objectWillChange` subscriptions with
  `withObservationTracking`, or read `owner.phase` from a SwiftUI view.
- Replace `@StateObject var owner = DIContainerHostOwner()` with
  `@State var owner = DIContainerHostOwner()`.

Observation calls an `onChange` handler before the new value is stored, as
`@Published` did. Read `owner.phase` after the change, for example from a
view or a task, instead of inside the handler.

### Asynchronous parents are rejected as child inputs

A `@SubContainer` child input wired to an asynchronous parent member now fails
with `sub.async-parent-member`. In 6.0 the same wiring failed to compile with
an unrelated missing-member error inside the generated child construction, so
no compiling source changes. Wire a synchronous parent member, or construct
the child after awaiting the parent member. `@SubContainerFactory(bindings:)`
reports the same code instead of
`provide.with-dependency-requires-synchronous-provider`; make that child input
`@Input(.assisted)` and pass the awaited value to the factory.

### Choose when asynchronous shared work starts

7.0 accepts `initialization: .onDemand` together with `asyncFactory:`. Nothing
changes for an existing eager provider. Use this table to choose a shape for
asynchronous construction:

| Need | Declaration |
|---|---|
| Start during initialization and never cancel | `@Provide(.shared, asyncFactory:)` |
| Start on the first read, and let the owner close it | `@Provide(.shared, initialization: .onDemand, asyncFactory:)` |
| Construct a fresh value on every read | `@Provide(.transient, asyncFactory:)` |
| Observe status, prepare a selected shared graph, or retry after failure | Opt in to `generateOwned: true` and use the generated owner; retain ``DIAsyncScope`` for explicit custom lifecycle adapters |

Moving an eager provider to `.onDemand` changes its accessor to
`get async throws`. A consumer that read the provider without `try` must add
it, and a sibling consumer with a non-throwing `async` factory must declare
`async throws`. Call `closeAsyncProviders()` where the feature that owns the
container ends. See <doc:Provide> for the lifetime contract.

### Replace key-path prewarm calls with typed selections

This is a required source migration for existing synchronous prewarm users.
Replace `try container.prewarm(\FeatureContainer.metrics)` with
`container.prewarm(.metrics)` and remove `try` from empty calls. The generated
method is nonthrowing and retains selected order, shared-cache identity and
laziness of unselected providers. Unsupported providers now fail at compilation;
`DIPrewarmError` remains declared but is no longer thrown by this method.

`InnoDI-Migrate` does not rewrite these calls. Convert dynamic `PartialKeyPath`
values and generic adapters by hand to the concrete container's generated
`_InnoDIPrewarmProvider` tokens or an explicit warming closure. There is no
key-path fallback. Only synchronous on-demand shared providers have cases;
tokens from different containers are distinct types. Cases follow the
container's visibility, even when the corresponding getter is less visible.
No natural-name `PrewarmProvider` alias is generated. See <doc:Provide>.

### Optionally adopt owned preparation and one-operation cleanup

`generateOwned: true` on either container macro adds a separate construction
path; existing initializer call sites retain their behavior. Use `makeOwned`
for direct overrides or `makeOwnedWithOverrides` for a required throwing
`Overrides` builder. Both return after setup and eager-work admission, before
readiness. On the returned owner, `prepare(.service)` produces a report;
`requireReady(.service)` throws ``DIAsyncPreparationFailure`` for non-ready
entries. `retryAndRequireReady(.service)` performs one retry transaction.

Long-lived owners require explicit `await owner.close()`. For one operation,
the generated `withPrepared` prepares the selected async graph, requires
readiness before entering its operation, and awaits close before returning or
throwing. It exists only for owned containers with async shared providers.
The preparation failure carries a report, not the original factory error.
See <doc:OwnedContainers> for cancellation and error precedence.

The existing 6.0 preparation APIs also have a cancellation behavior correction
in 7.0. Cancelling a caller no longer invents a `cancelled` provider state:
`DIAsyncScope.prepare()` returns the real state, while
`DIAsyncPreparationPlan.prepare(_:)` throws `CancellationError` for the caller.
Handle that error separately from a report containing failed/cancelled providers.
A different, uncancelled caller can join still-running work without retry;
`retry` remains valid only after the provider itself fails or is cancelled.
This applies while the owner stays open. `withPrepared` still closes its fresh
owner before propagating cancellation.

`owner.container` is a different nominal view type. Its async getters require
`try await`; original-container annotations, key paths, custom methods and
protocol conformances do not transfer. Adapt consumers to concrete services or
the generated view. Copies share the same async scopes and close boundary.
Close prevents later async reads but does not revoke returned services or
synchronous getters, adopt borrowed children, or drain cancellation-ignoring
factories. Synchronous transient values and eligible `Lazy`/`Provider` handles
retain their documented per-read behavior.

Opting in requires `validateDAG: true`. Async transient, assisted, collection,
transient-child, feature-root and custom-global-actor shapes remain unsupported.
Rename authored `makeOwned` or `makeOwnedWithOverrides` declarations before
opting in; rename `withPrepared` only when an owned async graph generates it.
The `_InnoDI` namespace remains reserved. Non-owned containers acquire none of
these owner helper name restrictions.

The separate `initializationOrder: ContainerInitializationOrder.dependency`
option is also additive. Declaration order stays the default; review observable
factory side effects before choosing dependency order. See <doc:DIContainer>.

### Optionally make test overrides and strict preflight explicit

Existing override assignments still work. `overrides.set(\.optional, to: nil)`
records an explicit optional-nil value; assigning `nil` to the field or calling
`overrides.useDefault(\.optional)` leaves its live factory enabled. A transient
value override returns the stored value on every read; it does not become a
fresh-value factory.

With `InnoDITesting`, pass `preset.applyValidated` to a throwing override
builder, including `withPrepared`'s `overrides:` argument, to apply the preset
and enforce strict marked-effect coverage before live construction. Unmarked
effects remain unverified. The existing `validated(base:profile:)` supports
custom policies; `applyValidated` preserves applied mutations if it throws.
MainActor isolation and the preset's `@Sendable` capture contract still apply.
Use an isolated override closure for actor-bound values.

### SwiftSyntax 604.0.0

InnoDI 7.0 requires SwiftSyntax exactly `604.0.0`. Every package in the
dependency graph must agree on it, so move other macro packages to 604.0.0
first, or stay on InnoDI 6.x until they support it. Xcode 27 (Swift 6.4)
builds InnoDI's macros with the matching SwiftSyntax prebuilt. Xcode 26.x
(Swift 6.3) and Swift 6.2 compile SwiftSyntax from source, which slows clean
builds but changes no behavior.

Versions after 7.0.2 accept `603.0.2...604.0.0`. A fresh resolution or
`swift package update` with no other SwiftSyntax constraint selects `604.0.0`,
and an existing `Package.resolved` keeps its pin while that version stays in
range. A graph that another macro package limits to versions below `604.0.0`
resolves when the two ranges overlap, to `603.0.2` today, instead of failing
to resolve.

---

## 4.2 → 4.3

### Feature-root helpers move into `@SubContainer`

```swift
// Before
@SubContainer(scope: .shared, with: [\Self.config])
@DIFeatureRoot(DashboardRootView.self)
@DIFeatureRoot(DashboardShellView.self, as: "dashboardShell")
var dashboard: DashboardContainer

// After
@SubContainer(
    scope: .shared,
    with: [\Self.config],
    featureRoots: [
        FeatureRoot(DashboardRootView.self),
        FeatureRoot(DashboardShellView.self, as: "dashboardShell")
    ]
)
var dashboard: DashboardContainer
```

For the common single-root case, prefer the shorter form:

```swift
@SubContainer(scope: .shared, with: [\Self.config], featureRoot: DashboardRootView.self)
var dashboard: DashboardContainer
```

The generated helper names are unchanged: the default root still emits
`dashboardRootView()`, and an alias such as `"dashboardShell"` emits
`dashboardShellRootView()`. The difference is ownership: helper generation now
belongs to the `@DIContainer` member expansion, so `@SubContainer` no longer
needs to be stacked with another peer macro on the same property.

In 4.3, `@DIFeatureRoot` remained available as a deprecated compatibility
macro. InnoDI 5.0 removes it; migrate every remaining call site to
`featureRoot:` / `featureRoots:` before upgrading.

---

## Internal v1-v3 adopters moving to 4.x

Teams that adopted early InnoDI builds in a modular
monorepo should treat 4.x as a validation and public-contract migration, not
only a package-version bump.

Recommended order:

1. Add the 4.x package dependency and build one target without the DAG plugin.
2. Fix macro diagnostics first: reserved generated prefixes, missing factories,
   concrete opt-ins, and custom `init` declarations inside container types.
3. Migrate nested container wiring to `with:` or `bindings:` before enabling the
   hierarchy validator.
4. Enable `InnoDIDAGValidationPlugin` on the target and move `--scratch-path`
   to a local disk if derived data lives on a shared volume.
5. Add `Tools/check-docs-code-blocks.sh` and strict-concurrency tests to the
   repo gate so local examples and internal tutorials do not drift.

Do not migrate by wrapping InnoDI in a runtime service locator. That preserves
old call sites but removes the reviewability and graph validation that make the
4.x line worth adopting. See <doc:AntiPatterns> for boundary examples.

---

## 4.1 → 4.2

### `@SubContainer(... withNames:)` removed

```swift
// Before
@SubContainer(scope: .shared, withNames: ["config", "apiClient"])
var feature: FeatureContainer

// After
@SubContainer(scope: .shared, with: [\Self.config, \Self.apiClient])
var feature: FeatureContainer
```

`withNames:` is no longer present in the public `@SubContainer` signature,
the macro parser, or build-support hierarchy validation. Most sites should
move directly to `with:` because it gives key-path autocompletion and rename
safety in IDE refactors.

If a property previously stacked `@SubContainer` with another peer macro and
used `withNames:` to avoid Swift's key-path circular reference limitation,
split that helper generation instead of keeping the string escape hatch. For
example, keep `@SubContainer(scope:with:)` on the container member and add a
small extension method that constructs the root view from the generated child
container.

`bindings:` remains the explicit child-label to parent-member remapping form,
and `with: []` remains the explicit empty same-name subset that emits
`Child()`.

### Validation plugin state directory

The DAG validation build plugin now stores its lock/cache state under
SwiftPM's `pluginWorkDirectoryURL` instead of `<package>/.build`. This keeps
state off unsafe package-root filesystems when callers move the SwiftPM
scratch path with `swift build --scratch-path /tmp/innodi-cache`.

For lock diagnostics, pass the scratch/plugin state directory you want to
inspect to `swift run InnoDI-DependencyGraph --diagnose-lock <path>`.

### Documentation snippet gate

Release and PR gates now run `Tools/check-docs-code-blocks.sh`. Only Swift
fenced blocks immediately preceded by `<!-- innodi:compile -->` are compiled,
so illustrative snippets stay unmarked while contract snippets fail CI when
they drift.

---

## 4.0 → 4.1

### Lock-timeout stderr format change

The validation coordinator's lock-timeout diagnostic moved from
a one-line message to a structured multi-line block. CI scripts
that grep the previous wording (`Timed out waiting for
validation coordinator lock at '...'`) should switch to the
structured fields:

```text
path:        <the lock path>
waited:      <seconds>s
holder pid:  <pid>
holder age:  <seconds>s
boot id:     <id>
```

If you only ever read exit code `1` plus the metrics artifact's
`reasonCodes` array, no change is needed.

### Filesystem safety guard — opt-in for unsafe scratch paths

If your build runs the SPM scratch directory on **NFS**,
**SMB**, **CIFS**, **WebDAV**, or some FUSE-based filesystems,
the coordinator now refuses to acquire its lock. Either:

1. Move the scratch path: `swift build --scratch-path /tmp/innodi-cache`
2. Opt-in to the unsafe path: `INNODI_ALLOW_UNSAFE_LOCK=1 swift build`
   (the coordinator still emits a warning so the bypass is
   auditable in CI logs).

Local APFS / HFS+ / ext4 / btrfs / xfs / tmpfs builds need no
change.

### Macro-synthesized `fatalError` traps removed

If you depended on the runtime `fatalError("...")` that
`@Provide(.transient)` used to synthesize for malformed input
(no factory, wildcard parameters, unknown scope), be aware those
traps are gone. The same conditions now produce a build-time
diagnostic plus a Swift compiler "stored property has no initial
value" error from the property whose accessor was dropped.

This was source-incompatible only for callers who relied on the
trap as a runtime gate — which we believe is no one — but is
listed here for completeness.

### `ValidationReasonCode.unsafeFilesystem` (artifact change)

If you parse the validation metrics JSON artifact, add a case
for `unsafe-filesystem`. It appears in the `reasonCodes` array
when the FS guard fail-fasts. No schema bump because the field
is `[String]` and has always been open.

### New operator tools

Two additions that you don't have to use, but might want to:

- `swift run InnoDI-DependencyGraph --diagnose-lock [<scratch-path>]` —
  prints filesystem class, environment overrides, and any
  active/stale lock files with metadata. Runbook for
  `lock-contention-timeout` on CI.
- `Tools/check-no-fatalerror-in-macros.sh` — repository-local
  guard that fails CI if any direct `fatalError(...)` slips into the
  macro plugin sources. Runtime invariant paths use the hidden
  `_innoDITrap` entry point instead.

---

## 5.x → 6.0 vocabulary

The 6.0 source vocabulary separates external inputs from provider lifetime and
makes hierarchy/isolation intent part of `@DIContainer`:

```swift
// Before
@DIComponent
@DIContainer(mainActor: true)
struct FeatureContainer {
    @Provide(.input) var config: FeatureConfig
}

// After
@DIContainerRole(
    role: ContainerRole.component,
    mainActor: true
)
struct FeatureContainer {
    @Input var config: FeatureConfig
}
```

Use `@DIContainerRole(role: ContainerRole.root)` in place of `@DIHierarchyRoot`
combined with `@DIContainer(root: true)`. A container with neither marker that
used `@DIContainer(mainActor: true)` becomes
`@DIContainerRole(role: ContainerRole.local, mainActor: true)`, because the
role macro requires `role:`. For 6.0, `InnoDI-Migrate --check`,
`--report`, and `--write` apply the new spelling mechanically, preserve
`validateDAG` and `escaping`, and are idempotent. The migrator leaves commented,
dynamic, or conflicting role sites unchanged and emits a blocking diagnostic
rather than guessing intent.

`@Input(.assisted)` records that the value arrives at a child-factory call.
For 6.0, declare a source-visible nested
`@AssistedFactory(...static:...assisted:...) struct AssistedFactory {}` and let
the parent own it with `@SubContainerFactory(Child.self, bindings: ...)`.
Whole-source validation requires every ordinary child input exactly once and
rejects assisted inputs in the static binding list. RFC 0006 accepts these
spellings; migrate pinned 5.x pilots before adopting the stable 6.0 contract.

Replace `_InnoDIMultibindingPrototype(members: ["first", "second"])` with a
direct injectable collection declaration:

```swift
@Multibinding([\Self.first, \Self.second])
var services: [any Service]
```

For current 7.0.x usage, contributors need to be **assignable** to the array
element type, not textually identical; see <doc:Composition>. The following
paragraph records the original 6.0 transition.

Contributor key-path order is output order. Contributors must be synchronous
direct managed dependencies whose written type exactly matches the array
element type. The collection preserves contributor lifetimes and overrides,
can itself be injected into another provider, and has its own test override.
The superseded SPI was removed after public `@Multibinding` replaced its
ordered-collection contract. Pinned preparation consumers must migrate to the
public spelling before adopting 6.0.

Keyed, provider-backed, or otherwise factory-built collections declare their
graph identity separately from runtime composition:

```swift
@Provide(
    .transient,
    collection: .keyedProviders([
        .init(key: "auth", contributor: \Self.auth),
        .init(key: "logging", contributor: \Self.logging),
    ]),
    factory: makeProviders()
)
var providers: DIKeyedProviderCollection<String, any Service>
```

Only the closed literal forms `.ordered`, `.keyed`, `.providers`, and
`.keyedProviders` are accepted at `@Provide(collection:)`. An explicit empty
array is valid and remains distinct from omitted metadata. Keys, order,
canonical contributor IDs, and the contributors' declared lifetimes are graph
contract; InnoDI does not inspect factory bodies, discover module members, or
apply an implicit last-wins rule.

Graph JSON consumers must opt into schema v6 for 6.0. In addition to the v4
provider contract, v5 records every factory parameter's canonical provider ID
and eager, `Lazy`, or `Provider` kind. Fixed and assisted child ownership also
records canonical child-input-to-parent-provider binding pairs. Schema v6 adds
explicit collection kind, key, order, contributor ID, and contributor lifetime.
Source line and column changes remain diagnostic-only, while endpoint,
deferred-kind, or collection metadata changes are contractual. `--diff` rejects
older documents, providers missing binding arrays, and malformed collection
metadata, so regenerate both baselines before enabling
`--check-contract` on this version.

`--why` and `--dependents` now resolve unqualified selectors against container
and provider namespaces together. If one spelling names both kinds, the query
fails with both candidate lists. Retry with `container:<selector>` or
`provider:<selector>`. Exact graph IDs continue to select their existing target.

### Generated runtime tracing

6.0 container initializers, component dependency initializers, and
`withOverrides` overloads add a final defaulted `_innoDITrace:` parameter.
Existing calls remain source-compatible because the default is
``DITraceContext/disabled``. To correlate runtime events with schema-v6 graph
providers, construct a ``DITraceContext`` with the graph target ID keyed by the
runtime module name and pass it when creating the container. Generated
providers then record factory starts and terminal outcomes, overrides, cache
hits, and async/on-demand wait relationships without copying provider IDs into
application code.

Trace event decoders must accept the 6.0 fields `ownerID`, `generation`,
`origin`, `relatedProviderID`, and `relatedInstanceID`, plus the new
`waitStart` and `waitEnd` kinds. Events remain metadata-only: provider identity,
UUIDs, generation, origin, relation, kind, and monotonic time are present;
input values, results, tokens, error values, and service descriptions are not.
Runtime work started opaquely inside a factory is outside automatic tracing.

---

## 4.x → 5.0

5.0 restores the compiler and graph contracts before adding more macro
surface. The originally paired wiring simplification has already landed, and
experimental features do not automatically become GA because this is a major
release.

| Area | Consumer effect |
|---|---|
| `concrete:` | Delete the argument. The declared property type determines concrete versus existential storage. |
| `@DIFeatureRoot` | Replace it with `@SubContainer(featureRoot:)` or `featureRoots:`. |
| Declaration kinds | Use file-scope or nominally nested non-generic structs for 5.0 containers/components; unsupported kinds, local scopes, and explicit `private` containers receive dedicated diagnostics. Use `fileprivate` for same-file mounting or a default-access container inside a private namespace. |
| `@Provide` declaration | Keep exactly one `@Provide` on a uniquely named, unescaped, direct, plain, stored instance `var` in its supported `@DIContainer`. Remove duplicate provider attributes or property names, backtick-escaped names, `let`, computed/observed accessors, storage modifiers, property wrappers, conditional/unknown attributes, setter access controls, all source-written property-level actor attributes (including `@MainActor`), standalone, and indirectly nested uses. Request isolation with `@DIContainer(mainActor: true)` and never attach `_InnoDIProvideAccessor` manually. |
| `@SubContainer` declaration | Keep exactly one `@SubContainer` on an unescaped, direct, plain, stored instance `var` in its supported parent `@DIContainer`. Move complete child declarations out of `#if`, remove competing wrappers and storage/accessor modifiers, and never attach `_InnoDISubContainerAccessor` manually. |
| Provider type | Replace opaque `some Protocol` with existential `any Protocol`. Replace implicitly unwrapped `T!` with explicit `T` or `T?`. |
| Function-valued `.input` | Generated initializer parameters remain eager `T` values, so `try` / `await` argument evaluation is unchanged. Direct non-optional function types are detected automatically. Add literal `escaping: true` when a non-optional function type is hidden behind a typealias; the option is invalid outside `.input`. |
| Construction source | A `.shared`/`.transient` member must have exactly one of `factory:`, `asyncFactory:`, `Type.self`, or a property initializer. An `.input` member must have none and cannot use `with:`. |
| Sibling wiring | Use uniquely named, unescaped parameters on the root `factory:`/`asyncFactory:` closure literal, or `Type.self` with a literal array containing only canonical direct-member key paths such as `[\Self.config]` (or `[]`). Duplicate effective names across ordinary, `Lazy<T>`, and `Provider<T>` parameters and all backtick-escaped dependency parameter names are rejected. Named/module/typealias roots, nested components, optional chaining, subscripts, and computed elements are rejected. `with:` supports synchronous providers only. Non-closure factories and property initializers are zero-edge sources and cannot read sibling members. |
| Factory effects | Declare async and throwing effects explicitly. Effect compatibility remains enforced with `validateDAG: false`; `Type.self`/`with:` remains synchronous-only. |
| MainActor | Put dependency conformers, construction, and use of non-`Sendable` generated values for `mainActor: true` components on `@MainActor`. From off actor, construct and consume them inside `MainActor.run`; use direct `await` only when the isolated operation returns a `Sendable` result. Override-application closures for convenience initializers, `withOverrides`, child overrides, and component mounting are now `@MainActor`. |
| Non-main-actor async `withOverrides` | Generated `async` / `async throws` methods and operation closure types are `nonisolated(nonsending)`. They retain the caller's actor executor, so arbitrary non-`Sendable` containers and closures stay within the caller's isolation. Sync overloads are unchanged. |
| Validation | Replace dynamic scope expressions, conditional provider attributes, and complete `@Provide` or `@SubContainer` member declarations inside `#if` with supported, statically analyzable forms. |
| Generated names | Rename direct container declarations beginning with `_storage_`, `_override_`, `_innoDI`, or `_InnoDI`, plus any direct declaration named `InnoDI`, nested type/typealias named `Swift` or `_Concurrency`, and a container, enclosing nominal, or generic parameter named `InnoDI`, `Swift`, or `_Concurrency`. Value members named `Swift` or `_Concurrency` remain available. `@DIEnvironmentBridge` also reserves type-namespace `Swift`, `SwiftUI`, and `InnoDISwiftUI` in its target and visible enclosing binders, supports only struct/class/enum targets, and no longer supports an extension target, a target nested in an extension, or a local target inside executable code. The required target-scoped full-source preflight rejects visible qualifier shadows from sibling files, enclosing members, matching extensions, and imported dependency targets, plus direct-extension and local bridge targets that an attached macro cannot validate alone. Without that preflight, Swift may issue its compiler-owned restriction first for direct-extension or local targets. Former implementation-local spellings such as `_resolved_`, `_task_`, `_lazyCell_`, `_subBuildCell_`, and `_lazySelf` are available again. Public initializer and operation labels are unchanged. |
| Generated peer collisions | Give every direct `@Provide` and `@SubContainer` property a unique name across both roles. Distinct names can still map to the same hidden peer—for example async `X` and `task_X`, or child `X` and `sub_X`, `sub_apply_X`, or `apply_X`. Follow `container.generated-symbol-collision` and rename either declaration; the diagnostic names the exact generated symbol and its first source claim. |
| Graph JSON | Migrate consumers to schema v2 module-qualified IDs and explicit target/root-pruning scope. |
| `@GenerateMock` | Remains experimental; no migration or GA freeze is implied by 5.0. |

If a generated container or bridge is a class, or is nested in one, its first
inherited type must resolve through the target-scoped source snapshot. The
preflight follows source-visible superclass and typealias chains to find
inherited qualifier shadows. SDK-only and binary-only declarations are outside
this conservative syntactic index, so they fail in the same way as unresolved
or ambiguous first inheritance with
`generated-qualifier.inheritance-unverifiable`. Move the generated site to a
struct/enum or a source-visible adapter when that chain cannot be exposed. For
bridge generation, inherited type members named `Swift` or `SwiftUI` must be
renamed; inherited `InnoDISwiftUI` is safe, while direct and enclosing
declarations with that name remain reserved.

Run the public migration executable before compiling the rest of the package:

```bash
swift run InnoDI-Migrate --root . --check
swift run InnoDI-Migrate --root . --report --output migration-report.json
swift run InnoDI-Migrate --root . --write
swift run InnoDI-Migrate --root . --check
```

`--check` exits with `1` and prints one `MIGRATE` record per file when safe
rewrites are pending. Give the final `--check` the same
`--swiftui-import-access` choice as the `--write` that used one. `--report` performs the same read-only preflight and emits
a deterministic schema-v1 JSON inventory to standard output, or atomically to
the path supplied with `--output`. The report contains relative paths, stable
codes, counts, status, and diagnostic messages, but never original or migrated
source bodies. Each change also lists the `rules` that rewrote the file, such
as `migrate.parent-key-path` or `migrate.swiftui-import` for 7.0, and the
`MIGRATE` and `MIGRATED` lines print the same rule codes. Its exit codes are `0` for clean, `1` for changes required, and
`2` for blocked. `--write` parses and preflights the complete source tree
before its first atomic file exchange, then preserves an existing UTF-8
byte-order mark and POSIX access mode independently of umask. Ambiguous ownership, unsupported legacy arguments, parse
errors, source symlinks, and concurrent source changes fail closed with exit
code `2`. A source symlink is a `.swift` link, or a directory link that
resolves outside the root, into `.build`, `.git`, or `.swiftpm`, or into a
nested Git repository. A directory link to an in-root directory the scan
already covers, such as a framework's `Versions/Current`, is not followed:
each source behind it is planned and written through its real path. Preflight failures write nothing. Each publication atomically swaps
the source with a staged file and retains the displaced entry under the printed
`RECOVERY` path (`.innodi-migrate-recovery-<name>-<UUID>` in the same directory).
The tool never unlinks that recovery entry, even on success: an editor holding
the old descriptor can still write to it after publication. Review source and
recovery files after closing editors, then remove only the copies you no longer
need. These files are not Swift inputs and are not reapplied on the second pass.

A conflict in the final publication window exits `2`, names the recovery file,
and leaves the source potentially containing tool output. Recover the editor's
version manually after reviewing both paths; automatic conflict restoration
could overwrite another save and is deliberately not attempted. Earlier writes
are rolled back only while matching tool output, using the same preserving
exchange protocol. A filesystem without atomic exchange fails without falling
back to an overwriting rename. This is not a filesystem-wide transaction or a
promise to preserve ACLs/extended attributes on the newly generated file.
Doctor schema v3 also reports successful apply recovery paths.

When ownership is ambiguous, first confirm
the attribute's actual owning module. For InnoDI-owned declarations,
module-qualify the complete macro pair: `@InnoDI.DIContainer` with `@InnoDI.Provide`, or
`@InnoDI.SubContainer` with `@InnoDISwiftUI.DIFeatureRoot`, before rerunning.
The scanner skips `.build`, `.git`, `.swiftpm`, and nested Git repositories;
pass a nested repository as its own `--root` when it must be migrated too.
`InnoDI-Doctor` leaves nested repositories out of its plugin and graph checks
as well, and checks a container in a nested package, a directory with its own
`Package.swift`, against that package's manifest. <doc:DiagnosticsGuide> lists
every `migrate.*` and `doctor.*` code with what to do about it.

The public underscored `DIEnvironmentBridging` witness is a breaking rename in
5.0: `_innodiEnvironmentBridgeModifier()` becomes
`_innoDIEnvironmentBridgeModifier()`. Rename any manual conformance or direct
call that used the old spelling. Prefer `@DIEnvironmentBridge` and the public
`.innodi(_:)` view API so application code does not depend on this compiler
support requirement.

Generated conformances now spell the protocol as
`InnoDISwiftUI.DIEnvironmentBridging`, so bridge targets and visible type
binders named `InnoDISwiftUI` must also be renamed.

Generated-name migration for a standalone `@DIEnvironmentBridge` target is
namespace-aware. Rename a direct nested nominal type, protocol, typealias,
static/class variable or function, or enum case named
`_InnoDIEnvironmentBridgeModifier`, and rename a direct instance variable or
zero-parameter instance function named
`_innoDIEnvironmentBridgeModifier`. Top-level `#if` branches follow the same
rules. Uppercase instance values/functions, lowercase static/class members and
parameterized overloads, target and generic parameter names, cross-namespace
declarations, and declarations inside nested bodies do not collide with bridge
synthesis. Use a direct `\EnvironmentValues.member` or
`\SwiftUI.EnvironmentValues.member` mapping; aliases, other roots, chains, and
subscripts are no longer accepted. Change any private target or enclosing
lookup component nested in another nominal to `fileprivate` or default access.
A file-scope private bridge target remains supported. A target that also declares
`@DIContainer` remains subject to the container's broader `_innoDI` and
`_InnoDI` prefix reservation. Move a bridge off any target that declares a
generic parameter pack; use ordinary generic parameters or a non-generic
adapter type.

5.0 splits the component mounting marker by isolation. Ordinary components
continue to conform to `InnoDI._InnoDIComponentMountable`; components whose
container uses `mainActor: true` instead conform to
`InnoDI._InnoDIMainActorComponentMountable`. Hierarchy roots similarly conform
to `InnoDI.DIHierarchyRootMarker`. These module-qualified conformances cannot
be captured by same-named declarations in a consumer module. Update generic
mounting helpers with a separate `@MainActor` actor-marker overload and type its override parameter as
`@MainActor (inout Component._InnoDIComponentOverrides) -> Void`. A helper that
only constrains `_InnoDIComponentMountable` no longer accepts a main-actor
component. Keep a non-`Sendable` mounted result inside the `@MainActor` caller
or the `MainActor.run` block instead of returning it to an off-actor context.
Rename a backtick-escaped `@DIComponent` target to an unescaped Swift
identifier so its generated `<Container>Dependencies` protocol has one
canonical name.

For containers without `mainActor: true`, keep asynchronous `withOverrides`
work on the caller's isolation. The generated `async` and `async throws`
methods, including their operation closure types, use
`nonisolated(nonsending)`: they retain the caller's actor executor instead of
requiring the container or closure to cross an isolation boundary. Do not add
`Sendable` merely to satisfy this call path. The synchronous overloads are
unchanged, while every `mainActor: true` overload remains `@MainActor`.

Convert class, actor, enum, protocol, extension, and generic container
declarations to non-generic struct boundaries before adopting 5.0. The same
boundary applies to a stacked `@DIComponent`. Preserve runtime or type-specific
state as an explicit protocol dependency or `.input` value instead of putting
that state on the container declaration itself. A container nested inside a
generic nominal declaration is generic for this policy even when the nested
declaration does not spell its own type parameters. Declarations nested inside
extensions must also move to file scope or a non-generic nominal declaration
because an attached syntax macro cannot prove the genericity of an extension's
target. Containers in executable scopes—including functions, closures,
initializers, accessors, switch cases, and local blocks—must move to file scope
or a non-generic nominal declaration regardless of whether that scope is
generic. Swift may add its own language diagnostic for an inherently invalid
placement such as a type nested in a generic function or a local container
stacked with an attached-extension macro such as `@DIComponent`.
An explicitly `private` container must become `fileprivate` for same-file
mounting, or move behind a private namespace while retaining default access.
This prevents generated child-mount APIs from becoming inaccessible to sibling
containers.

Move every provider to a plain stored instance variable:

```swift
// Before: observed/static/accessor-backed provider declarations are unsupported.
@Provide(.shared, factory: Service(), concrete: true)
static var service: Service {
    didSet { audit(service) }
}

// After
@Provide(.shared, factory: Service())
var service: Service
```

Do not attach `_InnoDIProvideAccessor` yourself. It is internal accessor
support synthesized by the container macro for valid provider members.
Keep only one `@Provide` attribute per property, and give every direct provider
property and root factory dependency parameter a unique, unescaped effective
name. Direct `@Provide` and `@SubContainer` properties share one managed-member
identity namespace, so their names must also be unique across roles. Even when
the source names differ, rename a declaration if
`container.generated-symbol-collision` reports that both declarations map to
the same hidden peer. `@SubContainer` property names must also be unescaped and declared
exactly once as direct plain stored instance variables outside `#if`. Do not
attach `_InnoDISubContainerAccessor`; the parent container owns it. A deliberately forged
combination of the compiler-support accessor with another property wrapper can
also receive Swift structural diagnostics in addition to the stable InnoDI
misuse diagnostic.

Remove property wrappers, conditional or unknown attributes, setter access
modifiers such as `private(set)`, and every source-written property-level
global-actor attribute from provider declarations. This includes `@MainActor`:
request isolation with `@DIContainer(mainActor: true)` instead. An
isolation attribute InnoDI generates on the provider declaration or accessor
is internal compiler support. Move a complete provider member out of `#if`;
branch inside its factory or injected implementation instead.

Normalize provider property types before relying on generated storage:

```swift
// Before: opaque and implicitly unwrapped provider types are unsupported.
@Provide(.shared, factory: LiveService())
var service: some ServiceProtocol

@Provide(.input)
var delegate: ServiceDelegate!

// After
@Provide(.shared, factory: LiveService())
var service: any ServiceProtocol

@Provide(.input)
var delegate: ServiceDelegate?

typealias Handler = @Sendable () -> Void

// A direct function spelling is automatic; an alias needs the explicit opt-in.
@Provide(.input, escaping: true)
var handler: Handler
```

Input initializer parameters are still eager values of the declared type.
Callers can continue to pass `throwingValue: try makeValue()` and
`asyncValue: await makeValue()`; Swift evaluates those expressions before the
initializer call. `escaping:` must be a literal Boolean and applies only to a
non-optional function-valued `.input`. Obvious nonfunction or optional-function
shapes receive `provide.escaping-nonfunction-type`, while other scopes receive
`provide.escaping-invalid-scope`. The macro accepts identifier/member aliases
conservatively, so Swift may add its own diagnostic if an alias marked
`escaping: true` does not resolve to a non-optional function type.

Audit construction sources before rewriting edges. A `.shared` or `.transient`
member must declare exactly one of `factory:`, `asyncFactory:`, `Type.self`, or
a property initializer. An `.input` member declares none of those and cannot
use `with:`. The four sources are alternatives, not additive configuration.

Rewrite every sibling-dependent construction source into one of the two
explicit edge forms:

```swift
@DIContainer
struct FeatureContainer {
    @Provide(.input)
    var apiClient: APIClient

    // Before: opaque zero-edge expression that illegally reads a sibling.
    @Provide(.shared, factory: Repository(client: apiClient), concrete: true)
    var repository: Repository

    // After: the root closure's named parameter declares the sibling edge.
    @Provide(.shared, factory: { (apiClient: APIClient) in
        Repository(client: apiClient)
    })
    var migratedRepository: Repository
}
```

`Type.self` plus a literal `with:` key-path array remains the explicit
autowiring form. Because the public parameter is `[AnyKeyPath]`, every entry
must use exactly the canonical direct-member spelling `\Self.member`, such as
`with: [\Self.apiClient]`; an empty `with: []` is valid. Named container,
module-qualified, and typealias roots are rejected, as are nested components,
optional chaining, subscripts, and computed elements. This form can reference
only synchronously constructed providers. A non-closure `factory:` expression
or property initializer is allowed only as an opaque zero-edge source; use a
qualified global/static construction symbol so it cannot be mistaken for
sibling wiring.

Effects are not inferred from those edges. Use `asyncFactory:` when a named
root parameter or `with:` key path targets an async provider, and make the
closure `async throws` when the provider can throw. `validateDAG: false` does
not bypass this compatibility matrix. `Type.self`/`with:` is intentionally
stricter and cannot target either `async` or `async throws` providers.

The stable diagnostics, `InnoDI-Migrate` command, and before/after examples in
this section are part of the 5.0 release candidate. Run the migration command
with `--check` after reviewing any write-mode changes so unresolved or
unsupported sites fail closed before adopting 5.0.

---

## 3.x → 4.0

Covered in detail in [`CHANGELOG.md` § 4.0.0](https://github.com/InnoSquadCorp/InnoDI/blob/main/CHANGELOG.md#400).
The high-impact items:

- New `@SubContainer` wiring matrix at the time: `with:` / `withNames:` /
  `bindings:` plus the implicit form. Current releases accept `with:` /
  `bindings:` only. Pick exactly one
  spelling per member (the validator now diagnoses conflicts).
- `Lazy<T>` and `Provider<T>` are intentionally non-`Sendable`
  deferred handles that must stay on the container's original
  isolation domain.
- The previously public `_LazyCell<T>` runtime helper is removed.
  The macro now emits a local `_InnoDIDeferredCell<T>` inside
  synthesized initializers; downstream code should not depend on
  either symbol.
- In 4.x, container members whose names began with `_storage_`,
  `_override_sub_`, `_innoDISubBuild_`, `_innoDIUnresolvedDependency`,
  `_subBuildCell_`, `_lazyCell_`, or `_lazySelfForSub` were rejected with
  `container.reserved-name-prefix`. In 5.0 the canonical generated prefixes
  are `_storage_`, `_override_`, `_innoDI`, and `_InnoDI`, so the first four
  examples remain reserved by those broader prefixes. Former local spellings
  outside that namespace — `_subBuildCell_`, `_lazyCell_`, `_lazySelfForSub`,
  `_resolved_`, and `_task_` — are available again.

---

## 2.x → 3.x

Validation tightening only. No public API churn. If you have a
3.x project already passing the validator with no warnings,
upgrading from 2.x requires no code changes — only fixing any
diagnostics the stricter validator now surfaces.

---

## 1.x → 2.x

The earliest archived migration. See git history of `RELEASING.md`
for the contemporary notes. If you're still on 1.x, the
recommended path is to upgrade to 4.1 in one step rather than
incrementally — the diagnostic surface in 4.1 is far more
informative than 1.x or 2.x.

---

## See also

- <doc:lock-safety> — filesystem safety policy and lock-timeout
  diagnostic reference.
- <doc:DiagnosticsGuide> — every diagnostic ID with its cause
  and remediation.
- <doc:Validation> — overall validation pipeline and where
  each diagnostic fires in it.
