#!/usr/bin/env bash
# Fetch the Lamplighter registry that settles events on time, at the commit
# that is live on Onyx, into gno.land/r/<address>/lamplighter/registry/v2
# (git-ignored). Tests and the local chain need its source; on Onyx it is
# already deployed at that path.
#
# LAMPLIGHTER_SRC=/path/to/a/lamplighter/clone uses a local clone instead of
# downloading one.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NS=g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx
REPO="${LAMPLIGHTER_REPO:-https://github.com/sontrh/lamplighter.git}"
REV="${LAMPLIGHTER_REV:-efde3e8fd2b250e8e3ac8ebf2f35bfe20e9e648b}"
PKG="gno.land/r/$NS/lamplighter/registry/v2"
DEST="$ROOT/$PKG"

SRC="${LAMPLIGHTER_SRC:-$ROOT/.tools/lamplighter}"
if [[ ! -d "$SRC/.git" ]]; then
	git clone --quiet --filter=blob:none "$REPO" "$SRC"
fi
git -C "$SRC" cat-file -e "$REV^{commit}" 2>/dev/null || git -C "$SRC" fetch --quiet origin

rm -rf "$DEST"
mkdir -p "$DEST"
# The registry's own tests stay out: they belong to the Lamplighter repo.
git -C "$SRC" archive "$REV" "$PKG" | tar -x -C "$ROOT" --exclude='*_test.gno'
echo "lamplighter registry ${REV:0:7} -> $PKG"
