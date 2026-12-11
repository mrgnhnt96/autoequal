#!/bin/bash
# Publish the packages merged on main to pub.dev and tag the release.
#
#   tb release cut v1.4.0                  the way to run it; the board records
#                                          the release only if this succeeds
#   ./scripts/release.sh v1.4.0 --dry-run  check everything, publish nothing
#   ./scripts/release.sh v1.4.0 --force    without the board (when it's down)
#
# Merge a PR first that bumps the version in pubspec.yaml and CHANGELOG.md of
# each package to release. This publishes every package whose version on main
# isn't on pub.dev yet. The release is named after one of those versions,
# normally equatable_gen's.
#
# It works in a throwaway worktree of origin/main, and is safe to re-run after
# a partial failure: what is already published or tagged is left alone.
set -euo pipefail

packages="equatable_annotations equatable_gen autoequal_gen"

force=
dry_run=
name=
for a in "$@"; do
  case "$a" in
    --force) force=1 ;;
    --dry-run) dry_run=1 ;;
    *) name="$a" ;;
  esac
done

version="${name#v}"
if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]]; then
  echo "Usage: $0 v<major.minor.patch> [--dry-run] [--force]" >&2
  exit 1
fi
tag="v$version"

if [ -z "${TB_RELEASE:-}" ] && [ -z "$force" ] && [ -z "$dry_run" ]; then
  echo "Run tb release cut $tag instead; it runs this script and records the release. (--force to run it without the board.)" >&2
  exit 1
fi

# dvm puts dart here; a non-interactive shell may not have it on PATH.
if [ -d "$HOME/.dvm/shims" ]; then
  PATH="$HOME/.dvm/shims:$PATH"
fi
command -v dart >/dev/null || { echo "dart is not on PATH" >&2; exit 1; }

repo="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo"
git fetch -q origin main --tags
commit=$(git rev-parse "${RELEASE_REF:-origin/main}")
if [ -n "${RELEASE_REF:-}" ] && [ -z "$dry_run" ]; then
  echo "RELEASE_REF only works with --dry-run; releases come from origin/main." >&2
  exit 1
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/equatable-release.XXXXXX")
cleanup() {
  git -C "$repo" worktree remove --force "$work" >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT
git worktree add -q --detach "$work" "$commit"
cd "$work"

# A tag on origin must already be this commit; never move a published tag.
remote_tag=$(git ls-remote origin "refs/tags/$tag^{}" | awk '{print $1}')
[ -n "$remote_tag" ] || remote_tag=$(git ls-remote origin "refs/tags/$tag" | awk '{print $1}')
if [ -n "$remote_tag" ] && [ "$remote_tag" != "$commit" ]; then
  echo "$tag is already on origin at ${remote_tag:0:7}, not origin/main (${commit:0:7})." >&2
  exit 1
fi

pending=
named=
for package in $packages; do
  pubspec=$(awk '/^version:/ {print $2; exit}' "$package/pubspec.yaml")
  changelog=$(awk '/^#+ / {print $2; exit}' "$package/CHANGELOG.md")
  if [ "$pubspec" != "$changelog" ]; then
    echo "$package: pubspec.yaml says $pubspec but CHANGELOG.md says $changelog." >&2
    exit 1
  fi
  [ "$pubspec" = "$version" ] && named=1

  status=$(curl -sL -o /dev/null -w '%{http_code}' "https://pub.dev/api/packages/$package/versions/$pubspec" || true)
  case "$status" in
    200) echo "$package $pubspec is already on pub.dev" ;;
    404) echo "$package $pubspec will be published"; pending="$pending $package" ;;
    *) echo "Couldn't ask pub.dev about $package $pubspec (HTTP $status)." >&2; exit 1 ;;
  esac
done

if [ -z "$named" ]; then
  echo "No package on main is at $version. Merge the version bump first." >&2
  exit 1
fi

# Check every package before publishing any: a published version is permanent.
for package in $pending; do
  echo "Checking $package"
  (
    cd "$package"
    dart pub get >/dev/null
    dart analyze . --fatal-warnings
    if [ -d test ]; then dart test; fi
    # A validation error fails this; warnings are only printed.
    dart pub publish --dry-run --ignore-warnings
  )
done

if [ -n "$(git status --porcelain)" ]; then
  echo "The checkout changed while testing:" >&2
  git status --short >&2
  exit 1
fi

if [ -n "$dry_run" ]; then
  echo "Dry run: would publish${pending:- nothing} and tag $tag at ${commit:0:7}"
  exit 0
fi

for package in $pending; do
  echo "Publishing $package"
  (cd "$package" && dart pub publish --force)
done

if [ -z "$remote_tag" ]; then
  echo "Tagging $tag at ${commit:0:7}"
  git tag -f -a "$tag" -m "$tag" "$commit"
  git push -q origin "refs/tags/$tag"
else
  echo "$tag is already on origin at ${commit:0:7}"
fi

echo "Released $tag"
