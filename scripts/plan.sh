#!/usr/bin/env bash
# CI's decision: what this run builds, reuses and releases (see
# .github/workflows/build.yml). Writes the outputs to $GITHUB_OUTPUT and a
# table to $GITHUB_STEP_SUMMARY; prints the plan. Needs gh and GH_TOKEN.
#
#   scripts/plan.sh <event> [version]      (mise run plan -- <event> [version])
#
# event: pull_request, push or workflow_dispatch.
set -euo pipefail
cd "$(dirname "$0")/.."
event=${1:?usage: plan.sh <event> [version]}
repo=${GITHUB_REPOSITORY:-SpechtLabs/rpi-kernel}
v=$(scripts/version.sh "${2:-}")
# 6.12.115-1+rpt1 -> v6.12.115-1-rpt1: no '+' in tags and URLs.
tag="v${v//+/-}"
key=$(scripts/build-key.sh "$v")

released=false released_key=
if gh release view "$tag" -R "$repo" >/dev/null 2>&1; then
    released=true
    released_key=$(gh release download "$tag" -R "$repo" -p build-key -O - 2>/dev/null || true)
fi
artifact_run=$(gh api "repos/$repo/actions/artifacts?name=kernel-$key&per_page=10" \
    -q '[.artifacts[] | select(.expired == false)][0].workflow_run.id // empty' 2>/dev/null || true)

build=false release=false reuse=false
case $event in
    pull_request)
        # Built already: a release or an earlier run (a re-run, another push
        # that doesn't touch the build) has the key.
        [ "$released_key" = "$key" ] || [ -n "$artifact_run" ] || build=true ;;
    push)
        if [ "$released" = false ]; then
            release=true
            if [ -n "$artifact_run" ]; then reuse=true; else build=true; fi
        elif [ "$released_key" != "$key" ] && [ -n "$artifact_run" ]; then
            # The build changed and its PR built this version: the release
            # takes that build, so it always matches main.
            release=true reuse=true
        fi ;;
    workflow_dispatch)
        build=true release=true ;;
    *) echo "unknown event $event" >&2; exit 2 ;;
esac

out=${GITHUB_OUTPUT:-/dev/null}
{
    echo "version=$v"; echo "tag=$tag"; echo "key=$key"
    echo "build=$build"; echo "release=$release"; echo "reuse=$reuse"
    echo "artifact_run=$artifact_run"
} >> "$out"
{
    echo "### $v ($tag)"
    echo "| | |"; echo "|---|---|"
    echo "| build key | \`$key\` |"
    echo "| released | $released (key \`${released_key:-none}\`) |"
    echo "| artifact for the key | ${artifact_run:-none} |"
    echo "| plan | build $build, reuse $reuse, release $release |"
} >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
echo "$v ($tag), key $key: build $build, reuse $reuse, release $release${artifact_run:+, artifact from run $artifact_run}"
