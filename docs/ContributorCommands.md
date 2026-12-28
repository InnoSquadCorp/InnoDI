# Contributor commands and snapshot workflows

Use these from the repository root. Review differences before accepting regenerated snapshots.
[Review and release evidence](../CLAUDE.md#review-and-release-evidence) is evaluated separately.

## Build and Test Commands

### Build

```bash
swift build
swift build --target InnoDI
swift build --target InnoDIMacros
swift build --target InnoDI-DependencyGraph
```

### Test

```bash
swift test --no-parallel
swift test --no-parallel -Xswiftc -strict-concurrency=complete -Xswiftc -warnings-as-errors
swift test --filter InnoDIMacrosTests
swift test --filter InnoDIDependencyGraphCLITests
```

The full suite takes roughly half an hour serially, almost all of it in
contracts that build separate consumer packages. `CONTRIBUTING.md` lists the PR
fast-lane command, which skips those contracts and runs in a few minutes. Use
it while iterating and run the full suite before reporting a change as
verified.

### DocC

```bash
Tools/generate-docc.sh
```

## Snapshot Workflows

### Macro snapshots

Macro tests use:

- `assertMacroExpansionSnapshot`
- `assertMacroExpansionInline`
- `assertMacroExpansionDiagnosticCodes`

Record snapshots with:

```bash
Tools/record-macro-snapshots.sh
Tools/record-macro-snapshots.sh DIContainerMacroTests
```

### CLI renderer snapshots

Renderer snapshots live under:

```text
Tests/InnoDIDependencyGraphCLITests/__Snapshots__/GraphRendererSnapshotTests/
```

Record them with:

```bash
Tools/record-cli-snapshots.sh
Tools/record-cli-snapshots.sh InnoDIDependencyGraphCLITests
```
