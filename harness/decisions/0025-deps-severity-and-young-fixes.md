# 0025: Gate deps by severity, and security fixes younger than the release age

Status: accepted, 2026-12-07. Changes 0021.

## Context

Two rules of the harness block each other:

- `harness/quality-gates.md` requires `minimumReleaseAge: 10080` in `pnpm-workspace.yaml`: a new
  version stays out for seven days, so a taken-over package is found before it is installed.
- `make deps` fails for every finding of `osv-scanner`, whatever its severity.

When an advisory is published for a dependency and its fixed version is younger than seven days,
every pull request that changes a dependency manifest fails `deps` until the fixed version is old
enough. In the worst case a project stops for seven days.

Seen on 2026-12-07 in studio-cockpit, spec 0001: `GHSA-3924-r96c-gp9w` in `minimatch 11.0.9`
(transitive through ESLint 10), CVSS 3.7 (low). The fixed version 11.0.10 was published on
2026-11-30 19:39 UTC; the skeleton spec could not pass `deps` before 2026-12-07 19:39 UTC.

`osv-scanner` has no option for a minimum severity. Its JSON output has `max_severity` (the CVSS
score) per group of aliases and the fixed versions per advisory.

## Options

### A: Exclude the fixed version from the release age

The exact version that the advisory names as fixed goes into `minimumReleaseAgeExclude`; the pull
request names the advisory in a line `Gate-Änderung:`.

- Advantages: the fix is in at once. The exclusion covers one version and has no effect after
  seven days.
- Disadvantages: for that one version the protection against a taken-over package is gone. The
  risk is small: the advisory points to the version, and the maintainer of the package published
  it.

### B: Ignore the finding until the fixed version is old enough

An entry in `osv-scanner.toml` with `ignoreUntil` and a reason.

- Advantages: the release age stays untouched.
- Disadvantages: the vulnerable version stays installed. When the entry expires and nobody updated
  the package, the next pull request fails.

### C: Fail only from a severity

`make deps` fails from a CVSS level on; lower findings are a note.

- Advantages: a low finding no longer stops a project.
- Disadvantages: alone it leaves the conflict for findings of the blocking levels. It needs a
  script, because `osv-scanner` has no such option.

### D: Do nothing

- Advantages: no change.
- Disadvantages: a project waits up to seven days, or an agent works around the gate without a
  rule.

## Decision

A and C together (decision of the person in the session, 2026-12-07).

### 1. `harness/scripts/deps-scan.sh`

`make deps` runs `deps-scan.sh` instead of calling `osv-scanner` directly. The script runs
`osv-scanner scan source --recursive --format json`, reads `max_severity` of each group and maps
the CVSS score to a level: low below 4.0, medium from 4.0, high from 7.0, critical from 9.0
(CVSS v3 ranges). `deps_fail_severity` in `harness/config.yml` names the lowest level that fails
the gate: `low`, `medium` (default, also when the key is missing), `high`, `critical`. A finding
without a score, or with a score of 0 or below, fails at every level. The fixed versions are those
of the advisory for the same package, in version order. Each finding is one line: `blockierend` or `Hinweis`, the
id, the level and score, `<package>@<version>`, the fixed versions of the advisory, the lock file.

The exit codes of `osv-scanner` keep their meaning: 128 with "No package sources found" passes,
any other code than 0 and 1 fails with the output. Output without a list `results` fails. An
`osv-scanner` older than 2.7.0 fails the gate, because older versions read only part of a pnpm
lock file of version 9.

### 2. Procedure for a fixed version younger than the release age

`harness/quality-gates.md`, section "Security fix younger than the release age": the exact
version from `behoben in` goes into `minimumReleaseAgeExclude`, the package is updated, the pull
request has the line `Gate-Änderung: <advisory id>, <package>@<version> …`. `implement` follows
the procedure instead of stopping. The code reviewer reports any other entry in the exclude list
as a blocking `security` finding and checks package and version against the advisory; it reads
the advisory only for an id of the form `GHSA-xxxx-xxxx-xxxx`.

The entry is not a gate marker in `harness/risk-matrix.yml` and does not set `needs-human`: the
exclusion is limited to the fix of a published advisory and ends by itself. A project with
`human_gate_for: ""` keeps running.

Not covered: `trustPolicy` (a missing provenance is a signal of a takeover, not of age).

## Consequences

- A low finding does not fail a pull request or the daily run of `security-watch.yml` with the
  default level; it shows as a note. A project that wants every finding to fail sets
  `deps_fail_severity: low`.
- `harness/scripts/deps-scan.sh` is a gate file in `gate-scope.sh`: a change to it runs `deps`.
- `deps` needs `jq` for the vulnerability scan as well; `stack-check.sh` needed it before.
- The setup action template pins osv-scanner v2.7.1 instead of v2.0.2. v2.0.2 read 17 of 435
  packages of the pnpm lock file (version 9) of studio-cockpit, so `deps` in CI passed while the
  local scan with v2.7.0 reported `GHSA-3924-r96c-gp9w`.
- Projects get the script, the gate target and the skill text with `update.sh`. `harness/config.yml`
  is project-owned; without the key the default `medium` applies.
- Not solved here: in a worktree under `.claude/worktrees/` `osv-scanner` reads the `.gitignore`
  of the main checkout, finds no lock file and passes. CI is not affected.

## Open questions

- A lower `deps_fail_severity` in a pull request takes effect in that pull request; the change is
  high risk (`harness/config.yml`) but not a gate marker. Should it be one?
- No check removes an old entry of `minimumReleaseAgeExclude`; it has no effect after seven days.

- Should `deps-scan.sh` run with `--no-ignore` in a worktree, or should worktrees move out of the
  checkout? `--no-ignore` also reads `node_modules/.pnpm/lock.yaml`.
