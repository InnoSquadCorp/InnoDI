# Changelog

Release notes and upgrade notes for every InnoDI version. Each `## <version>`
section becomes the body of that version's GitHub Release. The release
process, including how a development train becomes a stable version, lives in
[RELEASING.md](RELEASING.md).

Latest stable public release: `7.0.2`
Current development train: `7.1.0` (unreleased)

## Unreleased

### Highlights

- Render the maintained Korean DocC catalog under `/InnoDI/ko`, alongside
  the English site, and reject missing, stale or incorrectly hosted current API
  articles before publishing documentation. Require the Korean source catalog
  and read rendered locale payloads explicitly as UTF-8.
- Accept SwiftSyntax `603.0.2...604.0.0` instead of exactly `604.0.0`. A
  consumer graph that another macro package limits to versions below
  `604.0.0`, such as one that includes Mockable 0.6.4, now resolves when that
  limit overlaps the range, to `603.0.2` today, instead of failing to resolve.
  Both endpoints pass the in-process contracts under complete strict
  concurrency with warnings as errors.
- Promote `@GenerateMock` to general availability. Semantic versioning now
  covers the generated mock shape as well as the attribute. Generated helper
  names, storage suffixes, and slot types are unchanged; the `@GenerateMock`
  entry below lists the shapes this release repairs or rejects.
- Scope build-plugin lookups by declaring target, so a name that a dependency
  target also declares no longer fails a valid build. A plain type in another
  target that shares a container's name keeps its extension initializers. A
  nested typealias or container in another target no longer answers a bare
  input type or child name in hierarchy validation. A root in a dependency no
  longer reports the built target's component as an orphan. Same-named
  containers that Swift accepts no longer fail with
  `graph.duplicate-semantic-identity`: `private` or `fileprivate` namesakes
  in different files of one target, and, in a Tuist workspace, containers in
  different Tuist modules whose `Project.swift` lists their sources. Hierarchy
  validation in a Tuist workspace uses those modules too, so same-named
  components of different modules no longer fail, and a component of a module
  that no root's module imports is no longer reported as an orphan. In every
  workspace, hierarchy validation also accepts `fileprivate` components with
  one name in different files of one target. Concurrent runs that share the
  plugin's state directory no
  longer fail with `POSIXLockError` (`ENOENT`) or validate one signature twice
  at once when one of them removes the other's cached result, and a run that
  dies while recovering a stale lock no longer makes every later run of that
  signature time out. The Integration Guide now states that a native Xcode
  project's gate sees only the built target's sources, and how to validate a
  container that mounts one from another target.
- Make five accepted container shapes compile or fail with one InnoDI
  diagnostic instead of an error inside the expansion. A container under a
  custom global actor such as `@SessionActor` keeps that actor on its async
  `withOverrides` overloads and on a nested `@AssistedFactory`. An input type
  named `OperationResult`, and a hosted feature-root child named `Identity`, no
  longer collide with generated generic parameters. A transient `@SubContainer`
  wired from a parent input named `apply` receives that input. A component's
  `<Name>Dependencies` protocol spells input types nested in the container
  through the container name.
- Report `@DIContainer` together with `@DIContainerRole`, or either written
  twice, on one declaration with one `container.multiple-container-macros`
  error instead of redeclaration errors from both expansions. The build
  plugin's and the graph tools' declaration preflight report the same error,
  where the plugin used to fail only in compilation and the graph tools graphed
  the declaration as one container. A `Lazy` or `Provider` handle that a
  factory passes to code that calls it while the container is still
  initializing now traps with
  a message that names the member and the fix, not an InnoDI codegen
  invariant. The `DIContainer` article and the `DiagnosticsGuide` give the
  compiler errors, and the workarounds, for an actor-isolated child mounted by
  a nonisolated parent and for a global actor whose name does not end in
  `Actor`.
- Make every `@GenerateMock` shape that expanded to a broken or misbehaving
  mock either compile or fail with `mock.unsupported-member`. Now generated:
  `where Self: Sendable` protocols (lock-backed, like `: Sendable`); two or
  more `borrowing`/`consuming` arguments and `sending` arguments on `Sendable`
  protocols; call records that a signature type such as `ToolCall` would
  shadow (`ToolCall2`); results and properties of function types with
  optional results, implicitly unwrapped optionals (`T!`), and types written
  across several lines; `Optional<T>` results that return a stubbed `nil`;
  throwing mocks next to a type named `Error` or `Result`, including a
  `Result` that an imported module declares; typed throws written with a
  space or a comment before the parentheses (`throws (Failure)`), which was
  rejected, and `throws(Never)`, whose mock warned about an unneeded `try`;
  and method names such as `_2fa` and arguments named `await`, `inout`, or
  `copy`. A mock's method now repeats the requirement's
  `@discardableResult`, `@preconcurrency`, and `@_disfavoredOverload`, so
  ignoring a discardable result on the mock no longer warns. Now rejected:
  `where Self: Parent` inheritance, a requirement's own platform `@available`
  beyond InnoDI's minimum platforms and the protocol's availability, parameter
  packs, and `some` inside a parameter type such as `[some Sequence<Int>]`.
  `mock.unsupported-member` names a rejected `#if` block on one line, by its
  first requirement and condition, instead of printing the whole block.
- Repair the dependency-graph tooling's source discovery and lookups.
  `InnoDI-DependencyGraph --root` no longer crashes with "Duplicate values for
  key" when a Swift file is reachable through a symbolic link inside the root,
  and `InnoDI-DeferredAliasScan` no longer lists that file's aliases twice.
  `--root` skips Xcode `DerivedData` and `SourcePackages` directories, so a
  derived-data path inside the repository no longer pulls dependency checkouts
  into the graph. A Swift source linked from outside the root is named on
  stderr instead of disappearing silently, and so is a Swift source link whose
  destination does not exist, under every root: it used to disappear under
  `/tmp` and fail loading everywhere else. A container imported only through
  an `@_exported import` in another file of the same target now resolves in
  `--analysis-manifest` mode and in the build plugin, instead of failing with
  `graph.unresolved-container-reference`. `--root` resolves a module-qualified
  container type, such as
  `@SubContainer var child: Feature.ChildContainer`, instead of failing with
  `graph.unresolved-container-reference`, and a reference in a file with a
  `fileprivate` container of that name resolves to it instead of being
  ambiguous. [Validation](Sources/InnoDI/InnoDI.docc/Validation.md#container-edges)
  now lists which construction spellings record an edge between containers.
  An edge changed only for those module-qualified spellings and where a
  file-private or Tuist-module namesake used to make a reference ambiguous.
- Align `InnoDI-DeferredAliasScan` and the build plugin's
  `deferred-alias.workspace-finding` warnings with the aliases that can
  actually hide `Lazy<T>` or `Provider<T>` at a factory parameter. They now
  also list aliases written in parentheses, aliases of such aliases, and
  aliases inside a type or extension body, and they no longer list an alias of
  an unrelated type named `Provider` (such as `Vendor.Provider`) or an alias
  local to a function body.
- Stop `InnoDI-Doctor` from reporting healthy or correctly migrated projects
  as broken. Doctor accepts `--swiftui-import-access` and checks and applies
  with that choice, so a root migrated with `--swiftui-import-access internal`
  can be confirmed healthy. A container in a nested package is checked against
  that package's `Package.swift`, and a nested Git repository is left out, as
  `InnoDI-Migrate` leaves it out. A target with `path: "."` owns the sources at
  the package root. A `Package.swift`, `Tuist.swift`, or `Project.swift` with
  CRLF line endings no longer yields `doctor.toolchain.unknown` or a version
  read from another line. A directory link to an in-root directory that both
  tools scan anyway, such as a framework's `Versions/Current` or this
  repository's product-test links, no longer stops `InnoDI-Doctor` and
  `InnoDI-Migrate` with exit 2. Doctor's provider-graph check now judges the
  sources its plugin check judges: a cycle inside a nested Git repository or in
  a DocC catalog's Swift files, which SwiftPM does not compile, is no longer
  reported as `container.dependency-cycle`, and a container in a DocC catalog no
  longer yields `doctor.plugin.missing`.
- Make the SwiftUI surface agree with its documentation. A hosted feature root
  on a `.shared` child presents the parent's child through
  `<name>RootView(identity:)` without a close hook, and its 7.0
  `identity:close:` spelling is deprecated, because that hook received the
  parent's own child, which the parent keeps serving, at every identity change.
  `@DIEnvironmentBridge` now reads unlabeled `("member", \EnvironmentValues.key)`
  tuples, diagnoses a tuple without a member or key path instead of silently
  dropping the conformance, no longer crashes the macro plugin when the target
  redeclares a member, and warns when two mappings set the same key.
  `DIContainerHost` no longer shows the previous identity's container or error
  for the first evaluation after an identity change. The `#PreviewWithContainer`
  documentation now shows a form that compiles and explains why arguments that
  call generated initializers or helpers cannot.
- Correct reference documentation that disagreed with the code. `InnoDICore`
  is described as the internal target it is, the `Lazy` and `Provider` alias
  warnings and the Xcode plugin outputs describe current behavior, the
  `DiagnosticsGuide` lists the build plugin's assisted-factory, hierarchy,
  graph and deferred-alias codes and every `doctor.*` and `migrate.*` code that
  `InnoDI-Doctor` and `InnoDI-Migrate` print, and the Korean README and DocC
  mirrors regain statements they had dropped. The README's example list points
  at `Examples/SampleApp` instead of `Sources/InnoDIExamples/main.swift`, a
  source that no target had built since 1.1.0 and that is now removed.
  `OwnedContainers` and `AsyncPreparation` now state that `cancel` neither
  cancels nor waits for a provider still awaiting the cancelled one, that a
  `retry` right after `cancel` can therefore throw `retryWhileRunning` naming
  that dependant, and how to sequence the two calls. `Provide` and
  `Validation` now state that a `@Provide` argument cannot call the generated
  initializer of a container declared in the same module, and what to write
  instead.

### Breaking and Behavior Changes

`@GenerateMock` leaves the experimental phase, which makes this a minor
release. From 7.1.0 a change to the generated symbol shape (mock helper names,
storage suffixes, override slot names) needs a major version. Requirements the
macro cannot mock, such as associated types and custom global actors, are
still rejected with `mock.unsupported-member`;
[RFC 0010](docs/rfcs/0010-generate-mock-post-ga-scope.md) tracks them. The
promotion was a maintainer decision made without the adopter reports the
roadmap asks for; [RFC 0001](docs/rfcs/0001-macro-mock-generation.md#promotion-record)
records that deviation.

The SwiftSyntax requirement changes from `exact: "604.0.0"` to
`"603.0.2"..."604.0.0"`. A fresh resolution or `swift package update` of a
graph with no other SwiftSyntax constraint still selects `604.0.0`, and a
consumer lock that already pins `604.0.0` keeps it, so those builds are
unchanged. An existing `Package.resolved` that pins another version in the
range keeps that version until it is updated. Public container APIs, supported
toolchains and platform minimums are unchanged.

`Tools/cold-build-benchmark.sh --target consumer --keep-user-cache` with 100
bindings reported `prebuilt` at both endpoints on a local Apple silicon Mac
with Xcode 27.2 (Swift 6.4.2): 40.5 s at `604.0.0` and 42.8 s at `603.0.2`
(`--swift-syntax-version 603.0.2`). Swift 6.3 at `603.0.2` is not measured
yet; the weekly cold-build benchmark now records it.

The build plugin now accepts code it rejected when a dependency target declared
a matching name. The custom-init preflight matches an extension only against a
container in the extension's own target, so it no longer reports an
initializer that another module adds to a container; Swift requires that
initializer to delegate through `self.init(...)` or `self = ...`. Hierarchy
validation reaches another target's nested declarations only by their written
or module-qualified path, and reports `hierarchy.orphan-component` only when
the snapshot holds a root in the component's target or in a target that
depends on it. Two targets whose own aliases name different input types still
fail with `hierarchy.unsatisfied-dependency`, and a coordinator run given a
workspace root (`--root`) keeps its workspace-wide lookups.

Graph validation, in the build plugin and in `InnoDI-DependencyGraph
--analysis-manifest`, accepts same-named containers that no file can see
together. Two `private` or `fileprivate` declarations, on the container or an
enclosing type, in different files of one target no longer fail with
`graph.duplicate-semantic-identity`. In a Tuist workspace, the Xcode plugin's
snapshot now also lists every `Project.swift`; the coordinator reads each
target's literal `sources:` globs to learn which module declares a source,
does not validate the manifests as sources, and keeps same-named containers
of different modules apart. A reference prefers its own file's file-private
namesake, then its own Tuist module's, then one from a module the file
imports, and a qualifier such as `FeatureA.SessionContainer` names a Tuist
module. Only containers that used to collide change identity: each takes the
file-qualified form `--root` uses, such as
`xcode:Demo:App::Projects/Demo/FeatureA/Sources/Session.swift#SessionContainer`;
every other identity is byte-identical. Runtime trace events of such a
container keep the unqualified `target::Container.member` form, so their
provider IDs do not match the graph. Shapes Swift rejects still fail: two
`internal` declarations in one module, a `fileprivate` and an `internal` one,
two in one file, and any namesake whose Tuist module is unknown because no
target, or more than one, lists its source in string literals. A file that
sees neither of two file-private namesakes still reports
`graph.ambiguous-container-reference`. A `Lazy` or `Provider` argument that
used to be dropped silently as ambiguous may now resolve to its file's or
module's namesake and record its edge, so a cycle through it is now reported,
as it is when the other namesake is renamed. Editing a `Project.swift` now
reruns the Tuist workspace's gate instead of reusing its cached result.

Hierarchy validation in the Tuist fallback uses the same modules. Among
same-named children a `@SubContainer` reaches its parent's own module, then a
module its parent's file imports, and a qualifier such as
`FeatureB.SessionContainer` selects that module's container, where all of them
used to fail with `hierarchy.ambiguous-child-reference` or
`hierarchy.unresolved-child-reference`. The orphan check reads the module
graph from `import` declarations: a component is reported as
`hierarchy.orphan-component` only when a root in its own module, or in a
module that reaches it through imports, could mount it, as the manifest check
requires a root in the component's target or a target that depends on it. A
component of a module that no root's module imports is therefore no longer
checked in that build; a component or root without an assigned module is
checked against every root as before.

A coordinator run given a workspace root (`InnoDI-DAGValidationCoordinator
--root`), which no plugin path uses, reads a module-qualified child type the
way `InnoDI-DependencyGraph --root` does, and two containers matching it now
report `hierarchy.ambiguous-child-reference` instead of
`hierarchy.unresolved-child-reference`. It also records each Swift source link
it skips as a `workspace.skipped-source-link` warning in its validation
summary and adds such links to its cache key, so a root with one validates
once more; the warning never fails the run.

A run removes another signature's cached result only after taking that
directory's lock as a validating run does, and moves the directory away before
deleting it. A run waiting for a directory that another run removed now
recreates it and validates instead of failing with `POSIXLockError` (`ENOENT`),
and a removal can no longer let a second run take the lock of a signature that
a first run is still validating. A directory whose lock file holds no
metadata is now removed only once it is older than `INNODI_STALE_LOCK_AGE`,
the age at which a waiting run would recover it, instead of at once.

A run that recovers a dead holder's lock now records its PID, creation time
and boot ID in `<lock>.recovering`, the file that keeps a second run from
recovering the same lock, and a later run takes that file over by the lock's
own rule: at once when it names a dead PID or an earlier boot, and, without
readable metadata, as 7.0 wrote it, once it is older than
`INNODI_STALE_LOCK_AGE`. A run that died while recovering used to leave the
file behind; every later run of that signature then waited
`INNODI_LOCK_TIMEOUT` and failed with `Timed out waiting for the InnoDI
validation coordinator lock.`, and a prune kept the directory, until someone
deleted the file. A file whose owner is alive is never taken over, and a run
holds a lock or recovery file only while its path still names the file the run
locked, so two runs never recover or hold one lock at once. This applies to
`signature.lock` as well.

Hierarchy validation reads same-named `@SubContainer` children by the graph's
file-private rule in every mode: a child declared `fileprivate`, or nested in
a `private` or `fileprivate` type, wins in its own file and is not a candidate
in another. Two such components with one name in different files of a
target, each mounted by a root in its file, now pass where both roots failed
with `hierarchy.ambiguous-child-reference` and both components with
`hierarchy.orphan-component`. A root in a third file that sees neither, and
`internal` namesakes, which Swift rejects, still fail.

The build plugin's limit in native Xcode projects is now documented; the
plugin behaves as before. Xcode reports no target dependencies to build-tool
plugins (on Xcode 27.2 the list is empty for explicit target dependencies,
link-only frameworks and Swift package products alike), so a target's gate
sees only its own sources. A container that mounts or references a container
of another target or package fails with `graph.unresolved-container-reference`,
or, for a root mounting a component, `hierarchy.unresolved-child-reference`,
and a generated site in a class whose superclass another target declares fails
closed with `generated-qualifier.inheritance-unverifiable`.
[Integration Guide](Sources/InnoDI/InnoDI.docc/IntegrationGuide.md#build-plugin)
lists the remedies: declare both containers in Swift package targets, use a
Tuist workspace, or, for a container outside every root's hierarchy, opt it
out with `validateDAG: false`.

The container macros change generated spellings that callers never write. The
`withOverrides` generic parameter is now `_InnoDIOperationResult` (was
`OperationResult`) and the hosted feature-root helper's is `_InnoDIIdentity`
(was `Identity`); both shadowed a user type of the same name in the input or
child types of the same signature. A transient child's resolver binds its
override closure as `_innoDIApply` (was `apply`), which shadowed a parent input
of that name. A container type with a custom global actor attribute no longer
marks its async `withOverrides` overloads `nonisolated(nonsending)`; they
inherit the actor, as an explicit `@MainActor` type already did, and the
container's member-attribute role gives a nested `@AssistedFactory` without its
own actor that attribute. The actor is recognized by its `…Actor` spelling,
like `container.mainactor-conflict`. A component's `<Name>Dependencies`
requirements spell a type nested directly in the container, and `Self`, as
`<Name>.Mode`; spellings that name nothing nested are unchanged.

Two diagnostics reject shapes whose expansion could never compile:
`container.missing-effect-overrides-name-conflict` reports an override slot
named `missingEffectOverrides` (a provider, a child, or the `<name>Overrides`
slot of a child named `missingEffect`) beside an effect-marked provider, which
redeclared the `DIOverrideEffectValidating` requirement.
`component.custom-global-actor-unsupported` reports a component-role container
under a custom global actor, whose initializer cannot witness the nonisolated
mounting protocol. Both shapes already failed in generated code, so no code
that compiled is newly rejected.

`container.multiple-container-macros` is a new error for a declaration that
carries `@DIContainer` and `@DIContainerRole`, or either one twice. Such a
declaration never compiled, because each expansion generated the same
initializer, `Overrides` builder and storage. Now no container attribute
generates code and only the second one reports. Its fix-it removes an exact
repeat or an argument-free `@DIContainer`; two attributes that both configure
the container get none. The build plugin's and `InnoDI-DependencyGraph`'s
full-source declaration preflight report the same error at the same attribute,
with exit code 1 from the graph CLI, so the plugin now fails before compilation
and the graph CLI no longer graphs the declaration as the container its first
attribute describes. The generated deferred-dependency cell now receives its
member name, as in `_InnoDIDeferredCell<Engine>(member: "engine")`, and its
runtime trap reads `InnoDI: 'engine' was resolved through a Lazy or Provider
handle while its container was still initializing, …` instead of `InnoDI
codegen invariant violated: deferred dependency resolved before initialization
completed.` It fires in exactly the cases it fired before.

`@GenerateMock` changes generated code in ways that keep its symbol shape.
Untyped errors are spelled `_InnoDIMockError`, a new reserved public alias of
`Error` in `InnoDI`, instead of `Error`, which a nested or file-scope type named
`Error` captured; `Swift.Error` was not an option because a type named `Swift`
hides the module. Throwing slots are spelled through `_InnoDIMockResult`, a
new reserved public generic alias of `Result`, for the same reason: a nested,
file-scope, or imported type named `Result` captured them. Slots such as
`fetchResult: Result<String, any Error>` keep their type. Other standard names
in generated code, such as `String` and `Sendable`, stay unqualified; the
`AutoMock` article lists them as a limit. A mock's method repeats the
requirement's `@discardableResult`, `@preconcurrency`, and
`@_disfavoredOverload`; deprecation and `noasync` are still not repeated. A
typed-throws witness is spelled `throws(Failure)` however the requirement
spaces its clause, and a `throws(Never)` or `throws(Swift.Never)` witness
returns its stored result without `try`; a failure spelled through a typealias
of `Never` still warns about that `try`. A non-optional `nameReturnValue` slot
now counts `nil` as missing, so `missingStubSelectors` reports it and agrees with the call, which already
trapped. An optional result is recognized by its spelling (`T?`, `T!`,
`Optional<T>`); one behind a typealias stays non-optional, so stub its `nil`
with `.some(nil)`. A call record renamed away from a signature type, such as
`ToolCall2`, was a type that failed to compile before.

`@GenerateMock` now rejects two shapes that some protocols compiled with, and
the `mock.unsupported-member` message lists them. A requirement's own `@available`
that introduces a platform version later than InnoDI's minimum (iOS 17, macOS
14, Mac Catalyst 17, tvOS 17, watchOS 10, visionOS 1) and not implied by the
protocol or an enclosing declaration fails, because the mock's stored stubs
cannot be made potentially unavailable; it compiled only when every type it
used already existed at the deployment target. `obsoleted:` and `unavailable`
fail the same way. `where Self: Parent` fails like `: Parent`; it compiled only
when `Parent` had no requirements. Member-level deprecation and renaming are
still accepted. Parameter packs and `some` inside a parameter type, such as
`[some Sequence<Int>]`, now fail too; their mocks never compiled. The message
names a `#if` block as its first requirement and condition, such as
`debugOnly (inside #if DEBUG)`, and prints any other member on one line,
instead of copying the block's source with its line breaks.

The graph tools' output changes only for inputs they mishandled. Root-path
discovery resolves every path through symbolic links, keeps each resolved file
once, and adds `DerivedData` and `SourcePackages` to the skipped directories;
[Validation](Sources/InnoDI/InnoDI.docc/Validation.md#global-dag-validation)
lists them all. A `.swift` link that resolves outside the
root is still not analyzed, but `InnoDI-DependencyGraph` and
`InnoDI-DeferredAliasScan` now print `warning: skipped '<path>': …` on stderr
for it; stdout and exit codes are unchanged. A `.swift` link whose destination
does not exist gets the same treatment under every root. Under a root below
`/private`, such as one under `/tmp`, it used to be skipped silently; under any
other root both tools, and `InnoDI-DAGValidationCoordinator --root`, failed
with exit 1 because the link could not be read. `--root` has no module names, and a
reference that it reports when it does not resolve now reads a leading
component as a module: a `@SubContainer` or `@SubContainerFactory` child type,
a `Lazy` or `Provider` argument ending in `Container`, and a call whose
property has the same spelling ending in `Container`. The component must name
no type or typealias in the workspace and the rest must spell exactly one
container's declared path, so `@SubContainer var child: Feature.ChildContainer`
records its ownership edge instead of failing with
`graph.unresolved-container-reference`, and several matching containers report
`graph.ambiguous-container-reference`. A module-qualified call that `--root`
does not report still records no edge. A reference in a file that declares a
`fileprivate` container of the referenced name resolves to that container in
`--root` as well, instead of being ambiguous. Root-path identities are
unchanged. Otherwise the graph's edges between containers are unchanged;
[Validation](Sources/InnoDI/InnoDI.docc/Validation.md#container-edges)
now documents which spellings record one. `Type.self` with `with:`, a property
initializer, and `.init(...)` construct a child without an edge, as before.
The target-scoped resolver adds a
target's `@_exported import` declarations to the imports of every file and
file-scope alias in that target, so a reference that previously failed now
yields its edge; a plain `import` in another file still does not count.
`--root ""` and other empty option values now fail argument parsing (exit 1,
or 2 for `InnoDI-DeferredAliasScan`) instead of analyzing the current
directory. `InnoDI-DeferredAliasScan` and the build plugin's
`InnoDI-DAGValidationCoordinator` print error descriptions instead of raw
error values, such as `Unknown option --x.` for `unknownOption("--x")`; the
coordinator still exits 1. Mermaid output escapes `"` and `|` in labels as `#quot;` and
`#124;`, which Mermaid accepts; only path-derived labels of containers that
share a display name could contain them.

`InnoDI-Doctor` and `InnoDI-Migrate` change only for inputs they misjudged.
A check without a `--swiftui-import-access` choice still reports
`migrate.swiftui-import-access-ambiguous` for an explicit `internal` or
`package` SwiftUI import below its `InnoDISwiftUI` import's visibility, even
after a write with that choice: source alone cannot tell it from an unmigrated
file whose public API relied on the removed re-export. The message now says to
recheck with the same choice. Both tools skip a directory link whose
destination is a directory inside the root that they scan; each source behind
it is planned and written through its real path. A `.swift` link, and a
directory link that resolves outside the root, into `.build`, `.git`, or
`.swiftpm`, or into a nested Git repository, still blocks with exit 2, whether
the link's destination is inside the root, outside it, or missing; the error
names the link. Doctor leaves the Swift files of a DocC catalog (`*.docc`)
out of its plugin and provider-graph checks, and nested Git repositories out
of its provider-graph check as well as its plugin check, so neither yields
`doctor.plugin.missing` or `container.dependency-cycle`; a nested package
without its own repository is still checked. A `--write` that fails before its
first write now says `No earlier file was written.` instead of claiming a rollback
and listing an empty set of recovery files.
`InnoDI-Migrate` reports a missing or non-directory `--root` as
`Migration root is not a readable directory` in every mode instead of
`Could not anchor the migration root`. `InnoDI-Doctor` now rejects
single-dash options such as `-x`, positional arguments, options without a
value, and repeated options other than `--trust-module` with exit 64, as `InnoDI-Migrate` does; it used to
ignore them and run a diagnosis. Its text output marks `Proposed:` as blocked
while a `migrate.*` diagnostic prevents `--apply`. The schema-v3 JSON report
keeps its shape and listing.

The build plugin's shared-run validation cache key moves to version 14
(`shared-run-v14`), so a workspace validated by 7.0.x is validated once more
under the 7.1 lookup rules above: target-scoped custom-init and hierarchy
lookups, sibling `@_exported import` visibility, the deferred-alias set,
root-path discovery including dangling `.swift` links, the declaration
preflight's `container.multiple-container-macros`, same-named containers
that Swift accepts, the root-path module qualifier, Tuist-module hierarchy
validation, file-private component namesakes in hierarchy validation, and the
root-path `workspace.skipped-source-link` warnings. The first build after
upgrading revalidates once and repopulates the cache; no action is required.
The cache and lock formats are unchanged; a `<lock>.recovering` file now holds
the recovering run's metadata, which 7.0 coordinators sharing the directory
ignore.

The SwiftUI changes keep 7.0 code compiling and behaving the same, with these
exceptions. A hosted feature root on a `.shared` child now also generates
`<name>RootView(identity:)`; a call that passes `close:` to such a child
resolves to the unchanged 7.0 overload and now gets a deprecation warning,
which fails builds that treat warnings as errors. The hook still runs as before,
on the parent's own instance. `swiftui.environment-bridge-duplicate-environment`
is a new warning for a second mapping of an `EnvironmentValues` key path: the
generated modifier applies mappings in order, so views read the first member and
the later mapping never had an effect. A mapping tuple that lacks a member or
key path, which compiled but generated no bridge and failed only at the
`.innodi(_:)` call, now reports `swiftui.environment-bridge-invalid-arguments`
at the tuple. `DIContainerHost` renders `loading` while a changed identity
waits for its generation, where it rendered `content` or `failure` with the
previous identity's container or error once. A factory that throws
`CancellationError` itself still returns the host to `loading` until the
identity changes or the host remounts; the documentation now says so, and that
releasing the host never runs the close hook. The `#PreviewWithContainer`
diagnostics suggest `makePreviewApp()` and a wrapper view instead of a call to
a generated initializer. `Tools/check-docs-code-blocks.sh` accepts
`<!-- innodi:compile-library -->` for a block that must compile as a library
source file.

### Upgrade Actions

No source change is required for containers. Code that already uses
`@GenerateMock` keeps compiling without edits unless a requirement carries its
own platform `@available` later than InnoDI's minimum platforms, or the protocol
refines another protocol through `where Self:`. Move that availability to the
protocol, or write the mock by hand. A test that assigned `nil` to a
non-optional `nameReturnValue` slot and then required every stub now sees that
selector reported as missing. A type rename or a dropped root role that only
worked around one of the build failures above can be reverted. A container that
`container.missing-effect-overrides-name-conflict` reports needs that member
renamed. For `component.custom-global-actor-unsupported`, remove the actor, use
`mainActor: true`, or give the container a local or root role. Where
`container.multiple-container-macros` reports two container macros, keep one
and move the other's arguments onto it. A log filter or test that matched the
old deferred-handle trap text needs the new text. A custom global actor whose
name does not end in `Actor` can be spelled through a typealias that does,
such as `typealias SessionActor = Session`. A check that matched the
`mock.unsupported-member` text of a `#if` block or a multi-line member needs
the one-line name.

An owned-container caller that cancels a provider and immediately retries a
provider that depends on it can see `retryWhileRunning` for that dependant,
which has not settled yet. Select the dependant in the same `cancel` call, or
await its read, before calling `retry`.

A script that passed `--root ""` to mean the current directory must pass `.`.
Review new `InnoDI-DeferredAliasScan` findings and spell `Lazy<T>` or
`Provider<T>` directly at the factory parameters that use them. An
`import` added only to work around `graph.unresolved-container-reference` for
a sibling file's `@_exported import` can be removed. A container or component
renamed only because a `fileprivate` namesake in another file of its target,
or a namesake in another Tuist module, failed graph or hierarchy validation can
take its name back, and a root-role parent added only to satisfy hierarchy
validation in a Tuist workspace can be removed; for the Tuist case, list the
module's sources in its target's `sources:` as string literals. A cycle now
reported through a `Lazy` or `Provider` argument that such a namesake used to
make ambiguous is the cycle the graph reports when the containers have
different names; resolve it the same way. A CI job that relied on the Tuist
fallback to report an orphan component in a module that no root's module
imports must run a topology-aware check, as module-edge rules already require.
A `--root` check that failed on a module-qualified `@SubContainer` type no
longer needs an unqualified spelling. A `<lock>.recovering` file left by a
crashed build needs no manual deletion any more. A native Xcode target whose
container mounts another target's container still fails as it did; apply one
of the Integration Guide's remedies.

After `InnoDI-Migrate --write --swiftui-import-access <access>`, pass the same
option to the follow-up `InnoDI-Migrate --check` and to `InnoDI-Doctor`. A
script that gave `InnoDI-Doctor` an option it ignored, such as a positional
`apply` or a second `--root`, must drop it or spell it as a supported option.

For a hosted feature root on a `.shared` child, drop `close:` from
`<name>RootView(identity:close:)`, or declare the child
`@SubContainer(scope: .transient, ...)` when each identity needs its own child
that the host closes. A hook that only logged or reset state can move to the
route's own close path. Remove one of two `@DIEnvironmentBridge` mappings that
`swiftui.environment-bridge-duplicate-environment` reports; keep the first if
the current behavior is the one you want. Complete a mapping tuple that
`swiftui.environment-bridge-invalid-arguments` reports. A preview that called a
generated initializer inside `#PreviewWithContainer` never compiled; build the
container in a function and call generated helpers from a wrapper view, as
[SwiftUI Preview Helper](Sources/InnoDI/InnoDI.docc/SwiftUIPreviewHelper.md#previews)
shows.

To use InnoDI beside a macro package that limits SwiftSyntax to versions below
`604.0.0`, its requirement has to admit `603.0.2` or a later 603 release; one
that ends below `603.0.2` still fails to resolve. Resolve the graph and confirm
the selected version:

```bash
swift package resolve
swift package show-dependencies
```

한국어 업그레이드 안내:

- 소스 변경은 필요하지 않습니다. SwiftSyntax 요구 사항이 `604.0.0` 고정에서
  `603.0.2...604.0.0`으로 바뀌었습니다. 다른 SwiftSyntax 제약이 없는 graph는
  새로 해석하거나 `swift package update`를 실행하면 그대로 `604.0.0`이
  선택됩니다. 기존 `Package.resolved`는 고정된 버전이 범위 안에 있는 동안
  유지됩니다.
- Mockable 0.6.4처럼 SwiftSyntax를 `604.0.0` 아래로 제한하는 매크로 패키지와
  함께 쓰려면 그 요구 범위가 `603.0.2` 이상을 포함해야 합니다. 포함하면 해석에
  실패하는 대신 겹치는 범위에서 해석되고(현재 `603.0.2`), `603.0.2` 아래에서
  끝나는 범위는 여전히 해석에 실패합니다. 위 명령으로 선택된 버전을 확인하세요.
- `@GenerateMock`이 정식(GA)이 됐습니다. 이미 쓰고 있는 코드는 수정 없이
  컴파일되며, 7.1.0부터 생성되는 mock 형태에도 semantic versioning이 적용됩니다.
- `@GenerateMock`이 수용한 뒤 깨진 mock을 만들던 형태가 이제 컴파일되거나
  `mock.unsupported-member`로 거부됩니다. requirement 자체의 `@available`이
  InnoDI 최소 platform(iOS 17, macOS 14, Mac Catalyst 17, tvOS 17, watchOS 10,
  visionOS 1)보다 늦은 platform 버전을 도입하고 protocol이 그것을 보장하지
  않으면, 또는 protocol이 `where Self:`로 다른 protocol을 상속하면 이제
  거부됩니다. availability를 protocol로 옮기거나 mock을 직접 작성하세요.
  parameter pack과 `[some Sequence<Int>]`처럼 파라미터 타입 안에 쓴 `some`도
  거부되지만, 이런 mock은 원래 컴파일되지 않았습니다.
  타입이 없는 오류는 `Error`와 같은 별칭 `_InnoDIMockError`로, throwing slot은
  `Result`와 같은 별칭 `_InnoDIMockResult`로 생성되므로 `Result`라는 타입이
  옆에 있거나 import한 모듈에 있어도 mock이 컴파일됩니다. optional이
  아닌 `nameReturnValue` slot에 `nil`을 대입하면 missing으로 보고됩니다.
  typealias로 쓴 optional 반환의 `nil`은 `.some(nil)`로 stub하세요.
  mock 메서드는 requirement의 `@discardableResult`, `@preconcurrency`,
  `@_disfavoredOverload`를 그대로 붙입니다. `throws (Failure)`처럼 공백을 둔
  typed throws는 이제 받아들여지고, `throws(Never)` mock은 불필요한 `try` 경고를
  더 이상 내지 않습니다.
  `mock.unsupported-member`는 `#if` 블록을 첫 requirement와 조건으로
  한 줄에 표시하므로(예: `debugOnly (inside #if DEBUG)`), 이전 메시지에 맞춘
  검사는 새 문구로 바꾸세요.
- build plugin이 dependency target에 같은 이름의 선언이 있다는 이유로 정상
  코드를 거부하던 문제가 고쳐졌습니다(`container.custom-init-unsupported`,
  `hierarchy.unsatisfied-dependency`, `hierarchy.ambiguous-child-reference`,
  `hierarchy.orphan-component`). 소스 변경은 필요하지 않으며, 이 실패를 피하려고
  바꾼 타입 이름이나 root role은 되돌릴 수 있습니다.
- 수용된 뒤 확장 코드에서 컴파일 오류가 나던 컨테이너 형태 다섯 가지가 이제
  컴파일되거나 하나의 InnoDI 진단으로 거부됩니다. `@SessionActor` 같은 custom
  global actor를 붙인 컨테이너는 async `withOverrides`와 중첩된
  `@AssistedFactory`에서 그 actor를 유지합니다. `OperationResult`라는 input
  타입과 `Identity`라는 hosted feature-root child가 생성된 제네릭 매개변수에
  가려지지 않고, `apply`라는 부모 input에서 연결된 transient `@SubContainer`가 그
  값을 받으며, component의 `<Name>Dependencies`는 컨테이너에 중첩된 input 타입을
  컨테이너 이름으로 표기합니다. 소스 변경은 필요하지 않습니다.
- 새 진단 두 가지는 원래 컴파일될 수 없던 형태만 거부합니다.
  `container.missing-effect-overrides-name-conflict`가 나오면 그 member 이름을
  바꾸세요. `component.custom-global-actor-unsupported`가 나오면 actor를
  제거하거나 `mainActor: true`를 쓰거나 local 또는 root role을 사용하세요.
- 한 선언에 `@DIContainer`와 `@DIContainerRole`을 함께 쓰거나 같은 매크로를 두 번
  쓰면 재선언 오류가 이어지는 대신 새 오류 `container.multiple-container-macros`
  하나가 나옵니다. 원래 컴파일되지 않던 형태입니다. build plugin과 graph 도구의
  선언 preflight도 같은 오류를 보고합니다. 컨테이너 매크로를 하나만
  남기고 다른 attribute의 인자를 그쪽으로 옮기세요. factory가 handle을 넘긴 코드가
  컨테이너 초기화 중에 `Lazy`나 `Provider` handle을 호출할 때의 런타임 trap
  메시지가 member 이름과 해결 방법을 알려 주도록 바뀌었으니, 이전 문구에 맞춘 로그
  필터나 테스트는 새 문구로 바꾸세요. 이름이 `Actor`로 끝나지 않는 custom global
  actor는 `typealias SessionActor = Session`처럼 `Actor`로 끝나는 typealias로
  표기하세요.
- dependency-graph 도구가 고쳐졌습니다. `--root`는 root 안의 symbolic link로
  같은 파일에 도달해도 더 이상 중단되지 않고 그 파일을 한 번만 분석하며,
  `DerivedData`와 `SourcePackages` 디렉터리를 건너뜁니다. root 밖을 가리키는
  Swift 소스 link는 stderr 경고로 표시되고 출력과 exit code는 바뀌지 않습니다.
  대상이 존재하지 않는 Swift 소스 link도 어떤 root에서든 같은 경고로
  표시됩니다. 이전에는 `/tmp` 아래 root에서는 조용히 빠지고 다른 root에서는
  exit 1로 실패했습니다. 같은 target의 다른 파일에 있는 `@_exported import`로만
  보이는 컨테이너가 이제 해석되므로, 이를 피하려고 추가한 `import`는 지울 수
  있습니다. `--root ""`처럼 빈 옵션 값은 이제 인자 오류이므로 현재 디렉터리는
  `.`로 지정하세요. 어떤 생성 표기가 edge를 기록하는지 Validation 문서에 표로
  정리했습니다.
  `--root`는 해석하지 못하면 보고할 참조에서 `Feature.ChildContainer`처럼
  module로 한정한 컨테이너 타입을 해석하므로, `@SubContainer`에 module을 붙인
  타입을 이제 그대로 써도 됩니다. 컨테이너 간 edge는 이 module 한정 참조와, 같은
  이름의 file-private·Tuist module 컨테이너 때문에 모호하던 참조에서만
  바뀌었습니다.
- build plugin과 `--analysis-manifest` 그래프 검증이 Swift가 받아들이는 같은
  이름의 컨테이너를 더 이상 `graph.duplicate-semantic-identity`로 거부하지
  않습니다. 한 target의 서로 다른 파일에 있는 `private`·`fileprivate` 동명
  컨테이너와, Tuist workspace에서 `Project.swift`가 소스를 나열한 서로 다른 Tuist
  module의 동명 컨테이너가 해당합니다. 이 충돌을 피하려고 바꾼 이름은 되돌릴 수
  있으며, Tuist에서는 그 module의 소스를 target의 `sources:`에 문자열 literal로
  나열하세요. 전에 충돌하던 컨테이너만 `--root`가 쓰는 파일 한정 identity로
  바뀌고, 나머지 identity는 그대로입니다. 이런 동명 컨테이너 때문에 모호하던
  `Lazy`·`Provider` 인자가 이제 해석되어 cycle이 새로 보고되면, 컨테이너 이름이
  서로 다를 때 보고되는 것과 같은 cycle이므로 같은 방법으로 해결하세요.
- Tuist workspace의 hierarchy validation도 그 module을 씁니다. 같은 이름의 child가
  여럿이면 parent 자신의 module, 그다음 parent 파일이 import하는 module의
  컨테이너를 고르고, `FeatureB.SessionContainer` 같은 한정자는 그 module의
  컨테이너를 고릅니다. `hierarchy.orphan-component`는 자기 module이나 import로 그
  module에 닿는 module의 root가 mount할 수 있는 component에만 보고됩니다. 이를
  피하려고 바꾼 component 이름이나 root role parent는 되돌릴 수 있습니다. 어떤
  root의 module도 import하지 않는 module의 고아 component를 이 검사에 기대던 CI는
  module-edge 규칙처럼 topology-aware 검사를 돌리세요.
- build plugin state directory를 함께 쓰는 동시 실행이 다른 실행의 캐시 결과를
  지울 때 더 이상 `POSIXLockError`(`ENOENT`)로 실패하거나 한 signature를 동시에 두
  번 검증하지 않습니다. 결과는 그 디렉터리의 lock을 얻은 실행만 지우고, metadata
  없는 lock 파일이 있는 디렉터리는 `INNODI_STALE_LOCK_AGE`보다 오래된 뒤에
  지웁니다.
- stale lock을 복구하던 실행이 종료돼도 그 signature의 이후 실행이 모두
  `INNODI_LOCK_TIMEOUT` 뒤에 `Timed out waiting for the InnoDI validation
  coordinator lock.`으로 실패하지 않습니다. 복구하는 실행은 `<lock>.recovering`에
  자신의 PID, 생성 시각, boot ID를 기록하고, 이후 실행은 그 파일을 lock과 같은
  규칙으로 넘겨받습니다. 종료된 PID나 이전 boot면 즉시, 7.0이 남긴 것처럼
  metadata가 없으면 `INNODI_STALE_LOCK_AGE`보다 오래된 뒤입니다. 충돌한 빌드가 남긴
  `.recovering` 파일을 직접 지울 필요가 없습니다.
- hierarchy validation이 같은 이름의 `@SubContainer` child를 graph와 같은
  file-private 규칙으로 읽습니다. 한 target의 서로 다른 파일에 있는 같은 이름의
  `fileprivate` component를 각 파일의 root가 mount하면 더 이상
  `hierarchy.ambiguous-child-reference`와 `hierarchy.orphan-component`로 실패하지
  않습니다. 이를 피하려고 바꾼 component 이름은 되돌릴 수 있습니다.
- 네이티브 Xcode project에서 build plugin의 한계를 문서화했습니다. 동작은 그대로입니다.
  Xcode가 build-tool plugin에 target dependency를 알려 주지 않으므로 각 target의
  검증은 자기 source만 보고, 다른 target이나 package의 컨테이너를 mount하거나
  참조하는 컨테이너는 `graph.unresolved-container-reference`(component를 mount하는
  root는 `hierarchy.unresolved-child-reference`)로 실패하고, 다른 target이 선언한
  superclass를 둔 class 안의 generated site는
  `generated-qualifier.inheritance-unverifiable`로 실패합니다. 두 컨테이너를 모두
  Swift package target에 선언하거나, Tuist workspace를 쓰거나, 어떤 root의
  hierarchy에도 속하지 않는 컨테이너라면 `validateDAG: false`로 제외하세요. 자세한
  내용은 Integration Guide의 Build Plugin 절에 있습니다.
- plugin 경로가 쓰지 않는 `InnoDI-DAGValidationCoordinator --root` 실행은
  `Feature.ChildContainer` 같은 module 한정 child type을
  `InnoDI-DependencyGraph --root`처럼 읽고, 맞는 컨테이너가 둘이면
  `hierarchy.unresolved-child-reference` 대신
  `hierarchy.ambiguous-child-reference`를 보고합니다. 건너뛴 Swift source link는
  validation summary에 `workspace.skipped-source-link` 경고로 기록하고 cache key에
  더하므로, 그런 link가 있는 root는 한 번 다시 검증됩니다. 이 경고는 실행을
  실패시키지 않습니다.
- `InnoDI-DeferredAliasScan`과 build plugin의 `deferred-alias.workspace-finding`
  경고가 factory 매개변수에서 실제로 `Lazy<T>`·`Provider<T>`를 가릴 수 있는
  별칭과 일치합니다. 괄호로 감싼 별칭, 그런 별칭의 별칭, 타입·extension 본문 안의
  별칭이 추가로 보고되고, `Vendor.Provider` 같은 무관한 타입의 별칭과 함수 본문의
  지역 별칭은 보고되지 않습니다. 새로 보고된 별칭을 쓰는 factory 매개변수는
  `Lazy<T>`·`Provider<T>`를 직접 쓰세요.
- build plugin의 shared-run 검증 캐시 키가 version 14(`shared-run-v14`)로
  바뀌었습니다. 7.0.x에서 검증한 workspace는 업그레이드 후 첫 빌드에서 위의 7.1
  규칙(target 단위 custom-init·hierarchy 조회, 같은 target의 `@_exported import`,
  deferred-alias 집합, 대상이 없는 `.swift` link를 포함한 root 경로 탐색, 선언
  preflight의 `container.multiple-container-macros`, Swift가 받아들이는 같은 이름
  컨테이너, root 경로의 module 한정자, Tuist module hierarchy validation,
  hierarchy validation의 file-private component 동명 선언, root 경로의
  `workspace.skipped-source-link` 경고)으로 한 번 다시 검증되고 캐시가 다시
  채워집니다. 별도 조치는 필요하지 않습니다. 캐시와 lock 형식은 그대로이며,
  `<lock>.recovering` 파일에 기록되는 복구 실행의 metadata는 같은 디렉터리를 쓰는
  7.0 coordinator가 무시합니다.
- `InnoDI-Doctor`가 정상이거나 올바르게 변환된 프로젝트를 깨진 것으로 보고하던
  문제가 고쳐졌습니다. Doctor가 `--swiftui-import-access`를 받아 그 선택으로
  검사·적용하므로, `--swiftui-import-access internal`로 변환한 root는
  `InnoDI-Migrate --check`와 `InnoDI-Doctor`에 같은 선택을 넘기면 healthy로
  확인됩니다. 선택 없이 검사하면 계속 `migrate.swiftui-import-access-ambiguous`가
  나옵니다. nested package의 컨테이너는 그 package의 `Package.swift`로 검사하고
  nested Git repository는 건너뛰며, `path: "."` target과 CRLF manifest도 정상으로
  읽습니다. framework의 `Versions/Current`처럼 두 도구가 이미 scan하는 root 안
  디렉터리를 가리키는 link는 더 이상 exit 2로 중단시키지 않습니다. Doctor의
  provider 그래프 검사는 plugin 검사와 같은 source를 판정하므로, nested Git
  repository나 SwiftPM이 컴파일하지 않는 DocC catalog(`*.docc`)의 Swift 파일에 있는
  cycle은 더 이상 `container.dependency-cycle`로 보고되지 않고, DocC catalog 안의
  컨테이너는 `doctor.plugin.missing`을 내지 않습니다. 자체 repository가 없는
  nested package는 계속 검사합니다. `.swift` link는 대상이 root 안이든 밖이든
  없든 계속 exit 2로 멈추고 오류가 그 link를 알려 줍니다.
- `DiagnosticsGuide`가 `InnoDI-Doctor`와 `InnoDI-Migrate`가 출력하는 모든
  `doctor.*`·`migrate.*` 코드와 대처 방법을 나열합니다. 첫 쓰기 전에 실패한
  `--write`는 rollback과 빈 recovery 파일 목록 대신 `No earlier file was written.`을
  출력합니다. build plugin의 `InnoDI-DAGValidationCoordinator`는
  `unknownOption("--x")` 같은 원시 값 대신 `Unknown option --x.` 같은 오류 설명을
  출력하며 계속 exit 1로 종료합니다. README 예제 목록은 1.1.0 이후 어떤 target도
  빌드하지 않아 이번에 지운 `Sources/InnoDIExamples/main.swift` 대신
  `Examples/SampleApp`을 가리킵니다.
- `InnoDI-Doctor`는 이제 `-x`처럼 대시 하나로 시작하는 옵션, 위치 인자, 값이 없는 옵션,
  `--trust-module` 외의 반복 옵션을 exit 64로 거부합니다. 이전에는 무시하고 진단을
  실행했으므로, 그런 인자를 넘기던 script는 인자를 지우거나 지원하는 옵션으로
  고치세요. `InnoDI-Migrate`는 없는 `--root`를 `Migration root is not a readable
  directory`로 보고합니다.
- `.shared` child에 붙인 hosted feature root는 이제 close 훅 없는
  `<name>RootView(identity:)`로 부모의 child를 보여줍니다. 그런 child에 `close:`를
  넘기는 7.0 호출은 그대로 컴파일되고 동작하지만 deprecation 경고가 나오므로,
  경고를 오류로 다루는 빌드에서는 `close:`를 지우거나 identity마다 host가 닫는
  child가 필요하면 child를 `.transient`로 선언하세요. 로그만 남기거나 상태만
  초기화하던 훅은 route 자체의 close 경로로 옮길 수 있습니다.
- `@DIEnvironmentBridge`가 레이블 없는 `("member", \EnvironmentValues.key)` tuple을
  읽고, member나 key path가 빠진 tuple은 `swiftui.environment-bridge-invalid-arguments`로
  보고하므로 그 tuple을 완성하세요. 같은 key를 두 번 매핑하면 새 경고
  `swiftui.environment-bridge-duplicate-environment`를 냅니다. 뷰는 첫 매핑을
  읽으므로 둘 중 하나를 지우고, 지금 동작을 유지하려면 첫 매핑을 남기세요.
  대상 타입에 같은 이름의 멤버가 둘 있어도 매크로
  plugin이 더 이상 중단되지 않습니다.
- `DIContainerHost`는 identity가 바뀐 직후 이전 identity의 컨테이너나 오류 대신
  `loading`을 보여줍니다. `#PreviewWithContainer` 인자에서는 생성된 initializer나
  helper를 호출할 수 없으므로, 컨테이너는 함수에서 만들고 helper는 wrapper
  view에서 호출하세요.
- 소유 컨테이너에서 `owner.cancel(.dependency)` 직후 그 provider에 의존하는
  provider를 `retry`하면 `retryWhileRunning`이 날 수 있으며, 이는 문서화된
  동작입니다. `cancel`은 취소된 provider를 기다리는 dependant를 취소하지도
  기다리지도 않으므로, 그 dependant는 정리될 때까지 실행 중입니다. `retry` 전에
  dependant도 같은 `cancel` 호출에서 선택하거나 그 읽기가 `CancellationError`로
  끝날 때까지 기다리세요. `OwnedContainers`와 `AsyncPreparation` 문서가 이 순서를
  설명합니다.

## 7.0.2

### Highlights

- Give native Xcode DAG validation commands configuration/platform-specific
  outputs, removing the missing-output warning without disabling validation or
  colliding when an iOS app builds its watchOS companion. Swift targets receive
  a comment-only Swift input; Clang targets receive a comment-only header.
  Reports remain outside target resource bundles.
- Keep the consumer skill dependency-graph JSON on stdout free of build
  diagnostics, so structured consumers can parse it directly.
- Refresh current multilingual guides and English/Korean API navigation.

### Breaking and Behavior Changes

Native Xcode validation now orders compilation through SDK-specific
generated inputs. Validation failures still fail the build; unchanged
generated inputs retain their timestamps. Xcode may still invoke the gate
on an unchanged build, where the coordinator reuses validation caches.
SwiftPM Clang targets retain output-free gates. Public container APIs,
SwiftSyntax `604.0.0`, supported toolchains and platform minimums are unchanged.

### Upgrade Actions

Regenerate the consumer workspace after adopting the released patch. This
build-plugin fix does not require container source changes. Inspect a consumer
with the read-only tools before planning any source migration:

```bash
swift run InnoDI-Doctor --root /path/to/consumer
swift run InnoDI-Migrate --root /path/to/consumer --check
swift run InnoDI-Migrate --root /path/to/consumer --report
```

한국어 업그레이드 안내:

- 7.0.2를 해석한 뒤 소비자 workspace를 다시 생성하세요. Xcode DAG 검증은
  configuration과 SDK별 output을 사용하며, container 소스 migration은
  필요하지 않습니다. 변경 없는 빌드에서도 gate가 호출될 수 있고 검증 캐시는
  재사용됩니다.
- SwiftSyntax `604.0.0` 고정과 Mockable 0.6.4의 의존성 제약 충돌은 그대로입니다.
  기존 migration 및 consumer 검증 경계는 [7.0.1 업그레이드 노트](#701)를
  함께 확인하세요.

## 7.0.1

### Highlights

7.0.1 fixes generated owned-child access and multi-file SwiftUI import
migration, and clarifies the existing owned lifecycle contract. Public APIs,
SwiftSyntax `604.0.0`, supported toolchains, and platform minimums are unchanged.

- Preserve private child visibility without making the owned view's initializer
  inaccessible to its factory.
- Block mixed implicit/non-public explicit SwiftUI import plans before any file
  is written, including conflicts introduced by the same migration run.
  Check the final batch so peer imports upgraded by that same run do not
  falsely block an otherwise safe migration.
- Check observable task cancellation after dependency reads and before a user
  owned factory is called. The admission and non-draining close contracts remain.
- Refresh English/Korean 7.0 API documentation, describe the Mockable 0.6.4
  dependency conflict, and add an executable prewarm/owned retry/close example.
- Add the canonical InnoDI agent skill and standalone consumer fixtures for
  stable 7.0.x guidance. The recorded exact validation baseline remains 7.0.0;
  it is not evidence that every supported patch or consumer graph was tested.

### Breaking and Behavior Changes

A migration that would introduce ambiguous import access now stops for an
explicit review of peer imports. The access-choice flag does not normalize
all existing imports. No new Sendable conformance, actor opt-out, SwiftSyntax
range, conditional-graph support, or strict factory-entry barrier is introduced.

### Upgrade Actions

Inspect the consumer before changing its sources with these read-only commands:

```bash
swift run InnoDI-Doctor --root /path/to/consumer
swift run InnoDI-Migrate --root /path/to/consumer --check
swift run InnoDI-Migrate --root /path/to/consumer --report
```

- Review migration diagnostics before writing. Use a migration root for the
  relevant target, make remaining peer SwiftUI imports' access explicit where
  needed, and rebuild with that target's actual import defaults and warnings.
  Peer imports upgraded by the same plan do not need a separate manual rewrite.
- Before upgrading or combining macro packages, check the whole consumer
  SwiftPM dependency graph. Changing a lockfile or widening a range alone does
  not establish macro compatibility; dependency resolution and actual macro
  consumers must both pass. InnoDI 7.0.1 retains the 7.0.0 SwiftSyntax pin, so
  the Mockable 0.6.4 constraint conflict remains.
- No new source migration is required for valid 7.0.0 owned-container usage.
  Continue to check preparation readiness and explicitly close the owned scope.
  The pre-factory cancellation check does not introduce a strict barrier for
  every close-after-entry race.
- Existing 7.0.0 tags and artifacts remain immutable. Skill fixture pins,
  historical validation dates, and recorded 7.0.0 evidence retain their original
  meaning; validate an actual 7.0.1 consumer before recording new evidence.

한국어 업그레이드 안내:

- 소비자 소스를 변경하기 전에 위의 읽기 전용 Doctor, Migrate `--check`,
  `--report` 명령으로 현재 상태와 변경 계획을 확인하세요.
- 쓰기 전에 migration 진단을 검토하세요. 해당 target을 migration root로 삼고,
  필요한 경우 남아 있는 peer SwiftUI import의 접근 수준을 명시한 뒤 실제
  import 기본값과 warning 설정으로 다시 빌드하세요. 같은 계획에서 승격되는
  peer import를 따로 수동 변경할 필요는 없습니다.
- 업그레이드하거나 매크로 package를 함께 사용하기 전에 소비자 전체의 SwiftPM
  의존성을 확인하세요. lockfile 변경이나 버전 범위 완화만으로 매크로 호환성이
  보장되지는 않으며, 의존성 해석과 실제 매크로 사용을 모두 검증해야 합니다.
  7.0.1은 7.0.0의 SwiftSyntax 고정을 유지하므로 Mockable 0.6.4와의 제약 충돌도
  그대로입니다.
- 유효한 7.0.0 owned container 사용에는 새로운 소스 migration이 필요하지
  않습니다. 준비 상태를 확인하고 owned scope를 명시적으로 닫는 계약은 유지됩니다.
  factory 직전 취소 검사가 모든 close-after-entry 경합을 엄격히 막는 것은 아닙니다.
- 기존 7.0.0 tag와 artifact는 변경하지 않습니다. Skill fixture 고정 버전,
  과거 검증일과 7.0.0 검증 기록을 유지하고, 새 근거를 기록하기 전에 실제
  7.0.1 소비자를 별도로 검증하세요.

## 7.0.0

- Ordinary transient child builders retain a synchronous non-Sendable function
  type, preserving valid child composition after deferred-cell transfer checks
  were tightened. MainActor builders remain actor-bound and Sendable; unchecked
  transfer and cross-actor ordinary-container guarantees are not introduced.

- Legacy async on-demand close follows reverse dependency order, and reentry
  diagnostics include provider names. Joining readers forward their current
  task priority on runtimes with explicit priority escalation (Apple OS 26+);
  older runtimes and later priority changes retain the documented limits.
- Validation caches bind diagnostics to exact bytes, displayed source paths,
  and matching result records. Moving a checkout or inserting trivia refreshes
  error positions without disabling location-free semantic success reuse.
- Conditional duplicate containers fail before graph normalization with source
  locations and an explicit compiler-condition limitation. Declared in-package
  source-directory symlinks preserve logical paths while physical containment
  and duplicate ownership checks remain enforced.
- Build-plugin reports no longer become declared target resources; the Swift
  ordering barrier remains. Documented validation environment controls are
  forwarded, and signature locks record their owner for stale recovery.
- Migration distinguishes public imports from namespace re-exports, identifies
  ambiguous modules, and bounds retained recovery filenames. Async collection
  metadata now emits its intended diagnostic without a secondary key-path error.
- The README's async override journey and complete owned-container examples
  join executable documentation coverage. Macro inspection uses the native
  SwiftPM backend to preserve dump output. Plain/owned diagnostic workloads are
  explicitly unbaselined; no timing budget or performance claim is added.

- Experimental generated mocks now record variadics as arrays, bind protocol
  `Self` to the final mock class, preserve explicit `nonisolated` protocols,
  and copy retained Copyable ownership parameters correctly. Nonescaping
  closures, noncopyable generic inputs, and `sending` results receive a source
  diagnostic instead of an invalid peer. Escaping autoclosures remain lazy.
  Argument names such as `handler` no longer replace valid generic-handler
  inputs. Call history reserves `generation`; a same-named argument uses
  `generation2` or the next available suffix. Helper names are disambiguated
  from method requirements and private storage; fixed aggregate-API collisions
  remain unsupported. See Auto Mock Generation for affected test setup/record
  access and the existing erased-handler return-type contract.

- Preparation now distinguishes caller cancellation from provider cancellation.
  A cancelled plan/owner preparation throws `CancellationError`; the nonthrowing
  scope preparation returns the provider's real state. Caller cancellation alone
  no longer produces a misleading retryable `cancelled` provider report.

- Coordinated validation now consumes the exact source bytes and package/project
  syntax captured for its cache signature. An explicitly supplied external
  validator runs without shared-result caching because it rereads live paths.

- Collection graph analysis keeps contributor lifetimes local to each container
  declaration and no longer traps on repeated semantic IDs or malformed duplicate
  members. Ambiguous contributors do not receive an invented lifetime.

- Feature-root host overloads now require `FeatureRoot(..., hosted: true)` and
  explicit SwiftUI/InnoDISwiftUI imports in the container file. Plain roots no
  longer gain code based on unrelated modules becoming discoverable. The old
  `FeatureRoot(_:as:)` initializer remains available; see the migration guide.
- Explicit MainActor and option-enabled containers now use one code-generation
  isolation decision for override slots, callbacks, close, and component mount
  witnesses, including child override forwarding.

- Document and compile-test the existing caller-isolated async property syntax,
  `nonisolated(nonsending)`, including public consumers and owned views. No new
  resolver API is introduced. Targets with default MainActor isolation must
  spell the container isolation explicitly; implicit setting inference remains
  unsupported. Correct the Korean container reference's obsolete `root` argument.

- Legacy `Lazy`/`Provider` forwarding cells no longer bypass Swift's Sendable
  checking. Unsafe async captures are rejected; checked exclusive transfers
  and actor-local use remain available. Generated initializers finish deferred
  binding before starting asynchronous factories. Explicit `@MainActor`
  containers now use the same initializer capture policy as the role option.

- SwiftUI import migration preserves modifier/attribute trivia and comments,
  and keeps exported imports explicitly public. Ambiguous access now blocks
  writes with `migrate.swiftui-import-access-ambiguous`; use
  `--swiftui-import-access internal|package|public` after reviewing the target's public
  API and warning settings. It no longer removes an explicit modifier based
  on an unknown import default or silently guesses wider visibility.

7.0.0 supersedes 6.0.0. The 6.0.0 release stays published and immutable;
7.0.0 is the next major version and carries the breaking changes below.
`ContainerRole` stays a string-backed token in 7.0: returning it to an enum
needs a Swift 6.2 compiler canary result, which this train does not have, so
that change moves to 8.0.

### Macro-first API scope for 7.0

The following APIs are included in 7.0. Public API baseline comparison and
supported Apple toolchain qualification remain enforced by the Release Gate;
these notes do not replace its exact-candidate validation.
Owned construction, preparation, initialization ordering and override helpers
are additive or opt-in. Typed synchronous prewarming replaces the existing
key-path method and requires the source migration listed below.

- Owned async graphs gain `withPrepared`: selected readiness gates the consumer
  operation, and close is awaited on success, preparation failure and operation
  failure. `DIAsyncPreparationFailure` carries a structured report. Caller
  cancellation and operation-error precedence are explicit; borrowed values,
  escaped views and cancellation-ignoring factories keep their existing limits.
  `requireReady` and one-shot `retryAndRequireReady` support explicit long-lived
  owners. A user declaration named `withPrepared` now conflicts only in an
  owned async graph where the helper is generated.

- Typed Overrides gain `set(_:to:)` and `useDefault(_:)` to distinguish an
  explicit optional nil from leaving a live factory enabled. Transient value
  overrides still return the stored value. `DIOverridePreset.applyValidated`
  serves directly as a strict throwing preflight callback for marked effects;
  unmarked effects remain unverified. The mutation helpers are emitted only
  when the builder has provider or sub-container override slots. Empty and
  input-only builders keep their empty shape. Where helpers are emitted,
  source-visible type declarations named `Swift` must not shadow the standard
  library qualifier; value declarations with that name remain allowed.

- Public Lazy/Provider examples and deferred candidate diagnostics now reflect
  the same non-caching, scope and effect rules as actual provider resolution.
  Parameter-only rename fixes are withheld when binding uses or capture risks
  require a manual, scope-aware edit.

- Async `withOverrides` overloads now preserve a source-written `@MainActor`
  on the container instead of emitting a conflicting `nonisolated(nonsending)`
  modifier. Calls to an explicitly actor-isolated container stay on MainActor;
  no `Sendable` constraint or unchecked conversion is added. The existing
  `DIContainerRole(..., mainActor: true)` path is unchanged. Consumers using an
  explicit actor annotation no longer need to duplicate that isolation option
  merely to make the generated override helpers compile.

- `generateOwned: true` adds a separate `makeOwned` construction path with typed
  async preparation, selected running-work cancellation, retry, status, and
  idempotent close. The distinct generated view preserves typed service access;
  its async reads can throw lifecycle errors. Synchronous shared/transient getters
  stay usable after close, borrowed children are not adopted, and value overrides
  bypass live factories. Async transient, assisted and collection owner
  shapes remain unsupported. See the [owned-container guide](Sources/InnoDI/InnoDI.docc/OwnedContainers.md)
  for copy/admission/close contracts and nominal-type migration costs.
- `makeOwnedWithOverrides` accepts the existing `Overrides` builder through a required
  nonescaping trailing closure. Throwing override preflight finishes before any
  live construction, and cancellation is checked before the builder runs. Its
  separate name preserves existing child-override trailing closures. Preset reuse
  and explicit optional-nil overrides forward to
  the same direct factory. Owner lifetime and explicit close remain unchanged.
- Owned containers support synchronous Lazy/Provider targets and forward
  references through non-Sendable typed local cells. Existing target/effect/cycle
  checks and after-close synchronous access are preserved. Ordinary async or
  Sendable on-demand factories cannot capture those cells; MainActor consumers
  remain compiler-checked. No async wrapper or unchecked transfer is added.
- Containers with synchronous on-demand shared providers gain a generated
  `_InnoDIPrewarmProvider: Sendable` selection enum and nonthrowing
  `prewarm(.provider, ...)` method. Direct switch dispatch preserves selected
  order, caching, and isolation without a runtime registry. InnoDI 7.0
  replaces throwing key-path selections; empty calls are nonthrowing no-ops.
  Migrate simple `try prewarm(\Container.service)` calls to `prewarm(.service)`.
  Dynamic/generic `PartialKeyPath` adapters require explicit token or closure
  migration and have no automatic fallback. The compiler-owned prefixed name avoids
  capturing ordinary payload types named `PrewarmProvider`; no natural-name
  alias is emitted. Explicit token annotations use the longer nested spelling,
  and visible cases expose construction names even for less-visible getters.
  The release retains public API and supported-toolchain checks. See the
  [Provide guide](Sources/InnoDI/InnoDI.docc/Provide.md).
- Indexed macro dependency availability removes repeated full-member set
  construction while preserving declaration-order diagnostics and ownership
  edges. This is a compiler-analysis optimization, not a measured app-runtime
  or cross-library performance claim.
- `@DIContainer` and `@DIContainerRole` accept an opt-in
  `initializationOrder: ContainerInitializationOrder.dependency` policy.
  Shared providers can hard-reference later shared declarations within their
  synchronous/asynchronous construction stage. The default remains
  `ContainerInitializationOrder.declaration`; existing call sites need no
  migration. Review factory side-effect order when opting in. Lazy construction,
  effects, ownership-cycle rejection, parameter order and lifecycle rules remain
  unchanged. The named tokens follow the existing Swift 6.2 enum-macro crash
  workaround. See [the implementation plan](docs/plans/macro-first-next-major.md).

### Highlights

- `DIContainerHost` passes one stable lifecycle handle to hosted content and
  the environment. `DIContainerHostHandle` is now `Equatable`: two handles are
  equal when they operate on the same host owner, so a host redraw no longer
  looks like an environment change to views that read
  `innoDIContainerHostHandle`.

- The eager `asyncFactory:` lifetime is documented and pinned by runtime
  tests. A `.shared` asynchronous provider starts its construction task in the
  container initializer, reader cancellation and container release do not
  cancel it, and each read of a `.transient` sub-container starts the child's
  eager asynchronous work again.

- `@Provide(.shared, initialization: .onDemand, asyncFactory:)` is supported.
  The provider constructs its value on the first read through an owned task,
  concurrent readers share that construction, and cancelling a reader cancels
  only its own wait. The accessor is `get async throws` because a read can
  observe cancellation or a closed provider. A container with at least one
  such provider gains `closeAsyncProviders()`, which cancels in-flight
  construction, releases the value, including an overridden one, and makes
  later reads throw `DIAsyncScopeError.closed`. A construction that has not
  begun never starts the factory, and a value a running factory returns
  after close is discarded. The
  `provide.ondemand-async-unsupported` diagnostic is removed, and
  `container.close-async-providers-name-conflict` reserves the generated
  method name. See
  [RFC 0008](docs/rfcs/0008-async-on-demand-providers.md).

- The README states that InnoDI supports Apple platforms only, and
  `SECURITY.md` names `7.x` as the supported line under the existing policy
  that security fixes apply only to the latest stable major.

- The README installation is three steps: add the package, attach the
  validation plugin, and write a first container. Validator contract details,
  including the Xcode and Tuist limits, now live only in the Integration Guide.

- Only the English and Korean READMEs and DocC articles are maintained. The
  Japanese, Simplified Chinese, German, Spanish, and Russian translations
  are now notice pages that link their 6.0.0 versions.

- Every English DocC article, including the five tutorials, has a Korean
  mirror, and the localized documentation gate fails when an English article
  has none.

- New DocC guides, with Korean mirrors, map Factory and Swinject concepts to
  InnoDI and include compiled examples. `.spi.yml` points Swift Package Index
  at the hosted DocC documentation.

- CI step summaries list the slowest test suites for the fast PR lane and the
  coverage gate. An informational compiler canary reports whether each CI
  toolchain accepts enum-typed arguments on a multi-role attached macro, the
  shape that forced the string-backed `ContainerRole` token.

- The release candidate validator requires RFC 0008 and RFC 0009 to be
  recorded as exactly `Accepted`, in each RFC and in the RFC index, before a
  7.x release, as it requires RFC 0006 for a 6.x release.

- The fast PR lane skips the unique-binding fix-it consumer build, a
  clean-build contract that compiles SwiftSyntax from source; the exhaustive
  coverage gate still runs it, and CI Plan selects that gate for a pull
  request that changes the test. Main CI caches SwiftPM repository mirrors,
  downloaded prebuilts, and the external consumer scratch per toolchain and
  swift-syntax pin, while the Release Gate keeps cold consumer builds. Pull
  requests report the macro performance gate and trend instead of failing on
  hosted-runner variance; pushes to `main`, merge queue runs, and manual
  dispatch still enforce both. The Release Gate still enforces the pinned
  macro performance baseline but does not run the trend.

- The exhaustive CI lane runs the external consumer and strict-concurrency
  build contracts in their own job beside the coverage gate instead of inside
  it, and the Release Gate adds Xcode 26.6 to the compatibility matrix that
  runs them. CI Plan also selects that job for a pull request that changes a
  consumer fixture or contract. On `main` they took about 1,415 of the
  coverage pass's 1,460 test seconds while building fixture packages in
  separate processes. Every module stays above its coverage floor without
  them; in a local comparison the only lines they alone covered were two
  timing-dependent lock-contention branches in `InnoDIBuildSupport`.

- The public API gate folds symbol-graph extension blocks into the type they
  extend, so one baseline holds on every CI toolchain. With SwiftUI no longer
  re-exported, SwiftPM on Swift 6.4 emits blocks for `InnoDISwiftUI`'s
  extensions of `EnvironmentValues` and `View` even when asked to omit them,
  while Swift 6.3 attaches the members to the extended type. It also ignores
  the implicit `Copyable` and `Escapable` conformances that Swift 6.4 reports
  for a constrained extension's conformance, such as the one `@Observable`
  writes for `DIContainerHostOwner`. Baseline schema 11 records the members
  and their `memberOf` relationships only, and a mismatch lists each added and
  removed relationship.

- SwiftSyntax moves to exact `604.0.0`, and Xcode 27 (Swift 6.4) becomes the
  primary consumer toolchain. SwiftSyntax 604.0.0 has a matching prebuilt on
  Swift 6.4 and none on Swift 6.3.
  `Tools/cold-build-benchmark.sh --target consumer --keep-user-cache` with 100
  bindings reported `prebuilt` on Xcode 27.0 (36.3 s on a local Apple silicon
  Mac) and `source` on Xcode 26.6 (302.3 s on the hosted `macos-26` runner).
  The exact-SHA remote consumer, the representative SampleApp example, and the
  cold benchmark's primary scenario run on Xcode 27. The in-package test,
  coverage, performance, sanitizer, platform, and documentation lanes stay on
  Xcode 26.6, where the root package builds SwiftSyntax from source as before.

### Breaking or Behavior Changes

- Generated synchronous `prewarm` accepts only the container's typed provider
  selections and is nonthrowing. The `PartialKeyPath` overload is removed;
  unsupported providers now fail at compilation. `DIPrewarmError` remains
  declared for compatibility but is no longer thrown by generated prewarming.
  This is a 6.x-to-7.0 source break, including for dynamic and generic key-path
  adapters; `InnoDI-Migrate` does not rewrite these calls.

- The macOS floor is 14. `DIContainerHostOwner` is an `@Observable` class
  instead of an `ObservableObject`, so its `objectWillChange` and `$phase`
  publishers are gone, and `DIContainerHost` keeps it in `@State`. Other
  platform floors are unchanged. See
  [RFC 0009](docs/rfcs/0009-7.0-source-breaks.md).

- `InnoDISwiftUI` no longer re-exports SwiftUI. It still re-exports InnoDI.
  A file that uses SwiftUI names, including through generated
  `@SubContainer(featureRoot:)` helpers or `@DIEnvironmentBridge`, must
  import SwiftUI. `InnoDI-Migrate` adds the import. See
  [RFC 0009](docs/rfcs/0009-7.0-source-breaks.md).

- InnoDI requires SwiftSyntax exactly `604.0.0`; 6.x required `603.0.2`. Every
  package in a consumer graph must agree on that version, so a graph that also
  requires SwiftSyntax 603 no longer resolves. Xcode 27 (Swift 6.4) builds
  InnoDI's macros with the matching SwiftSyntax prebuilt; Xcode 26.x
  (Swift 6.3) and Swift 6.2 compile SwiftSyntax from source.

- Parent key paths in `@SubContainer(with:)` and on the `parent:` side of
  `@SubContainer(bindings:)` and `@SubContainerFactory(bindings:)` must be
  spelled `\Self.member`. A named root such as `\AppContainer.config` is
  rejected with `sub.noncanonical-parent-key-path` and a fix-it; InnoDI only
  ever read the member name, so the root was never checked. The rest of the
  container is still validated in the same pass. A nested component such as
  `\Self.config.baseURL`, which used to wire only its last component, is
  rejected as `sub.invalid-same-name-wiring` or `sub.invalid-bindings`. Build
  validation resolves named roots so the compiler fix-it is reported first,
  and rejects nested components. Its `bindings:` remediation examples spell
  the parent side as `\Self.member`.

- `InnoDI-Migrate --trust-module <name>` treats an imported module as
  declaring no InnoDI-named attribute or macro, and `InnoDI-Doctor` accepts
  the same option for its migration check. The
  `migrate.unqualified-ownership-ambiguous` message names the imports that
  caused it. On the InnoSample pilot, this unblocked 9 of 11 container files,
  each of which imported the application's own modules.

- `InnoDI-Migrate` reports which rule changed each file. Each report change
  gains an additive `rules` array, such as `migrate.parent-key-path` and
  `migrate.swiftui-import`, and `MIGRATE` and `MIGRATED` lines append the
  same codes. The report schema version stays 1, and reports without
  `rules` still decode.

- `InnoDI-Migrate` no longer blocks on a comment above or after
  `@Provide(.input)`, a legacy `@DIContainer(root:mainActor:)`, or a
  `@SubContainer` that receives `@DIFeatureRoot`. Those rewrites keep the
  attribute's surrounding comments. Comments inside the attribute, or on a
  `@DIComponent`, `@DIHierarchyRoot`, or `@DIFeatureRoot` attribute that the
  rewrite removes, still block with `migrate.input-argument-unsupported`,
  `migrate.container-option-comment`, or `migrate.feature-root-ambiguous`.

- `InnoDI-Migrate` no longer blocks a whole run when a current 6.0
  `@DIContainer` without legacy options carries a documentation or nearby
  comment. It previously reported `migrate.container-option-comment` for such
  files.

- `InnoDI-Migrate` rewrites a legacy `@DIContainer(mainActor: true)` that has
  no `@DIComponent` or `@DIHierarchyRoot` to
  `@DIContainerRole(role: ContainerRole.local, mainActor: true)`. 6.0 wrote
  `@DIContainerRole(mainActor: true)`, which does not compile because the
  role macro requires `role:`; the InnoSample pilot hit this in three feature
  containers. A legacy container left with only default options, such as
  `@DIContainer(root: false)`, stays `@DIContainer`. A `@DIComponent` that
  also sets `root: true` now blocks with `migrate.container-role-conflict`
  instead of losing `root: true`, because a 6.0 container has one role.

- `InnoDI-Migrate` blocks instead of reporting a file clean or writing code
  that no longer compiles when a legacy spelling sits where no rewrite
  reaches it, such as an attribute-list `#if` clause or a macro argument
  (`migrate.legacy-form-unsupported`), or when the scanned sources declare a
  name a rewrite would produce, such as `Input` or `ContainerRole`
  (`migrate.rewrite-target-ambiguous`). A nested parent key path in a file
  whose imports make `@SubContainer` ambiguous now reports
  `migrate.unqualified-ownership-ambiguous`, as a named root already did, and
  removing a marker from the end of a line leaves no trailing space.

- `InnoDI-Migrate` parses every migrated file again before writing and
  blocks the run with `migrate.output-parse-error` if a rewrite produced
  invalid Swift, instead of writing it.

- `InnoDI-Migrate` gives a legacy `@DIContainer` without arguments its
  argument list when a `@DIComponent` or `@DIHierarchyRoot` marker moves into
  it. 6.0 wrote `@DIContainerRolerole: ContainerRole.component`, which does
  not compile. A trailing comment on the container stays after the new
  argument list.

- `InnoDI-Migrate` keeps the blank line above a removed `@DIComponent`,
  `@DIHierarchyRoot`, or `@DIFeatureRoot` attribute that came first on its
  declaration. 6.0 dropped it, so the migrated declaration directly followed
  the previous import or member, as in three InnoSample pilot files. A
  rewritten `@DIContainer`, `@Provide(.input)`, or `@SubContainer` attribute
  written one argument per line keeps that layout. 6.0 joined the container
  arguments and left `)` alone on the last line, pulled the `)` of `@Input`
  onto the argument line, and appended `featureRoot:` to the line of the last
  `@SubContainer` argument.

- Generated support: an `.onDemand` `asyncFactory:` provider stores its value
  in the new public `_InnoDIAsyncSharedCell`, and `DITraceContext.disabled`
  is now a computed property built in the caller. The cell exists only for
  generated code; do not declare or reference it directly.

- The `deferred-alias.workspace-finding` warning no longer suggests moving a
  `Lazy` or `Provider` alias into the file that consumes it. InnoDI does not
  resolve such aliases in any file, and in a real build the macro-level alias
  warning never sees a file-scope alias. Spell the wrapper directly at the
  factory parameter.

- A module that calls a generated container initializer or `withOverrides`
  from another module no longer has to link InnoDI. Swift evaluates the
  trailing `_innoDITrace: .disabled` default argument in the caller, and in
  6.0 that read a stored property of InnoDI, so an Xcode test bundle that
  linked a framework containing containers, but not InnoDI, failed with an
  undefined `DITraceContext.disabled` symbol. `DITraceContext.disabled` is
  now built in the caller. The InnoSample pilot hit this in its `Layers`
  test bundle.

- A `@SubContainer` child input wired to an asynchronous parent member is
  rejected with `sub.async-parent-member`. In 6.0 the generated child
  construction failed to compile with an unrelated missing-member error, so
  no compiling source changes meaning. `@SubContainerFactory(bindings:)`
  reports the same code instead of
  `provide.with-dependency-requires-synchronous-provider`, whose remediation
  suggested an `asyncFactory:` rewrite that a factory member cannot use. A
  `with:`, `bindings:`, or `@Multibinding` key path that names an
  asynchronous member reports only InnoDI's diagnostic. 6.0 also reported
  `cannot form key path to property with 'throws' or 'async'` at that key
  path.

- A value named `InnoDI`, such as an enclosing type's `static let InnoDI`,
  that is visible from a container with a `.shared`
  `initialization: .onDemand` provider is rejected with
  `container.reserved-module-name` by build validation. The generated
  initializer constructs on-demand storage through `InnoDI.` in expression
  position, so in 6.0 such a value made generated code fail to compile. A
  type named `InnoDI` was already rejected for every container.

- Build validation no longer rejects an unqualified `Lazy<T>` or
  `Provider<T>` factory parameter with
  `provide.deferred-wrapper-qualification-required`. The plugin scans
  InnoDI's own sources along with the other dependency targets, and 6.0
  treated InnoDI's `Lazy` and `Provider` as same-module declarations, so every
  such parameter failed. Only a wrapper declared in the consumer's own module
  still requires `InnoDI.Lazy<T>` or `InnoDI.Provider<T>`. Declarations that
  share a path across the scanned targets, such as that consumer-declared
  `Lazy` or two containers with the same name in a target and its dependency,
  no longer crash validation with `Duplicate values for key`.

- The build plugin's shared-run validation cache key moves to version 11, so
  a workspace validated by an earlier build is validated once more under the
  7.0 rules, including the qualifier used by override mutation helpers. No
  action is required.

### Upgrade Actions

- Check the consumer's environment and dependency configuration before
  modifying its sources. This diagnostic command is read-only:

  ```bash
  swift run InnoDI-Doctor --root /path/to/consumer
  ```

- Replace literal key-path prewarming such as
  `try container.prewarm(\FeatureContainer.metrics)` with
  `container.prewarm(.metrics)`, and remove `try` from empty calls. Adapt
  dynamic/generic key-path consumers by hand to concrete generated tokens or
  explicit warming closures. See the [migration guide](Sources/InnoDI/InnoDI.docc/MigrationGuide.md).

- Adopt `generateOwned: true` only where explicit async lifetime control is
  needed. Use `makeOwned`/`makeOwnedWithOverrides` with explicit `close()`, or
  `withPrepared` for one prepared operation. The dependency view has a distinct
  nominal type; existing container methods, conformances and key paths do not
  transfer. Rename authored `makeOwned`/`makeOwnedWithOverrides` declarations
  when opting in, and `withPrepared` when the owned graph has async providers.
  Existing initializer call sites and non-owned graphs need no such migration.

- Existing override assignments remain valid. Prefer
  `overrides.set(\.optional, to: nil)` for an explicit optional-nil replacement;
  assigning `nil` to the slot or calling `useDefault` enables its live default.
  Pass `preset.applyValidated` to a throwing override builder when strict
  preflight of marked effects is required. Unmarked effects are not verified.

- Rewrite named-root parent key paths to `\Self.member`. `\Self.member` also
  compiles with 6.0, so this can land before the upgrade. Run the read-only
  check, review its report, then rerun the same command with `--write`:

  ```bash
  swift run InnoDI-Migrate --root /path/to/consumer --check
  swift run InnoDI-Migrate --root /path/to/consumer --report
  ```

  The same run gives every file that imports `InnoDISwiftUI` a full
  `import SwiftUI` at that import's access level, `@_exported` when that
  import is, raising an existing `import SwiftUI` when needed.

  Raise macOS deployment targets below 14 by hand, and replace
  `DIContainerHostOwner` publisher subscriptions with
  `withObservationTracking` or SwiftUI view reads.

  Nested parent key paths block the rewrite with
  `migrate.parent-key-path-unsupported`; name the intended direct member
  instead. Files that import another module may report
  `migrate.unqualified-ownership-ambiguous`, which now lists the modules
  involved. Qualify the attribute as `@InnoDI.SubContainer`, or add
  `--trust-module <name>` for each listed module that declares no
  InnoDI-named attribute or macro, typically the application's own modules.

- Move the other macro packages in the graph to SwiftSyntax `604.0.0`, or stay
  on InnoDI 6.x until they support it. Build with Xcode 27 to keep the
  prebuilt SwiftSyntax macro build; Xcode 26.x builds work but compile
  SwiftSyntax from source.

## 6.0.0

### Highlights

- 6.0 introduces explicit `@Input` and container roles, typed assisted child
  factories, injectable multibindings, graph contract gates, owned async
  preparation, on-demand services, and SwiftUI container lifecycle helpers.
  See the breaking changes and upgrade actions below before updating from 5.x.

- Release-note extraction handles long Unicode sections on macOS's system
  Bash without repeated full-string whitespace substitution. Exact content,
  missing-section, and empty-section contracts are covered by subprocess tests.

- Apple trace owners amortize OS random generation in a bounded, lazy 1 KiB
  batch while retaining random UUID v4 instance IDs. The owner lock protects
  batch refill and consumption; disabled tracing allocates no batch. The
  existing trace workloads and budgets are unchanged. See
  [profiling evidence](docs/internal/trace-performance-6.0.md).

- Runtime trace timing moves from mandatory CI/release gating to optional,
  exact-SHA manual diagnostics. Raw measurements and rejection checks remain;
  the reference budgets are not a 6.0.0 performance guarantee. Functional trace
  tests, sanitizer checks, and the separate macro-performance gate are unchanged.

- Trace sinks execute outside on-demand cell locks. Initializing state is
  installed before a start callback, and waiters recheck it after callbacks
  to avoid lost wakeups. Same-thread, same-cell reentry from any trace callback
  now diagnoses immediately; callbacks may safely resolve a different cell.

- Host phase observers may synchronously start or retry without losing the new
  generation's cancellation handle or overwriting its phase. Cleanup barriers
  are installed before notifications; replacements started from an idle or
  ready notification wait for the previous container's close hook.

- Independent macro-performance workloads now cover an assisted factory with
  8 static and 8 assisted inputs, 64-contributor multibinding, and 32-method mock
  generation. Run `Tools/measure-macro-features.sh`; CI archives all samples,
  dimensions, workload versions, compiler and SHA provenance separately.
  These v1 workloads are report-only until independently calibrated. They do
  not replace, update, or count toward the composite-v2 release/trend baseline.

- On-demand Sendable safety: unrestricted deferred cells no longer claim
  `Sendable`, even for a Sendable result, because arbitrary factory captures may
  be unsafe. Keep ordinary on-demand containers on their isolation domain;
  use eager storage or an explicitly main-actor container when appropriate.
  For nonisolated async factories, generated code now uses a separate checked
  handle requiring both a Sendable payload and an `@Sendable` factory, including
  transitive on-demand dependencies. Overrides preserve the same checks and
  still skip unused factories. Compiler-negative and runtime controls cover
  unsafe captures, payloads, regular/actor-isolated use and async dependency chains.
- Public collection metadata now uses checked `Sendable` conformance and accepts
  `AnyKeyPath & Sendable` at every construction boundary. Canonical member
  literals remain source-compatible; callers building arrays explicitly must
  preserve that intersection instead of erasing to `AnyKeyPath`. Mutable,
  non-Sendable subscript captures are compiler errors, not silently transferable
  metadata. The `@Provide(collection:)` canonical-member grammar is unchanged.
- Post-acceptance contract hardening:
  - Async waiter cancellation no longer retains completed-request IDs across
    scope resets. Caller cancellation is checked during actor-isolated
    continuation registration; late handlers only remove live waiters.
  - Public API baseline schema 9 additionally records typealias RHS identities,
    structure, actor isolation, Sendable and function effects. Compiler/consumer
    mutation tests distinguish source breaks from qualification/format changes.
    Generic RHS references use compiler-declared depth/index slots so direct
    symbol-graph emission and serialized-module extraction compare identically.
    Swift 6.2 omits function `@Sendable` from symbol graphs. The gate exports a
    compiler interface from each built module and records Sendable positions
    within alias type structure, including nested parameter/return/tuple
    functions. It never infers a missing effect from source text or the baseline.
    Nominal-scope lookup prevents same-named aliases from being conflated;
    missing or ambiguous compiler-interface declarations fail closed.
    Unknown nominal identities and ambiguous parameter metadata still fail
    closed. Tests exercise both compiler paths and distinct nested generic slots.
    This schema update changes no public declarations.
  - Release exact-revision consumers preserve preflight's annotated-tag/main
    ancestry contract after normal main progress. Untagged initial dispatches,
    rewritten history and mismatched checkouts still fail closed.
  - All seven READMEs now use the 6.0.0 package dependency and versioned
    documentation, with a source-migration link for existing 5.x consumers.

- Follow-up hardening of the c7 review candidate:
  - Validation reads and hashes source bytes before reusing any AST digest,
    including metadata-identical edits. Digest-cache version 7 invalidates old
    records; `metadata-hit` now means matching metadata **and** verified bytes.
  - Public API baseline schema 6 retains named actor attributes, isolation,
    public setter availability, mutating methods/getters and nonmutating
    setters (including subscripts). Real compiler/consumer fixtures cover
    breaking changes and formatting-only controls; no public symbols were
    added or removed by this baseline update.
  - Detached transient resolvers share typed dependency-only factory code
    instead of recursively duplicating diamond dependency paths. Each call
    still creates fresh transient values; overrides, lazy resolution and
    escaped-handle ownership remain unchanged.
  - Async preparation uses iterative traversal for deep valid/cyclic graphs,
    preserving declaration-order traversal and reverse close order.
  - Permanent async-scope close releases its stored factory captures. An
    already-running operation retains its own captures until it returns.
  - SwiftPM DAG validation emits a comment-only generated Swift input so the
    consumer compiler waits for the gate instead of racing and cancelling its
    structured diagnostics on warm builds. Clang targets retain report-only
    outputs; Xcode's multi-destination always-run gate remains unchanged.
  - Doctor verification and Graphviz use owned process groups and bounded
    in-memory output tails (16 KiB per stream; merged for Doctor). Doctor keeps
    its 300-second timeout; Graphviz now has a 30-second timeout. Group cleanup
    has a 200 ms TERM grace then KILL, and signalled exit codes use 128+signal.
    Descendants that deliberately leave the owned group are not forcibly
    discovered or terminated. This is not a sandbox for untrusted commands.
    Closed caller standard streams are normalized before spawn so child
    output remains correctly separated or merged.
  These changes do not migrate standalone products, approve a new performance
  baseline, or constitute release approval. Upgrading existing 5.x consumers
  is not a prerequisite for publishing the 6.0 library.
- SampleApp resolves its local dependency and DAG plugin using the checkout
  directory's normalized SwiftPM identity, matching the other examples.
  Renamed-checkout CI now tests and runs SampleApp as well as building the
  SwiftUI examples; no canonical `InnoDI` directory name is required.
- Accepted [RFC 0006](docs/rfcs/0006-assisted-subgraphs-and-container-roles.md)
  following explicit owner approval on 2026-09-24, after the promotion PR's
  seven-day cooldown. This freezes the 6.0 assisted-factory, `@Input`, explicit
  container-role and multibinding syntax, including the documented replacements
  for 5.x declarations. It records design acceptance, not a GitHub PR review,
  merge, tag or release approval. Publication is established by the exact-SHA
  Release Gate and immutable GitHub Release, not by RFC acceptance.
- Re-audited all 46 excellence requirements and 25 follow-up findings against
  code candidate `6332864ea83743fd5fec99c95b98a91b1b06ae8b`. A clean Swift 6.4
  strict coverage run passed 355 tests in 37 suites with package line coverage
  90.28% and `InnoDIMacros` 90.75% (floor 90.70%). Public API, graph schema v6,
  DocC, localized README, link, validation-escape-hatch, fatal-trap, alias and
  runtime trace performance contracts also passed. The synchronized exact
  branch HEAD is rechecked by the release-validation matrix and consumers.
  These are historical candidate measurements, not the final release proof.
- Hardened the 6.x release-candidate validator so publication fails closed
  unless RFC 0006 has exactly one `Accepted` status in both its authoritative
  document and the RFC index. Pending, missing, duplicate, and inconsistent
  records are covered by executable release-contract tests.
- **6.0 breaking ownership correction (R02):** `Lazy<T>` and `Provider<T>`
  no longer exempt dependency cycles. Local cycles are compile errors even
  with `validateDAG: false`; global DAG checks also include deferred edges.
  Migrate mutual references by extracting shared state or restructuring the
  graph. Acyclic forward references, transient re-entry, and escaped handle
  lifetime remain supported. No explicit scope-close API is introduced.
  The earlier candidate measurements immediately above predate this correction;
  see [final hardening](docs/plans/6.0.0-final-hardening.md).
- Migration publication and rollback now use a preserving atomic exchange
  (R01/R09), never an unconditional overwriting rename. Every displaced entry
  remains at a reported recovery path, including after success, so late writes
  through open editor descriptors are retained. A conflict exits nonzero and
  requires review of source and recovery paths; no unsafe restore is attempted.
  POSIX source modes are restored independently of umask. Doctor schema v3 adds
  `recoveryPaths`; migration's read-only report remains schema v1.
- `DIContainerHostOwner.close()` releases stored factory/close captures before
  suspension, without clearing a reentrant new generation's callbacks (R03).
- Subgraph retry now reserves library-owned scopes before checking states and
  commits all affected generations before release (R04/R05). Selected custom
  `DIAsyncPreparing` providers fail with `nonTransactionalProvider` before any
  mutation; prepare/close support remains. `DIAsyncScope` status/retry/reset/close
  are explicitly asynchronous, including calls made from actor-isolated code.
  Concrete, existential, and generic reset calls now share the same semantics.
- Added graph explainability commands: `--why` traces a shortest root path,
  `--dependents` reports reverse impact, `--unused` finds containers outside
  every rooted graph, and `--diff` compares two schema-v6 JSON artifacts.
  `--diff ... --check-contract` turns that comparison into a CI gate: unchanged
  contracts exit 0 and any scope, node, or edge drift, including assisted input,
  assisted-factory ownership, or ordered contribution changes, exits 5 while
  preserving the human-readable diff. Schema v6 treats canonical factory
  parameter wiring and fixed/assisted child binding pairs as contract. It
  additionally records explicit collection kind, keys, order, contributor IDs,
  and contributor lifetimes. It rejects earlier schemas, missing binding
  metadata, and malformed collection contracts rather than treating them as
  unchanged. Regenerate older baselines before
  comparing them with this candidate. Query selectors now check container and
  provider namespaces together. Cross-namespace collisions list both candidate
  sets and require `container:` or `provider:`; exact graph IDs remain stable,
  and provider dependents follow canonical binding IDs rather than parameter
  labels. Fixed-child and assisted-factory queries also follow canonical parent
  input bindings per mount. JSON validation rejects dangling/foreign references,
  invalid ownership, and incomplete ordinary child input coverage before diffing,
  including identical invalid inputs.
- Connected generated providers to opt-in runtime tracing. Container,
  component, override, on-demand, transient, and async paths now carry the
  canonical schema-v6 provider identity, container owner, and generation;
  start/terminal, override, cache-hit, and wait relationships are emitted
  automatically. The disabled default still avoids UUID/event/buffer
  allocation, events remain metadata-only, and opaque work started inside a
  service is deliberately outside the trace boundary.
- Completed generated-mock stub preflight across properties, ordinary returns,
  untyped and typed throwing functions, and generic handlers. Setup state is
  independent from optional storage, so an explicitly stubbed `nil` is not
  reported as missing. Unnamed parameters now receive legal body identifiers;
  unsupported generic typed throws and static properties fail at the source
  attribute without emitting a partial conformance.
- Added generation-aware reset to actual generated mocks. `.calls` atomically
  closes and returns the current call-history snapshot while preserving stubs;
  `.all` also returns every stub to its missing state. `Sendable` mocks use one
  shared critical region, and `@MainActor` mocks use actor serialization, so a
  racing call belongs to exactly one generation.
- Added `InnoDI-Migrate --report` for deterministic schema-v1 JSON inventories
  before migration writes. Reports expose paths, stable codes, counts, status,
  and diagnostics without including original or migrated source bodies.
- Removed the superseded underscored assisted-factory SPI after the public
  `@Input(.assisted)`, `@AssistedFactory`, and `@SubContainerFactory` surface
  replaced its same-target, cross-module, runtime-isolation, and override
  evidence. The SPI was never covered by SemVer and no recorded pilot remains
  pinned to it.
- The public assisted-factory bridge now preserves `@MainActor` on its
  initializer, call, and override-application closure. A same-target Swift 6
  strict-concurrency fixture guards the exact Xcode consumer shape that would
  otherwise reject override forwarding as a non-Sendable actor crossing.
- Added public `@Multibinding` for one injectable deterministic ordered
  collection from explicit local synchronous providers with the same written
  type. Macro, serialized validation, graph-v6, and strict external-consumer
  tests cover invalid contributors, injection, shared/transient lifetime
  behavior, contributor order, and overrides. The superseded underscored SPI
  has been removed after public consumer migration.
- Verified the public RFC 0006 runtime and SwiftUI host pilot in InnoSample
  commit `ec88716` against validated InnoDI code candidate
  `f1a3eaccf19bfc43164de3621c9197c731d92342`. The People route passes the
  consumer's full Xcode 27 gate, proves per-child shared-state isolation plus
  overrides, and replaces its manual state wrapper with `DIContainerHost`.
- Added two more committed consumer pilots against that code candidate. BlPia
  `c12560d` passes Doctor over 160 Swift files, an unchanged second migration
  pass, DAG validation, 10 test schemes, and a generic iOS/watch build; the
  strict hierarchy gate also corrected seven manually provided containers from
  `component` to `local` ownership. Lynceus `3edb77b` passes Doctor over 81
  Swift files, an unchanged second pass, a real
  two-container full-root DAG, 41 tests, and its macOS build. Mulbyul was tested
  without source changes and is deliberately not counted as a committed pilot.
- Refreshed the consumer boundary for the T42 candidate in isolated clones.
  InnoSample passes exact resolution, DAG, Remote tests, leaf/root features and
  generic iOS/watch builds. BlPia passes layer/feature/app tests and iOS build
  after explicitly linking trace runtime support into static test bundles.
  Lynceus passes format, Tuist sync, macOS build and all tests; Doctor correctly
  marks its helper-based Tuist target mapping analysis-incomplete instead of
  healthy. Mulbyul committed HEAD `092ff951` remains test-only: its isolated
  `Layers` build reaches the expected legacy `@Provide(.input)` source break,
  while read-only Doctor reports 481 files, one proposal and 11 errors without
  applying a change. The original Mulbyul and mixed BlPia checkouts are
  preserved.
- Hardened migration and workspace analysis from real-consumer evidence:
  ambiguous unqualified 6.0 vocabulary now fails closed (`dc34d14`), Doctor
  recognizes direct Tuist package workspaces (`ac1124b`), and skipped hidden
  files no longer suppress following source siblings during full-root graph
  discovery (`28a95a5`).
- Added isolated Thread Sanitizer and Address Sanitizer suites to both the main
  validation workflow and the SHA-bound release gate. They run every applicable
  in-process strict-concurrency test from separate scratch paths so sanitizer
  state cannot be reused across lanes; separately spawned fresh-consumer builds
  remain covered by the exhaustive and compatibility jobs.
- Hardened Xcode 27 / Swift 6.4 release preparation: external-consumer
  diagnostics now preserve exact toolchain-specific compiler output, while the
  public API guard tracks only source-authored product declarations instead of
  SDK symbols re-exported by toolchain-specific SwiftUI symbol graphs. The
  schema-v4 API baseline also preserves a per-parameter default-presence vector:
  removing a default now fails even when the symbol identity does not change.
  Declaration formatting and default-expression values are not API identity;
  executable compiler/consumer fixtures verify the omitted-argument contract.
  Macro defaults are recovered even when older compiler symbol graphs omit
  `functionSignature`; missing metadata is not silently treated as no defaults.
  The
  coverage collector now accepts both the combined package test bundle used by
  earlier toolchains and Swift 6.4's per-target test bundles, including public
  executable entry points without lowering any checked-in floor.
- The 6.0 vocabulary migrator and examples now emit a required `role:` label
  with a named, string-backed `ContainerRole` token and the established
  `mainActor: true` option. This avoids a Swift 6.2.3 compiler signal 11 while
  matching a public enum argument in the multi-role attached
  `@DIContainerRole` expansion, without dropping Xcode 26.2 compatibility from
  the release gate. Arbitrary strings fail with a stable InnoDI diagnostic.
- Added owned on-demand and async preparation scopes, a SwiftUI container host,
  concurrency-safe public testing support, explicit cross-module ordered/keyed
  provider collections, schema-v6 provider contract queries, metadata-only
  bounded runtime tracing, and a read-only-first `InnoDI-Doctor` workflow for
  the 6.0 candidate.
- Added `@Provide(collection:)` closed metadata for factory-built ordered,
  keyed, value, and provider collections. Key identity, order, canonical
  contributor, and declared contributor lifetime are contractual across graph
  artifacts; explicit empty is valid, duplicates fail, and no factory-body or
  module discovery is performed.
- Async preparation now rejects already-cancelled waiters before factory start,
  reports request and owned-operation cancellation separately from failure,
  and retries a failed selected child plus its downstream in fresh generations
  while preserving ready explicit parent dependencies.
- Generated override fallbacks now parenthesize precedence-sensitive raw factory ASTs, full-source
  validation rejects out-of-order child `bindings:` at the first mismatching
  key path, and async overrides no longer resolve dependencies used only by a
  bypassed live factory.
- Feature-root helpers now include an identity-taking `DIContainerHost`
  overload, hosted content receives an explicit lifecycle handle through the
  SwiftUI environment, and `#PreviewWithContainer` constructs lazily through
  the same generation owner. Existing direct and manual host APIs remain.
- Added explicit `@Provide(effect: .sideEffect)` metadata and generated
  `Overrides` completeness reporting. Test and preview targets can use
  `InnoDITesting` strict preflight to reject missing effect overrides before a
  live factory runs; recording mode returns the same deterministic report.
  Unmarked opaque factories remain unclassified, and production construction
  does not enable this opt-in policy globally.

### Breaking and Behavior Changes

- **New 6.0 vocabulary:** replace `@Provide(.input)` with `@Input`. Replace
  `@DIComponent`, `@DIHierarchyRoot`, and the former `@DIContainer(root:mainActor:)`
  options with `@DIContainerRole(role: ContainerRole.component)` for mountable
  features, `ContainerRole.root` for roots, or `ContainerRole.local` for local
  isolation. Add `mainActor: true` to the role macro when needed. Each
  declaration uses one container macro; ordinary containers continue to use
  `@DIContainer`.
- **Deferred ownership:** `Lazy` and `Provider` no longer make dependency cycles
  valid. Local cycles are rejected even with `validateDAG: false`, and the
  global DAG includes deferred edges. Ordinary on-demand storage is not
  `Sendable`; nonisolated async dependency handles require a Sendable payload
  and an `@Sendable` factory. Keep non-Sendable state in its isolation domain.
- **Collection metadata:** explicitly assembled key-path arrays must preserve
  `AnyKeyPath & Sendable`. The old assisted-factory and multibinding SPI is
  removed; use `@Input(.assisted)`, `@AssistedFactory`, `@SubContainerFactory`,
  and `@Multibinding`.
- **Graph and tooling contracts:** graph JSON is schema v6 and older baselines
  are rejected. Doctor schema v3 adds migration recovery paths; its read-only
  migration inventory remains schema v1. Ambiguous graph selectors require
  `container:` or `provider:`. A contract diff exits 5 on semantic drift.
- **Owned async lifecycle:** `DIAsyncScope` status, retry, reset, and close are
  explicitly async. Transactional subgraph retry rejects selected custom
  `DIAsyncPreparing` implementations before mutation; prepare and close remain
  supported. Applications own shutdown and should await close hooks.
- **Migration safety:** applying or rolling back a migration preserves each
  displaced entry at a reported recovery path, even after success. Conflicts
  exit nonzero instead of overwriting late editor changes. Review recovery
  paths before removing them.
- **Tracing and mocks:** generated initializers and override operations add a
  defaulted `_innoDITrace:` parameter. Trace decoders must accept owner,
  generation, origin, related identities, and wait events. Same-cell synchronous
  trace callback reentry is diagnosed. `@GenerateMock` remains experimental;
  6.0 does not make its generated helper layout a stable API.

### Upgrade Actions

1. Read the [5.x to 6.0 migration guide](Sources/InnoDI/InnoDI.docc/MigrationGuide.md#5x--60-vocabulary)
   and the accepted [RFC 0006](docs/rfcs/0006-assisted-subgraphs-and-container-roles.md)
   before changing the package requirement to `from: "6.0.0"`.
2. From an InnoDI 6.0 checkout, run these read-only checks first, replacing
   `/path/to/consumer` with the consumer's package or source-tree root:

   ```sh
   swift run InnoDI-Doctor --root /path/to/consumer
   swift run InnoDI-Migrate --root /path/to/consumer --check
   swift run InnoDI-Migrate --root /path/to/consumer --report
   ```

   `--check` exits 1 when migration is required; inspect the report rather than
   treating that result as a tool crash. Review the proposed vocabulary changes,
   commit or back up consumer work, then replace `--check` with `--write` only
   when ready to apply them. Resolve dynamic/conflicting sites manually and
   inspect any reported recovery paths.
3. Replace cyclic deferred wiring, removed SPI, and erased collection key paths.
   Rebuild actual consumers under complete strict concurrency with warnings as
   errors; validate factory captures as well as their result types.
4. Regenerate both graph baselines with the same 6.0 tools before enabling
   `--diff ... --check-contract`. Update JSON readers and trace event decoders
   for the schema and metadata changes above.
5. Exercise async cancellation/retry/close, on-demand overrides, and SwiftUI
   host replacement in each adopting application. Existing products may remain
   pinned to 5.x; publishing the library does not migrate them automatically.

## 5.1.0

### Highlights

- Added native Xcode build-tool plugin support to
  `InnoDIDAGValidationPlugin`, allowing native Xcode and Tuist-generated
  targets to run the same build-time coordinator used by SwiftPM consumers.
- Added a Tuist workspace fallback that discovers the workspace root and
  validates all production Swift sources, preserving cross-project container
  references in the source DAG.
- Extended workspace-analysis manifest validation and module-graph diagnostics
  to accept the additive `xcode` build-system identity namespace.

### Breaking and Behavior Changes

- Xcode validation commands intentionally declare no output files because
  multi-destination variants can share one plugin work directory. Xcode may
  therefore schedule the validation command during every build.
- The Xcode plugin API does not expose Tuist's complete cross-project target
  dependency topology. The Tuist fallback validates the full source DAG and
  declaration contracts, but module-edge hierarchy rules that depend on the
  exact target graph still require a topology-aware SwiftPM or CI check.

### Upgrade Actions

- Native Xcode and Tuist consumers should attach
  `InnoDIDAGValidationPlugin` to every target that declares an InnoDI container
  or standalone `@DIEnvironmentBridge`.
- Keep a topology-aware hierarchy check in SwiftPM or CI when cross-module
  `@DIComponent` / `@DIHierarchyRoot` relationships are a release gate.

## 5.0.0

### Highlights

- Accepted [RFC 0005](docs/rfcs/0005-5.0-contract-hardening.md), making
  public-contract correctness and external consumer compilation the 5.0
  release blockers.
- Declared `main` as the 5.0 development line while keeping 4.3.0 as the
  latest stable installation version.
- Added reusable external SwiftPM compile-pass and compile-fail fixtures, and
  enabled the strict macro test workflow for pushes to `main`.
- Restored public `@DIComponent` expansion across Swift module boundaries by
  exporting its generated associated-type witnesses.
- Added the public `InnoDI-DependencyGraph` executable product and stabilized
  graph JSON schema v2 around module-qualified node identities, explicit
  target scope, and explicit root-pruning metadata.
- Added a tracked-Markdown local-link gate so moved or removed documentation
  targets fail pull-request and release validation before DocC publication.
- Pinned every external GitHub Action to a full commit SHA, disabled persisted
  checkout credentials outside the dedicated performance-history writer, and
  scoped Pages write/identity permissions to the deploy job.
- Removed the unpublished `InnoDIValidationTools` placeholder package. It was
  not a usable product and did not reduce the macro-only consumer build floor;
  RFC 0005 keeps prebuilt validator publication out of the 5.0 contract.
- Updated the exact swift-syntax pin to `603.0.2`. Apple Swift 6.3.3 in Xcode
  26.6 provides a matching MacroSupport prebuilt for this patch, while Swift
  6.3.2 in Xcode 26.5 remains compatible through a SwiftSyntax source build.
  The prior `603.0.1` pin fell back to source on both toolchains.

### Breaking and Behavior Changes

- **Validation cache digests changed:** the stable hasher behind AST digests,
  raw content hashes, and shared-run cache keys now mixes 8-byte blocks
  instead of single bytes while preserving one digest for a byte sequence
  regardless of `combine` call boundaries. All digests change, so the AST
  digest manifest version moved to `6` and the shared-run cache key prefix to
  `shared-run-v9`. The first build after upgrading revalidates once and
  repopulates both caches; no action is required.
- **`InnoDI-DependencyGraph` exit-code change:** a workspace that contains no
  `@DIContainer` now exits with code `4` instead of `1`, so scripted callers
  can distinguish an empty-but-healthy project from a genuine failure. Exit
  codes `0` (success), `1` (failure), `2` (I/O error), and `3` (DAG validation
  failure) are unchanged.
- **Build dependency compatibility change:** InnoDI now resolves swift-syntax
  exactly at `603.0.2` so Swift 6.3.3/Xcode 26.6 consumers can use the
  toolchain-provided MacroSupport prebuilt without giving up SwiftSyntax 603
  syntax support. Swift 6.3.2/Xcode 26.5 remains supported but compiles
  SwiftSyntax from source on a cold build. A consumer that directly pins
  swift-syntax to `603.0.1` must remove that unnecessary direct dependency or
  align it to `603.0.2` before adopting InnoDI 5.0.
- **Intentional breaking change:** `@DIContainer` and `@DIComponent` now accept only effectively non-generic
  `struct` declarations at file scope or inside non-generic nominal
  declarations. Direct non-struct or generic declarations, declarations in an
  enclosing generic nominal context, declarations nested inside extensions,
  declarations in executable scopes, and explicitly `private` containers are
  rejected by stable InnoDI macro diagnostics or the full-source build/CLI
  preflight. Use `fileprivate` for file-local mounting, or nest a default-access
  container inside a private namespace. Current Swift toolchains
  require the full-source layer for types inside computed-property bodies and
  can add compiler-owned or companion-macro diagnostics without that preflight
  when a local container is stacked with an attached-extension macro such as
  `@DIComponent`.
- **Contract-restoring behavior correction:** The shared build-validation
  cache salt is now v7 so a workspace cannot reuse a green result produced
  before target-topology signatures and the target-scoped full-source
  generated-qualifier preflight existed.
- **Contract-restoring behavior correction:** Generated module-qualifier
  preflight now validates only support qualifiers actually emitted by locally
  viable managed members. A valid async `@Provide` peer keeps its `Swift` and
  `_Concurrency` checks even when an invalid container-owned sibling suppresses
  member-body generation; `mainActor: true` still retains its explicit `Swift`
  requirement.
- **Intentional breaking change:** Targets that declare an InnoDI container or
  a standalone `@DIEnvironmentBridge` must attach
  `InnoDIDAGValidationPlugin`. Its target-scoped full-source pass extends
  generated module-qualifier diagnostics to visible sibling-file, enclosing,
  matching-extension, and imported dependency declarations. It also rejects
  `@DIEnvironmentBridge` attached directly to an extension, nested in an
  extension, or declared inside executable code. Move bridge targets to file
  or nominal scope and rename `InnoDI`, `Swift`, `_Concurrency`, `SwiftUI`, or
  `InnoDISwiftUI` shadows according to the diagnostic.
- **Contract-restoring behavior correction:** Root-path graph rendering now
  fails when any discovered Swift source cannot be read or decoded. It no
  longer warns and renders a partial graph that could omit a validation site.
- **Intentional breaking change:** Public `@Provide` now accepts only a direct, plain, stored instance `var` in
  the same supported `@DIContainer` struct. `let`, computed or observed
  properties, `lazy`, `weak`, `unowned`, `static`/`class`, standalone or
  indirectly nested declarations, property wrappers, conditional/unknown
  attributes, setter access controls, every source-written property-level
  global-actor attribute (including `@MainActor`), and manual attachment of the
  internal `_InnoDIProvideAccessor` macro are rejected. Request actor isolation
  with `@DIContainer(mainActor: true)`; isolation attributes InnoDI generates
  on provider declarations and accessors are internal compiler support. A
  complete provider member inside `#if` receives the dedicated
  `provide.conditional-declaration-unsupported` diagnostic.
- **Intentional breaking change:** A property accepts exactly one `@Provide`; duplicate attributes are rejected
  with `provide.duplicate-attribute`. Opaque `some Protocol` provider types are
  rejected with `provide.opaque-type-unsupported` and must become
  `any Protocol`. Implicitly unwrapped `T!` provider types are rejected with
  `provide.iuo-type-unsupported` and must become explicit `T` or `T?`.
- **Intentional breaking change:** `.shared` and `.transient` providers now require exactly one construction
  source from `factory:`, `asyncFactory:`, `Type.self`, or a property
  initializer. `.input` providers reject all four sources and `with:`.
- **Intentional breaking change:** The public `@Provide` signature no longer accepts `concrete:`. The declared
  property type is the single source of truth for storage and override shape:
  a concrete nominal type produces concrete storage, while `any Protocol`
  produces existential storage. No replacement positional token or inference
  flag is added.
- **Contract-restoring behavior correction:** `.input` initializer parameters remain eager `T` values, preserving normal
  `try` / `await` argument evaluation. Direct non-optional function types are
  detected and emitted as escaping parameters automatically. A non-optional
  function type hidden behind a typealias uses the literal opt-in
  `@Provide(.input, escaping: true)`. Other scopes and obvious
  nonfunction/optional-function shapes receive stable diagnostics; Swift may
  diagnose a conservatively accepted alias that does not resolve to a
  non-optional function.
- **Intentional breaking change:** Sibling DI edges now have a closed syntax: named parameters on the root
  `factory:`/`asyncFactory:` closure literal, or `Type.self` plus a literal
  `with:` array containing only canonical direct-member key paths spelled
  exactly `\Self.member`, such as `[\Self.config]`; `[]` is also valid. Named
  container, module-qualified, and typealias roots are rejected, as are nested
  components, optional chaining, subscripts, and computed elements. `with:` is
  valid only with `Type.self` and can target synchronous providers only.
  Non-closure factories and property initializers are opaque zero-edge sources
  and may not read sibling container members.
- **Contract-restoring behavior correction:** Factory effects are explicit and checked on every explicit sibling edge.
  `validateDAG: false` does not suppress async/throwing compatibility errors.
- **Intentional breaking change:** The deprecated `@DIFeatureRoot` compatibility macro is removed. Declare
  SwiftUI roots through `@SubContainer(featureRoot:)` or `featureRoots:`.
- **Contract-restoring behavior correction:** Every `@DIContainer`, including a container with no managed members, now
  synthesizes the complete `Overrides` and trailing-override initializer ABI
  required for `@SubContainer` mounting. A user-declared nested `Overrides`
  type is now a terminal `container.overrides-name-conflict` error instead of
  suppressing only part of that ABI. Valid containers expose the reserved
  compiler-support alias `_InnoDIMountOverrides = Overrides`; generated parent
  mounting code uses it so an invalid child cannot bind to a user-collidable
  `Overrides` declaration. Consumers must not declare or reference the alias.
- **Intentional breaking change:** Every stored instance member in a container must now be managed by
  `@Provide` or `@SubContainer`; computed and type properties remain supported.
  Unmanaged stored state receives `container.unmanaged-stored-property` before
  the generated initializer could remove or conflict with a memberwise init.
- **Contract-restoring behavior correction:** With `validateDAG: false`, unresolved `Lazy<T>` and `Provider<T>` factory
  parameters now receive the same typed runtime-trap fallback as unresolved
  hard dependencies. This preserves the explicit opt-out without leaking an
  internal code-generation invariant or partial child storage.
- **Contract-restoring behavior correction:** `mainActor: true` now covers the whole generated surface: dependency
  accessors, every generated initializer, `Overrides`, the `applyOverrides`
  function types used by convenience initializers, `withOverrides`, child
  overrides, and component mounting, all four `withOverrides` operation
  closures, and feature-root helpers generated by `@SubContainer`.
- **Contract-restoring behavior correction:** For containers without `mainActor: true`, generated `async` and
  `async throws` `withOverrides` methods and their operation closure types are
  `nonisolated(nonsending)`. They retain the caller's actor executor, so
  arbitrary non-`Sendable` containers and closures do not cross isolation.
  Synchronous overloads are unchanged; main-actor overloads remain
  `@MainActor`.
- **Intentional breaking change:** Main-actor components now conform to the dedicated
  `_InnoDIMainActorComponentMountable` protocol; ordinary components continue
  to use `_InnoDIComponentMountable`. This split preserves the actor type on
  generic mounting override closures.
- **Intentional breaking change:** Graph JSON output is schema v2. JSON render
  mode requires a target-scoped `--analysis-manifest` plus an explicit
  `--root-pruning all|roots`; the legacy `--root` input remains available for
  text rendering and DAG validation but cannot emit schema v2 JSON. Node IDs
  are module-qualified, and the document records selected target and pruning
  scope.

### Upgrade Actions

- Remove a direct consumer dependency on swift-syntax when it exists only to
  constrain InnoDI transitively. If the consumer implements its own macros,
  align that package graph to swift-syntax `603.0.2` before resolving 5.0.
- Run the migration tool from the consumer package or workspace root, then
  review the diff and confirm a clean final check:
  ```sh
  swift run InnoDI-Migrate --root . --check
  swift run InnoDI-Migrate --root . --write
  swift run InnoDI-Migrate --root . --check
  ```
  It removes supported `concrete:` arguments and migrates supported deprecated
  feature-root declarations atomically. Resolve any reported ambiguous site
  manually before rerunning `--write`; the tool leaves the workspace unchanged
  when it cannot prove a safe migration.
- Delete any remaining `concrete:` argument and express the intended storage
  shape with the declared property type. Use a concrete nominal type for
  concrete storage or `any Protocol` for existential storage and overrides.
- Before adopting 5.0, move unsupported containers and components to file scope
  or a non-generic nominal `struct`; inject runtime or type-specific state
  through `@Provide(.input)` or protocol dependencies. Replace an explicit
  `private` container with `fileprivate` for same-file mounting, or nest a
  default-access container inside a private namespace.
- Move each `@Provide` onto a direct, plain, stored instance `var` in its
  container. Remove accessor/observer blocks, unsupported storage modifiers,
  property wrappers, conditional/unknown attributes, setter access controls,
  and every source-written property-level actor attribute, including
  `@MainActor`. Request isolation with `@DIContainer(mainActor: true)` and never
  attach `_InnoDIProvideAccessor` directly. Isolation attributes InnoDI
  generates on provider declarations and accessors are internal compiler
  support. Move complete provider members out of `#if` and branch inside their
  factories or injected implementations.
- Keep exactly one `@Provide` per property. Replace `some Protocol` with
  `any Protocol`, and replace `T!` with explicit `T` or `T?`. Deliberately
  forging the compiler-support accessor together with another property wrapper
  can also produce Swift structural diagnostics alongside InnoDI's misuse
  diagnostic.
- Keep `.input` call sites eager. `try` and `await` remain ordinary initializer
  argument evaluation. Direct non-optional function types need no annotation;
  add literal `escaping: true` only when such a type is hidden behind a
  typealias. Remove the option from other scopes and optional/nonfunction
  shapes, and expect Swift to diagnose an alias that is not actually a
  non-optional function.
- Give every `.shared`/`.transient` provider exactly one construction source:
  `factory:`, `asyncFactory:`, `Type.self`, or a property initializer. Remove
  all four and `with:` from `.input` providers.
- Rewrite sibling-dependent non-closure factories and property initializers as
  root closure literals whose named parameters match the sibling members. Use
  `Type.self` with a literal canonical `with:` array such as `[\Self.config]`
  (or `[]`) for synchronous autowiring. Named container, module-qualified, and
  typealias roots, nested components, optional chaining, subscripts, and
  computed elements are invalid. Use a qualified global/static construction
  symbol when the source intentionally has no DI edge. Do not target an async
  provider from `with:`.
- Spell consumer effects explicitly with `asyncFactory:` and, when required,
  an `async throws` closure. Audit containers using `validateDAG: false` because
  effect validation still applies there.
- Replace every remaining `@DIFeatureRoot` with
  `@SubContainer(featureRoot:)` or `featureRoots:` before adopting 5.0.
- Attach `InnoDIDAGValidationPlugin` to every target that declares a container
  or standalone `@DIEnvironmentBridge`. Rename generated-qualifier shadows
  reported from sibling files, enclosing members, matching extensions, or
  visible dependency targets. Move direct-extension, extension-nested, and
  local bridge targets to file or nominal scope. Ensure every Swift source
  below a legacy `--root` graph input is readable UTF-8 because partial graph
  rendering is no longer accepted.
- Invoke the public graph command with `swift run InnoDI-DependencyGraph`.
  Update JSON consumers to decode schema v2, provide a target-scoped
  `--analysis-manifest`, and choose `--root-pruning all` or `roots`
  explicitly. Do not request JSON with the legacy `--root` input.
- Move dependency conformers plus construction and use of non-`Sendable`
  generated values for `mainActor: true` components onto `@MainActor`. From an
  off-actor caller, construct and consume those values inside `MainActor.run`;
  use direct `await` only when the isolated operation returns a `Sendable`
  result.
- For a container without `mainActor: true`, keep asynchronous `withOverrides`
  work on the caller's isolation. Its generated async methods and operation
  closure types are `nonisolated(nonsending)`; do not add `Sendable` merely to
  move container or closure values across an actor boundary. Sync overloads
  remain unchanged.
- Update generic component-mounting helpers with a separate
  `@MainActor` `_InnoDIMainActorComponentMountable` overload whose override
  parameter is an `@MainActor` function type. Helpers constrained only to
  `_InnoDIComponentMountable` no longer accept main-actor components.
- Keep consumer package requirements on 4.3.0 during development. Only the
  final, fully validated release-candidate commit updates the repository's
  installation snippets to 5.0.0; the SHA-bound workflow must be dispatched
  immediately so it can create and verify that tag.

## 4.3.0

### Highlights

- **Feature-root helper generation is now integrated into `@SubContainer`.**
  New code should declare SwiftUI roots with `featureRoot:` for a single root
  or `featureRoots: [FeatureRoot(...)]` for multiple/default+aliased roots.
- `DIContainerMacro` now generates `<propertyName>RootView()` and
  `<alias>RootView()` helpers from sub-container metadata, avoiding stacked
  peer-macro expansion between `@SubContainer` and `@DIFeatureRoot`.
- `InnoDISwiftUI` no longer depends directly on `InnoDIMacros`; it continues
  to provide the SwiftUI facade API through its dependency on `InnoDI`.

### Breaking or Behavior Changes

- `@SubContainer` gained additive `featureRoot:` and `featureRoots:`
  parameters.
- `@DIFeatureRoot` remains available but is deprecated with the migration
  message: `Use @SubContainer(..., featureRoot:) or featureRoots: instead.`
- Feature-root alias, duplicate-default, and helper-name conflict diagnostics
  now also apply to the new `@SubContainer` feature-root metadata.

### Upgrade Actions

- Replace stacked feature-root declarations:
  `@SubContainer(...) @DIFeatureRoot(Root.self)` with
  `@SubContainer(..., featureRoot: Root.self)`.
- For multiple roots, replace repeated `@DIFeatureRoot` attributes with
  `featureRoots: [FeatureRoot(DefaultRoot.self), FeatureRoot(Shell.self, as: "shell")]`.
- Consumers that previously had duplicate `InnoDIMacros` copy phases through
  `InnoDI + InnoDISwiftUI` should update to `4.3.0` and depend on the
  `InnoDISwiftUI` product at SwiftUI root targets.

## 4.2.2

### Highlights

- **Tuist external-consumer compatibility for the package manifest.**
  The package no longer emits package-wide `SwiftSetting` entries from
  `Package.swift`. Current SwiftPM still accepts those settings, but Tuist's
  external package conversion can fail while decoding the Swift 6.3 manifest
  JSON when InnoDI is linked as an external dependency.
- `InnoDIBuildSupport` now declares its source path explicitly so Tuist does
  not mis-resolve the build-support target while constructing external package
  projects.
- Strict-concurrency validation remains enforced by the existing CI and release
  commands (`-strict-concurrency=complete -warnings-as-errors`) instead of
  being imposed through consumer-facing manifest settings.

### Breaking or Behavior Changes

- No runtime, macro, plugin, or public API behavior changes.

### Upgrade Actions

- Tuist-based consumers that could not generate projects with `4.2.1` should
  update to `4.2.2`.

## 4.2.1

### Highlights

- **swift-syntax pinned to `exact: "603.0.1"`.** The package dependency on
  `swiftlang/swift-syntax` is bumped from `from: "602.0.0"` (the prior
  next-major range) to `exact: "603.0.1"`. swift-syntax 603 tracks the
  Swift 6.3 toolchain that the project's CI matrix and macro-performance
  baseline already exercise; pinning explicitly removes the resolver
  ambiguity that surfaced during the 4.2.0 publish window when downstream
  consumers and the local resolver could land on different 602.x patch
  versions.
- **Maintainer-operations note for multi-account `gh auth`.** RELEASING.md
  now documents the `git` credential-helper / `gh auth switch` skew that
  surfaced during the 4.2.0 publish, so future releases of this package
  do not re-discover it.
- No user-facing API, runtime, or build-plugin behavior changes. The
  swift-syntax bump is a build-time dependency and does not alter the
  generated container surface.

### Breaking or Behavior Changes

- The package now pins swift-syntax exactly to `603.0.1`. Consumers whose
  own `Package.swift` declares an incompatible swift-syntax range (for
  example pinning to 602.x) will see an SPM resolver failure and must
  align their range with `603.x` or remove the constraint.

### Upgrade Actions

- If your `Package.swift` directly depends on `swiftlang/swift-syntax`
  with a 602.x constraint, update it to allow `603.x` (or remove the
  direct dependency if it was only there for InnoDI's transitive resolve).
- No source-code changes are required in your container or `@Provide`
  declarations.

### Internal Notes (Maintainer Operations)

- **Multi-account `gh` setups: `gh auth switch` does not, by itself, change
  which account `git push` uses.** When two GitHub accounts are configured
  (`gh auth status` shows both), the gh CLI's active account is independent
  from git's credential helper chain. On macOS, `osxkeychain` is consulted
  first and may return a token for the wrong account, producing a
  `403 Permission denied to <wrong-account>` even though `gh auth switch`
  reports the correct active account.
- **Permanent fix.** Run `gh auth setup-git` once on the maintainer's
  machine. That registers `!gh auth git-credential` as a credential helper
  alongside `osxkeychain`, so subsequent `gh auth switch -u <account>`
  calls deterministically change which account `git push` uses.
- **One-shot bypass without setup-git.** When pushing a single ref under a
  specific account without modifying the global helper chain, force the
  helper inline:
  ```sh
  git -c credential.helper='!gh auth git-credential' push origin <ref>
  ```
  This is the right escape hatch for shared release-runner machines where
  the global git config should not be mutated.
- **Symptom log from 4.2.0 publish.** A `git push origin main` succeeded,
  but the immediately following `git push origin 4.2.0` (the same shell,
  the same active gh account) returned 403 because keychain returned a
  different cached token for the second connection. After running
  `gh auth setup-git`, retrying with the inline `!gh auth git-credential`
  helper succeeded; subsequent operations followed `gh auth switch`
  deterministically.
- **Always restore the default account when done.** After publishing,
  switch the gh CLI back to the maintainer's primary account so unrelated
  shells do not push under the publishing identity.

## 4.2.0

### Highlights

- **`@SubContainer(withNames:)` removed.** Same-name child wiring now has a
  single supported explicit spelling: `with: [\.member]`. Use `bindings:` when
  child input labels differ from parent member names, and use `with: []` for an
  intentionally empty same-name subset.
- **Stacked peer-macro escape hatch removed from the API.** Sites that
  previously combined `@SubContainer(... withNames:)` with `@DIFeatureRoot` or
  another peer macro should split helper generation out into normal extension
  methods or another non-stacked helper surface.
- **DAG validation plugin state follows SwiftPM plugin work directories.** The
  build plugin no longer writes lock/cache state under
  `<package>/.build/innodi-dag-validation`; state is placed below
  `context.pluginWorkDirectoryURL`, so `swift build --scratch-path <local-dir>`
  moves validation state off unsafe package-root filesystems.
- **Documentation snippet compile gate.** `Tools/check-docs-code-blocks.sh`
  compiles Swift code fences marked with `<!-- innodi:compile -->`, and both PR
  and release gates run it.
- **Lazy eager-call validation.** Direct `Lazy<T>` invocation inside `.shared`
  factories now emits `provide.lazy-eager-call`, matching the Provider guard and
  preventing soft edges from silently becoming eager initialization traps.
- **CLI unknown options are hard errors.** `InnoDI-DependencyGraph` now fails
  unknown flags instead of warning and continuing, so typoed validation flags
  cannot silently skip release checks.
- **Optional prebuilt validation tools scaffold.** `InnoDIValidationTools`
  contains the companion prebuilt macOS validation plugin package and artifact
  preparation script. The source plugin remains the default compatibility path.
- **`@GenerateMock` consumer compile hardening.** The experimental mock macro
  now declares a deterministic `Mock` suffix, supports top-level protocols,
  qualifies helper names for overloaded methods, and handles generic method
  requirements through erased handler closures.
- **Korean adoption and DX docs.** The Korean README mirrors the English
  structure, migration guidance now includes internal v1-v3 adopter sequencing,
  and DocC includes anti-pattern guidance plus an interactive getting-started
  tutorial.
- **Apple Privacy Manifest bundled.** Both runtime products (`InnoDI` and
  `InnoDISwiftUI`) now ship a `PrivacyInfo.xcprivacy` resource declaring no
  user tracking, no tracking domains, no collected data types, and no Required
  Reason API usage. SwiftPM auto-bundles the manifest into apps that embed
  these libraries, so iOS / watchOS / tvOS / visionOS submissions surface the
  declaration in the aggregated privacy report. Build-time tools
  (`InnoDIBuildSupport`, dependency-graph CLI, macro plugin) are unaffected
  because they are not embedded in consumer apps.
- **Per-module test coverage on every PR.** The PR workflow now runs
  `swift test --enable-code-coverage` and `Tools/collect-coverage.sh` to
  produce a per-module rollup (lcov + JSON + Markdown). The Markdown table
  appears in the workflow's step summary; the four artifacts upload as
  `coverage`. Informational — merges are not gated on a coverage threshold.
- **Build-validation escape hatch report on every PR.**
  `Tools/report-validate-dag-escape-hatches.sh` lists every
  `@DIContainer(...validateDAG: false...)` site plus any active
  `INNODI_DISABLE_BUILD_VALIDATION=1` environment override in the workflow's
  step summary, separating production opt-outs from test/example fixtures.
  Set `INNODI_ESCAPE_HATCH_FAIL=1` in CI to escalate the report into a
  merge blocker.
- **Cross-file deferred-wrapper alias scanner.** New executable target
  `InnoDI-DeferredAliasScan` walks the workspace and lists every
  `typealias` that renames `Lazy<T>` or `Provider<T>`. The macro plugin
  only detects same-file aliases — cross-file ones silently behave as
  hard edges and disable cycle escape. The scanner closes that gap
  workspace-wide and is wired into the PR pipeline as a step-summary
  report plus `deferred-aliases-report` artifact. The `Lazy<T>` and
  `Provider<T>` docstrings now reference the scanner instead of the
  prior "planned workspace-analysis check" caveat.
- **Macro performance trend gate.** A new `perf-history` orphan branch
  records one macro-performance entry per push to `main` via the
  `Perf History` workflow + `Tools/append-performance-history.sh`. The
  PR workflow runs `Tools/check-performance-trend.sh`, which compares
  the current lower envelope against the rolling median of recent
  lower envelopes (default window 7, threshold 20%, same-toolchain filter on)
  and uploads `perf-trend-report.json` as an artifact. The pinned
  `Tools/macro-performance-baseline.json` gate stays in place; the
  trend gate runs alongside it to catch gradual creep under-threshold
  PRs accumulate. The `perf-history` branch bootstraps itself on the
  first `main` push after this release ships — no manual setup
  required.

### Breaking or Behavior Changes

- The public `@SubContainer` signature no longer accepts `withNames:`. Existing
  consumers must migrate to `with:` or `bindings:` before upgrading.
- Macro diagnostics and build-support diagnostics no longer include
  `sub.with-conflicts-with-with-names` or
  `hierarchy.with-conflicts-with-with-names`.
- `InnoDICore` no longer exposes `parseStrictStringArrayArgument`, and
  `SubContainerAttributeInfo` no longer carries `hasWithNamesDependencies`.
- `@GenerateMock` remains experimental. The attribute name is stable, but
  generated helper storage names are not release-frozen until its independent
  future GA criteria pass.

### Upgrade Actions

- Replace `@SubContainer(scope: .shared, withNames: ["config"])` with
  `@SubContainer(scope: .shared, with: [\.config])`.
- Replace `withNames: []` with `with: []`.
- For stacked peer-macro sites, keep `@SubContainer(scope:with:)` on the child
  container property and write the root/helper method manually.
- If CI diagnosed unsafe filesystem locks, move SwiftPM scratch/plugin work
  state with `swift build --scratch-path /tmp/innodi-cache`; `--diagnose-lock`
  can inspect the scratch or plugin state directory recursively.
- For teams adopting 4.x from early internal versions, migrate diagnostics and
  SubContainer wiring first, then enable the build plugin and repo documentation
  gates. See the migration guide and anti-patterns article before wrapping
  InnoDI in a runtime service locator.

## 4.1.0

### Highlights

- **No more macro-synthesized `fatalError` traps in user code.** The five
  `fatalErrorGetter` sites in `ProvideMacro` that previously produced
  runtime-trapping accessors for malformed `@Provide` inputs now emit a
  build-time diagnostic and an empty expansion. Invalid input fails at
  build time, never at run time. The `internal.codegen-invariant`
  diagnostic remains available as a defense-in-depth signal for InnoDI
  contributor bugs but no longer pairs with a runtime trap.
- **Validation coordinator refuses unsafe filesystems.** A new
  `FilesystemTypeDetector` runs `statfs(2)` against the lock directory
  before any `O_CREAT | O_EXCL` and classifies the filesystem. NFS mounts,
  SMB/CIFS, WebDAV, and FUSE-style filesystems are blocked unless the
  operator explicitly opts in via `INNODI_ALLOW_UNSAFE_LOCK=1`.
  Unrecognized filesystems emit a single-line stderr warning and
  proceed.
- **Structured lock-timeout diagnostic.** When the coordinator times
  out waiting for the lock it now prints a multi-line block with the
  holder PID, holder age, boot ID (when known), recovered-stale flag,
  and four numbered remediation actions. The new
  [`lock-safety.md`](Sources/InnoDI/InnoDI.docc/lock-safety.md) DocC
  article documents the supported and unsupported filesystems, the
  diagnostic's fields, and the recovery procedure.
- **`InnoDI-DependencyGraph --diagnose-lock`.** New CLI subcommand
  that prints the coordinator's view of a scratch directory:
  filesystem class, environment overrides, and any lock files it
  discovers (with metadata). Designed for incident response when a
  build is stuck on `lock-contention-timeout`.
- **`InnoDI-DependencyGraph --cache-stats`.** New CLI subcommand
  that aggregates `validation-metrics.json` artifacts under a state
  directory into a single hit/miss table plus per-reason-code
  counts and per-file scan totals. Useful for CI environments
  whose cache rules look right on paper but never reuse work.
- **flock(2) advisory layer on the validation lock.** The
  coordinator now acquires `O_CREAT | O_EXCL` *and*
  `flock(LOCK_EX | LOCK_NB)` on the lock descriptor. The advisory
  layer is redundant on local filesystems and acts as defense-in-depth on
  filesystems with advisory-lock support, but it does not make NFS or other
  unsafe filesystems supported by default.
- **New `MigrationGuide.md` DocC article.** Reorganizes the
  per-release upgrade notes from `RELEASING.md` into a "what
  changes a consumer must do" article, covering 1.x → 4.0,
  4.0 → 4.1, 4.1 → 4.2 (planned), and 4.x → 5.0 (planned).
- **Historical `@SubContainer` `withNames:` deferral.** 4.1.0 kept
  `withNames:` supported while the stacked peer-macro limitation was being
  evaluated. That deferral is superseded by the 4.2.0 wiring simplification
  above: current consumers should migrate to `with:` or `bindings:` only.

  **RFC 0002 status update**:
  [RFC 0002](docs/rfcs/0002-subcontainer-wiring-simplification.md)
  was `Deferred` in 4.1.0 while the stacked peer-macro escape hatch was still
  public. 4.2.0 applies the removal and documents the replacement path in
  the 4.2.0 upgrade actions; the RFC moves to `Implemented` in the index.

### Breaking or Behavior Changes

- Malformed `@Provide(.transient)` (no factory, no typeExpr, no
  inline initializer) now produces only the existing
  `provide.transient-factory-required` diagnostic, plus a Swift
  compiler "stored property has no initial value" error from the
  property whose accessor was dropped. No `fatalError` reaches user
  code. Source-incompatible only for callers who relied on the
  runtime trap for unreachable cases.
- `@Provide(.transient, factory: { (_: T) in ... })` (wildcard
  closure parameters) and `@Provide` with an unknown scope behave
  the same way: terminal diagnostic + no synthesized accessor.
- The validation coordinator emits `ValidationReasonCode.unsafeFilesystem`
  in its metrics artifact when fail-fast triggers. Downstream tooling
  that parses metrics should add the new case.
- The lock-timeout stderr block format has changed. CI scripts that
  grep the previous one-line format (`Timed out waiting for
  validation coordinator lock at '...'`) should switch to the
  structured fields: `path:`, `waited:`, `Suggested actions:`.

### Upgrade Actions

- `@SubContainer(... withNames: [...])` consumers on 4.1.0 had no
  release-blocking migration at that time. Consumers upgrading beyond this
  release should follow the 4.2.0 migration path and replace every
  `withNames:` site with `with:` or `bindings:`.
- CI runners that mount the SPM scratch directory on NFS or SMB —
  redirect with `swift build --scratch-path /tmp/innodi-cache`, or
  set `INNODI_ALLOW_UNSAFE_LOCK=1` (the coordinator still emits a
  warning so the bypass is auditable).
- If you previously parsed the validation coordinator's lock
  timeout stderr, update the parser to read the structured fields
  documented in `lock-safety.md`.
- Downstream metrics consumers — handle
  `ValidationReasonCode.unsafeFilesystem`.

### Internal Notes

- `Sources/InnoDIMacros/SyntaxBuilders.swift` no longer exports
  `fatalErrorStmt`; the helper had a single caller (the
  now-eliminated `.none` scope path) and was removed.
- A new CI step (`Tools/check-no-fatalerror-in-macros.sh`)
  enforces the macro-source `fatalError` allow-list. Any future
  attempt to add a runtime trap to a macro-synthesized accessor
  will fail the macro-tests workflow until either the trap is
  removed or `docs/internal/fatalerror-inventory.md` and the
  allow-list are explicitly extended.
- The PR macro-tests workflow now runs the same strict-concurrency
  command as the tag release gate, and the release gate also runs the
  macro-source `fatalError` guard.
- A non-fatal SwiftSyntax/compiler-plugin JSON decode message can still
  appear during `swift test` package test-bundle builds. It does not fail
  the suite and is tracked separately in
  `docs/internal/macro-plugin-json-investigation.md`.

## 4.0.0

### Highlights

- Consolidates InnoDI's current public contract around macro-generated containers, strict validation, graph rendering, hierarchy validation, and SwiftUI integration.
- Ships `Lazy<T>`, `Provider<T>`, `@SubContainer`, `@DIComponent`, `@DIHierarchyRoot`, rooted graph rendering, and validation artifacts as the stable 4.0.0 baseline.
- `@SubContainer` adds explicit name-based same-name wiring via the new `withNames:` argument, and the macro now diagnoses ambiguous, conflicting, or unparseable wiring (`with:` + `withNames:` conflict, same-name wiring + `bindings:` conflict, non-literal arrays, parent-name-collision when inferred wiring is ambiguous).
- Standardizes documentation around localized README and DocC entrypoints while treating this file as the single release and upgrade record.

### Breaking or Behavior Changes

- `@DIContainer(root:)` is a graph-rendering entry flag only. When at least one root exists, Mermaid, DOT, and ASCII output is pruned to the union of root-reachable nodes and edges.
- `validateDAG: false` skips global DAG validation plus the macro's local cycle and closure/`with:` graph-derived diagnostics, but raw-expression `factory:` and initializer references still diagnose at compile time and structural validation still runs.
- All containers synthesize `Overrides` scaffolding unless the user declares a nested `Overrides` type. Input-only containers therefore keep an empty builder and support no-op child override forwarding.
- `Lazy<T>` and `Provider<T>` are intentionally non-`Sendable` deferred handles and must stay on the container's original isolation domain.
- `Provider<T>` is limited to `.transient` targets.
- The previously public `_LazyCell<T>` runtime helper is removed. The macro now emits a local `_InnoDIDeferredCell<T>` inside synthesized initializers; downstream code should not depend on either symbol.
- `@SubContainer` implicit same-name wiring is only blessed when the parent has zero or one `@Provide` candidate. Larger parents must opt into `with:`, `withNames:`, or `bindings:`. `with: []` and `withNames: []` are explicit empty subsets that call `Child()`.
- `@SubContainer(with:)` / `withNames:` must be literal arrays the macro can read; runtime variables and computed elements are now rejected with `sub.invalid-same-name-wiring`.
- New diagnostics: `sub.with-conflicts-with-with-names`, `sub.bindings-conflicts-with-with`, `sub.invalid-same-name-wiring`, `container.reserved-name-prefix`. Build-support adds `hierarchy.unknown-child-input` for extras forwarded via `with:`/`withNames:`/`bindings:`.

### Upgrade Actions

- If you parse dependency graph payloads programmatically, support `isSoft`, `isProvider`, and `isOwnership`.
- If you relied on the old release-note flow, update internal tooling to read version sections from this file instead of legacy release-note files.
- If your tooling referenced older internal source paths, re-point it at the split macro and build-support file layout introduced before 4.0.0.
- If your module also defines `Lazy<T>` or `Provider<T>`, prefer spelling deferred wrapper parameters as `InnoDI.Lazy<T>` and `InnoDI.Provider<T>`.
- If you imported `_LazyCell` from InnoDI runtime, remove that import — the helper is now inlined per macro expansion and is no longer part of the public surface.
- If a container declares a member whose name starts with `_storage_`, `_override_sub_`, `_innoDISubBuild_`, `_innoDIUnresolvedDependency`, `_subBuildCell_`, `_lazyCell_`, or `_lazySelfForSub`, rename it. The macro now flags these reserved prefixes via `container.reserved-name-prefix`.
- New `InnoDICore` parsing helpers added to support strict literal-array validation: `parseStrictKeyPathArrayArgument`, `parseStrictStringArrayArgument`, `parseSubContainerBindingsArgument`, plus the supporting `SubContainerSameNameWiringLabel`, `SubContainerSameNameWiringParseState`, and `SubContainerBindingArgument` types and the new `hasWithDependencies` / `hasWithNamesDependencies` / `sameNameWiring` fields on `SubContainerAttributeInfo`. The non-strict `parseStringArrayArgument` was removed; migrate to the strict variant.

## 3.0.1

### Highlights

- Removed `swift-docc-plugin` from the main consumer package graph.

### Breaking or Behavior Changes

- No user-facing API migration was required.

### Upgrade Actions

- No code migration required.

## 3.0.0

### Highlights

- Promoted strict validation, semantic enforcement, build-stage validation, and release artifacts as the OSS baseline.
- Added repository governance and release automation documents.

### Breaking or Behavior Changes

- Established the documentation, validation, and release-contract model that later releases build on.

### Upgrade Actions

- Follow the README, Validation, and Policy Boundaries docs as the canonical integration path from 3.0.0 onward.
