#!/bin/sh
# Run from the SCIIP working tree. Default mode only reads Git and GitHub.
# To publish already-reviewed commits, pass --push followed by the full local SHA.
set -eu

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

case $# in
    0) publish=false ;;
    2) [ "$1" = --push ] || fail "Usage: sh verify-publication.sh [--push FULL_LOCAL_SHA]"
       publish=true ;;
    *) fail "Usage: sh verify-publication.sh [--push FULL_LOCAL_SHA]" ;;
esac

repo=leeassocind-rgb/SCIIP_OS
github_url="https://github.com/$repo.git"
root=$(git rev-parse --show-toplevel) || fail "Open the SCIIP Git working tree first."
cd "$root"
branch=$(git symbolic-ref --quiet --short HEAD) || fail "The working tree has no checked-out branch."
head=$(git rev-parse --verify 'HEAD^{commit}') || fail "Cannot identify the local commit."
ref="refs/heads/$branch"
origin_url=$(git remote get-url --all origin) || fail "No origin remote configured."
push_url=$(git remote get-url --push --all origin) || fail "No origin push URL configured."
for url in "$origin_url" "$push_url"; do
    case "$url" in
        "https://github.com/$repo"|"https://github.com/$repo.git"|"git@github.com:$repo"|"git@github.com:$repo.git"|"ssh://git@github.com/$repo"|"ssh://git@github.com/$repo.git") ;;
        *) fail "Origin must have a single fetch and push destination for the SCIIP GitHub repository." ;;
    esac
done

tracking_remote=$(git config --get "branch.$branch.remote" || :)
tracking_ref=$(git config --get "branch.$branch.merge" || :)
if [ -n "$tracking_remote$tracking_ref" ]; then
    [ "$tracking_remote" = origin ] && [ "$tracking_ref" = "$ref" ] ||
        fail "This branch tracks a different destination. Review its upstream before publishing."
fi

remote_head() {
    row=$(git ls-remote --exit-code --refs "$github_url" "$ref") ||
        fail "Cannot read the named branch from GitHub."
    printf '%s\n' "${row%%[[:space:]]*}"
}

remote=$(remote_head)
printf 'Branch: %s\nLocal commit: %s\nGitHub before check: %s\n' "$branch" "$head" "$remote"
if [ "$publish" = true ]; then
    [ "$2" = "$head" ] || fail "The supplied commit does not match the checked-out commit."
    if [ "$remote" != "$head" ]; then
        # A full SHA and explicit ref pin the change. Git rejects non-fast-forwards.
        git push --no-follow-tags --recurse-submodules=no "$push_url" "$head:$ref" ||
            fail "Git rejected the push. Publication is unverified."
        remote=$(remote_head)
    fi
fi

printf 'GitHub branch tip: %s\n' "$remote"
changes=$(git status --porcelain=v1 --untracked-files=normal --ignore-submodules=none) ||
    fail "Cannot check the working tree."
[ "$(git symbolic-ref --quiet --short HEAD)" = "$branch" ] &&
    [ "$(git rev-parse HEAD)" = "$head" ] || fail "The local branch changed during the check. Run again."
if [ -n "$changes" ]; then
    printf '%s\n' "The working tree has staged, modified, or untracked items. Review git status locally."
fi
[ "$remote" = "$head" ] || fail "The local and published branch tips differ."
printf '%s\n' "Verified: GitHub returned the exact local commit on the named branch."
if [ -n "$changes" ]; then
    exit 2
fi
