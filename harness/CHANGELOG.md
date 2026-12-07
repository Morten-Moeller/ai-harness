# Changelog

Versions follow semver. Breaking means: a project needs a manual step after `update.sh`.

## 0.12.0 (2026-12-07)

`make deps` fails by severity, and a security fix younger than the release age goes in at once
(decision 0025).

Not breaking. Without the new key `deps_fail_severity` in `harness/config.yml` the default
`medium` applies: a low finding is a note, no longer a failure.

Changes:

- `harness/scripts/deps-scan.sh`: runs `osv-scanner` with JSON output and fails from the CVSS
  level `deps_fail_severity` (`low`, `medium`, `high`, `critical`). A finding without a score
  fails. Each line names the fixed versions. `make deps` calls it; it needs `jq`.
- `harness/quality-gates.md`: section "Security fix younger than the release age": the exact fixed
  version goes into `minimumReleaseAgeExclude`, the PR body names the advisory in `Gate-Änderung:`.
- `implement` follows the procedure instead of stopping; the code reviewer checks each exclude
  entry against the advisory.
- `gate-scope.sh`: a change to `deps-scan.sh` runs `deps`.
- `harness/templates/setup-action.yml` and the setup action of this repository: osv-scanner
  v2.7.1 instead of v2.0.2. v2.0.2 reads only part of a pnpm lock file of version 9 (seen in
  studio-cockpit: 17 of 435 packages), so `deps` in CI passed with findings in the tree.

Manual steps after `update.sh`:

- `.github/actions/setup/action.yml` (project-owned): set `OSV_VERSION: v2.7.1`.
- Optional: add `deps_fail_severity: medium` to `harness/config.yml`, or another level.

## 0.11.0 (2026-11-27)

Gates run by the scope of the change (decision 0024). A pull request of documents runs `lint` and
`sast` only, `deps` runs only with a changed dependency manifest, a push of documents takes over
the passed results of the commit before, and `verify` uses the results of CI.

Not breaking. No ruleset change, no manual step. One effect to know: a project whose tests read
files under `docs/` or Markdown files no longer runs them for a pull request of documents only.

Changes:

- `harness/scripts/gate-scope.sh`: prints `run` or `skip: <reason>` for one gate. It holds the
  rules for `drift` and `e2e` that were in the workflow before; the config of the pull request may
  switch them on, never off.
- `quality-gates.yml`: the step "Gate active" runs `gate-scope.sh` from the base branch with the
  files of the pull request, and with `--since` for a push. The workflow has `checks: read`. Until
  the script is on the base branch, the old rules apply.
- `review-status.sh gates --sha <sha>`: the result per gate on a commit. `verify` runs only the
  gates that are not `success` there, and names the source per gate.

## 0.10.0 (2026-11-27)

The human gate G2 per risk level, and waves that run one after the other (decision 0023). For a
test project the specs of a roadmap run through without a label; the machine evidence and the
status `verified` replace the person.

Not breaking: without the new keys nothing changes.

Manual steps after `update.sh`:

- `harness/config.yml` (project-owned, `update.sh` shows the diff): add `human_gate_for: medium`
  and `wave_continue: false`. For a test project: `human_gate_for: ""` and `wave_continue: true`,
  in a pull request of its own (high risk, judged by the value on the default branch, so it needs
  the label once).
- The repository needs issues switched on (`gh repo edit --enable-issues`), when a level is exempt:
  `verify` opens an issue for each pull request with a criterion it could not check.

Changes:

- `human-gate.sh`: key `human_gate_for` (`medium` default, `high`, `""`; another value fails). An
  exempt level passes on the status `verified` without the label or an approval, also when
  `verify_required_for` does not name it; bots stay exempt from `verified`. The label `needs-human`
  and a level in `second_reviewer_for` put G2 back. The key applies to every author.
- `verify`: for an exempt level, a criterion `nicht prüfbar` does not block; `verify` opens one
  issue `Prüfen: <spec title> (<NNNN>, #<n>)` with the steps for the check by hand, or comments on
  the existing one, before it sets `verified`. Without the issue it sets no status. After
  `verified` = success it reruns the failed jobs of `auto-merge.yml` for the head, because a commit
  status starts no workflow.
- `wave`: key `wave_continue`. With `true` the session waits for the merge of every pull request
  of the wave and starts the next wave of `docs/roadmap.md` (approved specs at once, new specs
  through `/roadmap next` and its approval question). A pull request that does not merge stops
  the loop. `roadmap` starts `wave` also for one spec when the key is `true`.
- Session start hook: a line when `human_gate_for` is not `medium`, and the open issues
  `Prüfen: …` by number.
- `harness/policies/human-approval.md`, `harness/policies/auto-merge.md`, `harness/workflow.md`,
  the summaries of `implement` and `wave`: the exempt levels.

## 0.9.0 (2026-11-27)

Dependabot pull requests that merge, and a tested default branch (decision 0022). Found in the
first project with Dependabot for npm and Maven: five update pull requests with the label, none
merged.

Breaking: the new review rule `zeilenende` blocks a pull request that changes a text file stored
with CRLF.

Manual steps after `update.sh`:

- Before the update: `git ls-files --eol | grep 'i/crlf.*attr/text'`. Each file it lists is stored
  with CRLF against `.gitattributes`. Fix them in one pull request: `git add --renormalize <file>`,
  commit, push. Otherwise the next pull request that changes such a file fails `review-rules`.
- `harness/config.yml` (project-owned, `update.sh` shows the diff): the comment above
  `review_rules_disabled` names the new rule. No new key.

Changes:

- `risk-level.sh`: no size escalator for a Dependabot patch or minor update that changes only
  manifests and lock files. A group update with a large lock file diff stays low and merges
  without a person when the gates pass. Major updates stay medium.
- `human-gate.sh`: when the label or an approval passes G2, the output names a missing or failed
  status `ai-review` on the head and the command `/review <n>`.
- Session start hook: lists the open pull requests without `ai-review` = success, with the state
  and the command. One request to GitHub, at most five seconds; without `gh` or network it prints
  nothing.
- `quality-gates.yml`: trigger `workflow_dispatch`. `branch-cleanup.yml` (hourly): job `gates`
  starts it for the head of the default branch when that commit has no run, so a merge through
  auto-merge is tested on the default branch. The job has `actions: write`.
- `review-rules.sh`: rule `zeilenende`, blocking. A changed text file whose content in the head has
  CRLF although `.gitattributes` sets `text` or `text=auto`; the message names
  `git add --renormalize <file>`. CI runs it in `review-rules`, also for Dependabot.

## 0.8.0 (2026-11-23)

Stack versions and security watch (decision 0021). A stack decision takes the newest LTS line from
a lookup on the day; the gate `deps` checks the release lines of the stack against endoflife.date;
a daily run of `deps` on the default branch can be turned on for production.

Breaking: a project with a dependency manifest fails `make deps` until `stack` is filled.

Manual steps after `update.sh`:

- `harness/config.yml` (project-owned, `update.sh` shows the diff): add the keys `stack`,
  `stack_lts_grace_days: 30` and `security_watch: false`. Fill `stack` with one entry
  `"<product> <line>"` per runtime, language, framework, database and base image, with the names
  of <https://endoflife.date> (`harness/scripts/stack-check.sh --latest <product>` prints the
  newest LTS line). Then `make deps`: a line without support needs the upgrade; an older LTS line
  needs the upgrade as its own spec, or an ADR with the reason and `adr:<NNNN>` at the entry.
- `.github/dependabot.yml` (project-owned): add the package ecosystems of the project.
- `harness/scripts/setup-repo.sh` once more: it turns on Dependabot alerts and security updates.
- `.github/actions/setup/action.yml` (project-owned): `jq` must be installed for `deps`; the
  GitHub runners have it.
- With the first production release: `security_watch: true`, and optionally
  `gh secret set SECURITY_WATCH_SLACK_WEBHOOK` with a Slack incoming webhook.

Changes:

- `harness/policies/versions.md` (V1 to V5): newest LTS line, versions from a lookup and not from
  the memory of a model, an ADR with a reason for an older line, the list `stack`, no exception
  for a line without support. `harness/policies/adr.md` has the new condition 7.
- `harness/scripts/stack-check.sh`: the check of `stack`, and `--latest <product>` as the lookup.
  `make deps` runs it after OSV-Scanner.
- `.github/workflows/security-watch.yml`: `make deps` every day on the default branch with
  `security_watch: true`; a finding fails the run and goes to Slack when the secret is set.
- `/roadmap`, `/adr`, `/spec`: versions from the lookup; the skeleton spec fills `stack`, the
  toolchain files and `.github/dependabot.yml`. The architecture review checks V3 and V4.
- `setup-repo.sh`: Dependabot alerts and security updates.

## 0.7.1 (2026-11-12)

`bootstrap.sh` left out every `README.md` below the root since 0.1.0: the exclude meant for the
root README matched at any depth. A new project lacked `harness/README.md`, `docs/specs/`,
`docs/adr/`, `docs/domain/`, `docs/architecture/`, `contracts/` and `project-rules/README.md`.

Manual step for projects bootstrapped with 0.1.0 to 0.7.0:

- Copy the missing `README.md` files of `docs/specs/`, `docs/adr/`, `docs/domain/`,
  `docs/architecture/`, `contracts/` and `project-rules/` from the harness repository, unless the
  project wrote its own. `harness/README.md` comes with `update.sh`.

Changes:

- `bootstrap.sh` anchors the excludes of root files at the root (`/README.md`, `/Makefile`,
  `/AGENTS.md`, ...). A test checks the README files below the root.
- `app-lock.sh`, `specs.sh`, `wave-check.sh`: an option is not taken as the value of another
  option (`--owner --wait 5` is a usage error, exit 2).

## 0.7.0 (2026-11-12)

Roadmap and parallel waves (decisions 0019 and 0020). `/roadmap` turns an overall goal into specs
in waves with one approval, `/wave` implements the specs of a wave at the same time, one worktree
and one `implementer` agent per spec. The plan of a spec starts with a short block
`Entscheidungen` for the person. The state of a spec moves from the table in
`docs/specs/README.md` into its front matter, so parallel branches no longer conflict on it.

Manual steps, all optional until the first `/wave`:

- `docs/specs/README.md` (project-owned): move the state into the specs, once. For each row write
  `pr` (`"#<n>"`), `updated` (column `Stand`) and `note` (column `Notiz`) into the front matter of
  its spec; for each row of `Entscheidungen` add `- [x] <Frage> → <Antwort> (<Wer>, <Datum>)` under
  `## Offene Fragen` of its spec. Then replace the file with the harness copy, which has no tables.
  `make specs` prints the overview; until the move it shows `–` for the PR.
- `docs/specs/0000-template.md` (project-owned, now under `[diff-only]`, so `update.sh` shows the
  diff): the front matter fields `updated`, `pr`, `note`, the block `Entscheidungen` at the start of
  `## Umsetzung`, full paths under `Dateien:`, answered questions kept in the spec.
- `harness/config.yml`: the keys `parallel_max` (default 3) and `worktree_setup` (default
  `make setup`; add the dependency install of the project, a worktree starts without
  `node_modules` or build output).
- `harness/risk-matrix.yml`: the list `wave_exclusive`; without it `contracts/**` and migration
  directories count. Add the generated files of the project.
- `.gitignore`: `.claude/worktrees/`.
- Before the first parallel wave: tests that bind a fixed port follow the new rule T3.6 (Quarkus:
  `quarkus.http.test-port=0`), or an ADR replaces it and `parallel_max` is 1.

Changes:

- Skill `roadmap` with `template.md`: asks about goal, users, non-goals, quality targets and
  constraints, writes `docs/roadmap.md`, ADRs for the basic decisions and the specs of the next
  wave, asks once for approval (G0 for every spec of the wave), commits each spec on its own
  branch, continues with `implement` or `wave`. Wave 1 of a new project is the skeleton alone.
- Skill `wave` and agent `implementer` (`isolation: worktree`): `wave-check.sh` and
  `parallel_max` decide what runs; each worker runs `implement --worker` up to a verified pull
  request; questions come back to the session and go to the person in one question; one summary
  table. Worktrees of merged branches are removed at the next run.
- `harness/scripts/specs.sh` (`make specs`): the spec overview from the front matter; the
  SessionStart hook prints the open specs with it.
- `harness/scripts/wave-check.sh`: compares the paths under `Dateien:` of several specs, the list
  `wave_exclusive`, and reports abbreviated paths.
- `harness/scripts/app-lock.sh`: one lock per repository in the git common directory; `verify` and
  the end-to-end step of `implement` start the application only under it.
- Skill `spec`: numbers count the roadmap and the branches, the block `Entscheidungen` in the plan
  and in the approval summary, full paths, no table row. Skill `implement`: worker mode, state in
  the front matter, stops for a decision the block does not name. Skill `verify`: state in the front
  matter, the lock around the application.
- `harness/testing.md`: T3.6 free ports for tests. `harness/workflow.md`, `harness/README.md`,
  `harness/policies/human-approval.md`: roadmap, waves, state in the front matter.

## 0.6.0 (2026-11-11)

Verification before the merge (decision 0018). `implement` runs `verify` for medium and high risk
once CI passed, `verify` sets the commit status `verified`, and `human-gate` requires it for high
risk (G3). The spec row is `done` before the merge, so no pull request after the merge is needed.

Manual steps, all optional:

- `harness/config.yml` (project-owned, `update.sh` shows the diff): the key `verify_required_for`
  with its comment. Without it the default `high` applies: a high risk pull request needs the
  status `verified` on its head before the label counts. `medium` extends it, `""` switches it off.
- `docs/specs/README.md` (project-owned): the status line without `fertig`, as in the harness copy.
  A row with `fertig` on the default branch becomes `done`.
- A high risk pull request open during the update runs `verify` (`/verify <n>`) before the label.

Changes:

- `human-gate.sh` checks G3 before G2: for the levels in `verify_required_for` the head needs the
  commit status `verified` = `success`; pull requests by bots are exempt. New option
  `--statuses-json` for tests. `auto-merge.yml` gets `statuses: read`.
- `review-status.sh verify --sha --state success|failure --description` sets the status
  `verified`. The guard hook allows it; `set` stays for CI.
- Skill `verify`: before the merge only (an open PR), started by `implement`, after a push of the
  session or by `/verify <n>`. It writes the row as `done` with the PR number (or `in Arbeit`),
  pushes it, runs `review` and sets `verified` on that head; the description names the checked
  commit. Works without a spec and with a decision in the harness repository.
- Skill `implement`: new step 9 `verify` for medium and high risk; low risk writes the row as
  `done` with the PR number. The summary carries the verification.
- Skill `review`: the next step for medium and high risk names `verify` before the label.
- `harness/workflow.md`, `harness/policies/human-approval.md`, `harness/README.md`,
  `docs/specs/README.md`: G3 as the status `verified`; the status `fertig` is gone.
- The help of every script prints its header comment, read by awk instead of fixed line numbers.
  Five scripts printed a line of code or cut the last lines of their header.

## 0.5.1 (2026-11-11)

Fixes `update.sh` on macOS. The Maven wrapper counts as a dependency manifest and no longer trips
the keyword escalator.

Manual steps:

- A project below 0.5.1 runs `update.sh` twice. The first run still uses the old script of the
  project, the second the new one. The old script skips `harness/owned-paths.txt` on macOS, and
  below 0.4.0 also the entries with `*` (`.claude/skills/*/`, `.claude/agents/*.md`). Instead of
  two runs, the script of the harness checkout can run once:
  `<harness>/harness/scripts/update.sh <harness> --target <project>`.
- Optional, for Maven projects: `harness/risk-matrix.yml` (project-owned, `update.sh` shows the
  diff) takes over the wrapper lines of the harness file: under `dependency_manifests`
  `**/.mvn/wrapper/**` instead of `**/.mvn/wrapper/maven-wrapper.properties`, plus `**/mvnw` and
  `**/mvnw.cmd`; the new list `keyword_exempt` with the same three patterns. Without them a
  Dependabot update with a wrapper bump stays medium and a wrapper change by a person can become
  high; nothing breaks.

Changes:

- `update.sh` trims lines with `[[:space:]]`. BSD sed reads `[ \t]` as space, backslash or the
  letter t and cut `harness/owned-paths.txt` to `owned-paths.tx`, so the file was never copied.
- `human-gate.sh`: the message for a label from before the push says that the push time is the
  start of the first workflow run, a few seconds after the push.
- `harness/risk-matrix.yml`: `**/mvnw`, `**/mvnw.cmd` and everything under `**/.mvn/wrapper/` are
  dependency manifests. A Dependabot patch or minor update that also bumps the Maven wrapper stays
  low instead of medium.
- `risk-level.sh` and the new matrix list `keyword_exempt`: added lines in matching files do not
  count for the keyword escalator. The Maven wrapper scripts name `MVNW_PASSWORD` and `tokens` in
  comments and variables; a change that only renormalized `mvnw.cmd` was raised to high.
- `drift.sh`: the header and two tests state what a local run finds. A stale generated file in
  the working tree fails; a regenerated file that is not committed yet passes, CI finds it.

## 0.5.0 (2026-11-11)

A baseline of architecture and test rules, so a project does not start from zero. Decision 0017.

Manual steps after `update.sh`:

- `AGENTS.md`: the line on the baseline under `## Workflow` (`harness/templates/AGENTS.md`).
- `project-rules/testing.md` (project-owned): remove the general rules that are now in
  `harness/testing.md`, keep tools, commands, areas and test data; see the harness template.
- `docs/adr/0000-template.md` (project-owned): add the line `Ersetzt Grundregeln: <Nummern oder
  "keine">` under `Spec:`, as in the harness template.
- Deviations of existing code that the project keeps: one ADR each, with the rule numbers in that
  line.

Changes:

- New `harness/architecture.md` (A1 to A7) and `harness/testing.md` (T1 to T7), harness-owned.
- `harness/policies/adr.md`: a deviation from a baseline rule needs an ADR that names it.
- `spec` and `implement` read the baseline; the architecture review blocks a deviation without
  ADR; the code and security reviews name the rule number.
- `project-rules/testing.md` and `docs/architecture/overview.md` templates point to the baseline
  and keep only project details.

## 0.4.1 (2026-11-11)

Decision 0016.

Changes:

- New `.github/workflows/branch-cleanup.yml`: every hour it deletes the head branch of a pull
  request that a bot merged, when the branch still points to the merged commit and no open pull
  request builds on it. The job `delete-branch` of 0.3.1 never ran (an event of `GITHUB_TOKEN`
  starts no workflow); the job and the `closed` trigger are removed from `auto-merge.yml`.

## 0.4.0 (2026-11-11)

Checks instead of prose: generated files against their source, optional end-to-end tests in CI,
project rules as linter rules with a ratchet, documents that name their sources. Project skills
survive updates. Decisions 0012 to 0015.

Manual steps after `update.sh`:

- Run `harness/scripts/setup-repo.sh` after the merge of the update. The ruleset now requires
  `gates (drift)` and `gates (e2e)`; both pass without running until the project configures them.
- `harness/config.yml` (project-owned, `update.sh` shows the diff): add `e2e_in_ci: false`, and
  `doku` to the comment of `review_rules_disabled`. A project with generated files sets
  `contracts_generate_target` to the make target that writes them; the target must be
  deterministic (`harness/quality-gates.md`).
- `Makefile` (project-owned): add the `e2e` target, a stub or the real suite; optional
  `precommit` (`harness/templates/Makefile`).
- `project-rules/testing.md`: take over the sections Areas, End-to-end and Test data from the
  harness template and fill them.
- `AGENTS.md`: the lines of `## Verification` and the test data line of
  `harness/templates/AGENTS.md`.
- Every clone: `make setup` once, so the git hooks run.
- `.gitattributes`: `update.sh` reports it as missing; copy it from the harness and keep the
  project's own lines (generated paths).

Changes:

- New gate `make drift` (`harness/scripts/drift.sh`): runs the generator target and fails when it
  changed a file. `bootstrap.sh --contracts-target <target>` sets the key.
- New gate `make e2e`, required as `gates (e2e)`, runs in CI only with `e2e_in_ci: true`.
  `implement` writes end-to-end tests for screen criteria when the project has them and runs the
  specs of the touched areas; `/verify` runs them too. New skill `test-data`.
- `project-rules/testing.md` template: test levels with the default stance (public interface, real
  database, doubles only for other systems), areas, end-to-end, test data.
- `harness/scripts/lint-ratchet.sh`: known lint findings per rule in `lint-baseline.txt`, counts may
  only fall. Rules marked `(geprüft: <check>)` are skipped by the reviewer agents.
- New review rule `doku`: a Markdown file with `sources:` globs whose sources changed while it did
  not. `lint-baseline.txt` and `.githooks/` are gate files.
- `update.sh` copies `.claude/skills/*/` and `.claude/agents/*.md` one by one and keeps the skills
  and agents of the project; `[remove]` in `owned-paths.txt` deletes dropped harness paths.
- `.githooks/pre-commit` runs `make precommit` when defined; `make setup` and `bootstrap.sh` set
  `core.hooksPath`. The guard hook denies `--no-verify` and `git commit -n`.
- `.gitattributes` (project-owned, `[diff-only]`): LF for text files.
- The settings template no longer denies edits of `harness/config.yml` and
  `harness/risk-matrix.yml`; both stay high risk, and the rule check in CI reads the config of the
  base branch (`review-rules.sh --config`).
- `/contract` adds the generator target and the config key in the same change when they are
  missing.

## 0.3.1 (2026-11-10)

Changes:

- `auto-merge.yml` deletes the head branch after a merge by `github-actions`; the repository
  setting "Automatically delete head branches" acts only on merges by a person.
- The guard hook denies `bootstrap.sh --github`, because it runs `setup-repo.sh`.
- Note on 0.3.0: its fix of `review-rules.sh` (a decision stands in for a spec id in the title of
  a harness PR) takes effect from the first PR after 0.3.0, because CI runs the rule script of the
  base branch.

## 0.3.0 (2026-11-10)

Fewer interruptions: two decisions per feature (spec approval, label), no review comments.
Decisions 0009, 0010, 0011.

Manual steps after `update.sh`:

- Run `harness/scripts/setup-repo.sh` from the update branch before its merge. The ruleset now
  requires `review-rules` and `ai-review` instead of `review-code`, and pins the Actions checks to
  the GitHub Actions app. Without the new ruleset the update PR waits for `review-code`, which no
  longer exists.
- Copy the Maven and Gradle entries of `dependency_manifests` into `harness/risk-matrix.yml` when
  the project uses them; `update.sh` shows them in the diff of the matrix.
- `AGENTS.md`: the line "Medium and high risk stop after the plan and wait for a person" becomes
  "The person approves the spec with its plan in the session. For medium and high risk the
  person's label on the pull request is the merge decision.", plus the line "After every push to a
  pull request branch, run the skill `review` for it." (`harness/templates/AGENTS.md`).
- Specs in `draft`: add the section `## Umsetzung` before the approval.

Changes:

- `/review` sets the commit status `ai-review` (`harness/scripts/review-status.sh`) and reports
  the findings in the session; no PR comments. Results are kept in `.git/ai-harness/review/`.
  Without a PR number it reviews the local branch before the push.
- `ai-review.yml` keeps one job for the rule check, `review-rules`, which also runs on PR body
  edits, and sets `ai-review` for Dependabot patch and minor updates. `check-review-comment.sh` is
  gone.
- `/spec` writes the implementation plan into the spec (`## Umsetzung`), asks the open questions
  together with the approval, and on approval commits the spec on the feature branch and
  continues with `implement`. G1 is approved with the spec.
- `implement` runs up to a reviewed pull request: gates, review and fixes before the push, PR with
  evidence per criterion, status, CI watch and fixes. It stops only when the change leaves the plan.
- `auto-merge.yml` enables auto-merge for medium and high risk when `human-gate` passes, so the
  label is the merge decision, and never on a branch without required status checks.
- `/verify` and `/risk` write into the PR body instead of comments.
- A PreToolUse hook (`.claude/hooks/guard-bash.sh`) guards Bash: merge, reviews, labels, rulesets,
  secrets, foreign commit statuses, force pushes, pushes to the default branch, `setup-repo.sh`,
  `update.sh` and shell writes to protected paths. The deny rule for `gh pr edit` is gone, so the
  agent writes PR title and body.
- Local gates skip a missing tool with `übersprungen`; CI still fails (`have` in `harness/gates.mk`).
- `bootstrap.sh`: `--source-paths`, `--github owner/name`, no `.DS_Store`. `setup-repo.sh` says
  when the plan lacks rulesets or auto-merge and exits 1.
- Risk matrix: Maven and Gradle files count as dependency manifests.

## 0.2.1 (2026-11-09)

Manual steps after `update.sh`:

- Copy the list `gate_markers` into `harness/risk-matrix.yml`; `update.sh` shows it in the diff of
  the matrix. Without it every pull request gets a blocking finding of the rule `gate`.
- Projects on 0.1: the update pull request runs without rule check and with `human-gate.sh` from
  the pull request, because the base branch has neither yet. Review it by hand before the label.

Changes:

- An approval counts for G2 only from a person with the permission write, maintain or admin
  (collaborators API). Since 0.2.0 approvals also have to be on the head commit and from an
  account of type `User`.
- `review-rules.sh` blocks when the list `gate_markers` is missing or empty.
- `/review` decides the combined agent run by the size of the diff it reviews, the delta for an
  incremental run.
- The rule check in CI takes its scripts only from the base branch and removes a `needs-human`
  label that CI set when no gate finding is left. Decision 0008.

## 0.2.0 (2026-11-09)

Manual steps after `update.sh`:

- Add `human_approval_label: human-approved`, `second_reviewer_for: ""`,
  `review_combined_max_lines: 150` and `review_rules_disabled:` to `harness/config.yml`; remove
  `reviewer_model`. Rerun `harness/scripts/setup-repo.sh`: it creates the label and removes the
  code-owner requirement from the ruleset.
- Apply the new `.github/workflows/auto-merge.yml` by hand when the project keeps it on the deny
  list. `human-gate` now runs `harness/scripts/human-gate.sh` from the base branch (decision 0006).
- Set `cooldown.default-days: 7` in `.github/dependabot.yml`. The semgrep rule
  `dependabot-missing-cooldown` treats smaller values as missing and fails `make sast`.

Changes:

- G2 by label or by an approval of the head commit, decision 0006.
- `/review` replaces `/review-code`, `/review-security` and `/review-architecture`: rule script,
  reviewer agents on Sonnet, incremental runs, decision 0007.
- New scripts `review-rules.sh` and `human-gate.sh`; `ai-review.yml` runs the rule check.
- The PR template has a section `Gate-Änderung`.

## 0.1.0 (2026-11-09)

First version. Workflow with gates G0–G3, risk policy with machine-readable matrix, ADR, human
approval and auto-merge policies, ten skills, three reviewer agents, two hooks, four workflows,
bootstrap, update and setup scripts. Review skills run in the session; CI checks their comments
and runs them itself only with a token secret (decision 0005).
