#!/bin/bash
#
# Tests for build/assert-no-version-section.sh (issue #595). Each case builds a
# throwaway git repository with a `main` branch published as a local
# `origin/main` ref, and runs the real script inside it, so nothing touches
# this checkout.
#
# Usage: bash tests/build/assert-no-version-section.test.sh
#

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="${REPO_ROOT}/build/assert-no-version-section.sh"

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/assert-no-version-section-test.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

PASSED=0
FAILED=0
CASE=""

fail() {
    echo "  ✗ ${CASE}: $1" >&2
    FAILED=$((FAILED + 1))
}

pass() {
    echo "  ✓ ${CASE}"
    PASSED=$((PASSED + 1))
}

# A repo whose `main` CHANGELOG.md carries 0.2.40 and 0.2.41, published as
# origin/main, and a `release` branch cut before 0.2.41 was collated. The
# working branch is `pr`, starting at `release`. Sets $WORK and $BASE.
new_repo() {
    WORK="$(mktemp -d "${TMP_ROOT}/case.XXXXXX")"
    (
        cd "$WORK"
        git init -q -b main
        git config user.name test
        git config user.email test@example.com
        printf '%s\n' '# Changelog' '' '## [Unreleased]' '' '## [0.2.40] - 2026-12-01' '' '- forty' > CHANGELOG.md
        git add CHANGELOG.md
        git commit -q -m init
        git branch release
        printf '%s\n' '# Changelog' '' '## [Unreleased]' '' '## [0.2.41] - 2026-12-05' '' '- forty-one' '' '## [0.2.40] - 2026-12-01' '' '- forty' > CHANGELOG.md
        git commit -q -am 'chore(release): collate CHANGELOG for 0.2.41'
        git update-ref refs/remotes/origin/main main
        git checkout -q -b pr release
    )
    BASE="$(git -C "$WORK" rev-parse release)"
}

# Commit the given CHANGELOG.md content on the `pr` branch.
commit_changelog() {
    printf '%s\n' "$@" > "${WORK}/CHANGELOG.md"
    git -C "$WORK" commit -q -am change
}

# Run the script in $WORK with the given extra env assignments. Sets $RC, $OUT.
run_gate() {
    RC=0
    local head
    head="$(git -C "$WORK" rev-parse HEAD)"
    (cd "$WORK" && env -i PATH="$PATH" HOME="$TMP_ROOT" BASE_SHA="$BASE" HEAD_SHA="$head" "$@" bash "$SCRIPT") > "${TMP_ROOT}/out.log" 2>&1 || RC=$?
    OUT="$(cat "${TMP_ROOT}/out.log")"
}

CASE="back-merge carrying a section already on main passes"
new_repo
git -C "$WORK" merge -q --no-edit main
run_gate
if [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -qF 'carried in by a back-merge'; then pass; else fail "rc=${RC}: ${OUT}"; fi

CASE="hand-written section absent from main fails"
new_repo
commit_changelog '# Changelog' '' '## [Unreleased]' '' '## [0.3.0] - 2026-12-13' '' '- new' '' '## [0.2.40] - 2026-12-01' '' '- forty'
run_gate
if [ "$RC" -ne 0 ] && printf '%s' "$OUT" | grep -qF '[0.3.0]'; then pass; else fail "rc=${RC}: ${OUT}"; fi

CASE="mixed: only the section absent from main is reported"
new_repo
git -C "$WORK" merge -q --no-edit main
commit_changelog '# Changelog' '' '## [Unreleased]' '' '## [0.3.0] - 2026-12-13' '' '- new' '' '## [0.2.41] - 2026-12-05' '' '- forty-one' '' '## [0.2.40] - 2026-12-01' '' '- forty'
run_gate
error_block="$(printf '%s\n' "$OUT" | sed -n '/::error::/,$p')"
if [ "$RC" -ne 0 ] && printf '%s' "$error_block" | grep -qF '[0.3.0]' && ! printf '%s' "$error_block" | grep -qF '[0.2.41]'; then pass; else fail "rc=${RC}: ${OUT}"; fi

CASE="no version heading added passes"
new_repo
commit_changelog '# Changelog' '' '## [Unreleased]' '' '- pending' '' '## [0.2.40] - 2026-12-01' '' '- forty'
run_gate
if [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -qF 'No hand-written version section'; then pass; else fail "rc=${RC}: ${OUT}"; fi

CASE="unreadable reference ref fails closed"
new_repo
git -C "$WORK" merge -q --no-edit main
run_gate REFERENCE_REF=origin/does-not-exist
if [ "$RC" -ne 0 ] && printf '%s' "$OUT" | grep -qF 'Cannot read CHANGELOG.md at origin/does-not-exist'; then pass; else fail "rc=${RC}: ${OUT}"; fi

CASE="prerelease heading on main does not exempt its base version"
new_repo
git -C "$WORK" checkout -q main
commit_changelog '# Changelog' '' '## [Unreleased]' '' '## [0.4.0-rc.1] - 2026-12-10' '' '- rc'
git -C "$WORK" update-ref refs/remotes/origin/main main
git -C "$WORK" checkout -q pr
commit_changelog '# Changelog' '' '## [Unreleased]' '' '## [0.4.0] - 2026-12-13' '' '- new' '' '## [0.2.40] - 2026-12-01' '' '- forty'
run_gate
if [ "$RC" -ne 0 ] && printf '%s' "$OUT" | grep -qF '[0.4.0]'; then pass; else fail "rc=${RC}: ${OUT}"; fi

echo ""
echo "${PASSED} passed, ${FAILED} failed"
[ "$FAILED" -eq 0 ]
