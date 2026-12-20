#!/bin/bash
#
# Tests for build/version.sh on main (issue #596). Each case drives the real
# script inside a throwaway git repo, so nothing here touches this checkout.
#
# Usage: bash tests/build/version.test.sh
#

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT_SRC="${REPO_ROOT}/build/version.sh"

# Isolate git from the caller's global/system config and hooks.
export GIT_CONFIG_NOSYSTEM=1
export GIT_CONFIG_GLOBAL=/dev/null

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/version-test.XXXXXX")"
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

# Fresh repo at $WORK with one commit tagged $1 and, unless $2 is "no", a commit
# after it. version.sh cds to its own project root, so the script under test is
# copied into the repo's build/ to keep every git call inside the throwaway.
new_repo() {
    local tag="$1" ahead="${2:-yes}"
    WORK="$(mktemp -d "${TMP_ROOT}/case.XXXXXX")"
    git -C "$WORK" init -q -b main
    mkdir -p "$WORK/build"
    cp "$SCRIPT_SRC" "$WORK/build/version.sh"
    git -C "$WORK" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m "base"
    git -C "$WORK" tag "$tag"
    if [[ "$ahead" == "yes" ]]; then
        git -C "$WORK" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m "merge"
    fi
}

# Run `version.sh next` on main in $WORK with RELEASE_BRANCH_VERSION=$1 (unset
# when empty). Prints stdout only; warnings go to stderr.
next_version() {
    local value="$1"
    if [[ -n "$value" ]]; then
        (cd "$WORK" && RELEASE_BRANCH_VERSION="$value" bash "$WORK/build/version.sh" --branch main next 2>/dev/null)
    else
        (cd "$WORK" && env -u RELEASE_BRANCH_VERSION bash "$WORK/build/version.sh" --branch main next 2>/dev/null)
    fi
}

expect() {
    local want="$1" got="$2"
    if [[ "$got" == "$want" ]]; then
        pass
    else
        fail "want '${want}', got '${got}'"
    fi
}

echo "build/version.sh next on main"

CASE="merged release/0.3.0 with latest tag 0.2.41 yields 0.3.0"
new_repo 0.2.41
expect "0.3.0" "$(next_version 0.3.0)"

CASE="release/ prefix form yields 0.3.0"
new_repo 0.2.41
expect "0.3.0" "$(next_version release/0.3.0)"

CASE="no value (hotfix merge) still patch-bumps"
new_repo 0.2.41
expect "0.2.42" "$(next_version "")"

# shellcheck disable=SC2016 # the literal $(id) is the point: it must not expand.
for bad in "0.3" "0.3.0; rm -rf x" "../x" "v0.3.0" "0.3.0-rc.1" '$(id)'; do
    CASE="malformed value '${bad}' is ignored"
    new_repo 0.2.41
    expect "0.2.42" "$(next_version "$bad")"
done

CASE="value not above the latest tag falls back to patch bump"
new_repo 0.2.41
expect "0.2.42" "$(next_version 0.2.0)"

CASE="value equal to the latest tag falls back to patch bump"
new_repo 0.2.41
expect "0.2.42" "$(next_version 0.2.41)"

CASE="value already tagged falls back to patch bump"
new_repo 0.2.41
git -C "$WORK" tag 0.3.0 HEAD~1
git -C "$WORK" tag -d 0.2.41 >/dev/null
git -C "$WORK" tag 0.2.41 HEAD~1
# 0.3.0 now exists and is the latest tag, so a rerun cannot re-emit it.
expect "0.3.1" "$(next_version 0.3.0)"

CASE="on an exact tag the tag is returned"
new_repo 0.2.41 no
expect "0.2.41" "$(next_version 0.3.0)"

echo
echo "Passed: ${PASSED}  Failed: ${FAILED}"
[[ "$FAILED" -eq 0 ]]
