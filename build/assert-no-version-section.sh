#!/bin/bash

#
# Card Almanac - Assert a PR adds no hand-written CHANGELOG version section
# (issues #542, #595)
#
# `## [X.Y.Z]` sections are written only by Build Release's post-merge
# collation (build/commit-changelog-back.sh), never by a PR. This script lists
# every `## [X.Y.Z]` heading the PR adds to CHANGELOG.md and fails if any of
# them is new.
#
# A heading whose version already exists in the reference ref's CHANGELOG.md
# (default `origin/main`) is exempt: it is a section Build Release collated on
# main, carried into this PR by a back-merge (for example main into a
# `release/*` branch). A heading absent from the reference still fails, so a
# hand-written section on a back-merge PR is still caught.
#
# Environment:
#   BASE_SHA       the PR's base commit (required)
#   HEAD_SHA       the PR's head commit (required)
#   REFERENCE_REF  ref whose CHANGELOG.md lists already-released versions
#                  (optional, default origin/main)
#
# Fails closed: if the reference CHANGELOG.md cannot be read, the script exits
# non-zero rather than treating every heading as allowed.
#

set -euo pipefail

: "${BASE_SHA:?BASE_SHA is required}"
: "${HEAD_SHA:?HEAD_SHA is required}"
REFERENCE_REF="${REFERENCE_REF:-origin/main}"

# Kept identical to the original inline gate (issue #542).
HEADING_RE='^\+ {0,3}##[[:space:]]+\[[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.-]+)?\]'

# Print the bracketed version of each heading line on stdin, one per line.
versions_of() {
    sed -E 's/^[^[]*\[([^]]+)\].*$/\1/'
}

if ! reference_changelog=$(git show "${REFERENCE_REF}:CHANGELOG.md" 2>/dev/null); then
    echo "::error::Cannot read CHANGELOG.md at ${REFERENCE_REF}; refusing to judge version sections without it."
    exit 1
fi

reference_versions=$(printf '%s\n' "${reference_changelog}" \
    | sed 's/^/+/' \
    | grep -E "${HEADING_RE}" \
    | versions_of \
    || true)

added=$(git diff "${BASE_SHA}...${HEAD_SHA}" -- CHANGELOG.md \
    | grep -E "${HEADING_RE}" \
    || true)

if [ -z "${added}" ]; then
    echo "::notice::No hand-written version section in CHANGELOG.md."
    exit 0
fi

new_headings=""
exempt_headings=""
while IFS= read -r line; do
    version=$(printf '%s\n' "${line}" | versions_of)
    if [ -n "${reference_versions}" ] && printf '%s\n' "${reference_versions}" | grep -Fxq -- "${version}"; then
        exempt_headings+="${line}"$'\n'
    else
        new_headings+="${line}"$'\n'
    fi
done <<< "${added}"

if [ -n "${exempt_headings}" ]; then
    echo "::notice::Version sections already on ${REFERENCE_REF}, carried in by a back-merge:"
    printf '%s' "${exempt_headings}"
fi

if [ -n "${new_headings}" ]; then
    echo "::error::This PR adds a versioned section to CHANGELOG.md:"
    printf '%s' "${new_headings}"
    echo ""
    echo "Version sections are written by Build Release after the merge to"
    echo "main. Record the change as a changelog.d/<issue>-<type>.md fragment"
    echo "instead."
    exit 1
fi
