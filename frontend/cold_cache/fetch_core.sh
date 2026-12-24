#!/usr/bin/env bash
# Fetch the pinned official moonbitlang/core source checkout used by
# the cold-cache harness. The checkout is kept outside the repository
# (default: $COLD_CACHE_HOME/core, else ~/.cache/moonbit-native-cold-cache/core)
# so it is never committed; only the pinned HEAD is recorded here.
#
# Pinned HEAD: c08494f31adb8cffed2eea1ce6842c4568e29552
#   (chore: drop invalid as_free_fn attribute (#5366))
set -euo pipefail

CORE_URL="${CORE_URL:-https://github.com/moonbitlang/core.git}"
CORE_HEAD="${CORE_HEAD:-c08494f31adb8cffed2eea1ce6842c4568e29552}"
DEST="${1:-${COLD_CACHE_HOME:-$HOME/.cache/moonbit-native-cold-cache}/core}"

if [ -d "$DEST/.git" ]; then
  git -C "$DEST" fetch --depth 50 origin "$CORE_HEAD" 2>/dev/null || git -C "$DEST" fetch origin
  git -C "$DEST" checkout -q "$CORE_HEAD"
else
  git clone --depth 50 "$CORE_URL" "$DEST"
  git -C "$DEST" checkout -q "$CORE_HEAD"
fi

actual="$(git -C "$DEST" rev-parse HEAD)"
if [ "$actual" != "$CORE_HEAD" ]; then
  echo "ERROR: core checkout HEAD is $actual, expected $CORE_HEAD" >&2
  exit 1
fi
echo "core checkout: $DEST @ $actual"
