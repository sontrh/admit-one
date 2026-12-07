#!/usr/bin/env bash
# Publish the realm to the Onyx testnet, then open the standing free event that
# lets anyone try it: buy a ticket, admit yourself, see the stamp.
#
# Onyx stores new code inert: a submitted package is parked until the chain's
# package approver enables it (status: https://gpas.onyx.testnets.gno.land).
# So this script is run twice: once to submit, and again once the realm is
# active, to create the standing event.
#
# It is safe to run again. A package that is already active or parked is
# skipped, and if the node cannot say which, the script stops rather than
# guess: the chain accepts a resubmission and would charge for it again.
#
# It signs with a testnet hot key. The key's password is read from a file
# outside the repository straight into gnokey and is never printed.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/env.sh"

KEYS="${TAVERN_KEYS:-$HOME/.gnome-tavern-keys}" # gnokey home; also holds the file "password"
KEY="${TAVERN_KEY:-tavern}"
CHAIN=onyx-1
RPC="${ONYX_RPC:-https://rpc.onyx.testnets.gno.land:443}"
WEB=https://onyx.testnets.gno.land

NS="$(gnokey list -home "$KEYS" | sed -n "s/.* $KEY .*addr: \(g1[a-z0-9]*\).*/\1/p")"
[[ -n "$NS" ]] || {
	echo "no key named '$KEY' in $KEYS"
	exit 1
}
REG="gno.land/r/$NS/lamplighter/registry/v2"
AO="gno.land/r/$NS/admitone/v2"

[[ -d "$ROOT/$AO" ]] || {
	echo "the source tree is not under the namespace of key '$KEY' ($NS)"
	exit 1
}
[[ -r "$KEYS/password" ]] || {
	echo "$KEYS/password is missing: a file holding only the key's password"
	exit 1
}

# state prints active, parked or absent for a package path, and fails if the
# node's answers do not settle it.
state() {
	local files parked
	files="$(gnokey query vm/qfile -data "$1" -remote "$RPC" 2>&1 || true)"
	if grep -q '^data: ' <<<"$files" && grep -q 'gnomod.toml' <<<"$files"; then
		echo active
		return
	fi
	parked="$(gnokey query vm/qinertpaths -data "$1" -remote "$RPC" 2>&1 || true)"
	grep -q '^height: ' <<<"$parked" || return 1 # the node did not answer the question
	if sed 's/^data: //' <<<"$parked" | grep -Fxq "$1"; then
		echo parked
		return
	fi
	grep -q 'is not available' <<<"$files" || return 1 # some other error, not "no such package"
	echo absent
}

tx() { # tx <gnokey maketx args...>: broadcast, print a summary, fail unless it succeeded
	local out
	out="$(gnokey maketx "$@" -broadcast -chainid "$CHAIN" -remote "$RPC" \
		-insecure-password-stdin -home "$KEYS" "$KEY" <"$KEYS/password" 2>&1 || true)"
	out="$(grep -v -i 'enter password' <<<"$out" || true)"
	if [[ "$out" == *"OK!"* ]]; then
		grep -E 'OK!|GAS USED|HEIGHT|STORAGE|TOTAL TX COST|TX HASH' <<<"$out" | sed 's/^/    /' || true
		return 0
	fi
	echo "    transaction failed:"
	head -12 <<<"$out" | sed 's/^/    /'
	return 1
}

balance() { gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1 | sed -n 's/^data: "\(.*\)"/\1/p'; }
chain_now() {
	local t
	t="$(curl -s "${RPC%:443}/status" | sed -n 's/.*"latest_block_time": *"\([^"]*\)".*/\1/p' | head -1)"
	date -d "$t" +%s
}

echo "key $KEY = $NS, balance $(balance) on $CHAIN"

st="$(state "$REG")" || {
	echo "cannot tell whether $REG is live; try again later"
	exit 1
}
[[ "$st" == active ]] || {
	echo "the Lamplighter registry $REG is $st; publish Lamplighter first"
	exit 1
}

st="$(state "$AO")" || {
	echo "cannot tell whether $AO is already submitted; try again later"
	exit 1
}
case "$st" in
active) echo "active:  $AO" ;;
parked)
	echo "waiting for the approver: $AO"
	exit 0
	;;
absent)
	echo "submitting $AO"
	tx addpkg -pkgpath "$AO" -pkgdir "$ROOT/gno.land/r/$NS/admitone/v2" -gas-fee 100000ugnot -gas-wanted 100000000
	echo
	echo "Submitted, not active yet. Run this script again once the approver has enabled it:"
	echo "  https://gpas.onyx.testnets.gno.land/?path=$AO"
	exit 0
	;;
esac

home="$(gnokey query vm/qrender -data "$AO:" -remote "$RPC" 2>&1 || true)"
if grep -q 'No events yet' <<<"$home"; then
	now="$(chain_now)"
	start=$((now + 120))
	end=$((start + 89 * 24 * 3600))
	echo "opening the standing free event (until $(date -u -d "@$end" '+%Y-%m-%d'))"
	tx call -pkgpath "$AO" -func CreateEvent \
		-args "Judges' table" \
		-args "A free event that stays open: buy a ticket, then admit yourself and watch it get stamped." \
		-args "$start" -args "$end" -args 0 -args 1000 -args 1 -args 0 -args 0 \
		-gas-fee 20000ugnot -gas-wanted 20000000
else
	echo "events exist already; nothing to open"
fi

echo
echo "balance now $(balance)"
echo "Admit One: $WEB/r/$NS/admitone/v2"
