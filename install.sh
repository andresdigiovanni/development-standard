#!/usr/bin/env bash
# Set up development-standard in the current repository, and nowhere else.
# Options are passed to "devstd init". DEVSTD_REF chooses a tag or branch, and
# DEVSTD_SOURCE another repository.
set -euo pipefail

TEMP=''
cleanup() { [ -z "$TEMP" ] || rm -rf "${TEMP:?}"; }

fail() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

# A function, so that an interrupted download runs nothing.
main() {
  local source=${DEVSTD_SOURCE:-https://github.com/andresdigiovanni/development-standard}
  local ref=${DEVSTD_REF:-}
  git rev-parse --show-toplevel >/dev/null 2>&1 || fail "run this inside a Git repository"

  if [ -z "$ref" ]; then
    ref=$(git ls-remote --tags --refs "$source" | sed 's|.*refs/tags/||' |
      { grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' || true; } | sed 's/^v//' |
      sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1)
    [ -n "$ref" ] || fail "$source has no releases"
    ref=v$ref
  fi

  trap cleanup EXIT
  TEMP=$(mktemp -d)
  git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$ref" -- "$source" "$TEMP/tool" ||
    fail "could not download $ref from $source"
  "$TEMP/tool/.standard/bin/devstd" init "$@"
}

main "$@"
