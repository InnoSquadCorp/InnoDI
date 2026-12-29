# Validation

InnoDI validates dependency definitions in layers.

## Read This Next

Recommended reading order:

1. `README.md`
2. this document
3. <doc:PolicyBoundaries>
4. <doc:ModuleWideInitDetection>

## Macro Validation

Macro validation checks:

- scope rules
- direct, plain, stored instance-`var` placement for `@Provide`
- missing factories
- declaration-order availability
- local dependency cycles
- strict name-based resolution
- effect compatibility on explicit sibling edges
- invalid user-defined `init` declarations
- async factory validity

The explicit sibling-edge sources are named parameters on the root
`factory:`/`asyncFactory:` closure literal and literal `with:` key paths paired
with `Type.self`. Non-closure factories and property initializers are opaque
zero-edge sources and must not reference sibling members.

`validateDAG: false` does not disable declaration validation or explicit-edge
effect compatibility. It skips global DAG validation and local graph-derived
availability checks. Local ownership cycles are always rejected, including
cycles through `Lazy` or `Provider`.

## Build Validation

The coordinated build pipeline adds:

1. cross-file custom `init` validation
2. semantic container reference checks
3. hierarchy validation for component and root `@DIContainerRole` declarations
4. DAG validation
5. metrics and summary artifact emission

The plugin validates a snapshot of the target being built and every target it
depends on. In a native Xcode project that snapshot holds only the built
target, because Xcode reports no target dependencies to the plugin; see
<doc:IntegrationGuide>. Hierarchy validation resolves a child reference or an input type
from the target that declares it. A partial spelling such as `Cart` reaches
that target's own nested `Checkout.Cart`, but another target's declarations
only by their written or module-qualified path, so a nested `Shop.Cart` or
`Client.Config` in a dependency never answers a bare `Cart` or `Config`. A
component is reported as `hierarchy.orphan-component` only when the snapshot
holds a root-role container in the component's own target or in a target that
depends on it. A root in a dependency cannot mount the built target's
component; that component's parent is validated when the target that mounts it
is built. A coordinator run given a workspace root (`--root`) keeps one
workspace-wide scope for these lookups and checks every component against every
root. It reads a module-qualified child type such as `Feature.ChildContainer`
as `InnoDI-DependencyGraph --root` does: only when the type resolves to nothing
as written, the leading component names no type or typealias in the workspace,
and the rest names a container; two such containers are ambiguous. That run
also records each Swift source link it skips, one that resolves outside the
root or whose destination does not exist, as a
`workspace.skipped-source-link` warning in its validation summary. The warning
never fails the run, and adding, removing or retargeting such a link
revalidates.

The build plugin's source manifest preserves each declared source's
package-relative path, including an in-package directory symlink. The symlink
must resolve inside its owning package, and two declared paths cannot claim
the same physical file. An external symlink destination remains unsupported
for a declared source.

A container reference resolves through the imports of the file that writes
it plus every `@_exported import` in any file of the same target, as Swift
resolves names. A plain `import` in another file of the target does not count.

A manifest identifies a container by its target and declaration path, so two
declarations of one path normally fail as `graph.duplicate-semantic-identity`.
Swift accepts two such declarations when no file can see both: each is
`private` or `fileprivate`, on the declaration or on an enclosing type, and
they live in different files; or, in the Xcode plugin's Tuist fallback, they
belong to different Tuist modules (see <doc:IntegrationGuide>). The analysis
accepts them too, and each takes the identity form `--root` uses, naming its
file: `<target>::<relative path>#<declaration path>`. Every other container
keeps `<target>::<declaration path>`. A reference prefers a file-private
namesake in its own file and never reaches one in another file; in the Tuist
fallback it prefers its own module's namesake, then one from a module the
file imports. Two same-named containers that Swift rejects, such as two
`internal` declarations in one module or a `fileprivate` and an `internal`
one, still fail. Build-time hierarchy validation reads a `@SubContainer` child
by the same file-private rule, so a root and its component may share their
names with a root and component in another file when both components are
file-private.

## Global DAG Validation

Use the CLI for global graph validation:

```bash
swift run InnoDI-DependencyGraph --root . --validate-dag
```

The `--root` input analyzes every `.swift` file under the directory and skips:

- every top-level directory whose name starts with `.`, such as `.build`,
  `.git`, and `.swiftpm`;
- any directory named `.build`, `Derived`, `DerivedData`, `SourcePackages`,
  `.tuist`, `.git`, `Pods`, `Carthage`, or `.swiftpm`, and any
  `Tuist/Dependencies` directory, at any depth. `DerivedData` and
  `SourcePackages` cover Xcode derived data and package checkouts kept inside
  the repository;
- every `*.xcodeproj` and `*.xcworkspace` bundle.

Every path is resolved through symbolic links first. A file reached through a
link inside the root is analyzed once, at its real path, and is skipped when
that path is in a skipped directory. A `.swift` link that resolves outside the
root, or whose destination does not exist, is not analyzed; the CLI and
`InnoDI-DeferredAliasScan` name it in a `warning:` line on stderr and leave
their output and exit code unchanged, under any root, `/tmp` included. The
command does not descend into a linked directory.

### Container Edges

Like sibling edges, edges between containers are read from syntax. The graph
records an edge from a parent container to a child container only for the
spellings below. Each row gives the edge kind each input records, as the JSON
`kind` field names it, or `none`.

| Spelling in the parent container | `--root` | `--analysis-manifest` |
|---|---|---|
| `@SubContainer var child: ChildContainer` | `ownership` | `ownership` |
| `@SubContainer var child: Feature.ChildContainer` | `ownership` | `ownership` |
| `@SubContainerFactory(ChildContainer.self, bindings: ...)` | `assistedFactoryOwnership` | `assistedFactoryOwnership` |
| `@Provide(.shared, ChildContainer.self, with: [...])` | `none` | `none` |
| `factory: { ... ChildContainer(...) }` | `hard` | `hard` |
| `factory: { ... ChildContainer.init(...) }` | `hard` | `hard` |
| `factory: { ... -> ChildContainer in .init(...) }` | `none` | `none` |
| `factory: { ... Feature.ChildContainer(...) }` | `none` | `hard` |
| `factory: { ... Feature.ChildContainer(...) }` on `var child: Feature.ChildContainer` | `hard` | `hard` |
| `factory: ChildContainer(...)` | `hard` | `hard` |
| `factory: Wrapper(child: ChildContainer(...))` | `hard` | `hard` |
| `factory: ChildContainer.make()` | `none` | `none` |
| `var child: ChildContainer = ChildContainer(...)` | `none` | `none` |
| `factory: { (child: Lazy<ChildContainer>) in ... }` | `soft` | `soft` |
| `factory: { (child: Lazy<Feature.ChildContainer>) in ... }` | `soft` | `soft` |
| `factory: { (child: Provider<ChildContainer>) in ... }` | `provider` | `provider` |
| `var child: ChildContainer { ChildContainer(...) }` | `none` | `none` |

A `hard` edge comes from a call that names the child type,
`ChildContainer(...)` or `ChildContainer.init(...)`, anywhere in a `@Provide`
argument, inside a closure or not. `asyncFactory:`, `.transient`, and
on-demand providers follow the same rows. `--root` has no module names. It
reads a leading component as a module only in a reference it would otherwise
report as `graph.unresolved-container-reference`: a `@SubContainer` or
`@SubContainerFactory` child type, a `Lazy` or `Provider` argument whose type
ends in `Container`, or a call whose property is declared with the same
spelling ending in `Container`. The component must name no type or typealias
in the workspace, and the rest must spell a container's declared path; when
several containers match, the reference reports
`graph.ambiguous-container-reference`. Any other module-qualified call records
its edge only with `--analysis-manifest`. `--root` records nothing for it, and
reading its qualifier as a module would add edges to graphs that validate
today, including an edge to a same-named container in the root when the
qualifier names a module outside it.
`Type.self` with `with:`, a property initializer, an implicit `.init(...)`, a
static factory method, and code outside a `@Provide` attribute, such as a
computed property or a method, construct the child without an edge. Cycle
detection, `--why`, `--dependents`, and root reachability do not see such a
construction: unless another edge reaches the child, `--unused` lists it and
`--root-pruning roots` leaves it out. Mount the child with `@SubContainer` or
`@SubContainerFactory` when the graph should own it.

The rows that call `ChildContainer(...)` in a `@Provide` argument compile only
when the child is declared in another module. In the parent's own module,
Swift reports `'ChildContainer' cannot be constructed because it has no
accessible initializers` for such a call; <doc:Provide> lists what to write
instead.

`validateDAG: false` containers are excluded from global DAG validation, but
unsupported provider declarations and effect mismatches on explicit sibling
edges still diagnose at compile time.

## Artifacts

Build validation emits:

- `validation-metrics.json`
- `validation-summary.md`
- `dag-validation-metrics.json`
- `dag-validation-summary.md`

These artifacts are part of the documented release contract in `RELEASING.md`.
They remain in the plugin work directory and its validation-state directories;
the plugin does not declare reports as target resources. Swift targets declare
only a comment-only generated Swift file to order validation before compilation.
SwiftPM Clang targets use output-free commands so no Swift source is introduced.
SwiftPM consumers require tools version 6.0 or later for output-free commands.

In the native Xcode adapter shipped in 7.0.2, outputs are isolated by configuration,
effective platform and SDK platform inside the plugin work directory. This
removes the missing-output warning and avoids iOS/watchOS output collisions.
Swift targets use the comment-only Swift input; Clang targets use a comment-only
header. Xcode may still schedule the gate on an unchanged build; the coordinator
reuses cached validation and preserves unchanged generated input timestamps.
Source/manifest changes still invalidate validation. The InnoDI 7.0.1 Xcode adapter
used output-free gates instead.

The plugin forwards only the documented coordinator environment controls:
`INNODI_LOCK_TIMEOUT`, `INNODI_STALE_LOCK_AGE`, `INNODI_ALLOW_UNSAFE_LOCK`,
`INNODI_VALIDATION_VERBOSE` and `INNODI_VALIDATION_DEBUG`. Set them in the
environment that launches the build. The coordinator still validates their
values and retains its existing defaults, including refusing unsafe
filesystems unless the operator explicitly opts in. See <doc:lock-safety>.

## See Also

- <doc:DIContainer>
- <doc:Provide>
- <doc:PolicyBoundaries>
- <doc:ModuleWideInitDetection>
