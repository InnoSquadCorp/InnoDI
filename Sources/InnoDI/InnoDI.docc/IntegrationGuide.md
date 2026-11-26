# Integration Guide

Use InnoDI as generated Swift source plus build-time validation. Most tooling
works best when it treats macro output as compiler-generated implementation
detail and keeps user-authored container declarations as the review surface.

## Periphery

- Run Periphery against generated build settings, not hand-written source
  globs, so macro-expanded members are visible to the compiler.
- Keep `@DIContainer`, `@Provide`, `@SubContainer`, and generated override
  entry points reachable through tests, sample apps, or explicit retention
  rules when they are only invoked by reflection-free wiring.
- Prefer suppressing generated-member noise by retaining the container type or
  its public entry points rather than ignoring the whole module.

## SwiftLint

- Lint user-authored source normally.
- Do not lint macro-expanded output as if it were handwritten code.
- If your setup checks generated interface artifacts, exclude InnoDI's reserved
  generated prefixes: `_storage_`, `_override_`, `_innoDI`, and `_InnoDI`.

## SwiftFormat

- Format the container declarations you write.
- Do not require a separate formatting pass over macro expansion snapshots in
  consumer projects.
- Keep attributes and factory closures readable at the declaration site; that
  is the source reviewers should inspect.

## Macro-Generated Members

InnoDI generates initializers, storage, overrides, and helper closures from
container declarations. Treat those generated members as part of the compiled
API surface, but keep manual dependencies explicit in the source container.

When a tool reports a generated symbol, map it back to the nearest
`@DIContainer`, `@Provide`, or `@SubContainer` declaration before deciding
whether the report is actionable.

## Build Plugin

Attach `InnoDIDAGValidationPlugin` to each target that declares containers or a
standalone `@DIEnvironmentBridge`. This is required by the 5.0 correctness
contract because attached macros cannot inspect sibling extensions, every
enclosing declaration, or other source in the same target. The target-scoped
full-source pass rejects matching same-file and cross-file custom initializers,
generated-qualifier shadows in enclosing or other same-target declarations,
visible qualifier shadows with `public` or `package` access in imported
dependency targets, and direct-extension or standalone-local bridge targets
before Swift compilation.

Starting in 5.1, this package plugin also conforms to
`XcodeBuildToolPlugin`. Attach it directly to every container target in a
native Xcode project or a Tuist-generated project. For Tuist workspaces, it
discovers the workspace root and builds one production-source snapshot so
cross-project container references remain visible to source-level validation.

In a native Xcode project, and in a Tuist project without both
`Workspace.swift` and `Tuist.swift`, each target's validation sees only that
target's own sources. The Xcode plugin API reports no target dependencies: on
Xcode 27.2, `XcodeTarget.dependencies` is empty for an explicit Target
Dependencies entry, for a framework that is only linked, and for a Swift
package product, whether the build names the project or a workspace. A
container that the target names from another target or package therefore
resolves to nothing. A `@SubContainer` or `@SubContainerFactory` child, a
`Lazy` or `Provider` argument that names a `…Container`, or a factory call that
constructs a container of its property's type fails the build with
`graph.unresolved-container-reference`; a root that mounts another target's
component fails with `hierarchy.unresolved-child-reference`. References inside
the target are unaffected. Other checks that read another target's
declarations see none either: the generated-qualifier shadow check leaves a
shadow declared in another target to the compiler, and a generated site in a
class whose superclass another target declares fails closed with
`generated-qualifier.inheritance-unverifiable`. Choose one remedy:

- Declare both containers in Swift package targets, the mounting one in a
  target whose manifest depends on the other. The package's gate reads that
  dependency, also when Xcode builds the package, and the app target uses the
  mounting container.
- In a Tuist project, add `Workspace.swift` beside `Tuist.swift`. The Tuist
  fallback described next validates the whole workspace as one snapshot.
- Write `@DIContainer(validateDAG: false)` on the mounting container. That
  removes its references, the failing one included, from DAG validation in the
  plugin and in `InnoDI-DependencyGraph`, so only the compiler checks the child
  type; see <doc:DAGValidation>. Hierarchy validation still checks a root and
  every container a root mounts, so this remedy does not help a container in a
  root's hierarchy.

The Xcode plugin API does not expose Tuist's complete cross-project target
dependency topology. The Tuist fallback therefore validates the full source DAG
and declaration contracts, but module-edge hierarchy rules that depend on the
exact target graph still require a topology-aware SwiftPM or CI check. The
snapshot also lists every `Project.swift` in the workspace. The coordinator
reads them to learn which Tuist module declares each source and does not
validate them as sources; editing one invalidates the cached result. Two
containers with the same name in different Tuist modules, such as an internal
`SessionContainer` in each of two features, are therefore both accepted, and
each module's references reach its own. A reference from another module
follows that file's imports, or a module qualifier such as
`FeatureA.SessionContainer`. A source gets a module only when exactly one
target lists it in a `sources:` argument written as string literals. A target
built by a helper function, a glob with `excluding:`, or a target without
`sources:` assigns nothing, and same-named containers in sources without a
module still fail the build with `graph.duplicate-semantic-identity`; give
those containers distinct names. Hierarchy validation uses the same modules.
Among same-named children, a `@SubContainer` reaches its parent's own module
first, then a module the parent's file imports, and a module qualifier selects
that module's container. A component is reported as
`hierarchy.orphan-component` only when a root in its own module, or in a
module that reaches it through `import` declarations, could mount it; a
component or root without a module is still checked against every root. Xcode
commands declare one comment-only output per configuration, effective platform
and SDK platform inside the plugin work directory:
`_InnoDIDAGValidation.generated.swift` for a Swift target and
`_InnoDIDAGValidation.generated.h` for a Clang target. Multi-destination
variants therefore do not collide. Xcode may still schedule the validation on
an unchanged build, where the coordinator reuses its cached result; see
<doc:Validation>.

For a class bridge, or a container/bridge nested in a class, the preflight also
follows the first inherited type as the potential superclass. Every traversed
class and typealias must be source-visible in the workspace snapshot. An
SDK-only, binary-only, unresolved, or ambiguous first inherited type is rejected
with `generated-qualifier.inheritance-unverifiable`; use a struct/enum or a
source-visible adapter when the external hierarchy cannot be indexed. The
syntax-only index conservatively rejects inherited `Swift` and `SwiftUI` type
members used by bridge generation, but accepts an inherited `InnoDISwiftUI`
member. Direct and enclosing `InnoDISwiftUI` declarations remain reserved.

The plugin now runs the DAG validator in-process through the build coordinator;
the standalone `InnoDI-DependencyGraph` executable remains available for local
inspection and CI artifacts.

Use a local SwiftPM scratch path when derived data lives on a network volume:
the scratch path must be writable and on a local disk. Replace `/tmp` with the
appropriate local temporary directory for your OS or CI environment when needed.

```sh
swift build --scratch-path /tmp/innodi-cache
```

See <doc:lock-safety> for filesystem classifications and lock recovery.
