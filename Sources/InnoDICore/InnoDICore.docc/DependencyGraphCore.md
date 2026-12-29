# Dependency Graph Core

The vocabulary types every InnoDI graph consumer shares.

## Overview

A dependency graph is expressed as two flat collections:

- **Nodes** — one `DependencyGraphNode` per container type. Each carries
  a stable `id` (semantic path, qualified by file for same-named
  containers the graph accepts), a human-friendly `displayName`, a flag
  for whether the container is the hierarchy root, and the names of the
  ordinary input members the parent must provide and a separate
  `assistedInputs` list supplied at child-factory call time.
- **Edges** — one `DependencyGraphEdge` per wiring. Edges carry the
  source/target node IDs, an optional label (usually the member name
  that created the edge), and semantic flags that describe the edge's
  semantics:

  - `isSoft` — `Lazy<T>` parameter. Included in cycle detection, rendered
    dashed.
  - `isProvider` — `Provider<T>` parameter. Included in cycle detection,
    rendered with a dotted glyph.
  - `isOwnership` — parent-owned `@SubContainer`. Participates in cycle
    detection (child construction happens during parent init) and is
    classified as `EdgeKind.ownership` by renderers so they can emphasize
    the relationship with their own label or style.
  - `isAssistedFactoryOwnership` — parent-owned child factory. It remains a
    hard ownership edge but serializes as `assistedFactoryOwnership` so tools
    can distinguish runtime-input child creation from a fixed child.
  - `isContribution` — ordered `@Multibinding` contributor metadata. The
    owning container is both endpoint; `contributor` and `order` identify the
    collection element. Contribution annotations are excluded from cycles.

Normal factory parameters land on the default (all three booleans
false) and behave as hard dependency edges.

Provider records carry the construction contract that node edges cannot
express: type, role, lifetime, initialization, isolation, effect, canonical
factory bindings, child bindings, and optional collection metadata. Graph JSON
schema v6 represents collection kind plus each entry's key (for keyed forms),
zero-based order, canonical contributor provider ID, and the contributor's
declared lifetime. Explicit empty metadata is serialized as an empty contract;
omitted metadata stays absent. Consumers must reject duplicate keys, gaps in
order, missing or cross-container contributors, and stale lifetime copies.

Canonical provider adjacency also includes parent IDs from fixed-child and
assisted-factory bindings. Bindings belong to each mount, not globally to the
child type. Queries and cycle validation share this adjacency. JSON loading
checks factory targets, mount ownership, parent/child container identity, and
complete ordinary child input coverage before comparing contracts; an invalid
document does not become valid by comparing it with itself.

## Building an adjacency list for cycle detection

`buildCycleDetectionAdjacency(nodes:edges:)` returns a dictionary
suitable for ``detectDependencyCycles(adjacency:depthLimit:)``. The
helper includes soft and provider edges: deferred resolver contexts retain
their dependencies. This matches the macro-level ownership-cycle check.

Ordered contribution annotations are also dropped: they describe collection
membership within one container rather than a container construction edge.

Ownership edges stay hard even when a merged edge still carries deferred
flags from upstream callers: the parent constructs the child eagerly, so
ownership always participates in cycle analysis.
