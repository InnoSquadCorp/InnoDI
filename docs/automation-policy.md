# CI, dependency updates, and public operations

This is InnoDI's repository-local contract and the starting template for the
other InnoSquad public Swift packages. Reuse the interface and policy; inventory
each repository's manifests, consumers, platform/toolchain lanes, and publication
controls before adapting it. No central repository or credentials are required.

## Validation levels and changed paths

`CI` in `macro-tests.yml` creates **CI Plan** and **CI Required** for
`opened`, `synchronize`, and `reopened` PR events, adding/removing
`release-validation`, base-branch retargets (`edited` with `changes.base`), main
pushes, manual validation, and merge queue `checks_requested`. Drafts receive
the same path-selected validation as ready PRs. `ready_for_review` remains a
coordinator eligibility wake-up but no longer repeats expensive CI for an
unchanged revision. Other label changes and title/body edits create a native
metadata-only run. Its unique concurrency group cannot cancel real validation.
It skips every job except the aggregate, which keeps the name **CI Required**
and runs on a hosted runner, so the run publishes a new **CI Required** check
for the head. That check runs no validation: `Tools/verify-ci-metadata.py`
passes it only when the newest real validation of the head succeeded, checked
the same merge commit and finished its **CI Required** job within the last 24
hours. Until those hold the check stays in progress or fails, as
[Recovery](#recovery) describes. There are no workflow-level path
filters that could leave a required check pending. Adding or removing
`release-validation` still replaces the previous plan for that PR. Its spelling
is matched without case sensitivity in both the native workflow and the Python
planner, so a case-only label rename cannot downgrade full validation.

Base retargets compare the new event base/head and reselect affected checks.
Re-running an old Actions run retains its original event SHA/ref, and a generic
manual dispatch is not bot PR proof. The bot coordinator still requires current
main/test-merge parents and exact run head/base association; stale or unverified
proof stays blocked. No automatic retarget/reopen/head mutation is introduced.

Metadata-only runs are never validation evidence. When selecting the latest
actual CI run, the bot and main-reuse policies authenticate newer metadata runs
against their immutable workflow blob and event merge parents, complete native
job/check inventories, skipped outcomes without steps, app/suite/URLs, and stable
attempt metadata. The event-bound run title alone cannot exempt a check. Missing,
pending, changed or unrecognized evidence blocks bot approval or falls back to
full main execution; a failed real CI run never becomes green. Older terminal
runs retain the existing historical attribution rules once a newer real
validation supersedes them. Hosted confirmation of the skipped-job inventory,
concurrency isolation and required-check identity is a deployment gate; local
transcript tests do not establish GitHub UI behavior.

| Level | Contract |
| --- | --- |
| Normal PR | Always run policy tests; select the affected fast jobs below. Source PRs retain strict in-process tests, public API, DAG, one representative example, compiled documentation, and DocC. |
| Main | Every unique validation contract, including coverage floors, the external consumer and strict-concurrency build contracts, TSAN/ASAN, Swift 6.2, Xcode 27/Swift 6.4, five Apple platforms, renamed path, all examples, and exact remote macro/plugin consumers. |
| `release-validation` PR | Every unique validation contract; label and unlabel events recalculate the current plan. No publication or history write. |
| Merge queue / manual CI | Every unique validation contract. Queue candidates are validated with the full merged tree. |
| Release candidate | Dispatch `Release Gate` on main with stable version, full lowercase SHA, and `publish=false` (default). Complete candidate gates, compatibility matrix, packaged DocC/notes/checksums, and exact-SHA consumers; **Candidate Required** must succeed. |
| Publication | A separate owner-approved dispatch with the same version/SHA and `publish=true`; revalidation and the existing `release` environment approval precede the public annotated tag. |

`Tools/ci-policy.py plan` compares the exact event base/head with Git's NUL-delimited
name/status stream. It uses the PR merge base, includes deleted paths and both
names of a rename/copy, and never downloads a truncated REST changed-file list.
Missing anchors, invalid events/labels/paths, or Git failures fail the plan. An
empty diff or an unknown path selects the full contract. Each job needs a
successful plan. Whenever the exhaustive coverage job is selected, the duplicate
fast job is unselected: the coverage pass uses the same strict compiler flags
and serialization with fewer skipped suites, and the exhaustive job also runs
every fast API, DAG, validation, and informational report command. Executable
tests pin the skip-set inclusion and complete fast-step inventory.
The policy job owns `test_public_api*.py` on Xcode 26.6; fast and exhaustive
CI skip only its duplicate Swift subprocess wrapper, and sanitizer runs skip
that non-instrumented compiler subprocess. The default local coverage command
and Release Gate retain the wrapper once. Swift 6.2 keeps its separate compiler
contract, and every applicable aggregate still requires the owner to succeed.
Consumer, TSAN/ASAN, platform, coverage-floor, performance, and exact-SHA gates remain
separate requirements; no unique check is removed.

The existing required policy job also runs `Tools/check-ci-workflows.py`; lint
does not allocate a separate runner. It downloads actionlint 1.7.12 for the host,
verifies a reviewed SHA-256 digest before extracting its executable, and checks
every workflow. Optional host-installed shellcheck/pyflakes integrations are
disabled so the result does not depend on the runner image. The unsupported
`concurrency.queue` diagnostic is narrowly exempted only after checking that
the three known coordinator writer queues retain their exact `max` values and
locations. Parsed diagnostics must match those exact files, lines, columns and
messages; a new queue in block or flow syntax is not covered by a global ignore
pattern. A changed queue requires reviewing this exception. Download,
checksum and lint failures fail the policy job.

Every runner job has an explicit timeout. The previously unbounded exhaustive
CI pass now has 60 minutes; Examples and DocC have 30 minutes; lightweight
aggregates have 5 minutes, artifact/history transport 10 minutes, Pages deployment
15 minutes, and manual performance reconstruction 60 minutes. Existing dedicated
consumer/sanitizer/release budgets are retained. These initial bounds leave
headroom above the observed PR #50 exhaustive pass (22m04s), current-main pass
(17m13s), and 2–4 minute example/DocC jobs; they are not estimates of worst-case
cold runs. Revisit them with hosted distributions if legitimate runs approach
the limit. Timeout is a failure, never reusable success.

For a normal single-commit squash push to main, six jobs may reuse successful
PR verification: primary consumer contracts, sanitizers, Swift 6.2 compatibility,
Xcode 27 compatibility, Apple platform builds and path identity. The read-only
admission check requires an unambiguous merged same-repository PR, the latest
successful full CI run/attempt, exact native job/check/app/suite identities,
and the immutable tested merge commit with parents `[previous main, PR head]`.
Its complete Git tree must equal the new main tree, including workflow/action
and policy code. Source validation must have completed before the merge and
within 24 hours of both the merge and the current verification. No PR artifacts,
cache state or precomputed success flag is imported.

The plan retains every full logical requirement and carries explicit reuse
evidence separately. Only those six physical jobs may skip; `CI Required`
revalidates the identical source run/attempt/tree proof after the fresh jobs
finish. Missing, stale, ambiguous or inaccessible evidence during admission
selects ordinary full execution. Evidence revoked or changed after admission
fails the aggregate and blocks downstream publication/history work. Fork,
direct, multi-commit, forced, queue and manual runs remain full validation.

Policy validation, exhaustive coverage and main performance enforcement/trends,
examples, documentation contracts, DocC with main Pages artifacts, and the
exact-main-SHA remote consumer still run fresh. Performance history depends on
the successful aggregate and fresh exhaustive job, so intended physical skips
cannot suppress or bypass it. Its explicit status guard also requires a
successful plan and a non-cancelled run. The writer verifies its main checkout
SHA and consumes only this run's named macro-performance report artifact;
failure, missing artifacts and foreign run/repository overrides cannot supply
history evidence. Release Gate never consumes this reuse proof.

Cache observation commands are deliberately fail-closed. Invalid or unreadable
fingerprint/state/profile data fails the job; a `restored` observation failure
before validation can prevent subsequent tests from starting. A `report` failure
after validation can fail the job even when those tests already passed. The
workflow does not suppress these errors with `continue-on-error`. Cache hits,
product size/mtime observations and elapsed times are diagnostic evidence only;
they never substitute for successful current validation. A normal cache miss
is valid and continues through a cold build.

| Changed path | Selected PR validation (policy always runs) |
| --- | --- |
| Root manifest/lock, shared Xcode action, shared CI policy or unclassified build/release script | Full validation |
| Runtime/macro/plugin source | Fast contracts, representative example, documentation contracts, DocC |
| Tests / materialized consumer templates | Fast contracts; clean consumer fixtures select the Xcode 26.6 consumer contracts and both compatibility lanes; migration and mechanical fix-it tests select the full suite; remote fixture also selects remote proof |
| Live example source/manifest | All examples |
| README / ordinary Markdown | Compiled snippet, local link and localized README contracts |
| DocC catalogs / `.spi.yml` / DocC generator or lock | Documentation contracts and DocC |
| Dependabot only / issue and PR templates / LICENSE / SECURITY | Policy and public operations validation |
| Examples workflow | All examples |
| DocC/build or Pages workflow | DocC |
| Remote consumer workflow | Exact-revision remote macro/plugin proof |
| Release workflow | Full candidate-relevant read-only validation |
| Manual trace/cold benchmark/history workflow | Static policy and the executable shell/metadata negative contracts; optional timings remain manual diagnostics |
| CI orchestration workflow | All jobs (the orchestrator controls all validation) |

The final evaluator requires exactly one result for every declared dependency.
Selected jobs require fresh `success` or the final revalidated six-job reuse
proof. Only those proof-backed physical skips and explicitly unselected jobs
may be `skipped`.
Failure, cancellation, unknown/missing results, malformed plans, and unexpected
skips fail closed. `always()` prevents skipped `needs` propagation from suppressing
the aggregate. Reusable Examples has its own aggregate; each required child must
pass. Compatibility matrices use `fail-fast: false`, never `continue-on-error`.
A failed matrix child makes the required parent fail. PR validation uses no
release secrets, persisted checkout credentials, or write permissions. The
separate metadata-only Dependabot coordinator uses `pull_request_target` and
trusted main code; it never executes PR source. GitHub starts those runs only
while the repository's [Actions event policy](#actions-event-policy-for-the-merge-gate)
allows the event. Public fork consumers resolve the exact fork
head through its public URL with normalized package identity; main retains the
exact-tip check, queue validation uses its temporary `head_ref`, and manual
branch validation uses the selected branch ref, including direct dispatch of
the reusable remote-consumer workflow without an explicit `branch_ref` input.
An explicit input must still match the selected SHA. Moving branches
can invalidate a run and require a fresh one.

Docs publication consumes the Pages artifact of a successful main push **CI**
run or verified actual Dependabot post-merge recovery via `workflow_run`; it never executes downloaded source from a PR. Ordinary manual runs still upload no Pages artifact. Before
deployment its originating SHA must still equal remote main, so a stale run or
rerun cannot roll documentation back. Main
performance history appends only after CI Required succeeds. These existing
post-validation writes are never part of candidate or PR validation.
The Docs trigger filters originating branches to main, and only its eligible
deployment job enters the `pages` concurrency group after artifact preparation
succeeds. PR/metadata-only/failed/ordinary-manual CI notices cannot occupy that
deployment queue or replace a pending deployment. Actual hosted queue ordering
remains part of deployment verification.

## Cache identity and measurements

Root `Package.resolved` is ignored/untracked, so it is not a cache fingerprint.
`Tools/ci-cache.py` requires tracked, nonempty `Package.swift` and fixture profile
inputs and exact dependency pins. Keys include the actual complete Apple Swift
compiler version, Xcode version/build, macOS product/build, host architecture,
manifest and scratch-profile implementation. Unknown compiler profiles, empty
inputs and unpinned dependencies fail before restore. There are no broad fallback
restore prefixes, and old `v1` entries cannot match the `v2` keys.

The dependency cache contains only repository mirrors and downloaded prebuilts;
the root build stays cold. External consumer products use `shared-source` on
Swift 6.2/6.3 and `dag-plugin-source` on Swift 6.4, matching the fixture code.
Each profile keeps `pass`, `fail`, and `signature` scratch roots separate.
Macro-only prebuilt products are never restored into a source profile. This
change does not add shared scratch paths to strict-concurrency fixtures or change
fixture execution/assertions. The `Release Gate` workflow remains uncached.

Each cached lane reports its exact keys and cache-hit outcomes, elapsed restore
and validation observation windows, restored dependency-product counts and how
many retained their size/mtime afterward. Those observations support diagnosis;
a hit or unchanged product is not proof that a consumer passed, and elapsed
windows include surrounding steps. Use actual hosted step/suite durations for
before/after comparisons. A new fingerprint first produces a cold miss; no
percentage improvement is promised from the configuration alone.

## Release interface and boundaries

`Tools/validate-release-candidate.sh --version <version> --commit-sha <40-char-sha>`
is the local, network-free metadata interface. It creates no tag or Release.
`Tools/ci-policy.py require --jobs ...` is the common strict dependency evaluator
used by Candidate Required and reusable example validation.

The existing release workflow remains the single publication implementation.
Keep its annotated tag embedded-name/direct-commit/peeled-SHA checks, main ancestry
and untagged-tip policy, recoverable drafts, exact-tag Debug/Release consumers,
immutable Release verification, asset attestation, checksums and rerun recovery.
`publish=false` skips **stage-release**, **exact-tag-consumer**, and
**publish-release**. It can upload private workflow artifacts but cannot create
the SwiftPM-public tag, a draft Release, or a public Release. Approval must precede
the tag itself because SwiftPM consumers can resolve tags before GitHub Release
publication. Historical releases without this evaluator should use their original
recorded workflow for recovery; do not silently substitute new candidate code.

Repository settings are outside this change. The minimum proposed follow-up is
to make `CI Required` required for main/merge queue, retire obsolete per-job
required checks only after a successful new PR run, and verify the existing release
environment/ruleset contracts. A deletion/non-fast-forward ruleset alone does not
prove the absence of classic or other branch protections; a 403 is not proof of
absence. No protection, credentials, release settings, labels, or auto-merge are
changed by local validation.

## Actions event policy for the merge gate

Main requires two status checks, **CI Required** and **Dependabot Merge Ready**.
Only `.github/workflows/dependabot-ready.yml` reports the second, and its only
trigger is `pull_request_target`. GitHub's default policy
[blocks that event in public repositories](https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target#default-policy-for-pull_request_target)
unless a configured Actions event policy applies. The merge gate therefore
depends on a repository setting that no file in this repository creates.

That setting is a repository-level Actions policy with id `41814`, created on
2026-12-26 (dates in this section are UTC). A recreated policy gets a new id;
record it here. Its content, in the request-body form of the
[Actions policies REST API](https://docs.github.com/en/rest/actions/policies):

<!-- innodi:actions-event-policy -->
```json
{
  "name": "Allow pull_request_target for base-only gate workflows",
  "enforcement": "active",
  "conditions": {
    "workflow_path": {
      "include": [
        ".github/workflows/dependabot-ready.yml",
        ".github/workflows/dependabot-auto-merge.yml",
        ".github/workflows/merged-pr-cleanup.yml"
      ],
      "exclude": []
    }
  },
  "rules": [
    {
      "type": "restrict_action_events",
      "parameters": {
        "allowed_events": [
          "pull_request_target",
          "workflow_run",
          "push",
          "schedule",
          "workflow_dispatch"
        ]
      }
    }
  ]
}
```

The three targeted files are the only workflows that declare
`pull_request_target`: the Ready reporter, the Dependabot coordinator and
merged-PR cleanup. GitHub's reference describes `restrict_action_events` as
choosing the events that may trigger workflows. The policy is therefore treated
as an allow-list for those three files and lists every trigger they declare,
not only `pull_request_target`.

### What a missing policy looks like

The repository had no such policy until 2026-12-26. The last reporter run that
started was on 2026-11-29 and the first blocked one on 2026-12-19. The three
workflow files had not changed since 2026-10-08, so nothing in the repository
explained the failure.

- Every `pull_request_target` run of the reporter and the coordinator ended in
  `startup_failure` at once, with zero jobs. `gh run view` reports only a
  generic workflow-file problem. The cause is on the run's web page, as the
  annotation "GitHub restricts `pull_request_target` on public repositories by
  default."
- **Dependabot Merge Ready** was never reported for the head, so every pull
  request, from a person or from Dependabot, stayed `BLOCKED`.
- The coordinator's other triggers still started. From the first blocked
  reporter run on, every scheduled run and every `workflow_run` wake-up failed.
  The `ready-plan` job reports `Native Ready rejected: native reporter must
  have exactly one fixed-name job`, because the newest reporter run has no job.
- Merged-PR cleanup uses the same event and is expected to be blocked the same
  way. No pull request was merged or closed during the outage, so that was not
  observed.

A policy that exists but is not `active`, no longer includes one of the three
paths, or omits an event one of them triggers on is expected to block the
affected runs in the same way. Only the missing policy has been observed.

### Checking the live policy

No workflow can check this setting. The endpoint answers a job token with
HTTP 403 and `x-accepted-github-permissions: administration=write`, and a job
token cannot hold the Administration permission. This was tested on 2026-12-26
with five `permissions:` sets, from none to `read-all`. A maintainer with
administrative access to the repository checks it by hand:

```bash
gh api -H 'X-GitHub-Api-Version: 2026-03-10' repos/InnoSquadCorp/InnoDI/actions/policies --jq '.policies[] | {id, name, enforcement}'
```

```bash
gh api -H 'X-GitHub-Api-Version: 2026-03-10' repos/InnoSquadCorp/InnoDI/actions/policies/41814 --jq '{name, enforcement, conditions, rules}'
```

The first command lists one `active` policy. The second prints the four fields
recorded above; the key order differs, the values must not.

`Tools/tests/test_pull_request_target_policy.py` checks the repository side
only. It passes when the workflows and the record above agree, which says
nothing about the live setting.

### Recovery

1. Confirm the cause. `gh run list --workflow dependabot-ready.yml --limit 5`
   shows `startup_failure`, the run has no jobs, and the first command above
   lists no policy, or the second differs from the record.
2. Restore the policy. This changes a repository setting and needs the owner's
   approval. Save the recorded JSON as `policy.json` and create the policy with
   `gh api -X POST -H 'X-GitHub-Api-Version: 2026-03-10' repos/InnoSquadCorp/InnoDI/actions/policies --input policy.json`,
   or correct an existing one with `PUT` on `actions/policies/<id>`. Record a
   new id here.
3. Give every open pull request a new pull request event. A blocked run cannot
   be re-run, and restoring the policy starts nothing by itself. Every event
   below starts the reporter. Choose one by what else it starts.

   - **A title or description edit, or a label change other than
     `release-validation`.** `CI` answers with a metadata-only run, which
     publishes a new **CI Required** check for the head. That check runs
     `Tools/verify-ci-metadata.py`, which passes only when the newest real
     validation of the head meets all of these:

     - it succeeded;
     - it checked the merge commit the edit event checks out: the same head,
       the same base and the same `release-validation` state;
     - its **CI Required** job finished within the last 24 hours.

     Until they hold, the new check does not pass. `Tools/metadata_wait.py`
     repeats the verifier every 30 seconds for up to 21,000 seconds (5 hours
     50 minutes) while the repository variable `INNO_JOB_CANCELLATION` is unset
     or `enabled`. A validation that is still running can finish and satisfy
     it. One that is too old, failed or checked another merge commit cannot, so
     the check stays in progress for the whole wait and then fails. With any
     other value of the variable the verifier runs once and the check fails at
     once. Use an edit only on a pull request that meets all three conditions.
     `gh run list --workflow macro-tests.yml --commit <full head SHA> --json displayTitle,conclusion,updatedAt`
     lists the head's runs; the newest `CI validation` entry is the one that
     counts. PR #73 recovered by an edit on 2026-12-26, about five hours after
     its validation finished. On 2026-12-24 four metadata-only runs on PR #74
     each waited the full 5 hours 50 minutes and then failed, because the pull
     request had changed or its validation had not succeeded. A rejection for
     age alone goes through the same loop and has not been observed.
   - **A new commit, or closing and reopening.** `CI` runs a real validation.
     Use this when the last validation is older than 24 hours, failed, or
     checked a different base.
   - **Converting to draft and marking ready for review again.** Each is a
     reporter trigger and neither is a `CI` trigger, so no **CI Required**
     check is replaced. The reporter does not read the draft state of a pull
     request from a person. For a Dependabot pull request the proof rejects a
     draft. `ready_for_review` started a passing reporter run and no `CI` run
     on PR #59 and PR #65 in October 2026. Neither event has been used since
     the policy was restored, and `converted_to_draft` has not been observed
     here.

   A Dependabot pull request whose head has a blocked reporter run needs a new
   head commit, such as one from a Dependabot rebase or recreate. Its proof
   reads every reporter run of the head and accepts a run without jobs only
   when it was cancelled (`verified_check_ids` in
   `Tools/dependabot-ready-policy.py`). Another event on the same head starts
   the reporter, which then reports a failing verdict. This reading comes from
   the source: no Dependabot pull request has been recovered since the policy
   was restored.
4. Verify each pull request with `gh pr checks <number>`.

   - The policy is restored for a pull request when **Dependabot Merge Ready**
     comes from a `Dependabot Ready` run that started and has that single job.
     For a pull request from a person the check then passes. For a Dependabot
     pull request it also reports eligibility: standby, or CI proof that is
     missing or unfinished, still fails it. The log of the run's `Evaluate
     Ready snapshot …` step ends with the reason. That is a separate
     diagnosis, not a policy failure.
   - **CI Required** is still passing. After an edit it comes from a
     `CI metadata-only` run. While that check is in progress, look at the
     head's newest `CI validation` run with the command in step 3. If it is
     still running, wait: the check passes once that validation succeeds. If
     it has finished and does not meet the conditions in step 3, the check
     will not pass. In that case, or once the check has failed, the pull
     request needs a real validation: a new commit, or closing and reopening.
   - The scheduled coordinator run passes `ready-plan` again once every open
     pull request has a reporter run that started.

### Changing a targeted workflow

The policy is acceptable only because none of the three workflows can run pull
request source. Every `actions/checkout` step pins `ref` to
`${{ github.workflow_sha }}` or `refs/heads/main` and sets
`persist-credentials: false`. They use no other action and no reusable
workflow, and the pull request head reaches nothing but display labels.

The test above is a regression guard for these reviewed files, not proof that a
workflow cannot reach pull request source. It reads workflow text and fails on
the forms it knows: a checkout `ref` other than the two above, a missing
`persist-credentials: false`, any other checkout input such as `repository:`,
any other action, `allow-unsafe-pr-checkout`, `gh pr checkout`, a `git fetch`,
a pull request ref, the head branch name, and the pull request head, the whole
pull request, the whole event payload or the whole `github` context in an
expression outside a display label, in dot or index notation. A display label
is `run-name` or a step's `name`, not a line of a script that looks like one. A
`uses` key in a quoted, escaped or explicit form and an expression that is not
closed on its line are errors. It does not follow what a script does with the
payload in `$GITHUB_EVENT_PATH`, and a spelling it does not recognize passes.
Review every change to these three files by hand as well.

Each change below also changes `Tools/tests/test_pull_request_target_policy.py`
in the same pull request. The test holds the three paths and the five events as
fixed expectations, and some of its negative controls name them.

- Adding a trigger to one of the three workflows: add the event to the live
  policy first, then change the workflow and the record above in one pull
  request. An event the policy omits is blocked at startup.
- Adding `pull_request_target` to a fourth workflow: it must meet the same
  base-only contract, and its path must be added to the live policy and the
  record. Never widen the policy to `~ALL` or to a workflow that checks out or
  executes pull request code.
- Removing a trigger: merge the workflow change and the record first, then
  narrow the live policy. The one `allowed_events` list covers all three
  workflows, so remove an event from it only when none of them declares that
  event any more. A workflow that stops declaring `pull_request_target` leaves
  `include`.

The test fails until the workflows, the record and its own expectations agree.
It cannot tell whether the live policy was changed, so verify that change with
the commands above.

## Dependabot contract

The config is JSON syntax inside `.yml` (JSON is a YAML subset), allowing the
repository guard to use Python's standard library. Validate it with a current
YAML parser and schema in addition to the executable repository guard.

| Ecosystem | Schedule (Asia/Seoul) | Open version PRs | Title/commit prefix | Group |
| --- | --- | --- | --- | --- |
| GitHub Actions | Monday 09:00 | 5 | `chore(ci)` | Minor/patch only, `actions-minor-patch` |
| Swift | Monday 09:30 | 3 | `chore(deps)` | Minor/patch only, `swift-minor-patch`, excluding SwiftSyntax |

Unmatched major upgrades and every SwiftSyntax upgrade remain individual reviewable
PRs. The normalized SwiftSyntax dependency name is
`github.com/swiftlang/swift-syntax`, not the bare package identity. Do not use
`prefix-development`, group `dependency-type`, or invented toolchain keys for Swift.
GitHub Actions uses `/`, preserving full commit-SHA pins and version comments.
Individual major and SwiftSyntax updates are eligible for the same guarded native
auto-merge as grouped updates. Every bot update must pass full CI. The coordinator
is prepared in standby; repository feature/protection/flag activation remains a
separate owner-approved settings step. See [activation and safety contract](dependabot-auto-merge.md).

Track root and the three current `Examples/*/Package.swift` manifests explicitly.
The examples currently use local path dependencies; listing them makes later
external dependencies visible without recursively modernizing test fixtures.
Do not include historical migration packages, `.fixture` templates, generated
DocC packages, scratch consumers, or intentionally pinned negative contracts.
`Tools/docc/Package.resolved` has no persistent companion manifest: update it
through the documented DocC generator in a coordinated maintainer PR.

SwiftSyntax stays a closed range between two tested versions,
`603.0.2...604.0.0`. The root lock, the DocC lock, and every ordinary lane use
the upper bound; `Tools/check-swift-syntax-lower-bound.sh` runs the in-process
contracts on the lower bound. A proposed change to either bound must coordinate
the root requirement and lock, DocC lock and injection regex, the lower-bound
lane, matching prebuilt consumer proof, Swift 6.2 minimum, the Xcode 27 primary
consumer toolchain, the Xcode 26.6 in-package lanes, and calibrated performance
baselines. The public-operations guard rejects floating requirements (`from:`,
open ranges, branches), a narrowed exact pin, and partial manifest/lock/generator
changes. Review toolchain selection separately from low-risk dependency groups,
and retain the `release-validation` label until those checks pass.

SwiftSyntax 604.0.0 has a matching prebuilt on Swift 6.4 and none on Swift 6.3,
so Xcode 27 is the primary consumer toolchain. The exact-revision remote
consumer, the representative SampleApp example, and the cold build benchmark's
primary scenario run on the `xcode-27` runner. The remote consumer verifies an
isolated primary macro-only build with `Tools/cold-build-benchmark.sh` and
requires `swift_syntax_mode=prebuilt` there before running the combined
macro/plugin consumer; on Xcode 26.6 the same build reports `source`. The
in-package test, coverage, performance, sanitizer, platform, and documentation
lanes stay on Xcode 26.6: the root package builds SwiftSyntax from source on
every toolchain, and the performance baseline is calibrated there. A local
prebuilt observation is not evidence for the runner's lane.

Configured labels are `dependencies` plus `github-actions` or `swift`; both ecosystems
also request `release-validation`. At the implementation baseline only
`release-validation` exists among these labels. GitHub ignores missing custom
labels; creating shared ecosystem labels requires a separate approved settings
step. Version PR limits do not limit security-update PRs. Security updates and
alerts remain governed by existing repository settings.

Official references: [Dependabot options](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference),
[Swift URL normalization](https://github.com/dependabot/dependabot-core/blob/main/swift/lib/dependabot/swift/url_helpers.rb),
[exact requirement handling](https://github.com/dependabot/dependabot-core/blob/main/swift/lib/dependabot/swift/native_requirement.rb).

## Public package operations

InnoDI already appears in the official
[SPI PackageList](https://github.com/SwiftPackageIndex/PackageList/blob/main/packages.json)
and has an [SPI listing](https://swiftpackageindex.com/InnoSquadCorp/InnoDI).
Registration is distinct from current-version indexing and documentation health.
The observed SPI page snapshot showed 5.1.0 while GitHub's current stable release
was 6.0.0; do not describe this as confirmed 6.0.0 indexing. On 2026-09-30,
GitHub Pages' API confirmed the configured homepage; HTTP 200 checks of its root
and `data/documentation/innodi/migrationguide.json` confirmed a published 6.0
migration guide without an unreleased marker. The successful main Docs run at
baseline `249e26703ab285092fd717896e48bba2d87a4533` is
[recorded here](https://github.com/InnoSquadCorp/InnoDI/actions/runs/36417345440). Do not submit duplicate
registration PRs.

`.spi.yml` uses SPI's supported `external_links.documentation` pointing to the
existing GitHub Pages DocC site. The canonical generator strips localized source
mirrors and restores catalogs excluded from ordinary Swift 6.4 builds. SPI does
not execute `Tools/generate-docc.sh`, so listing native `documentation_targets`
without proving SPI's build path would risk incomplete documentation. Keep public
targets `InnoDI`, `InnoDISwiftUI`, and `InnoDITesting` in the package inventory;
adopting native SPI generation later requires actual native target/archive checks.
No DocC plugin is added to the consumer manifest.

Validate the manifest through the [official SPI validator](https://swiftpackageindex.com/validate-spi-manifest)
or SPIManifest's current parser, and generate/inspect the existing DocC output.
See SPI's [common use cases](https://github.com/SwiftPackageIndex/SPIManifest/blob/main/Sources/SPIManifest/Documentation.docc/CommonUseCases.md).
After an approved release, verify the indexed tag/SHA, reported compiler/platform
builds, documentation link and landing page. Record stale indexing as a separate
follow-up; a local build is not hosted-documentation evidence.

Keep the MIT 2026 InnoSquad license, existing private advisory reporting URL, and
latest-stable-major security support principle. SECURITY's stale `5.x` annotation
is aligned to current stable `6.x`; no older-line support or response-time promise
is introduced. The English README and its Korean mirror preserve installation,
requirements and structure; release/license badges and SPI links point to evidence.
The five translations frozen at 6.0.0 are notice pages that link the English
README and their 6.0.0 text.
CONTRIBUTING, issue forms, the PR template, `CHANGELOG.md` and RELEASING remain
the contribution, triage, review, release-note and release-process sources.
`CHANGELOG.md` is the single release-note source; no second changelog is created.

Repository description, homepage and topics were empty at the read-only baseline.
Propose a short package description, DocC homepage and relevant Swift/DI/macros
topics for owner approval; do not mutate external metadata during implementation.
External directory submissions, license changes, new SPI registration, support
policy changes, visibility and security settings also require separate decisions.
