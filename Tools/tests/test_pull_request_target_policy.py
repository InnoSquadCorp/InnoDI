"""Keep `pull_request_target` workflows base-only and in step with the recorded Actions event policy.

GitHub starts a `pull_request_target` run on this public repository only while
a repository Actions event policy allows it. That policy is a repository
setting: no workflow token can read it, so nothing here can check the live
value. These tests guard the two things the repository does control:

- the property that makes the policy safe: a workflow that declares
  `pull_request_target` checks out trusted base source only, never the pull
  request head;
- the record of the policy in `docs/automation-policy.md`: it names exactly the
  workflows that declare the event and exactly the events they use, so a new
  trigger or a fourth workflow fails here until the live policy and the record
  are updated.
"""
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
RECORD = "docs/automation-policy.md"
MARKER = "<!-- innodi:actions-event-policy -->"
EVENT = "pull_request_target"
CHECKOUT = re.compile(r"actions/checkout@[0-9a-f]{40}")
TRUSTED_REFS = ("${{ github.workflow_sha }}", "refs/heads/main")
# `repository`, `token`, `ssh-key` and `allow-unsafe-pr-checkout` are absent on
# purpose: `ref: refs/heads/main` of another repository is not base source.
REVIEWED_CHECKOUT_INPUTS = {"ref", "persist-credentials", "sparse-checkout", "sparse-checkout-cone-mode"}
# Expressions are matched after `dotted` rewrites index notation, and without
# regard to case, as GitHub reads them. The later alternatives are the whole
# pull request, the whole event payload and the whole `github` context, which
# all contain the head.
HEAD = re.compile(r"github\.event\.pull_request\.head\b|github\.event\.pull_request(?!\.?\w)|"
                  r"github\.event(?!\.?\w)|(?<![\w.-])github(?=\s*(?:\)|\}\}))", re.I)
INDEX = re.compile(r"""\[\s*['"]([\w-]+)['"]\s*\]""")
LABEL = re.compile(r"run-name:| *- name:")
UNSAFE = (
    (re.compile(r"allow-unsafe-pr-checkout"), "opts in to pull request head checkout"),
    (re.compile(r"\bgh\s+pr\s+checkout\b|\bgh\s+repo\s+clone\b"), "fetches source with gh"),
    (re.compile(r"\bgit\s+(?:fetch|clone|pull|checkout|switch|worktree|submodule)\b"), "fetches or switches source with git"),
    (re.compile(r"refs/pull/"), "names a pull request ref"),
    (re.compile(r"github\.head_ref|GITHUB_HEAD_REF|pull_request\.head\.ref", re.I), "uses the pull request head branch name"),
)


def code(text):
    return [line for line in text.splitlines() if line.strip() and not line.lstrip().startswith("#")]


def indent(line):
    return len(line) - len(line.lstrip(" "))


def dotted(line):
    """`line` with `a['b']` and `a["b"]` written as `a.b`."""
    return INDEX.sub(r".\1", line)


def events(text):
    """Top-level `on:` event names. A form this reader does not know is an error, not an empty set."""
    lines = code(text)
    starts = [index for index, line in enumerate(lines) if re.match(r'''(?:on|"on"|'on')\s*:''', line)]
    if len(starts) != 1:
        raise ValueError("expected exactly one top-level on: key")
    inline = re.sub(r"\s+#.*$", "", lines[starts[0]].split(":", 1)[1]).strip()
    if inline:
        names = inline[1:-1].split(",") if inline.startswith("[") and inline.endswith("]") else [inline]
    else:
        block = []
        for line in lines[starts[0] + 1:]:
            if not line.startswith(" "):
                break
            block.append(line)
        if not block:
            raise ValueError("on: declares no event")
        names = [re.sub(r"^- ", "", line.strip()).split(":", 1)[0] for line in block if indent(line) == indent(block[0])]
    names = [re.sub(r"\s+#.*$", "", name).strip() for name in names]
    if not names or len(set(names)) != len(names) or not all(re.fullmatch(r"[a-z_]+", name) for name in names):
        raise ValueError("unreadable on: events")
    return set(names)


def steps_using(text):
    """`(action, inputs)` for every `uses:` entry, where inputs are its block-style `with:` scalars."""
    lines = code(text)
    result = []
    for index, line in enumerate(lines):
        match = re.fullmatch(r"( *)(- )?uses:\s*(\S+)(?:\s+#.*)?", line)
        if not match:
            # A quoted key is the same key to GitHub and must not be skipped.
            if re.search(r"""\buses["']?\s*:""", line):
                raise ValueError("unreadable uses: " + line.strip())
            continue
        column = len(match[1]) + len(match[2] or "")  # Where this step's keys start.
        end = index + 1
        while end < len(lines) and indent(lines[end]) >= column:
            end += 1
        start = index
        if not match[2]:
            # Walk up to the list item that owns this key. A job-level `uses:`
            # (a reusable workflow) has none and so has no inputs to read.
            while start >= 0 and indent(lines[start]) >= column:
                start -= 1
            if start >= 0 and not (column >= 2 and lines[start].startswith(" " * (column - 2) + "- ")):
                start = -1
        body = [] if start < 0 else [" " * column + lines[start][column:]] + lines[start + 1:end]
        inputs = {}
        blocks = [number for number, entry in enumerate(body) if re.match(r" {%d}with\s*:" % column, entry)]
        if len(blocks) > 1 or (blocks and body[blocks[0]].strip() != "with:"):
            raise ValueError("unreadable with: for " + match[3])
        entries = body[blocks[0] + 1:] if blocks else []
        for entry in entries:
            if indent(entry) <= column:
                break
            if indent(entry) > indent(entries[0]):
                continue  # Content of a block scalar such as sparse-checkout.
            name, separator, value = entry.strip().partition(":")
            if (indent(entry) < indent(entries[0]) or not separator or name in inputs or
                    not re.fullmatch(r"[A-Za-z0-9_-]+", name)):
                raise ValueError("unreadable with: input: " + entry.strip())
            inputs[name] = re.sub(r"\s+#.*$", "", value).strip().strip("'\"")
        result.append((match[3], inputs))
    return result


def base_only_problems(path, text):
    """Why a workflow that declares pull_request_target could run or fetch pull request source."""
    found = []
    for action, inputs in steps_using(text):
        if not CHECKOUT.fullmatch(action):
            found.append(f"{path}: `uses: {action}` is not a reviewed, SHA-pinned actions/checkout")
            continue
        if inputs.get("ref") not in TRUSTED_REFS:
            found.append(f"{path}: checkout ref {inputs.get('ref')!r} is not trusted base source")
        if inputs.get("persist-credentials") != "false":
            found.append(f"{path}: checkout must set persist-credentials: false")
        for name in sorted(set(inputs) - REVIEWED_CHECKOUT_INPUTS):
            found.append(f"{path}: checkout input {name!r} is not reviewed for {EVENT}")
    for line in code(text):
        for pattern, reason in UNSAFE:
            if pattern.search(dotted(line)):
                found.append(f"{path}: {reason}: {line.strip()}")
        # The reporter binds the head SHA and repository ID into display
        # labels. The head must not reach a step's with:, env:, run: or if:.
        if HEAD.search(dotted(line)) and not LABEL.match(line):
            found.append(f"{path}: passes the pull request head outside a display label: {line.strip()}")
    return found


def policy_parts(policy):
    """`(workflow paths, allowed events)` of a policy in the one reviewed shape."""
    rule, = policy["rules"]
    if (set(policy) != {"name", "enforcement", "conditions", "rules"} or policy["enforcement"] != "active" or
            set(policy["conditions"]) != {"workflow_path"} or
            set(policy["conditions"]["workflow_path"]) != {"include", "exclude"} or
            policy["conditions"]["workflow_path"]["exclude"] != [] or
            rule["type"] != "restrict_action_events" or set(rule) != {"type", "parameters"} or
            set(rule["parameters"]) != {"allowed_events"}):
        raise ValueError("recorded policy is not the reviewed shape")
    paths, allowed = policy["conditions"]["workflow_path"]["include"], rule["parameters"]["allowed_events"]
    for values in (paths, allowed):
        if not values or len(set(values)) != len(values) or not all(isinstance(value, str) for value in values):
            raise ValueError("recorded policy lists must be unique strings")
    return set(paths), set(allowed)


def problems(workflows, policy):
    """Every way `workflows` (path -> text) leaves the base-only contract or the recorded policy."""
    paths, allowed = policy_parts(policy)
    declared = {path: events(text) for path, text in workflows.items()}
    gated = {path for path, names in declared.items() if EVENT in names}
    found = []
    for path in sorted(gated - paths):
        found.append(f"{path} declares {EVENT} but the recorded policy does not target it")
    for path in sorted(paths - gated):
        found.append(f"the recorded policy targets {path}, which does not declare {EVENT}")
    for path in sorted(set(workflows) - gated):
        if any(EVENT in line for line in code(workflows[path])):
            found.append(f"{path} names {EVENT} without declaring it under on:")
    used = set().union(*(declared[path] for path in gated))
    for name in sorted(used - allowed):
        found.append(f"a targeted workflow triggers on {name}, which the recorded allowed_events omit")
    for name in sorted(allowed - used):
        found.append(f"the recorded allowed_events list {name}, which no targeted workflow uses")
    for path in sorted(gated):
        found += base_only_problems(path, workflows[path])
    return found


def recorded_policy(document):
    """The JSON block that follows the marker in the automation policy document."""
    if document.count(MARKER) != 1:
        raise ValueError("expected exactly one recorded Actions event policy")
    lines = document.split(MARKER, 1)[1].lstrip("\n").splitlines()
    if not lines or lines[0] != "```json" or "```" not in lines[1:]:
        raise ValueError("the recorded policy must be a json fence directly after its marker")
    return json.loads("\n".join(lines[1:lines.index("```", 1)]))


def repository_workflows():
    directory = ROOT / ".github/workflows"
    files = sorted(directory.glob("*.yml")) + sorted(directory.glob("*.yaml"))
    return {path.relative_to(ROOT).as_posix(): path.read_text() for path in files}


class PullRequestTargetPolicyTests(unittest.TestCase):
    def setUp(self):
        self.workflows = repository_workflows()
        self.policy = recorded_policy((ROOT / RECORD).read_text())

    def rejected(self, expected, workflows=None, policy=None):
        found = problems(self.workflows if workflows is None else workflows, self.policy if policy is None else policy)
        self.assertTrue(any(expected in problem for problem in found), (expected, found))

    def changed(self, path, old, new, count=1):
        text = self.workflows[path]
        self.assertGreaterEqual(text.count(old), count, old)
        return {**self.workflows, path: text.replace(old, new, count)}

    def edited(self, mutate):
        policy = json.loads(json.dumps(self.policy))
        mutate(policy)
        return policy

    def test_recorded_policy_matches_the_workflows_and_they_are_base_only(self):
        # A failure here means a workflow and the record disagree. The live
        # policy is an allow-list: change it first (an owner-approved settings
        # change), then the record, or GitHub blocks the new trigger at startup.
        self.assertEqual(problems(self.workflows, self.policy), [], "see 'Actions event policy for the merge gate' in " + RECORD)
        paths, allowed = policy_parts(self.policy)
        self.assertEqual(paths, {".github/workflows/dependabot-ready.yml",
                                 ".github/workflows/dependabot-auto-merge.yml",
                                 ".github/workflows/merged-pr-cleanup.yml"})
        self.assertEqual(allowed, {EVENT, "workflow_run", "push", "schedule", "workflow_dispatch"})
        # The guard has something to guard: every targeted workflow checks out.
        for path in paths:
            self.assertTrue([action for action, _ in steps_using(self.workflows[path]) if CHECKOUT.fullmatch(action)], path)

    def test_new_trigger_or_fourth_workflow_fails_until_the_record_changes(self):
        ready = ".github/workflows/dependabot-ready.yml"
        notice = ".github/workflows/dependabot-review-notice.yml"
        self.rejected("triggers on issue_comment, which the recorded allowed_events omit",
                      self.changed(ready, "on:\n", "on:\n  issue_comment:\n"))
        self.rejected(notice + " declares pull_request_target but the recorded policy does not target it",
                      self.changed(notice, "on:\n", "on:\n  pull_request_target:\n"))
        self.rejected(notice + " names pull_request_target without declaring it",
                      self.changed(notice, "echo 'Review", "test \"$GITHUB_EVENT_NAME\" != pull_request_target && echo 'Review"))
        self.rejected("which does not declare pull_request_target",
                      self.changed(".github/workflows/merged-pr-cleanup.yml", "  pull_request_target:\n", "  pull_request:\n"))
        self.rejected("merged-pr-cleanup.yml declares pull_request_target but the recorded policy does not target it",
                      policy=self.edited(lambda p: p["conditions"]["workflow_path"]["include"].remove(".github/workflows/merged-pr-cleanup.yml")))
        self.rejected("triggers on schedule, which the recorded allowed_events omit",
                      policy=self.edited(lambda p: p["rules"][0]["parameters"]["allowed_events"].remove("schedule")))
        self.rejected("list issues, which no targeted workflow uses",
                      policy=self.edited(lambda p: p["rules"][0]["parameters"]["allowed_events"].append("issues")))

    def test_unreviewed_policy_shapes_and_unreadable_triggers_fail_closed(self):
        for mutate in (lambda p: p.update(enforcement="disabled"),
                       lambda p: p.update(enforcement="evaluate"),
                       lambda p: p["conditions"]["workflow_path"]["exclude"].append(".github/workflows/dependabot-ready.yml"),
                       lambda p: p["conditions"].update(repository_name={"include": ["~ALL"]}),
                       lambda p: p["rules"].append({"type": "require_lockfile"}),
                       lambda p: p["rules"][0].update(type="restrict_actions_actors"),
                       lambda p: p["rules"][0]["parameters"]["allowed_events"].append(EVENT),
                       lambda p: p["conditions"]["workflow_path"].update(include=[]),
                       lambda p: p.pop("rules")):
            with self.assertRaises((ValueError, KeyError)):
                problems(self.workflows, self.edited(mutate))
        for text in ("name: x\njobs: {}\n", "on: {pull_request_target: {}}\n", "on: &events\n  push:\n",
                     "on:\n  ? pull_request_target\n", "on:\n  \"pull_request_target\":\n", "on:\n", "on: push\non: pull_request_target\n"):
            with self.assertRaises(ValueError, msg=text):
                events(text)
        self.assertEqual(events("on: [push, pull_request_target]  # both\n"), {"push", EVENT})
        self.assertEqual(events("'on':\n  # comment\n  - push\n  - workflow_dispatch\n"), {"push", "workflow_dispatch"})
        document = (ROOT / RECORD).read_text()
        for broken in (document.replace(MARKER, ""), document + MARKER, document.replace(MARKER + "\n```json", MARKER + "\n```")):
            with self.assertRaises(ValueError):
                recorded_policy(broken)

    def test_known_routes_to_pull_request_source_are_rejected(self):
        ready = ".github/workflows/dependabot-ready.yml"
        coordinator = ".github/workflows/dependabot-auto-merge.yml"
        cleanup = ".github/workflows/merged-pr-cleanup.yml"
        sha = "          ref: ${{ github.workflow_sha }}\n"
        main = "          ref: refs/heads/main\n"
        step = "      - name: Enforce Ready snapshot\n"
        cases = [
            (ready, sha, "          ref: ${{ github.event.pull_request.head.sha }}\n", "is not trusted base source"),
            (ready, sha, "          ref: ${{ github.event.pull_request.head.ref }}\n", "is not trusted base source"),
            (ready, sha, "          ref: ${{ github.head_ref }}\n", "uses the pull request head branch name"),
            (ready, sha, "          ref: refs/pull/${{ github.event.pull_request.number }}/merge\n", "names a pull request ref"),
            (ready, sha, "", "checkout ref None is not trusted base source"),
            (cleanup, sha, "          ref: ${{ github.sha }}\n", "is not trusted base source"),
            (coordinator, main, "          ref: main\n", "is not trusted base source"),
            (coordinator, main, "          ref: ${{ github.event.workflow_run.head_sha }}\n", "is not trusted base source"),
            (ready, "          persist-credentials: false\n", "", "must set persist-credentials: false"),
            (coordinator, "          persist-credentials: false\n", "          persist-credentials: true\n", "must set persist-credentials: false"),
            (coordinator, main, main + "          repository: ${{ github.event.pull_request.head.repo.full_name }}\n",
             "checkout input 'repository' is not reviewed"),
            (cleanup, sha, sha + "          allow-unsafe-pr-checkout: true\n", "opts in to pull request head checkout"),
            (cleanup, sha, sha + "          token: ${{ secrets.EXAMPLE }}\n", "checkout input 'token' is not reviewed"),
            (ready, step, "      - uses: example/checkout-pull-request@0123456789abcdef0123456789abcdef01234567\n" + step,
             "is not a reviewed, SHA-pinned actions/checkout"),
            (ready, "  ready:\n", "  reuse:\n    uses: ./.github/workflows/examples.yml\n  ready:\n", "is not a reviewed, SHA-pinned actions/checkout"),
            (ready, step, "      - run: gh pr checkout \"$PR_NUMBER\"\n" + step, "fetches source with gh"),
            (ready, step, "      - run: git fetch origin \"pull/$PR_NUMBER/head\" && git checkout FETCH_HEAD\n" + step,
             "fetches or switches source with git"),
            (ready, "          PR_NUMBER: ${{ github.event.pull_request.number }}\n",
             "          PR_NUMBER: ${{ github.event.pull_request.number }}\n          HEAD_SHA: ${{ github.event.pull_request.head.sha }}\n",
             "passes the pull request head outside a display label"),
            # An env entry that happens to be called `name` is not a display label.
            (ready, "          PR_NUMBER: ${{ github.event.pull_request.number }}\n",
             "          name: ${{ github.event.pull_request.head.sha }}\n",
             "passes the pull request head outside a display label"),
            (ready, step, "      - run: echo \"$GITHUB_HEAD_REF\"\n" + step, "uses the pull request head branch name"),
        ]
        # Index notation, another case and the enclosing objects name the same head.
        number = "          PR_NUMBER: ${{ github.event.pull_request.number }}\n"
        for expression, expected in (
                ("github.event.pull_request['head'].sha", "passes the pull request head outside a display label"),
                ('github["event"]["pull_request"]["head"]["sha"]', "passes the pull request head outside a display label"),
                ("github.Event.Pull_Request.HEAD.sha", "passes the pull request head outside a display label"),
                ("github.event.pull_request['head']['ref']", "uses the pull request head branch name"),
                ("github['head_ref']", "uses the pull request head branch name"),
                ("toJSON(github.event.pull_request)", "passes the pull request head outside a display label"),
                ("toJSON(github.event.pull_request.*)", "passes the pull request head outside a display label"),
                ("toJSON(github.event)", "passes the pull request head outside a display label"),
                ("toJSON(github['event'])", "passes the pull request head outside a display label"),
                ("toJSON(github)", "passes the pull request head outside a display label")):
            cases.append((ready, number, number + "          VALUE: ${{ " + expression + " }}\n", expected))
        cases.append((ready, step, "      - run: echo '${{ github.event.pull_request['head']['ref'] }}'\n" + step,
                      "uses the pull request head branch name"))
        for path, old, new, expected in cases:
            with self.subTest(path=path, new=new.strip()):
                self.rejected(expected, self.changed(path, old, new))
        # Every checkout of every targeted workflow is read, not only the first.
        for path, old in ((coordinator, main), (cleanup, sha)):
            text = self.workflows[path]
            for position in [found.start() for found in re.finditer(re.escape(old), text)]:
                altered = text[:position] + "          ref: ${{ github.event.pull_request.head.sha }}\n" + text[position + len(old):]
                self.rejected("is not trusted base source", {**self.workflows, path: altered})
        unpinned = CHECKOUT.sub("actions/checkout@v7", self.workflows[cleanup], count=1)
        self.assertNotEqual(unpinned, self.workflows[cleanup])
        self.rejected("is not a reviewed, SHA-pinned actions/checkout", {**self.workflows, cleanup: unpinned})
        # A second checkout written with a quoted key must not go unread.
        quoted = ("      - \"uses\": actions/checkout@0123456789abcdef0123456789abcdef01234567\n        with:\n" + main +
                  "          persist-credentials: false\n          repository: example/untrusted\n")
        for old, new in (("        with:\n", "        with: {ref: main}\n"),
                         ("          persist-credentials: false\n", "          persist-credentials: false\n          ref: refs/heads/main\n"),
                         ("          persist-credentials: false\n", "          \"repository\": example/fork\n"),
                         (step, quoted + step),
                         (step, quoted.replace('"uses"', "'uses' ") + step),
                         (step, "      - {uses: example/action@0123456789abcdef0123456789abcdef01234567}\n" + step)):
            with self.assertRaises(ValueError, msg=new):
                problems(self.changed(ready, old, new), self.policy)


if __name__ == "__main__":
    unittest.main()
