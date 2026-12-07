#!/usr/bin/env bash
# Tests for the harness scripts and hooks. Plain bash, no test framework needed.
set -u

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../../.." && pwd)
RISK="$ROOT/harness/scripts/risk-level.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
pass=0
fail=0

check() {
  if [ "$2" = "$3" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    echo "FAIL: $1"
    echo "  expected: $2"
    echo "  actual:   $3"
  fi
}

files() {
  printf '%s\n' "$@" > "$TMP/files"
  echo "$TMP/files"
}

level() { "$RISK" --format level "$@"; }

# Level by path
check "docs only is low" low "$(level --files-from "$(files docs/specs/0001-x.md README.md)")"
check "source file is medium" medium "$(level --files-from "$(files src/orders/service.ts)")"
check "contract is high" high "$(level --files-from "$(files contracts/api/orders.yaml)")"
check "auth under src is high" high "$(level --files-from "$(files src/auth/login.ts)")"
check "unknown path is medium" medium "$(level --files-from "$(files something.xyz)")"
check "highest level wins" high "$(level --files-from "$(files docs/a.md src/b.ts contracts/c.json)")"
check "test dir outside src is low" low "$(level --files-from "$(files tests/orders.test.ts)")"
check "workflow is high" high "$(level --files-from "$(files .github/workflows/ci.yml)")"
check "AGENTS.md is high" high "$(level --files-from "$(files AGENTS.md)")"
check "skill file is medium, not low by *.md" medium "$(level --files-from "$(files .claude/skills/spec/SKILL.md)")"
check "empty change is low" low "$(level --files-from "$(files)")"

# Dependency manifests
check "manifest alone is medium" medium "$(level --files-from "$(files package.json pnpm-lock.yaml)")"
check "dependabot patch on manifests is low" low "$(level --files-from "$(files package.json pnpm-lock.yaml)" --dependabot version-update:semver-patch)"
check "dependabot minor on manifests is low" low "$(level --files-from "$(files go.mod go.sum)" --dependabot version-update:semver-minor)"
check "dependabot major stays medium" medium "$(level --files-from "$(files package.json)" --dependabot version-update:semver-major)"
check "dependabot patch with a source file is medium" medium "$(level --files-from "$(files package.json src/a.ts)" --dependabot version-update:semver-patch)"
check "maven manifest is a dependency manifest" low "$(level --files-from "$(files backend/pom.xml)" --dependabot version-update:semver-minor)"
check "gradle wrapper is a dependency manifest" low "$(level --files-from "$(files gradle/wrapper/gradle-wrapper.properties build.gradle.kts)" --dependabot version-update:semver-patch)"
check "maven wrapper scripts are dependency manifests" low "$(level --files-from "$(files backend/mvnw backend/mvnw.cmd backend/.mvn/wrapper/maven-wrapper.properties backend/.mvn/wrapper/maven-wrapper.jar backend/pom.xml)" --dependabot version-update:semver-minor)"
check "manifest with contract is high" high "$(level --files-from "$(files package.json contracts/x.yaml)")"

# Escalators
check "size raises low to medium" medium "$(level --files-from "$(files docs/a.md)" --lines 300)"
check "size below the limit keeps low" low "$(level --files-from "$(files docs/a.md)" --lines 200)"
check "size does not raise medium" medium "$(level --files-from "$(files src/a.ts)" --lines 5000)"
check "size does not raise a dependabot minor group of manifests" low "$(level --files-from "$(files package.json pnpm-lock.yaml backend/pom.xml)" --dependabot version-update:semver-minor --lines 706)"
check "size does not raise a dependabot patch of manifests" low "$(level --files-from "$(files go.mod go.sum)" --dependabot version-update:semver-patch --lines 390)"
check "a large dependabot patch with another file stays medium" medium "$(level --files-from "$(files package.json docs/a.md)" --dependabot version-update:semver-patch --lines 390)"
check "size still applies to manifests changed by a person" medium "$(level --files-from "$(files package.json)" --lines 390)"

cat > "$TMP/diff-src" <<'D'
diff --git a/src/a.ts b/src/a.ts
--- a/src/a.ts
+++ b/src/a.ts
@@ -1 +1,2 @@
 x
+const Password = readSecret();
D
check "keyword in source raises medium to high" high "$(level --files-from "$(files src/a.ts)" --diff-from "$TMP/diff-src")"

cat > "$TMP/diff-doc" <<'D'
diff --git a/docs/a.md b/docs/a.md
--- a/docs/a.md
+++ b/docs/a.md
@@ -1 +1,2 @@
 x
+Never commit a password or token.
D
check "keyword in a low file does not raise" low "$(level --files-from "$(files docs/a.md)" --diff-from "$TMP/diff-doc")"

cat > "$TMP/diff-removed" <<'D'
diff --git a/src/a.ts b/src/a.ts
--- a/src/a.ts
+++ b/src/a.ts
@@ -1,2 +1 @@
 x
-const password = "old";
D
check "keyword in a removed line does not raise" medium "$(level --files-from "$(files src/a.ts)" --diff-from "$TMP/diff-removed")"

cat > "$TMP/diff-wrapper" <<'D'
diff --git a/backend/mvnw.cmd b/backend/mvnw.cmd
--- a/backend/mvnw.cmd
+++ b/backend/mvnw.cmd
@@ -1 +1,2 @@
 x
+@REM   MVNW_USERNAME/MVNW_PASSWORD - user and password for downloading maven
D
check "keyword in a maven wrapper script does not raise" medium "$(level --files-from "$(files backend/mvnw.cmd)" --diff-from "$TMP/diff-wrapper")"
cat "$TMP/diff-src" >> "$TMP/diff-wrapper"
check "keyword in source next to a wrapper still raises" high "$(level --files-from "$(files backend/mvnw.cmd src/a.ts)" --diff-from "$TMP/diff-wrapper")"

cat > "$TMP/diff-skip" <<'D'
diff --git a/tests/a.test.ts b/tests/a.test.ts
--- a/tests/a.test.ts
+++ b/tests/a.test.ts
@@ -1 +1,2 @@
 x
+it.skip("slow", () => {})
D
check "gate marker raises low to medium" medium "$(level --files-from "$(files tests/a.test.ts)" --diff-from "$TMP/diff-skip")"
cat > "$TMP/diff-skip-doc" <<'D'
diff --git a/docs/a.md b/docs/a.md
--- a/docs/a.md
+++ b/docs/a.md
@@ -1 +1,2 @@
 x
+Never write it.skip( in a test.
D
check "gate marker in Markdown does not raise" low "$(level --files-from "$(files docs/a.md)" --diff-from "$TMP/diff-skip-doc")"

# Lines counted from the diff
check "lines are counted from the diff" "1" "$("$RISK" --files-from "$(files src/a.ts)" --diff-from "$TMP/diff-removed" --format json | sed 's/.*"lines":\([0-9]*\).*/\1/')"

# Output formats
out=$("$RISK" --files-from "$(files docs/a.md)" --format json)
check "json has docs_only true" "true" "$(printf '%s' "$out" | sed 's/.*"docs_only":\([a-z]*\).*/\1/')"
out=$("$RISK" --files-from "$(files src/a.ts)" --format json)
check "json has docs_only false" "false" "$(printf '%s' "$out" | sed 's/.*"docs_only":\([a-z]*\).*/\1/')"
if command -v jq >/dev/null 2>&1; then
  check "json is valid" "ok" "$("$RISK" --files-from "$(files 'src/we ird.ts' docs/a.md)" --format json | jq -r 'if .level then "ok" else "bad" end')"
fi
check "markdown starts with a heading" "## Risiko: medium" "$("$RISK" --files-from "$(files src/a.ts)" --format markdown | head -1)"
check "text first line" "risk: high" "$("$RISK" --files-from "$(files contracts/a.yaml)" --format text | head -1)"
check "unknown format exits 2" "2" "$("$RISK" --files-from "$(files a.md)" --format nope >/dev/null 2>&1; echo $?)"

# Hooks
out=$(CLAUDE_PROJECT_DIR="$ROOT" "$ROOT/.claude/hooks/session-context.sh"; echo "exit=$?")
check "session hook exits 0" "exit=0" "$(printf '%s' "$out" | tail -1)"
check "session hook names the harness" "yes" "$(printf '%s' "$out" | grep -q 'AI harness' && echo yes || echo no)"
mkdir -p "$TMP/fakegh"
cat > "$TMP/fakegh/gh" <<'G'
#!/usr/bin/env bash
q=.
data=$FAKE_GH_JSON
[ "$1" = issue ] && data=${FAKE_GH_ISSUES:-/dev/null}
while [ $# -gt 0 ]; do case "$1" in --jq) q="$2"; shift 2 ;; *) shift ;; esac; done
[ -n "${FAKE_GH_SLEEP:-}" ] && sleep "$FAKE_GH_SLEEP"
[ "$data" = /dev/null ] && exit 0
jq -r "$q" "$data"
G
chmod +x "$TMP/fakegh/gh"
cat > "$TMP/prs.json" <<'J'
[{"number":15,"title":"chore(ci): bump","isDraft":false,"statusCheckRollup":[{"__typename":"CheckRun","name":"risk"}]},
 {"number":16,"title":"feat: done","isDraft":false,"statusCheckRollup":[{"__typename":"StatusContext","context":"ai-review","state":"SUCCESS"}]},
 {"number":17,"title":"feat: draft","isDraft":true,"statusCheckRollup":[]},
 {"number":18,"title":"feat: failed","isDraft":false,"statusCheckRollup":[{"__typename":"StatusContext","context":"ai-review","state":"FAILURE"}]}]
J
printf '[{"number":21,"title":"Prüfen: Login (0004, #19)"},{"number":22,"title":"Bug in Prüfen: x"}]\n' > "$TMP/issues.json"
hook() { CLAUDE_PROJECT_DIR="$ROOT" PATH="$TMP/fakegh:$PATH" FAKE_GH_JSON="$TMP/prs.json" FAKE_GH_ISSUES="$TMP/issues.json" "$ROOT/.claude/hooks/session-context.sh"; }
check "session hook names pull requests without ai-review = success" "  #15: ai-review none, /review 15|  #18: ai-review failure, /review 18" "$(hook | grep '#1[5678]' | tr '\n' '|' | sed 's/|$//')"
check "session hook lists the open issues Prüfen by number" "  #21" "$(hook | grep -A1 'check by a person' | tail -1)"
mkdir -p "$TMP/hookroot/harness"
printf 'human_gate_for: ""\n' > "$TMP/hookroot/harness/config.yml"
check "session hook names human_gate_for when it is empty" "yes" "$(CLAUDE_PROJECT_DIR="$TMP/hookroot" "$ROOT/.claude/hooks/session-context.sh" | grep -q 'human_gate_for: "". Risk medium and high merge without the label' && echo yes || echo no)"
printf 'human_gate_for: medium\n' > "$TMP/hookroot/harness/config.yml"
check "session hook is silent about human_gate_for medium" "" "$(CLAUDE_PROJECT_DIR="$TMP/hookroot" "$ROOT/.claude/hooks/session-context.sh" | grep 'human_gate_for' || true)"
check "session hook stays silent when gh does not answer in time" "" "$(FAKE_GH_SLEEP=8 hook | grep 'ai-review' || true)"
out=$(echo '{"hook_event_name":"Stop","stop_hook_active":false}' | CLAUDE_PROJECT_DIR="$ROOT" "$ROOT/.claude/hooks/stop-reminder.sh"; echo "exit=$?")
check "stop hook exits 0" "exit=0" "$(printf '%s' "$out" | tail -1)"
out=$(echo '{"stop_hook_active":true}' | CLAUDE_PROJECT_DIR="$ROOT" "$ROOT/.claude/hooks/stop-reminder.sh")
check "stop hook is silent when already active" "" "$out"

# Bootstrap into a temporary directory
target="$TMP/demo"
"$ROOT/harness/scripts/bootstrap.sh" "$target" --name demo --owner someone --no-git >/dev/null
check "bootstrap copies the workflow" "yes" "$([ -f "$target/harness/workflow.md" ] && echo yes || echo no)"
check "bootstrap uses the template Makefile" "yes" "$(grep -q 'not configured' "$target/Makefile" && echo yes || echo no)"
check "bootstrap replaces the project name" "yes" "$(grep -q '^demo\.' "$target/AGENTS.md" && echo yes || echo no)"
check "bootstrap sets the owner" "yes" "$(grep -q '@someone' "$target/.github/CODEOWNERS" && echo yes || echo no)"
check "bootstrap drops the harness decisions" "no" "$([ -d "$target/harness/decisions" ] && echo yes || echo no)"
check "bootstrap drops the templates" "no" "$([ -d "$target/harness/templates" ] && echo yes || echo no)"
check "bootstrap uses the template settings" "yes" "$(grep -q 'harness/policies' "$target/.claude/settings.json" && echo yes || echo no)"
check "bootstrap writes the version" "$(cat "$ROOT/HARNESS_VERSION")" "$(cat "$target/HARNESS_VERSION")"
check "bootstrapped make test fails on purpose" "no" "$(make -C "$target" test >/dev/null 2>&1 && echo yes || echo no)"
check "bootstrap copies the dotfiles" "yes" "$([ -f "$target/.claude/hooks/guard-bash.sh" ] && [ -f "$target/.github/workflows/ai-review.yml" ] && echo yes || echo no)"
check "bootstrap registers the guard hook" "yes" "$(jq -e '.hooks.PreToolUse[0].hooks[0].command | test("guard-bash")' "$target/.claude/settings.json" >/dev/null && echo yes || echo no)"
check "bootstrap keeps the README files below the root" "yes" "$(for f in harness/README.md docs/specs/README.md docs/adr/README.md docs/domain/README.md docs/architecture/README.md contracts/README.md project-rules/README.md; do [ -f "$target/$f" ] || echo "missing $f"; done | grep -q missing && echo no || echo yes)"
check "bootstrap writes the root README from the template" "# demo" "$(head -1 "$target/README.md")"
check "bootstrap keeps the default source paths" "  - src" "$(awk '/^source_paths:/ { getline; print; exit }' "$target/harness/config.yml")"
src_copy="$TMP/src-copy"
mkdir -p "$src_copy"
rsync -a --exclude .git "$ROOT/" "$src_copy/"
touch "$src_copy/.DS_Store" "$src_copy/harness/.DS_Store"
target2="$TMP/bootstrap-paths"
"$src_copy/harness/scripts/bootstrap.sh" "$target2" --name demo2 --owner someone --no-git --source-paths frontend/src,backend/src/main >/dev/null
check "bootstrap skips .DS_Store" "" "$(find "$target2" -name .DS_Store)"
check "bootstrap writes the source paths" "$(printf '  - frontend/src\n  - backend/src/main')" "$(awk '/^source_paths:/ { f = 1; next } f && /^[ \t]*-/ { print; next } f { exit }' "$target2/harness/config.yml")"
check "bootstrap keeps the key after the source paths" "yes" "$(grep -q '^contracts_generate_target:' "$target2/harness/config.yml" && echo yes || echo no)"
check "bootstrap rejects a bad --github" "2" "$("$ROOT/harness/scripts/bootstrap.sh" "$TMP/x" --name x --github 'not a repo' >/dev/null 2>&1; echo $?)"
check "bootstrapped make help works" "yes" "$(make -C "$target" help 2>/dev/null | grep -q 'sast' && echo yes || echo no)"
check "bootstrapped make help lists drift" "yes" "$(make -C "$target" help 2>/dev/null | grep -q 'drift' && echo yes || echo no)"
check "bootstrap lets agents edit the config and the risk matrix" "0" "$(jq '[.permissions.deny[] | select(test("config.yml|risk-matrix.yml"))] | length' "$target/.claude/settings.json")"
check "bootstrap leaves the generator empty by default" 'contracts_generate_target: ""' "$(grep '^contracts_generate_target:' "$target/harness/config.yml")"
target3="$TMP/bootstrap-contracts"
"$ROOT/harness/scripts/bootstrap.sh" "$target3" --name demo3 --owner someone --no-git --contracts-target contracts >/dev/null
check "bootstrap writes the contracts target" "contracts_generate_target: contracts" "$(grep '^contracts_generate_target:' "$target3/harness/config.yml")"
check "bootstrapped make help lists e2e and setup" "yes" "$(make -C "$target" help 2>/dev/null | grep -q 'e2e' && make -C "$target" help 2>/dev/null | grep -q 'setup' && echo yes || echo no)"
check "bootstrapped make e2e passes without tests" "0" "$(make -C "$target" e2e >/dev/null 2>&1; echo $?)"
check "bootstrap copies the baseline" "yes" "$([ -f "$target/harness/architecture.md" ] && [ -f "$target/harness/testing.md" ] && echo yes || echo no)"
check "the baseline is harness-owned" "2" "$(grep -cxE 'harness/(architecture|testing)\.md' "$ROOT/harness/owned-paths.txt")"
check "bootstrap copies the git hooks and attributes" "yes" "$([ -x "$target/.githooks/pre-commit" ] && [ -f "$target/.gitattributes" ] && echo yes || echo no)"
target4="$TMP/bootstrap-git"
"$ROOT/harness/scripts/bootstrap.sh" "$target4" --name demo4 --owner someone >/dev/null
check "bootstrap points git to the hooks" ".githooks" "$(git -C "$target4" config core.hooksPath)"
check "bootstrap rejects a contracts target that is no make target" "2" "$("$ROOT/harness/scripts/bootstrap.sh" "$TMP/y" --name y --no-git --contracts-target '-f x' >/dev/null 2>&1; echo $?)"

# Update from the harness into the bootstrapped project
echo "changed" >> "$target/harness/workflow.md"
echo "changed" >> "$target/harness/owned-paths.txt"
"$ROOT/harness/scripts/update.sh" "$ROOT" --target "$target" >/dev/null
check "update restores an owned file" "no" "$(grep -q '^changed$' "$target/harness/workflow.md" && echo yes || echo no)"
check "update copies a path that ends in t" "no" "$(grep -q '^changed$' "$target/harness/owned-paths.txt" && echo yes || echo no)"
check "update keeps project-owned files" "yes" "$(grep -q '^demo\.' "$target/AGENTS.md" && echo yes || echo no)"
mkdir -p "$target/.claude/skills/orders-area"
printf -- '---\nname: orders-area\n---\n' > "$target/.claude/skills/orders-area/SKILL.md"
printf 'project agent\n' > "$target/.claude/agents/orders-reviewer.md"
echo "changed" >> "$target/.claude/skills/review/SKILL.md"
mkdir -p "$target/.claude/skills/old-harness-skill"
up_src="$TMP/update-src"
rsync -a --exclude .git "$ROOT/" "$up_src/"
echo "notes" > "$up_src/harness/notes.txt"
printf '[copy]\n\tharness/notes.txt \t=>\t tools/notes.txt \t\n[remove]\n.claude/skills/old-harness-skill/\nsrc/\n' >> "$up_src/harness/owned-paths.txt"
mkdir -p "$target/src"
"$up_src/harness/scripts/update.sh" "$up_src" --target "$target" >/dev/null
check "update keeps a skill of the project" "yes" "$([ -f "$target/.claude/skills/orders-area/SKILL.md" ] && echo yes || echo no)"
check "update keeps an agent of the project" "yes" "$([ -f "$target/.claude/agents/orders-reviewer.md" ] && echo yes || echo no)"
check "update restores a harness skill" "no" "$(grep -q '^changed$' "$target/.claude/skills/review/SKILL.md" && echo yes || echo no)"
check "update deletes a path under [remove]" "no" "$([ -d "$target/.claude/skills/old-harness-skill" ] && echo yes || echo no)"
check "update never removes a project path" "yes" "$([ -d "$target/src" ] && echo yes || echo no)"
check "update trims spaces and tabs around src => dst" "notes" "$(cat "$target/tools/notes.txt" 2>/dev/null)"

# Human gate
HG="$ROOT/harness/scripts/human-gate.sh"
SHA_A=1111111111111111111111111111111111111111
SHA_B=2222222222222222222222222222222222222222
gate_cfg() {
  printf 'human_approval_label: %s\nsecond_reviewer_for: %s\n' "$1" "$2" > "$TMP/gate.yml"
  if [ $# -gt 2 ]; then printf 'verify_required_for: %s\n' "$3" >> "$TMP/gate.yml"; fi
  echo "$TMP/gate.yml"
}
printf '{"state":"success","statuses":[{"context":"ai-review","state":"success"},{"context":"verified","state":"success"}]}\n' > "$TMP/verified-ok.json"
printf '{"state":"failure","statuses":[{"context":"ai-review","state":"success"},{"context":"verified","state":"failure"}]}\n' > "$TMP/verified-failed.json"
printf '{"state":"success","statuses":[{"context":"ai-review","state":"success"}]}\n' > "$TMP/verified-none.json"
echo '[]' > "$TMP/no-reviews.json"
printf '[{"commit_id":"%s","user":{"login":"reviewer","type":"User"},"author_association":"COLLABORATOR","state":"APPROVED"}]\n' "$SHA_A" > "$TMP/approved-a.json"
printf '[{"commit_id":"%s","user":{"login":"reviewer","type":"User"},"author_association":"COLLABORATOR","state":"APPROVED"}]\n' "$SHA_B" > "$TMP/approved-b.json"
printf '[{"commit_id":"%s","user":{"login":"author","type":"User"},"author_association":"OWNER","state":"APPROVED"}]\n' "$SHA_A" > "$TMP/approved-self.json"
printf '[{"commit_id":"%s","user":{"login":"reviewer","type":"User"},"author_association":"COLLABORATOR","state":"APPROVED"},{"commit_id":"%s","user":{"login":"reviewer","type":"User"},"author_association":"COLLABORATOR","state":"CHANGES_REQUESTED"}]\n' "$SHA_A" "$SHA_A" > "$TMP/approved-then-changes.json"
printf '[{"event":"labeled","label":{"name":"human-approved"},"actor":{"type":"User"},"created_at":"2026-11-09T12:00:00Z"}]\n' > "$TMP/label-user-noon.json"
printf '[{"event":"labeled","label":{"name":"human-approved"},"actor":{"type":"Bot"},"created_at":"2026-11-09T12:00:00Z"}]\n' > "$TMP/label-bot-noon.json"
printf '[{"commit_id":"%s","user":{"login":"stranger","type":"User"},"author_association":"NONE","state":"APPROVED"}]\n' "$SHA_A" > "$TMP/approved-stranger.json"
printf '[{"commit_id":"%s","user":{"login":"app","type":"Bot"},"author_association":"COLLABORATOR","state":"APPROVED"}]\n' "$SHA_A" > "$TMP/approved-bot.json"
gate() { "$HG" --pr 7 --sha "$SHA_A" --author author --events-json "$TMP/label-user-noon.json" --statuses-json "$TMP/verified-ok.json" --pushed-at 2026-11-09T11:00:00Z --permissions "reviewer=write,author=admin,stranger=read,app=write,reader=read" "$@" >/dev/null 2>&1 && echo pass || echo fail; }
printf '[{"commit_id":"%s","user":{"login":"reader","type":"User"},"author_association":"MEMBER","state":"APPROVED"}]\n' "$SHA_A" > "$TMP/approved-reader.json"
c=$(gate_cfg human-approved '""')
check "gate: low passes without anything" pass "$(gate --level low --config "$c" --labels "" --reviews-json "$TMP/no-reviews.json")"
check "gate: medium without label or review fails" fail "$(gate --level medium --config "$c" --labels "" --reviews-json "$TMP/no-reviews.json")"
check "gate: label by a person after the push passes" pass "$(gate --level high --config "$c" --labels "risk:high,human-approved" --reviews-json "$TMP/no-reviews.json")"
check "gate: label from before the push fails" fail "$(gate --level high --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json" --pushed-at 2026-11-09T13:00:00Z)"
check "gate: a label from before the push explains the push time" yes "$("$HG" --pr 7 --sha "$SHA_A" --author author --level high --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json" --events-json "$TMP/label-user-noon.json" --statuses-json "$TMP/verified-ok.json" --pushed-at 2026-11-09T13:00:00Z --permissions "author=admin" 2>&1 | grep -q "first workflow run" && echo yes || echo no)"
check "gate: label set by a bot fails" fail "$(gate --level medium --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json" --events-json "$TMP/label-bot-noon.json")"
check "gate: approval by another person on the head commit passes" pass "$(gate --level high --config "$c" --labels "" --reviews-json "$TMP/approved-a.json")"
check "gate: approval on an older commit does not count" fail "$(gate --level high --config "$c" --labels "" --reviews-json "$TMP/approved-b.json")"
check "gate: approval by an account without write access does not count" fail "$(gate --level high --config "$c" --labels "" --reviews-json "$TMP/approved-stranger.json")"
check "gate: approval by a member with read permission does not count" fail "$(gate --level high --config "$c" --labels "" --reviews-json "$TMP/approved-reader.json")"
check "gate: approval by a bot does not count" fail "$(gate --level high --config "$c" --labels "" --reviews-json "$TMP/approved-bot.json")"
check "gate: approval by the author does not count" fail "$(gate --level high --config "$c" --labels "" --reviews-json "$TMP/approved-self.json")"
check "gate: changes requested after approval does not count" fail "$(gate --level high --config "$c" --labels "" --reviews-json "$TMP/approved-then-changes.json")"
c=$(gate_cfg human-approved high)
check "gate: second reviewer for high ignores the label" fail "$(gate --level high --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json")"
check "gate: second reviewer for high accepts an approval" pass "$(gate --level high --config "$c" --labels "" --reviews-json "$TMP/approved-a.json")"
check "gate: second reviewer for high keeps the label for medium" pass "$(gate --level medium --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json")"
c=$(gate_cfg human-approved High)
check "gate: unknown second_reviewer_for fails closed" fail "$(gate --level medium --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json")"
c=$(gate_cfg '""' '""')
check "gate: switched-off label needs an approval" fail "$(gate --level medium --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json")"
c=$(gate_cfg 'risk:high' '""')
check "gate: label named like a CI label is refused" fail "$(gate --level medium --config "$c" --labels risk:high --reviews-json "$TMP/no-reviews.json")"
printf 'doc_language: de\n' > "$TMP/gate-empty.yml"
check "gate: missing keys fall back to the label human-approved" pass "$(gate --level medium --config "$TMP/gate-empty.yml" --labels human-approved --reviews-json "$TMP/no-reviews.json")"
c=$(gate_cfg human-approved '""')
check "gate G3: high without the status verified fails" fail "$(gate --level high --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json" --statuses-json "$TMP/verified-none.json")"
check "gate G3: high with verified = failure fails" fail "$(gate --level high --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json" --statuses-json "$TMP/verified-failed.json")"
check "gate G3: the message names /verify" yes "$("$HG" --pr 7 --sha "$SHA_A" --author author --level high --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json" --statuses-json "$TMP/verified-none.json" 2>&1 | grep -q '/verify 7' && echo yes || echo no)"
check "gate G3: an approval does not replace verified" fail "$(gate --level high --config "$c" --labels "" --reviews-json "$TMP/approved-a.json" --statuses-json "$TMP/verified-none.json")"
check "gate G3: medium without verified passes by default" pass "$(gate --level medium --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json" --statuses-json "$TMP/verified-none.json")"
check "gate G3: a pull request by a bot is exempt" pass "$(gate --level high --config "$c" --author "dependabot[bot]" --labels human-approved --reviews-json "$TMP/no-reviews.json" --statuses-json "$TMP/verified-none.json")"
check "gate G3: low never needs verified" pass "$(gate --level low --config "$(gate_cfg human-approved '""' medium)" --labels "" --reviews-json "$TMP/no-reviews.json" --statuses-json "$TMP/verified-none.json")"
c=$(gate_cfg human-approved '""' medium)
check "gate G3: verify_required_for medium covers medium" fail "$(gate --level medium --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json" --statuses-json "$TMP/verified-none.json")"
check "gate G3: verify_required_for medium passes with verified" pass "$(gate --level medium --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json")"
c=$(gate_cfg human-approved '""' '""')
check "gate G3: verify_required_for empty switches it off" pass "$(gate --level high --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json" --statuses-json "$TMP/verified-none.json")"
c=$(gate_cfg human-approved '""' High)
check "gate G3: unknown verify_required_for fails closed" fail "$(gate --level medium --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json")"
printf '{"state":"success","statuses":[{"context":"verified","state":"success"}]}\n' > "$TMP/review-none.json"
printf '{"state":"failure","statuses":[{"context":"ai-review","state":"failure"}]}\n' > "$TMP/review-failed.json"
c=$(gate_cfg human-approved '""')
gate_out() { "$HG" --pr 7 --sha "$SHA_A" --author author --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json" --events-json "$TMP/label-user-noon.json" --pushed-at 2026-11-09T11:00:00Z --permissions "author=admin" "$@" 2>&1; }
check "gate: the label passes without the status ai-review" pass "$(gate --level medium --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json" --statuses-json "$TMP/review-none.json")"
check "gate: the label names a missing ai-review and /review" yes "$(gate_out --level high --statuses-json "$TMP/review-none.json" | grep -q 'no status ai-review.*/review 7' && echo yes || echo no)"
check "gate: the label names a failed ai-review" yes "$(gate_out --level medium --statuses-json "$TMP/review-failed.json" | grep -q 'ai-review = failure' && echo yes || echo no)"
check "gate: no note with ai-review = success" "" "$(gate_out --level medium --statuses-json "$TMP/verified-ok.json" | grep 'ai-review' || true)"
check "gate: an approval names a missing ai-review" yes "$(gate_out --level medium --labels "" --reviews-json "$TMP/approved-a.json" --permissions "reviewer=write" --statuses-json "$TMP/review-none.json" | grep -q 'no status ai-review' && echo yes || echo no)"
gate_for_cfg() {
  printf 'human_approval_label: human-approved\nsecond_reviewer_for: %s\nverify_required_for: high\nhuman_gate_for: %s\n' "$2" "$1" > "$TMP/gate-for.yml"
  echo "$TMP/gate-for.yml"
}
c=$(gate_for_cfg '""' '""')
check "gate 0023: human_gate_for empty passes medium without label when verified" pass "$(gate --level medium --config "$c" --labels "" --reviews-json "$TMP/no-reviews.json")"
check "gate 0023: human_gate_for empty passes high without label when verified" pass "$(gate --level high --config "$c" --labels "" --reviews-json "$TMP/no-reviews.json")"
check "gate 0023: an exempt medium level needs verified although verify_required_for is high" fail "$(gate --level medium --config "$c" --labels "" --reviews-json "$TMP/no-reviews.json" --statuses-json "$TMP/verified-none.json")"
check "gate 0023: the message names human_gate_for" yes "$("$HG" --pr 7 --sha "$SHA_A" --author author --level medium --config "$c" --labels "" --statuses-json "$TMP/verified-none.json" 2>&1 | grep -q 'human_gate_for exempts' && echo yes || echo no)"
check "gate 0023: verified = failure fails an exempt level" fail "$(gate --level high --config "$c" --labels "" --reviews-json "$TMP/no-reviews.json" --statuses-json "$TMP/verified-failed.json")"
check "gate 0023: needs-human puts G2 back" fail "$(gate --level medium --config "$c" --labels "needs-human" --reviews-json "$TMP/no-reviews.json")"
check "gate 0023: needs-human with the label of a person passes" pass "$(gate --level medium --config "$c" --labels "needs-human,human-approved" --reviews-json "$TMP/no-reviews.json")"
check "gate 0023: the key applies to an author outside the allowlist" pass "$(gate --level medium --config "$c" --author stranger --labels "" --reviews-json "$TMP/no-reviews.json")"
check "gate 0023: a bot passes an exempt level without verified" pass "$(gate --level high --config "$c" --author "dependabot[bot]" --labels "" --reviews-json "$TMP/no-reviews.json" --statuses-json "$TMP/verified-none.json")"
c=$(gate_for_cfg high '""')
check "gate 0023: human_gate_for high exempts medium" pass "$(gate --level medium --config "$c" --labels "" --reviews-json "$TMP/no-reviews.json")"
check "gate 0023: human_gate_for high keeps G2 for high" fail "$(gate --level high --config "$c" --labels "" --reviews-json "$TMP/no-reviews.json")"
c=$(gate_for_cfg medium '""')
check "gate 0023: human_gate_for medium keeps G2 for medium" fail "$(gate --level medium --config "$c" --labels "" --reviews-json "$TMP/no-reviews.json")"
check "gate 0023: a missing key keeps G2" fail "$(gate --level medium --config "$TMP/gate-empty.yml" --labels "" --reviews-json "$TMP/no-reviews.json")"
c=$(gate_for_cfg Medium '""')
check "gate 0023: an unknown value fails closed" fail "$(gate --level medium --config "$c" --labels human-approved --reviews-json "$TMP/no-reviews.json")"
c=$(gate_for_cfg '""' high)
check "gate 0023: second_reviewer_for high is checked first" fail "$(gate --level high --config "$c" --labels "" --reviews-json "$TMP/no-reviews.json")"
check "gate 0023: second_reviewer_for high leaves medium exempt" pass "$(gate --level medium --config "$c" --labels "" --reviews-json "$TMP/no-reviews.json")"
check "gate: bad sha is a usage error" "2" "$("$HG" --level medium --pr 7 --sha abc --author author >/dev/null 2>&1; echo $?)"

# Review rules, in a temporary project repository
RR="$TMP/rr"
mkdir -p "$RR/harness/scripts" "$RR/docs/specs" "$RR/docs/adr" "$RR/src" "$RR/contracts"
cp "$ROOT/harness/scripts/review-rules.sh" "$ROOT/harness/scripts/risk-level.sh" "$RR/harness/scripts/"
cp "$ROOT/harness/risk-matrix.yml" "$RR/harness/"
printf 'doc_language: de\ndefault_branch: main\nsource_paths:\n  - src\nlow_risk_max_lines: 200\nreview_rules_disabled:\n' > "$RR/harness/config.yml"
printf -- '---\nid: "0001"\nstatus: approved\nadrs: []\n---\n\n# Probe\n\n## Akzeptanzkriterien\n\n| Nr | Kriterium | Prüfung |\n|---|---|---|\n| A1 | x | Test |\n| A2 | y | Test |\n\n## Contracts\n\nkeine\n' > "$RR/docs/specs/0001-probe.md"
printf -- '---\nid: "0002"\nstatus: draft\n---\n\n# Draft\n' > "$RR/docs/specs/0002-draft.md"
printf '# 0001: Choice\n\nStatus: accepted\n\n## Kontext\n\nold text\n' > "$RR/docs/adr/0001-choice.md"
printf 'export const a = 1\n' > "$RR/src/a.ts"
rrgit() { git -C "$RR" -c user.email=t@example.com -c user.name=t "$@"; }
rrgit init -q -b main && rrgit add -A && rrgit commit -q -m base
rrgit checkout -q -b change
rr() {
  git -C "$RR" add -A
  git -C "$RR" diff --name-only main > "$TMP/rr.files"
  git -C "$RR" diff main > "$TMP/rr.diff"
  printf '%s\n' "$RR_BODY" > "$TMP/rr.body"
  "$RR/harness/scripts/review-rules.sh" --files-from "$TMP/rr.files" --diff-from "$TMP/rr.diff" \
    --body-from "$TMP/rr.body" --title "$RR_TITLE" --author "${RR_AUTHOR:-dev}" --base-ref main --format tsv 2>/dev/null || true
}
rule_rows() { printf '%s\n' "$1" | awk -F'\t' -v r="$2" '$1 == r { print $4 }' | sort -u | tr '\n' ' ' | sed 's/ $//'; }
RR_BODY=$'| A1 | test a |\n| A2 | test b |'
RR_TITLE="feat: probe (0001)"
printf 'export const a = 2\n' > "$RR/src/a.ts"
out=$(rr)
check "rules: approved spec, criteria covered, clean code has no findings" "" "$out"
RR_BODY='| A1 | test a |'
check "rules: criterion without evidence blocks" "ja" "$(rule_rows "$(rr)" kriterium)"
RR_TITLE="feat: probe"
RR_BODY=""
check "rules: medium without spec blocks" "ja" "$(rule_rows "$(rr)" spec)"
check "rules: dependabot needs no spec" "" "$(RR_AUTHOR=app/dependabot rule_rows "$(RR_AUTHOR=app/dependabot rr)" spec)"
RR_TITLE="feat: draft (0002)"
check "rules: draft spec blocks" "ja" "$(rule_rows "$(rr)" spec)"
RR_TITLE="feat: missing (0009)"
check "rules: a named spec that does not exist blocks" "ja" "$(rule_rows "$(rr)" spec)"
mkdir -p "$RR/harness/templates" "$RR/harness/decisions"
printf '# 0009: Probe\n\nStatus: accepted\n' > "$RR/harness/decisions/0009-probe.md"
check "rules: harness repo, a decision of the PR stands in for the spec of the title" "" "$(rule_rows "$(rr)" spec)"
rm -rf "$RR/harness/templates" "$RR/harness/decisions"
rrgit checkout -q main -- src/a.ts
printf 'more\n' >> "$RR/docs/guide.md"
RR_TITLE="docs: guide"
check "rules: low without spec does not block" "nein" "$(rule_rows "$(rr)" spec)"
rm -f "$RR/docs/guide.md"
RR_TITLE="feat: probe (0001)"
RR_BODY=$'| A1 | t |\n| A2 | t |'
printf 'export const a = 1\n// explain the value\n' > "$RR/src/a.ts"
check "rules: comment in source is reported, not blocking" "nein" "$(rule_rows "$(rr)" kommentar)"
printf 'doc_language: de\nsource_paths:\n  - src\nreview_rules_disabled:\n  - kommentar\n' > "$RR/harness/config.yml"
check "rules: disabled rule is skipped" "" "$(rule_rows "$(rr)" kommentar)"
rrgit checkout -q main -- harness/config.yml
printf 'review_rules_disabled:\n  - kommentar\n' > "$TMP/rr-base-config.yml"
rr >/dev/null
check "rules: --config replaces the config of the checkout" "" "$(rule_rows "$("$RR/harness/scripts/review-rules.sh" --files-from "$TMP/rr.files" --diff-from "$TMP/rr.diff" --body-from "$TMP/rr.body" --title "$RR_TITLE" --base-ref main --config "$TMP/rr-base-config.yml" --format tsv 2>/dev/null || true)" kommentar)"
printf 'export const a = 1\nit.skip("slow", () => {})\n' > "$RR/src/a.ts"
check "rules: switched-off test without reason blocks" "ja" "$(rule_rows "$(rr)" gate)"
RR_BODY=$'| A1 | t |\n| A2 | t |\nGate-Änderung: upstream outage, ticket 12'
check "rules: switched-off test with reason does not block" "nein" "$(rule_rows "$(rr)" gate)"
check "rules: gate change asks for a person" "true" "$("$RR/harness/scripts/review-rules.sh" --files-from "$TMP/rr.files" --diff-from "$TMP/rr.diff" --body-from "$TMP/rr.body" --title "$RR_TITLE" --base-ref main --format json 2>/dev/null | jq -r .needs_human)"
rrgit checkout -q main -- src/a.ts
printf '  - %s\n' "'eslint-disable'" >> "$RR/harness/risk-matrix.yml"
check "rules: the pattern list in the risk matrix is no switched-off check" "" "$(rule_rows "$(rr)" gate)"
rrgit checkout -q main -- harness/risk-matrix.yml
awk '/^gate_markers:/ { exit } { print }' "$ROOT/harness/risk-matrix.yml" > "$RR/harness/risk-matrix.yml"
check "rules: a missing gate_markers list blocks" "ja" "$(rule_rows "$(rr)" gate)"
rrgit checkout -q main -- harness/risk-matrix.yml
RR_BODY=$'| A1 | t |\n| A2 | t |'
printf 'openapi: 3.1.0\n' > "$RR/contracts/api.yaml"
out=$(rr)
check "rules: high risk without ADR blocks" "ja" "$(rule_rows "$out" adr)"
check "rules: contract change with spec Contracts 'keine' blocks" "ja" "$(rule_rows "$out" contract)"
RR_BODY=$'| A1 | t |\n| A2 | t |\nADR: docs/adr/0001-choice.md'
check "rules: linked ADR satisfies the ADR rule" "" "$(rule_rows "$(rr)" adr)"
rm -f "$RR/contracts/api.yaml"
printf '# 0001: Choice\n\nStatus: superseded by 0002\n\n## Kontext\n\nold text\n' > "$RR/docs/adr/0001-choice.md"
check "rules: status line change of an accepted ADR is allowed" "" "$(rule_rows "$(rr)" entscheidung)"
printf '# 0001: Choice\n\nStatus: accepted\n\n## Kontext\n\nnew text\n' > "$RR/docs/adr/0001-choice.md"
check "rules: content change of an accepted ADR blocks" "ja" "$(rule_rows "$(rr)" entscheidung)"
rrgit checkout -q main -- docs/adr/0001-choice.md
printf '// Code generated by tool. DO NOT EDIT.\nexport const g = 1\n' > "$RR/src/gen.ts"
check "rules: generated file is reported" "nein" "$(rule_rows "$(rr)" generiert)"
printf '# Shared targets. Owned by the harness; do not edit in a project.\nx:\n' > "$RR/src/gen.ts"
check "rules: a lower-case do-not-edit note is not a generated file" "" "$(rule_rows "$(rr)" generiert)"
rm -f "$RR/src/gen.ts"
printf -- '---\nsources: [src/**]\n---\n\n# Rules\n' > "$RR/docs/rules.md"
printf -- '---\nsources:\n  - "contracts/**"\n---\n\n# API\n' > "$RR/docs/api.md"
printf -- '---\nsources: []\n---\n\n# Empty\n' > "$RR/docs/empty.md"
rrgit add -A && rrgit commit -q -m docs && rrgit branch -f main HEAD
printf 'export const a = 3\n' > "$RR/src/a.ts"
check "rules: a changed source names its document" "docs/rules.md" "$(rr | awk -F'\t' '$1 == "doku" { print $2 }')"
printf 'more\n' >> "$RR/docs/rules.md"
check "rules: a document changed with its source is not named" "" "$(rule_rows "$(rr)" doku)"
rrgit checkout -q main -- docs/rules.md
printf 'openapi: 3.1.0\n' > "$RR/contracts/api.yaml"
check "rules: sources as a list" "docs/api.md docs/rules.md" "$(rr | awk -F'\t' '$1 == "doku" { print $2 }' | sort | tr '\n' ' ' | sed 's/ $//')"
rm -f "$RR/contracts/api.yaml"
rrgit checkout -q main -- src/a.ts
printf 'no-console 3\n' > "$RR/lint-baseline.txt"
check "rules: the lint baseline is a gate file" "nein" "$(rule_rows "$(rr)" gate)"
rm -f "$RR/lint-baseline.txt"

# Review rule zeilenende, in its own repository: a CRLF file committed before .gitattributes
EL="$TMP/el"
mkdir -p "$EL/harness/scripts" "$EL/backend"
cp "$ROOT/harness/scripts/review-rules.sh" "$ROOT/harness/scripts/risk-level.sh" "$EL/harness/scripts/"
cp "$ROOT/harness/risk-matrix.yml" "$EL/harness/"
printf 'doc_language: de\nreview_rules_disabled:\n' > "$EL/harness/config.yml"
elgit() { git -C "$EL" -c user.email=t@example.com -c user.name=t -c core.autocrlf=false "$@"; }
elgit init -q -b main && elgit add -A && elgit commit -q -m base
elgit checkout -q -b change
printf '@echo off\r\nexit 0\r\n' > "$EL/backend/mvnw.cmd"
printf 'a\r\nb\r\n' > "$EL/backend/notes.bin"
printf '\000\r\n' > "$EL/backend/data.dat"
printf 'plain\n' > "$EL/backend/lf.txt"
elgit add -A && elgit commit -q -m crlf
printf '* text=auto eol=lf\n*.cmd text eol=crlf\n*.bin -text\n' > "$EL/.gitattributes"
elgit add .gitattributes && elgit commit -q -m attributes
git -C "$EL" diff --name-only main > "$TMP/el.files"
git -C "$EL" diff main > "$TMP/el.diff"
el() { "$EL/harness/scripts/review-rules.sh" --files-from "$TMP/el.files" --diff-from "$TMP/el.diff" --title "chore: bump" --author "dependabot[bot]" --level low --base-ref main "$@" --format tsv 2>/dev/null || true; }
out=$(el --head-ref change)
check "rules: CRLF in a text file blocks" "ja" "$(rule_rows "$out" zeilenende)"
check "rules: zeilenende names the file and the fix" "yes" "$(printf '%s\n' "$out" | grep -q 'zeilenende	backend/mvnw.cmd	.*git add --renormalize backend/mvnw.cmd' && echo yes || echo no)"
check "rules: zeilenende skips -text, binary content and LF files" "1" "$(printf '%s\n' "$out" | grep -c '^zeilenende')"
check "rules: zeilenende reads the index without a head" "ja" "$(rule_rows "$(el)" zeilenende)"
printf 'doc_language: de\nreview_rules_disabled:\n  - zeilenende\n' > "$EL/harness/config.yml"
check "rules: zeilenende can be switched off" "" "$(rule_rows "$(el --head-ref change)" zeilenende)"
printf 'doc_language: de\nreview_rules_disabled:\n' > "$EL/harness/config.yml"
elgit add --renormalize . && elgit commit -q -m renormalize
git -C "$EL" diff --name-only main > "$TMP/el.files"
check "rules: zeilenende passes after git add --renormalize" "" "$(rule_rows "$(el --head-ref change)" zeilenende)"

# Guard hook (.claude/hooks/guard-bash.sh)
GUARD="$ROOT/.claude/hooks/guard-bash.sh"
GR="$TMP/guard"
mkdir -p "$GR/.claude" "$GR/harness"
printf 'default_branch: main\n' > "$GR/harness/config.yml"
printf '{"permissions":{"deny":["Edit(./AGENTS.md)","Edit(./harness/policies/**)","Bash(gh pr merge*)"]}}\n' > "$GR/.claude/settings.json"
guard() {
  printf '%s' "$1" | jq -Rs '{tool_name: "Bash", tool_input: {command: .}}' \
    | CLAUDE_PROJECT_DIR="$GR" "$GUARD" | jq -r '.hookSpecificOutput.permissionDecision // empty' | grep . || echo allow
}
while IFS='|' read -r expected command; do
  [ -n "$command" ] || continue
  actual=$(guard "$command")
  check "guard: $command" "$expected" "$actual"
done <<'G'
deny|gh pr merge 5 --squash
deny|git commit --no-verify -m x
deny|git commit -n -m x
deny|git push --no-verify origin feat/x
deny|git commit -nm x
deny|git -c core.hooksPath=/dev/null commit -m x
deny|git config core.hooksPath /tmp/none
allow|git config core.hooksPath .githooks
allow|git config --get core.hooksPath
deny|git -c core.hooksPath=/dev/null commit -m "git config --get x"
allow|git commit -m x
allow|git commit --amend --no-edit
deny|cd /x && gh pr review 5 --approve
deny|gh label create x
deny|gh pr edit 5 --add-label human-approved
deny|gh pr edit 5 --add-label=human-approved
deny|gh pr edit 5 --remove-label needs-human
deny|gh pr create --title x --body-file b -l human-approved
deny|gh issue edit 5 --add-label x
deny|gh api -X POST repos/o/r/issues/5/labels -f labels[]=x
deny|gh api graphql -f query=x
deny|gh api -X PUT repos/o/r/rulesets/1 --input r.json
deny|gh api -X PUT repos/o/r/pulls/5/merge
deny|gh api repos/o/r/statuses/abc -f state=success -f context=human-gate
deny|gh api repos/o/r/statuses/abc -f state=success -f context=ai-review
deny|harness/scripts/review-status.sh set --sha abc --state success --description x
deny|gh api repos/o/r/statuses/abc -f state=success -f context=verified
deny|gh -R o/r pr merge 5
deny|gh --repo=o/r pr review 5 --approve
deny|git -C . push --force origin feat/x
deny|git -C /repo push origin main
deny|N=5; gh api -X PUT repos/o/r/pulls/$N/merge
deny|gh api -X PATCH repos/o/r/issues/5 --input body.json
deny|gh api repos/o/r/issues/5 -f state=closed
deny|gh api repos/o/r/statuses/abc -fstate=success -fcontext=ai-review
deny|gh api -XPOST repos/o/r/statuses/abc
deny|gh api -X post repos/o/r/statuses/abc
deny|gh api -X POST repos/o/r/statuses/abc -X GET
deny|gh auth token
deny|gh secret set X
deny|gh repo edit --enable-auto-merge
deny|curl -X POST https://api.github.com/repos/o/r/issues/5/labels
deny|git push --force origin feat/x
deny|git push -f origin feat/x
deny|git push --force-with-lease origin feat/x
deny|git push origin +feat/x
deny|git push origin main
deny|git push origin HEAD:main
deny|echo x > AGENTS.md
deny|echo x >> ./AGENTS.md
deny|sed -i '' s/a/b/ AGENTS.md
deny|cat new.md | tee harness/policies/risk.md
deny|cp /tmp/x harness/policies/risk.md
deny|git checkout origin/main -- AGENTS.md
deny|harness/scripts/setup-repo.sh
deny|./harness/scripts/update.sh ../ai-harness
deny|harness/scripts/bootstrap.sh ../demo --name demo --github o/demo
deny|bash harness/scripts/human-gate.sh --level medium --pr 5 --remove-stale
allow|gh pr edit 5 --title "feat: x" --body-file /tmp/body.md
allow|gh pr create --title x --body-file b --base main
allow|gh pr view 5 --json labels
allow|gh api repos/o/r/pulls/5
allow|gh api repos/o/r/commits/abc/statuses
allow|gh api repos/o/r/issues/5/comments
allow|gh api -X GET search/issues -f q=repo:o/r
allow|gh api -X PATCH repos/o/r/pulls/5 --input body.json
allow|git push -u origin feat/x
allow|git push --follow-tags origin feat/main-fix
allow|cat AGENTS.md 2>/dev/null
allow|sed -i '' s/a/b/ harness/templates/AGENTS.md
allow|git add AGENTS.md && git commit -F /tmp/msg
allow|grep -n policies harness/policies/risk.md > /tmp/out
allow|harness/scripts/review-status.sh publish --sha abc
allow|harness/scripts/review-status.sh verify --sha abc --state success --description x
allow|harness/scripts/bootstrap.sh ../demo --name demo --source-paths src
G
check "guard: heredoc body is not matched" "allow" "$(guard "$(printf 'cat > doc.md <<'"'"'X'"'"'\ngh pr merge --auto runs in auto-merge.yml\nX\n')")"
check "guard: python write to a protected path" "deny" "$(guard "$(printf 'python3 - <<X\nopen("AGENTS.md", "w").write("x")\nX\n')")"
check "guard: commands after a heredoc are matched" "deny" "$(guard "$(printf 'cat > a <<X\ntext\nX\ngh pr merge 5\n')")"
mkdir -p "$TMP/nojq"
for tool in bash cat awk sed tr grep git env; do ln -s "$(command -v "$tool")" "$TMP/nojq/$tool"; done
nojq() { printf '%s' "$1" | jq -Rs '{tool_name: "Bash", tool_input: {command: .}}' > "$TMP/nojq.json"; PATH="$TMP/nojq" CLAUDE_PROJECT_DIR="$GR" bash "$GUARD" < "$TMP/nojq.json" | grep -o '"permissionDecision":"deny"' || echo allow; }
check "guard: without jq gh is blocked" '"permissionDecision":"deny"' "$(nojq 'gh pr merge 5')"
check "guard: without jq other commands pass" "allow" "$(nojq 'ls -la')"
check "guard: without jq a tab does not hide git" '"permissionDecision":"deny"' "$(nojq "$(printf 'git\tpush origin main')")"
git -C "$GR" init -q -b main
check "guard: bare push on the default branch" "deny" "$(guard 'git push')"
git -C "$GR" checkout -q -b feat/x
check "guard: bare push on a feature branch" "allow" "$(guard 'git push')"

# Review status: results of the gates in CI (decision 0024)
printf '{"check_runs":[{"name":"gates (test)","status":"completed","app":{"slug":"github-actions"},"conclusion":"failure","completed_at":"2026-11-27T09:00:00Z"},{"name":"gates (test)","status":"completed","app":{"slug":"github-actions"},"conclusion":"success","completed_at":"2026-11-27T10:00:00Z"},{"name":"gates (lint)","status":"completed","app":{"slug":"github-actions"},"conclusion":"failure","completed_at":"2026-11-27T10:00:00Z"},{"name":"gates (sast)","status":"in_progress","conclusion":null,"completed_at":null}]}\n' > "$TMP/rs-checks.json"
out=$("$ROOT/harness/scripts/review-status.sh" gates --sha "$SHA_A" --checks-json "$TMP/rs-checks.json" | tr '\t\n' ':,')
check "status gates: newest completed result per gate, none without one" "test:success,typecheck:none,lint:failure,sast:none,deps:none,drift:none," "$out"

# Review status (harness/scripts/review-status.sh)
RS="$ROOT/harness/scripts/review-status.sh"
c1=1111111111111111111111111111111111111111
c2=2222222222222222222222222222222222222222
c3=3333333333333333333333333333333333333333
SR="$TMP/status-repo"
mkdir -p "$SR" "$TMP/bin"
git -C "$SR" init -q
printf '# no header\n' > "$TMP/no-header.md"
(cd "$SR" && "$RS" save --sha "$c1" --file "$TMP/no-header.md" >/dev/null 2>&1)
check "status: save rejects a result without header" "2" "$?"
printf '<!-- ai-review state=failure level=medium reviews=code,security blocking=1 notes=2 -->\n\n1. a.ts:3\n' > "$TMP/result.md"
(cd "$SR" && "$RS" save --sha "$c1" --file "$TMP/result.md" >/dev/null)
check "status: load returns the saved result" "1. a.ts:3" "$(cd "$SR" && "$RS" load --sha "$c1" | tail -1)"
(cd "$SR" && "$RS" load --sha "$c3" >/dev/null 2>&1)
check "status: load without a result exits 1" "1" "$?"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" > "%s"\n' "$TMP/gh-args" > "$TMP/bin/gh"
chmod +x "$TMP/bin/gh"
(cd "$SR" && PATH="$TMP/bin:$PATH" "$RS" publish --sha "$c1" --repo o/r >/dev/null)
check "status: publish sets the state from the header" "state=failure" "$(grep '^state=' "$TMP/gh-args")"
check "status: publish uses the context ai-review" "context=ai-review" "$(grep '^context=' "$TMP/gh-args")"
check "status: publish describes the reviews" "description=Code, Sicherheit: 1 blockierend, 2 Hinweise" "$(grep '^description=' "$TMP/gh-args")"
printf '%s\n' "$c1" "$c2" "$c3" > "$TMP/commits"
check "status: last finds the newest commit with a saved result" "$c1" "$(cd "$SR" && "$RS" last --commits-from "$TMP/commits")"
(cd "$SR" && "$RS" save --sha "$c2" --file "$TMP/result.md" >/dev/null)
check "status: last prefers the newer commit" "$c2" "$(cd "$SR" && "$RS" last --commits-from "$TMP/commits")"
printf '%s\n' "$c3" > "$TMP/commits3"
check "status: last prints nothing without a saved result" "" "$(cd "$SR" && "$RS" last --commits-from "$TMP/commits3")"
(cd "$SR" && PATH="$TMP/bin:$PATH" "$RS" publish --sha "$c1" --repo o/r --note "übernommen von 2222222" >/dev/null)
check "status: publish puts the note first" "description=übernommen von 2222222; Code, Sicherheit: 1 blockierend, 2 Hinweise" "$(grep '^description=' "$TMP/gh-args")"

(cd "$SR" && PATH="$TMP/bin:$PATH" "$RS" verify --sha "$c1" --state success --description "2026-11-11, geprüft auf 2222222" --repo o/r >/dev/null)
check "status: verify uses the context verified" "context=verified" "$(grep '^context=' "$TMP/gh-args")"
check "status: verify sets the given state" "state=success" "$(grep '^state=' "$TMP/gh-args")"
check "status: verify refuses pending" "2" "$(cd "$SR" && PATH="$TMP/bin:$PATH" "$RS" verify --sha "$c1" --state pending --description x --repo o/r >/dev/null 2>&1; echo $?)"
check "status: verify needs a description" "2" "$(cd "$SR" && PATH="$TMP/bin:$PATH" "$RS" verify --sha "$c1" --state failure --repo o/r >/dev/null 2>&1; echo $?)"

# Help of every script: the header comment, nothing of the code
for s in "$ROOT"/harness/scripts/*.sh; do
  want=$(awk 'NR > 1 && /^#/ { n++; next } NR > 1 { exit } END { print n + 0 }' "$s")
  got=$("$s" --help 2>/dev/null | wc -l | tr -d ' ')
  check "help of ${s##*/} prints its header" "$want" "$got"
  check "help of ${s##*/} prints no code" "no" "$("$s" --help 2>/dev/null | grep -q 'set -euo' && echo yes || echo no)"
done

# Drift of generated files (harness/scripts/drift.sh)
DR="$TMP/drift"
mkdir -p "$DR/harness/scripts"
cp "$ROOT/harness/scripts/drift.sh" "$DR/harness/scripts/"
cat > "$DR/Makefile" <<'MK'
same: ; @printf 'v1\n' > gen.txt
changed: ; @printf 'v2\n' > gen.txt
added: ; @printf 'x\n' > extra.txt
broken: ; @exit 3
MK
printf 'contracts_generate_target: ""\n' > "$DR/harness/config.yml"
printf 'v1\n' > "$DR/gen.txt"
drgit() { git -C "$DR" -c user.email=t@example.com -c user.name=t "$@"; }
drgit init -q -b main && drgit add -A && drgit commit -q -m base
drift() {
  printf 'contracts_generate_target: %s\n' "$1" > "$DR/harness/config.yml"
  "$DR/harness/scripts/drift.sh" > "$TMP/drift.out" 2>&1
  echo $?
}
check "drift: no generator passes" "0" "$(drift '""')"
check "drift: no generator says so" "yes" "$(grep -q 'kein Generator' "$TMP/drift.out" && echo yes || echo no)"
check "drift: --print-target prints nothing without a generator" "" "$("$DR/harness/scripts/drift.sh" --print-target)"
check "drift: generator output equal to the commit passes" "0" "$(drift same)"
check "drift: --print-target prints the target" "same" "$("$DR/harness/scripts/drift.sh" --print-target)"
check "drift: a changed generated file fails" "1" "$(drift changed)"
check "drift: names the changed file" "  gen.txt" "$(grep '^  ' "$TMP/drift.out")"
check "drift: leaves the new output in the working tree" "v2" "$(cat "$DR/gen.txt")"
check "drift: a second run on the regenerated tree passes" "0" "$(drift changed)"
drgit checkout -q -- gen.txt
printf 'stale\n' > "$DR/gen.txt"
check "drift: a stale uncommitted generated file fails" "1" "$(drift same)"
check "drift: a regenerated file not committed yet passes locally" "0" "$(drift same)"
drgit checkout -q -- gen.txt
check "drift: a new generated file fails" "1" "$(drift added)"
check "drift: names the new file" "  extra.txt" "$(grep '^  ' "$TMP/drift.out")"
rm -f "$DR/extra.txt"
printf 'local work\n' > "$DR/notes.txt"
check "drift: other uncommitted files do not count" "0" "$(drift same)"
rm -f "$DR/notes.txt"
check "drift: a failing generator fails" "1" "$(drift broken)"
check "drift: a target that is no make target is a usage error" "2" "$(drift '-f')"

# Lint ratchet (harness/scripts/lint-ratchet.sh)
LR="$ROOT/harness/scripts/lint-ratchet.sh"
BL="$TMP/lint-baseline.txt"
printf 'no-console 3\nno-any 1\n' > "$BL"
ratchet() { printf '%b' "$1" | "$LR" --baseline "$BL" "${@:2}" >/dev/null 2>&1; echo $?; }
check "ratchet: equal counts pass" "0" "$(ratchet 'no-console 3\nno-any 1\n')"
check "ratchet: a higher count fails" "1" "$(ratchet 'no-console 4\nno-any 1\n')"
check "ratchet: a new rule with findings fails" "1" "$(ratchet 'no-console 3\nno-any 1\nno-eval 1\n')"
check "ratchet: a lower count passes" "0" "$(ratchet 'no-console 2\n')"
check "ratchet: --update refuses a higher count" "1" "$(ratchet 'no-console 5\n' --update)"
check "ratchet: --update lowers" "0" "$(ratchet 'no-console 2\n' --update)"
check "ratchet: the lowered baseline" "no-console 2" "$(grep -v '^#' "$BL")"
rm -f "$BL"
check "ratchet: --update writes the first baseline" "0" "$(ratchet 'no-any 7\n' --update)"
check "ratchet: the first baseline" "no-any 7" "$(grep -v '^#' "$BL")"
check "ratchet: an unknown argument is a usage error" "2" "$(ratchet '' --bad)"

# Git hook (.githooks/pre-commit)
HK="$TMP/hook-repo"
mkdir -p "$HK"
cp -R "$ROOT/.githooks" "$HK/"
printf 'precommit: ; @touch ran.marker\n' > "$HK/Makefile"
hkgit() { git -C "$HK" -c user.email=t@example.com -c user.name=t "$@"; }
hkgit init -q -b main && hkgit config core.hooksPath .githooks && hkgit add -A && hkgit commit -q -m one
check "hook: pre-commit runs make precommit" "yes" "$([ -f "$HK/ran.marker" ] && echo yes || echo no)"
rm -f "$HK/ran.marker"
printf 'other: ; @true\n' > "$HK/Makefile"
hkgit add -A && hkgit commit -q -m two
check "hook: no precommit target, no run" "no" "$([ -f "$HK/ran.marker" ] && echo yes || echo no)"
printf 'include missing.mk\nprecommit: ; @true\n' > "$HK/Makefile"
hkgit add -A
check "hook: a broken Makefile stops the commit" "1" "$(hkgit commit -q -m broken >/dev/null 2>&1; echo $?)"
printf 'precommit: ; @exit 1\n' > "$HK/Makefile"
hkgit add -A
check "hook: a failing precommit stops the commit" "1" "$(hkgit commit -q -m three >/dev/null 2>&1; echo $?)"

# Spec overview (harness/scripts/specs.sh)
SPECS="$ROOT/harness/scripts/specs.sh"
SD="$TMP/specs"
mkdir -p "$SD"
printf -- '---\nid: "0000"\ntitle: <Titel>\nstatus: draft\n---\n' > "$SD/0000-template.md"
printf -- '---\nid: "0001"\ntitle: Artikel anlegen\nstatus: done\nrisk: high\npr: 3\nupdated: 2026-11-10\ncreated: 2026-11-09\nnote: alle Kriterien erfüllt\n---\n\n# A\n' > "$SD/0001-artikel.md"
printf -- '---\nid: "0002"\ntitle: "Filter | Suche"\nstatus: approved\nrisk: medium\npr: ""\ncreated: 2026-11-11\n---\n\n# B\n' > "$SD/0002-filter.md"
printf '# Ohne Frontmatter\n' > "$SD/0003-ohne.md"
out=$("$SPECS" --dir "$SD")
check "specs: header and one row per spec, no template" "5" "$(printf '%s\n' "$out" | wc -l | tr -d ' ')"
check "specs: a done row with PR, Stand and note" "| 0001 | Artikel anlegen | high | done | #3 | 2026-11-10 | alle Kriterien erfüllt |" "$(printf '%s\n' "$out" | grep '^| 0001')"
check "specs: quotes go, a bar is escaped, created stands in for updated" '| 0002 | Filter \| Suche | medium | approved | – | 2026-11-11 | – |' "$(printf '%s\n' "$out" | grep '^| 0002')"
check "specs: a file without front matter keeps its number" "| 0003 | – | – | – | – | – | – |" "$(printf '%s\n' "$out" | grep '^| 0003')"
check "specs: --open leaves out done" "no" "$("$SPECS" --open --dir "$SD" | grep -q '^| 0001' && echo yes || echo no)"
check "specs: an empty directory prints nothing" "" "$(mkdir -p "$TMP/nospecs" && "$SPECS" --dir "$TMP/nospecs")"
check "specs: a missing directory exits 0" "0" "$("$SPECS" --dir "$TMP/missing" >/dev/null 2>&1; echo $?)"
check "specs: an unknown argument exits 2" "2" "$("$SPECS" --bad >/dev/null 2>&1; echo $?)"
check "specs: --dir needs a value" "2" "$("$SPECS" --dir >/dev/null 2>&1; echo $?)"
check "specs: --dir does not take an option" "2" "$("$SPECS" --dir --open >/dev/null 2>&1; echo $?)"
SC="$TMP/session-project"
mkdir -p "$SC/harness/scripts" "$SC/docs"
cp "$SPECS" "$SC/harness/scripts/"
cp -R "$SD" "$SC/docs/specs"
echo 9.9.9 > "$SC/HARNESS_VERSION"
out=$(CLAUDE_PROJECT_DIR="$SC" "$ROOT/.claude/hooks/session-context.sh")
check "session hook lists an open spec" "yes" "$(printf '%s\n' "$out" | grep -q '^| 0002' && echo yes || echo no)"
check "session hook leaves out a done spec" "no" "$(printf '%s\n' "$out" | grep -q '^| 0001' && echo yes || echo no)"

# Wave check (harness/scripts/wave-check.sh)
WC="$ROOT/harness/scripts/wave-check.sh"
WD="$TMP/wave"
mkdir -p "$WD"
plan() { # <file> <id> <Dateien lines...>; ^ stands for a backtick
  local f="$1" id="$2"; shift 2
  { printf -- '---\nid: "%s"\nstatus: approved\n---\n\n# S\n\n## Scope\n\n- ^src/scope-only.ts^ nicht im Plan\n\n## Umsetzung\n\nEntscheidungen:\n\n- keine\n\nDateien:\n\n' "$id"
    printf '%s\n' "$@"
    printf '\nSchritte:\n\n- ^src/step-only.ts^ zuerst\n\n## Offene Fragen\n\n- [ ] ^src/question.ts^?\n'; } | tr '^' '\140' > "$WD/$f"
}
plan a.md 0011 '- ^src/a.ts^: neu, Komponente' '- ^contracts/api.yaml^: ändern' '- ^gen/x.ts^, ^gen/y.ts^: generiert über ^make contracts^'
plan b.md 0012 '- ^src/b.ts^: neu' '- ^contracts/other.yaml^: neu'
plan c.md 0013 '- ^src/a.ts^: ändern'
plan d.md 0014 '- ^.../Foo.java^: ändern' '- ^src/d.ts|html|css^: neu' '- ^src/ok.ts^: neu'
plan f.md 0016 '- ^src/f.ts^: neu' '- ^src/scope-only.ts^: nein, nur im Scope erwähnt' 
printf -- '---\nid: "0015"\n---\n\n# E\n\n## Umsetzung\n\nSchritte:\n\n1. etwas\n' > "$WD/e.md"
wc_out() { "$WC" "$@" 2>&1; echo "exit=$?"; }
check "wave: separate specs pass" "ok: 2 specs, no overlap|exit=0" "$(wc_out "$WD/a.md" "$WD/f.md" | tr '\n' '|' | sed 's/|$//')"
check "wave: the same path is an overlap" "overlap	0011	0013	src/a.ts" "$(wc_out "$WD/a.md" "$WD/c.md" | grep '^overlap')"
check "wave: two contract changes are exclusive" "exclusive	0011	0012	contracts/**" "$(wc_out "$WD/a.md" "$WD/b.md" | grep '^exclusive')"
check "wave: findings exit 1" "exit=1" "$(wc_out "$WD/a.md" "$WD/b.md" | tail -1)"
check "wave: every path before the colon, none after it" "gen/x.ts gen/y.ts" "$(plan g.md 0017 '- ^gen/x.ts^, ^gen/y.ts^: auch' && wc_out "$WD/a.md" "$WD/g.md" | awk -F'\t' '$1 == "overlap" { print $4 }' | tr '\n' ' ' | sed 's/ $//')"
check "wave: abbreviated and alternative paths are unchecked" "unchecked	0014	.../Foo.java|unchecked	0014	src/d.ts|html|css" "$(wc_out "$WD/d.md" "$WD/f.md" | grep '^unchecked' | tr '\n' '|' | sed 's/|$//')"
check "wave: a spec without Dateien" "no-paths	0015" "$(wc_out "$WD/e.md" "$WD/f.md" | grep '^no-paths')"
check "wave: scope, steps and questions are not the plan" "ok: 2 specs, no overlap" "$(plan h.md 0018 '- ^src/step-only.ts^: neu' '- ^src/question.ts^: neu' && wc_out "$WD/h.md" "$WD/a.md" | sed -n 1p)"
printf 'wave_exclusive:\n' > "$TMP/matrix-noexcl.yml"
check "wave: an empty wave_exclusive turns the default off" "exit=0" "$(wc_out --matrix "$TMP/matrix-noexcl.yml" "$WD/a.md" "$WD/b.md" | tail -1)"
printf 'wave_exclusive:\n  - "src/b.ts"\n  - "src/f.ts"\n' > "$TMP/matrix-excl.yml"
check "wave: a project list replaces the default" "exit=0" "$(wc_out --matrix "$TMP/matrix-excl.yml" "$WD/b.md" "$WD/f.md" | tail -1)"
plan i.md 0019 '- ^src/app/^: neu, ganzes Verzeichnis'
plan j.md 0020 '- ^src/app/x.ts^: ändern' '- ^./src/f.ts^: ändern'
check "wave: a directory overlaps the files in it" "overlap	0019	0020	src/app/" "$(wc_out "$WD/i.md" "$WD/j.md" | grep '^overlap')"
check "wave: a leading ./ is dropped" "overlap	0016	0020	src/f.ts" "$(wc_out "$WD/f.md" "$WD/j.md" | grep '^overlap')"
check "wave: --matrix needs a value" "2" "$("$WC" "$WD/a.md" "$WD/b.md" --matrix >/dev/null 2>&1; echo $?)"
check "wave: one spec is a usage error" "2" "$("$WC" "$WD/a.md" >/dev/null 2>&1; echo $?)"
check "wave: a missing spec is a usage error" "2" "$("$WC" "$WD/a.md" "$WD/nope.md" >/dev/null 2>&1; echo $?)"

# Application lock (harness/scripts/app-lock.sh)
AL="$ROOT/harness/scripts/app-lock.sh"
LR="$TMP/lock-repo"
mkdir -p "$LR"
git -C "$LR" init -q -b main && git -C "$LR" -c user.email=t@example.com -c user.name=t commit -q --allow-empty -m one
git -C "$LR" worktree add -q "$TMP/lock-wt" -b other 2>/dev/null
lock() { local d="$1"; shift; (cd "$d" && "$AL" "$@" >/dev/null 2>&1); echo $?; }
check "lock: the first owner takes it" "0" "$(lock "$LR" acquire --owner a)"
check "lock: another worktree sees the owner" "a" "$(cd "$TMP/lock-wt" && "$AL" status | cut -d' ' -f1)"
check "lock: another owner is refused" "1" "$(lock "$TMP/lock-wt" acquire --owner b)"
check "lock: the owner takes it again" "0" "$(lock "$LR" acquire --owner a)"
check "lock: another owner cannot release it" "1" "$(lock "$TMP/lock-wt" release --owner b)"
check "lock: the owner releases it" "0" "$(lock "$LR" release --owner a)"
check "lock: free after the release" "free" "$(cd "$LR" && "$AL" status)"
check "lock: free again for another owner" "0" "$(lock "$TMP/lock-wt" acquire --owner b)"
check "lock: a stale lock is taken over" "0" "$(lock "$LR" acquire --owner c --stale 0)"
check "lock: the new owner after a takeover" "c" "$(cd "$LR" && "$AL" status | cut -d' ' -f1)"
LOCKLINK="$LR/.git/ai-harness/app.lock"
rm -f "$LOCKLINK" && ln -s "1:old/branch" "$LOCKLINK"
check "lock: a lock older than 60 minutes is taken over" "0" "$(lock "$TMP/lock-wt" acquire --owner d)"
check "lock: the owner after the old lock" "d" "$(cd "$LR" && "$AL" status | cut -d' ' -f1)"
rm -f "$LOCKLINK" && ln -s "$(date +%s):feat/0001-x" "$LOCKLINK"
check "lock: a branch name with a slash is the owner" "feat/0001-x" "$(cd "$LR" && "$AL" status | cut -d' ' -f1)"
check "lock: a fresh lock of another owner stays" "1" "$(lock "$LR" acquire --owner e)"
rm -f "$LOCKLINK" && ln -s "garbage" "$LOCKLINK"
check "lock: a lock without a readable time is taken over" "0" "$(lock "$LR" acquire --owner f)"
check "lock: no renamed link is left behind" "" "$(find "$LR/.git/ai-harness" -name 'app.lock.stale.*')"
check "lock: --owner needs a value" "2" "$(lock "$LR" acquire --owner)"
check "lock: an option is not a value" "2" "$(lock "$LR" acquire --owner --wait 5)"
check "lock: --owner is required" "2" "$(lock "$LR" acquire)"
check "lock: outside git is a usage error" "2" "$(lock "$TMP/nospecs" status)"
check "lock: an unknown command is a usage error" "2" "$(lock "$LR" grab --owner a)"

# Gate scope (harness/scripts/gate-scope.sh, decision 0024)
GS="$ROOT/harness/scripts/gate-scope.sh"
printf 'contracts_generate_target: ""\ne2e_in_ci: false\n' > "$TMP/gs-off.yml"
printf 'contracts_generate_target: generate\ne2e_in_ci: true\n' > "$TMP/gs-on.yml"
gs() { local g=$1; shift; "$GS" --gate "$g" --config "$TMP/gs-on.yml" "$@" 2>&1 | cut -c1-4; }
gsf() { printf '%s\n' "$@" > "$TMP/gs.files"; echo "$TMP/gs.files"; }
f=$(gsf docs/specs/0001-x.md README.md)
for g in test typecheck deps drift e2e; do check "scope: documents only skip $g" "skip" "$(gs $g --files-from "$f")"; done
for g in lint sast; do check "scope: documents only run $g" "run" "$(gs $g --files-from "$f")"; done
f=$(gsf src/a.ts docs/a.md)
for g in test typecheck lint sast drift e2e; do check "scope: code runs $g" "run" "$(gs $g --files-from "$f")"; done
check "scope: code without a manifest skips deps" "skip" "$(gs deps --files-from "$f")"
check "scope: a lock file runs deps" "run" "$(gs deps --files-from "$(gsf src/a.ts frontend/pnpm-lock.yaml)")"
check "scope: a pom runs deps" "run" "$(gs deps --files-from "$(gsf backend/pom.xml)")"
check "scope: the config runs deps (stack list)" "run" "$(gs deps --files-from "$(gsf harness/config.yml)")"
check "scope: osv-scanner.toml runs deps" "run" "$(gs deps --files-from "$(gsf osv-scanner.toml)")"
check "scope: the risk matrix runs deps" "run" "$(gs deps --files-from "$(gsf harness/risk-matrix.yml)")"
check "scope: a workflow runs deps" "run" "$(gs deps --files-from "$(gsf .github/workflows/quality-gates.yml)")"
check "scope: the Makefile runs deps" "run" "$(gs deps --files-from "$(gsf Makefile)")"
check "scope: the deps scan script runs deps" "run" "$(gs deps --files-from "$(gsf harness/scripts/deps-scan.sh)")"
check "scope: a push to the default branch runs deps" "run" "$(gs deps --event push --files-from "$(gsf src/a.ts)")"
check "scope: a dispatch runs test for documents" "run" "$(gs test --event workflow_dispatch --files-from "$(gsf README.md)")"
check "scope: drift without a generator skips" "skip" "$(gs drift --config "$TMP/gs-off.yml" --files-from "$(gsf src/a.ts)")"
check "scope: e2e without e2e_in_ci skips" "skip" "$(gs e2e --config "$TMP/gs-off.yml" --event push)"
check "scope: the config of the pull request may switch e2e on" "run" "$(gs e2e --config "$TMP/gs-off.yml" --pr-config "$TMP/gs-on.yml" --files-from "$(gsf src/a.ts)")"
check "scope: the config of the pull request cannot switch drift off" "run" "$(gs drift --config "$TMP/gs-on.yml" --pr-config "$TMP/gs-off.yml" --files-from "$(gsf src/a.ts)")"
check "scope: an unknown gate is a usage error" "2" "$("$GS" --gate build >/dev/null 2>&1; echo $?)"
check "scope: --since needs --head" "2" "$("$GS" --gate test --since 1111111111111111111111111111111111111111 >/dev/null 2>&1; echo $?)"
GSR="$TMP/gsr"
mkdir -p "$GSR/src" "$GSR/docs/specs"
gsgit() { git -C "$GSR" -c user.email=t@example.com -c user.name=t "$@"; }
gsgit init -q -b main
printf 'a\n' > "$GSR/src/a.ts"; gsgit add -A; gsgit commit -q -m code
code=$(gsgit rev-parse HEAD)
printf 'done\n' > "$GSR/docs/specs/0001-x.md"; gsgit add -A; gsgit commit -q -m spec
docs=$(gsgit rev-parse HEAD)
printf 'b\n' > "$GSR/src/a.ts"; gsgit add -A; gsgit commit -q -m code2
code2=$(gsgit rev-parse HEAD)
printf '{"check_runs":[{"name":"gates (test)","status":"completed","app":{"slug":"github-actions"},"conclusion":"success","completed_at":"2026-11-27T10:00:00Z"},{"name":"gates (deps)","status":"completed","app":{"slug":"github-actions"},"conclusion":"failure","completed_at":"2026-11-27T10:00:00Z"}]}\n' > "$TMP/gs-checks.json"
f=$(gsf src/a.ts docs/specs/0001-x.md frontend/pnpm-lock.yaml)
since() { gs "$1" --root "$GSR" --matrix "$ROOT/harness/risk-matrix.yml" --files-from "$f" --checks-json "$TMP/gs-checks.json" --since "$2" --head "$3"; }
check "scope: a documents push takes over a passed check" "skip" "$(since test "$code" "$docs")"
check "scope: a documents push does not take over a failed check" "run" "$(since deps "$code" "$docs")"
check "scope: a documents push without a check before runs" "run" "$(since typecheck "$code" "$docs")"
check "scope: a code push runs" "run" "$(since test "$docs" "$code2")"
check "scope: a force push (no ancestor) runs" "run" "$(since test "$code2" "$docs")"
check "scope: lint runs after a documents push" "run" "$(since lint "$code" "$docs")"
check "scope: the takeover names the commit" "yes" "$("$GS" --gate test --config "$TMP/gs-on.yml" --root "$GSR" --files-from "$f" --checks-json "$TMP/gs-checks.json" --since "$code" --head "$docs" | grep -q "passed on ${code:0:7}" && echo yes || echo no)"
check "scope: a manifest under docs/ is not a document" "run" "$(gs deps --files-from "$(gsf docs/site/package.json README.md)")"
check "scope: a gate file under docs/ is not a document" "run" "$(gs test --files-from "$(gsf docs/build.mk)")"
printf '{"check_runs":[{"name":"gates (test)","status":"completed","app":{"slug":"other-app"},"conclusion":"success","completed_at":"2026-11-27T10:00:00Z"}]}\n' > "$TMP/gs-foreign.json"
check "scope: a check of another app is not taken over" "run" "$(gs test --root "$GSR" --matrix "$ROOT/harness/risk-matrix.yml" --files-from "$f" --checks-json "$TMP/gs-foreign.json" --since "$code" --head "$docs")"
check "status gates: a check of another app does not count" "test	none" "$("$ROOT/harness/scripts/review-status.sh" gates --sha "$SHA_A" --checks-json "$TMP/gs-foreign.json" | head -1)"
check "status gates: an option without a value is a usage error" "2" "$("$ROOT/harness/scripts/review-status.sh" gates --sha "$SHA_A" --checks-json >/dev/null 2>&1; echo $?)"
awk '/- name: Gate active/ { f=1 } f && /^        run: \|/ { r=1; next } r && /^      - / { exit } r { sub(/^          /, ""); print }' \
  "$ROOT/.github/workflows/quality-gates.yml" > "$TMP/gate-step.sh"
GW="$TMP/gw"
mkdir -p "$GW/harness/scripts" "$GW/src" "$GW/docs/specs"
cp "$ROOT/harness/scripts/gate-scope.sh" "$GW/harness/scripts/"
cp "$ROOT/harness/risk-matrix.yml" "$GW/harness/"
printf 'contracts_generate_target: ""\ne2e_in_ci: false\n' > "$GW/harness/config.yml"
gwgit() { git -C "$GW" -c user.email=t@example.com -c user.name=t "$@"; }
gwgit init -q -b main && gwgit add -A && gwgit commit -q -m base
gwgit update-ref refs/remotes/origin/main HEAD
gwgit checkout -q -b change
printf 'a\n' > "$GW/src/a.ts"; gwgit add -A; gwgit commit -q -m code
gw_code=$(gwgit rev-parse HEAD)
printf 'done\n' > "$GW/docs/specs/0001-x.md"; gwgit add -A; gwgit commit -q -m spec
gw_docs=$(gwgit rev-parse HEAD)
printf '{"check_runs":[{"name":"gates (test)","status":"completed","app":{"slug":"github-actions"},"conclusion":"success","completed_at":"2026-11-27T10:00:00Z"}]}\n' > "$TMP/gw-checks.json"
step() {
  : > "$TMP/gw.out"
  (cd "$GW" && env GATE="$1" EVENT="$2" ACTION="$3" BEFORE="$4" HEAD_SHA="$gw_docs" BASE=main \
    GITHUB_WORKSPACE="$GW" RUNNER_TEMP="$TMP/gw-runner" GITHUB_OUTPUT="$TMP/gw.out" GITHUB_REPOSITORY=o/r \
    PATH="$TMP/fakegh:$PATH" FAKE_GH_JSON="$TMP/gw-checks.json" bash -e "$TMP/gate-step.sh" >/dev/null 2>&1)
  cat "$TMP/gw.out"
}
mkdir -p "$TMP/gw-runner"
check "workflow step: a documents push takes over the passed test" "run=false" "$(step test pull_request synchronize "$gw_code")"
check "workflow step: a new pull request with code runs test" "run=true" "$(step test pull_request opened "")"
check "workflow step: deps without a manifest is skipped" "run=false" "$(step deps pull_request opened "")"
check "workflow step: a push to main runs deps" "run=true" "$(step deps push "" "")"
check "workflow step: drift without a generator is skipped" "run=false" "$(step drift push "" "")"
gwgit checkout -q main && gwgit rm -q harness/scripts/gate-scope.sh && gwgit commit -q -m old && gwgit update-ref refs/remotes/origin/main HEAD && gwgit checkout -q change
check "workflow step: without the script on the base the old rules apply" "run=true" "$(step deps pull_request opened "")"

# Stack versions (harness/scripts/stack-check.sh)
SK="$ROOT/harness/scripts/stack-check.sh"
SV="$TMP/stack"
mkdir -p "$SV/data" "$SV/root/docs/adr" "$SV/root/harness"
cat > "$SV/data/rt.json" <<'J'
{"result":{"releases":[
{"name":"27","releaseDate":"2026-12-01","isLts":true,"ltsFrom":null,"isEol":false,"eolFrom":"2031-12-01","latest":{"name":"27.0.0"}},
{"name":"26","releaseDate":"2026-05-01","isLts":false,"ltsFrom":"2026-10-28","isEol":false,"eolFrom":"2029-04-30","latest":{"name":"26.1.0"}},
{"name":"25","releaseDate":"2026-03-01","isLts":false,"ltsFrom":null,"isEol":false,"eolFrom":"2026-12-15","latest":{"name":"25.0.2"}},
{"name":"24","releaseDate":"2025-05-01","isLts":true,"ltsFrom":"2025-10-28","isEol":false,"eolFrom":"2028-04-30","latest":{"name":"24.9.0"}},
{"name":"22","releaseDate":"2024-05-01","isLts":true,"ltsFrom":"2024-10-28","isEol":true,"eolFrom":"2026-04-30","latest":{"name":"22.20.0"}}
]}}
J
cat > "$SV/data/fw.json" <<'J'
{"result":{"releases":[
{"name":"22","releaseDate":"2026-06-03","isLts":false,"ltsFrom":null,"isEol":false,"eolFrom":"2028-06-30","latest":{"name":"22.3.0"}},
{"name":"21","releaseDate":"2025-11-19","isLts":false,"ltsFrom":null,"isEol":false,"eolFrom":"2027-06-30","latest":{"name":"21.2.0"}}
]}}
J
printf '# 0003: Older line\n\nStatus: accepted\n' > "$SV/root/docs/adr/0003-older-line.md"
stack() { # <today> <entries...>; prints the exit code, the output goes to $TMP/stack.out
  local today="$1"; shift
  { printf 'doc_language: de\nstack:\n'; [ $# -eq 0 ] || printf '  - "%s"\n' "$@"; printf '\n# next key\nstack_lts_grace_days: %s\nsecurity_watch: false\n' "${STACK_GRACE:-30}"; } > "$SV/root/harness/config.yml"
  "$SK" --root "$SV/root" --data-dir "$SV/data" --today "$today" > "$TMP/stack.out" 2>&1
  echo $?
}
check "stack: the newest LTS line passes" "0" "$(stack 2026-11-23 'rt 26')"
check "stack: a line that is LTS later is not counted before that day" "0" "$(stack 2026-10-01 'rt 24')"
check "stack: a release of the future is not counted" "no" "$(grep -q '27' "$TMP/stack.out" && echo yes || echo no)"
check "stack: a newer LTS line inside the grace period passes" "0" "$(stack 2026-11-23 'rt 24')"
check "stack: the note names the day of the block" "yes" "$(grep -q 'neuere LTS-Linie 26, LTS seit 2026-10-28; blockiert ab 2026-11-27 (Hinweis)' "$TMP/stack.out" && echo yes || echo no)"
check "stack: a newer LTS line after the grace period fails" "1" "$(stack 2026-11-27 'rt 24')"
check "stack: the finding names the entry and the policy" "yes" "$(grep -q '^stack: rt 24: neuere LTS-Linie 26' "$TMP/stack.out" && grep -q 'harness/policies/versions.md' "$TMP/stack.out" && echo yes || echo no)"
check "stack: stack_lts_grace_days 0 blocks at once" "1" "$(STACK_GRACE=0 stack 2026-10-28 'rt 24')"
check "stack: an entry with an ADR passes" "0" "$(stack 2026-12-31 'rt 24 adr:0003')"
check "stack: an ADR that docs/adr does not have fails" "1" "$(stack 2026-11-23 'rt 24 adr:0009')"
check "stack: a line without support fails" "1" "$(stack 2026-11-23 'rt 22')"
check "stack: an ADR does not lift a line without support" "1" "$(stack 2026-11-23 'rt 22 adr:0003')"
check "stack: a line that is not LTS fails" "1" "$(stack 2026-11-23 'rt 25')"
check "stack: a line that is not LTS passes with an ADR" "0" "$(stack 2026-08-01 'rt 25 adr:0003')"
check "stack: support that ends within 90 days is a note" "yes" "$(stack 2026-11-23 'rt 25 adr:0003' >/dev/null; grep -q 'Support endet am 2026-12-15 (Hinweis)' "$TMP/stack.out" && echo yes || echo no)"
check "stack: a newer line of a product without LTS lines passes" "0" "$(stack 2026-11-23 'fw 21')"
check "stack: it is a note" "yes" "$(grep -q 'neuere Linie 22 seit 2026-06-03' "$TMP/stack.out" && echo yes || echo no)"
check "stack: one failing entry fails the list" "1" "$(stack 2026-11-23 'rt 26' 'fw 22' 'rt 22')"
check "stack: an unknown line is a config error" "2" "$(stack 2026-11-23 'rt 99')"
check "stack: an unknown product is a config error" "2" "$(stack 2026-11-23 'nope 1')"
check "stack: an entry of another form is a config error" "2" "$(stack 2026-11-23 'rt 26 because')"
check "stack: an empty list without a manifest passes" "0" "$(stack 2026-11-23)"
mkdir -p "$SV/root/backend" && touch "$SV/root/backend/pom.xml"
check "stack: an empty list with a manifest fails" "1" "$(stack 2026-11-23)"
check "stack: the finding names the manifest" "yes" "$(grep -q 'backend/pom.xml' "$TMP/stack.out" && echo yes || echo no)"
check "stack: a filled list with a manifest passes" "0" "$(stack 2026-11-23 'rt 26')"
printf 'doc_language: de\n' > "$SV/root/harness/config.yml"
check "stack: a config without the key counts as an empty list" "1" "$("$SK" --root "$SV/root" --data-dir "$SV/data" --today 2026-11-23 >/dev/null 2>&1; echo $?)"
check "stack: --latest prints the newest LTS line" "rt 26	LTS seit 2026-10-28, Support bis 2029-04-30, neueste Version 26.1.0" "$("$SK" --latest rt --data-dir "$SV/data" --today 2026-11-23 | head -1)"
check "stack: --latest lists the other supported lines" "2" "$("$SK" --latest rt --data-dir "$SV/data" --today 2026-11-23 | grep -c 'weitere Linie')"
check "stack: --latest without LTS lines prints the newest supported line" "fw 22" "$("$SK" --latest fw --data-dir "$SV/data" --today 2026-11-23 | head -1 | cut -f1)"
check "stack: --latest for an unknown product exits 2" "2" "$("$SK" --latest nope --data-dir "$SV/data" >/dev/null 2>&1; echo $?)"
check "stack: --today needs a date" "2" "$("$SK" --today tomorrow >/dev/null 2>&1; echo $?)"
check "stack: an option is not a value" "2" "$("$SK" --latest --today 2026-11-23 >/dev/null 2>&1; echo $?)"
check "stack: the harness repository itself passes" "0" "$("$SK" --data-dir "$SV/data" >/dev/null 2>&1; echo $?)"
check "stack: make deps runs the stack check" "yes" "$(grep -q 'harness/scripts/stack-check.sh' "$ROOT/harness/gates.mk" && echo yes || echo no)"
check "stack: the daily workflow is harness-owned" "1" "$(grep -cx '.github/workflows/security-watch.yml' "$ROOT/harness/owned-paths.txt")"
check "gate 0023: the template keeps G2 for medium and high" "human_gate_for: medium" "$(grep '^human_gate_for:' "$ROOT/harness/config.yml")"
check "gate 0023: the wave loop is off by default" "wave_continue: false" "$(grep '^wave_continue:' "$ROOT/harness/config.yml")"
check "stack: the daily run is off by default" "security_watch: false" "$(grep '^security_watch:' "$ROOT/harness/config.yml")"
check "stack: bootstrap copies the stack keys and the workflow" "yes" "$(grep -q '^stack:' "$target/harness/config.yml" && grep -q '^stack_lts_grace_days: 30' "$target/harness/config.yml" && [ -f "$target/.github/workflows/security-watch.yml" ] && [ -f "$target/harness/policies/versions.md" ] && echo yes || echo no)"

# deps-scan.sh (decision 0025): fail by severity
DS="$ROOT/harness/scripts/deps-scan.sh"
DV="$TMP/deps"
mkdir -p "$DV/root/harness"
dosv() { # <score or ""> <fixed or "">; writes $DV/osv.json with one finding in $DV/root/pnpm-lock.yaml
  local sev="" ev='{"introduced":"0"}'
  [ -n "$1" ] && sev="\"max_severity\":\"$1\","
  [ -n "$2" ] && ev="{\"introduced\":\"0\"},{\"fixed\":\"$2\"}"
  printf '{"results":[{"source":{"path":"%s/pnpm-lock.yaml","type":"lockfile"},"packages":[{"package":{"name":"minimatch","version":"11.0.9","ecosystem":"npm"},"vulnerabilities":[{"id":"GHSA-test","affected":[{"ranges":[{"type":"SEMVER","events":[%s]}]}]}],"groups":[{"ids":["GHSA-test"],"aliases":["GHSA-test"],%s"x":0}]}]}]}\n' "$DV/root" "$ev" "$sev" > "$DV/osv.json"
}
dscan() { # <deps_fail_severity or "">; prints the exit code, the output goes to $TMP/deps.out
  if [ -n "$1" ]; then printf 'doc_language: de\ndeps_fail_severity: %s\n' "$1"; else printf 'doc_language: de\n'; fi > "$DV/root/harness/config.yml"
  "$DS" --root "$DV/root" --input "$DV/osv.json" > "$TMP/deps.out" 2>&1
  echo $?
}
dosv 3.7 11.0.10
check "deps: a low finding passes with the default level" "0" "$(dscan "")"
check "deps: a low finding is printed as a note" "yes" "$(grep -q 'Hinweis	GHSA-test	low 3.7	minimatch@11.0.9	behoben in 11.0.10	pnpm-lock.yaml' "$TMP/deps.out" && echo yes || echo no)"
check "deps: a low finding fails with level low" "1" "$(dscan low)"
check "deps: the blocking line names the procedure for a young fix" "yes" "$(grep -q 'Security fix younger than the release age' "$TMP/deps.out" && echo yes || echo no)"
dosv 5.3 ""
check "deps: a medium finding fails with the default level" "1" "$(dscan "")"
check "deps: a finding without a fix says so" "yes" "$(grep -q 'keine korrigierte Version' "$TMP/deps.out" && echo yes || echo no)"
check "deps: a medium finding passes with level high" "0" "$(dscan high)"
dosv 9.8 1.0.1
check "deps: a critical finding fails with level critical" "1" "$(dscan critical)"
dosv 8.9 1.0.1
check "deps: a high finding passes with level critical" "0" "$(dscan critical)"
dosv "" 1.0.1
check "deps: a finding without a score fails at every level" "1" "$(dscan critical)"
check "deps: a finding without a score is marked unknown" "yes" "$(grep -q 'blockierend	GHSA-test	unbekannt	' "$TMP/deps.out" && echo yes || echo no)"
printf '{"results":[]}\n' > "$DV/osv.json"
check "deps: no finding passes without output" "0:" "$(dscan ""):$(cat "$TMP/deps.out")"
dosv 3.7 11.0.10
check "deps: an unknown level is a config error" "2" "$(dscan severe)"
check "deps: an option is not a value" "2" "$("$DS" --input --root "$DV/root" >/dev/null 2>&1; echo $?)"
dosv 0.0 1.0.1
check "deps: a score of 0 counts as no score" "1" "$(dscan critical)"
printf '{"results":[{"source":{"path":"x/pnpm-lock.yaml"},"packages":[{"package":{"name":"bar","version":"11.0.0"},"vulnerabilities":[{"id":"GHSA-multi","affected":[{"package":{"name":"foo"},"ranges":[{"events":[{"fixed":"3.0.0"}]}]},{"package":{"name":"bar"},"ranges":[{"events":[{"fixed":"11.0.10"},{"fixed":"9.0.2"}]}]}]}],"groups":[{"ids":["GHSA-multi"],"max_severity":"5.0"}]}]}]}\n' > "$DV/osv.json"
dscan "" >/dev/null
check "deps: fixed versions only of the package, in version order" "yes" "$(grep -q 'bar@11.0.0	behoben in 9.0.2, 11.0.10	' "$TMP/deps.out" && echo yes || echo no)"
printf '' > "$DV/osv.json"
check "deps: empty scanner output fails" "1" "$(dscan "")"
printf '{"x":1}\n' > "$DV/osv.json"
check "deps: output without results fails" "1" "$(dscan "")"
mkdir -p "$DV/bin"
printf '#!/bin/sh\nif [ "$1" = "--version" ]; then echo "osv-scanner version: %s"; exit 0; fi\necho "No package sources found, --help for usage information." >&2\nexit 128\n' 2.0.2 > "$DV/bin/osv-scanner"
chmod +x "$DV/bin/osv-scanner"
check "deps: osv-scanner older than 2.7.0 fails" "1" "$(PATH="$DV/bin:$PATH" "$DS" --root "$DV/root" >/dev/null 2>&1; echo $?)"
printf '#!/bin/sh\nif [ "$1" = "--version" ]; then echo "osv-scanner version: %s"; exit 0; fi\necho "No package sources found, --help for usage information." >&2\nexit 128\n' 2.7.1 > "$DV/bin/osv-scanner"
check "deps: no lock file passes with a current osv-scanner" "0" "$(PATH="$DV/bin:$PATH" "$DS" --root "$DV/root" >/dev/null 2>&1; echo $?)"
check "deps: the setup template pins a current osv-scanner" "OSV_VERSION: v2.7.1" "$(grep -o 'OSV_VERSION: v[0-9.]*' "$ROOT/harness/templates/setup-action.yml")"
check "deps: make deps runs the scan" "yes" "$(grep -q 'harness/scripts/deps-scan.sh' "$ROOT/harness/gates.mk" && echo yes || echo no)"
check "deps: the template fails from medium" "deps_fail_severity: medium" "$(grep '^deps_fail_severity:' "$ROOT/harness/config.yml")"

echo "passed: $pass, failed: $fail"
[ "$fail" -eq 0 ]
