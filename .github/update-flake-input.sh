#!/usr/bin/env bash
# Bump a GitHub flake input to its latest release tag.
#
# The tag in the input URL is the only place a version is written down;
# pkgs/default.nix reads the version back from flake.lock.
set -euo pipefail

GITHUB_OWNER="ideumi"
FLAKE_NIX="flake.nix"
FLAKE_LOCK="flake.lock"

CI=false
ONLY_CHECK=false
GITHUB_REPO=""
FLAKE_INPUT=""

usage() {
  echo "Usage: ${0##*/} --repo <github-repo> --input <flake-input> [--ci] [--only-check]" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --repo) GITHUB_REPO="${2:-}"; shift 2 ;;
    --input) FLAKE_INPUT="${2:-}"; shift 2 ;;
    --ci) CI=true; shift ;;
    --only-check) ONLY_CHECK=true; shift ;;
    *) echo "Unknown argument: $1" >&2; usage ;;
  esac
done

if [ -z "$GITHUB_REPO" ] || [ -z "$FLAKE_INPUT" ]; then
  usage
fi

BASE_URL="git+https://github.com/${GITHUB_OWNER}/${GITHUB_REPO}"
API="https://api.github.com/repos/${GITHUB_OWNER}/${GITHUB_REPO}"

set_output() {
  if $CI; then echo "$1=$2" >> "$GITHUB_OUTPUT"; fi
}

# Report "nothing to do" and exit successfully. A transient upstream problem
# must never turn the workflow red - it just means we retry on the next run.
skip() {
  echo "$1"
  set_output should_update false
  exit 0
}

# Echo the response body only if it is valid JSON, otherwise echo the fallback.
# curl -f already rejects HTTP >=400, but GitHub can also answer 200 with a
# non-JSON body (maintenance / anti-bot page).
fetch_json() {
  local url="$1" fallback="$2" body
  body=$(curl -sfL --retry 3 --retry-delay 2 --max-time 30 \
           -H 'Accept: application/json' "$url" 2>/dev/null) || body=""
  if [ -n "$body" ] && printf '%s' "$body" | jq -e . >/dev/null 2>&1; then
    printf '%s' "$body"
  else
    printf '%s' "$fallback"
  fi
}

# Strip the `V-` prefix upstream uses for release tags.
version_of() {
  printf '%s' "$1" | sed 's/^[Vv]-\{0,1\}//'
}

LATEST_TAG=$(fetch_json "${API}/releases/latest" '{}' | jq -r '.tag_name // empty')

# Fall back to tags if no releases exist
if [ -z "$LATEST_TAG" ]; then
  LATEST_TAG=$(fetch_json "${API}/tags?per_page=1" '[]' | jq -r '.[0].name // empty')
fi

if [ -z "$LATEST_TAG" ]; then
  skip "Could not determine latest version for ${GITHUB_REPO}"
fi

# The tag is interpolated into a sed expression and a flake URL below, so
# refuse anything outside a conservative character set.
if ! printf '%s' "$LATEST_TAG" | grep -qE '^[A-Za-z0-9._-]+$'; then
  skip "Refusing suspicious tag for ${GITHUB_REPO}: ${LATEST_TAG}"
fi

CURRENT_TAG=$(jq -r --arg input "$FLAKE_INPUT" \
  '.nodes[$input].original.ref // empty | sub("^refs/tags/"; "")' "$FLAKE_LOCK")
if [ -z "$CURRENT_TAG" ]; then
  skip "Could not find a pinned tag for input '${FLAKE_INPUT}' in ${FLAKE_LOCK}"
fi

CURRENT_VERSION=$(version_of "$CURRENT_TAG")
LATEST_VERSION=$(version_of "$LATEST_TAG")
echo "Current: ${CURRENT_VERSION}  Latest: ${LATEST_VERSION}"

if [ "$CURRENT_TAG" = "$LATEST_TAG" ]; then
  skip "Already up to date."
fi

echo "Update available: ${CURRENT_VERSION} -> ${LATEST_VERSION}"

# Exported so a later step can name the version in a failure report.
set_output current_version "$CURRENT_VERSION"
set_output latest_version "$LATEST_VERSION"

if $ONLY_CHECK; then
  set_output should_update true
  exit 0
fi

# Pin the flake input to the new tag, then make sure the rewrite happened.
sed -i "s|url = \"${BASE_URL}[^\"]*\"|url = \"${BASE_URL}?ref=refs/tags/${LATEST_TAG}\"|" "$FLAKE_NIX"
if ! grep -qF "\"${BASE_URL}?ref=refs/tags/${LATEST_TAG}\"" "$FLAKE_NIX"; then
  echo "Could not rewrite the ${FLAKE_INPUT} URL in ${FLAKE_NIX}" >&2
  exit 1
fi

nix flake update "$FLAKE_INPUT"

set_output should_update true
set_output commit_message "chore: update ${GITHUB_REPO} to ${LATEST_VERSION}"

echo "Updated ${GITHUB_REPO} to ${LATEST_VERSION}"
