#!/usr/bin/env bash
# End-to-end check on a throwaway local chain, with real transactions:
#
#   1. a paid event: tickets bought, one resold through the capped desk (and a
#      holder's own script failing to hand one over outside it), two holders
#      admitted at the door, two no-shows, and a Lamplighter job settling the
#      event at its end;
#   2. a free event: an RSVP and an attendance stamp;
#   3. a cancelled event: its job cancelled and every ticket refunded in full.
#
# It uses its own ports and its own keybase and never touches a real network.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/env.sh"

RPC=127.0.0.1:36657
WEB=127.0.0.1:8899
NS=g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx
REG=gno.land/r/$NS/lamplighter/registry/v2
AO=gno.land/r/$NS/admitone/v2
LOG="$(mktemp -t admitone-gnodev.XXXXXX)"

[[ -f "$ROOT/gno.land/r/$NS/lamplighter/registry/v2/registry.gno" ]] || {
	echo "the Lamplighter registry is missing; run: make deps"
	exit 1
}

# Throwaway keys with empty passwords, made on first use.
have_key() { gnokey list -home "$GNOHOME" 2>/dev/null | grep " $1 " >/dev/null; }
for name in organiser ann sam bo kim lighter; do
	have_key "$name" || printf '\n\n' | gnokey add "$name" -insecure-password-stdin -home "$GNOHOME" >/dev/null 2>&1
done
addr_of() { gnokey list -home "$GNOHOME" | sed -n "s/.* $1 .*addr: \(g1[a-z0-9]*\).*/\1/p"; }
ORG="$(addr_of organiser)"
ANN="$(addr_of ann)"
SAM="$(addr_of sam)"
BO="$(addr_of bo)"
KIM="$(addr_of kim)"
LIGHTER="$(addr_of lighter)"

# The realm lives in an address namespace, so the dev chain deploys it from
# that address, as a real network requires.
accounts=()
for name in organiser ann sam bo kim lighter; do accounts+=(-add-account "$name=20000000ugnot"); done
gnodev local -C "$ROOT/gno.land" \
	-node-rpc-listener "$RPC" -web-listener "$WEB" \
	-empty-blocks=true -empty-blocks-interval 1 \
	-add-account "$NS=10000000000ugnot" -deploy-key "$NS" "${accounts[@]}" \
	-no-watch -interactive=false \
	-paths "$REG,$AO" >"$LOG" 2>&1 &
DEV=$!
trap 'kill $DEV 2>/dev/null || true; wait $DEV 2>/dev/null || true' EXIT

ready=0
for _ in $(seq 1 180); do
	if grep -q 'node is ready' "$LOG"; then
		ready=1
		break
	fi
	kill -0 $DEV 2>/dev/null || break
	sleep 1
done
if [[ $ready -ne 1 ]]; then
	echo "gnodev did not become ready, see $LOG"
	exit 1
fi

fails=0
check() { # check <label> <haystack> <needle>
	if [[ "$2" == *"$3"* ]]; then
		echo "  ok    $1"
	else
		echo "  FAIL  $1 (wanted: $3)"
		{ echo "$2" | head -6 | sed 's/^/        /'; } || true
		fails=$((fails + 1))
	fi
}
tx() { # tx <key> <func> [flags...]: a call to the realm
	local key=$1 fn=$2
	shift 2
	echo "" | gnokey maketx call -pkgpath "$AO" -func "$fn" "$@" \
		-gas-fee 20000ugnot -gas-wanted 20000000 -broadcast -chainid dev \
		-remote "$RPC" -insecure-password-stdin -home "$GNOHOME" "$key" 2>&1 || true
}
reg() { # reg <key> <func> [flags...]: a call to the registry
	local key=$1 fn=$2
	shift 2
	echo "" | gnokey maketx call -pkgpath "$REG" -func "$fn" "$@" \
		-gas-fee 20000ugnot -gas-wanted 20000000 -broadcast -chainid dev \
		-remote "$RPC" -insecure-password-stdin -home "$GNOHOME" "$key" 2>&1 || true
}
# around <key> <ticket> <friend>: the holder signs a script of their own (maketx
# run) that tries to hand a ticket to a friend straight on the GRC721 ledger:
# first by making a teller that writes out of what Token returns, which is how
# admitone/v1 could be walked around, then with Token's own TransferFrom.
around() {
	local dir
	dir="$(mktemp -d -t admitone-run.XXXXXX)"
	cat >"$dir/around.gno" <<GNO
package main

import (
	"gno.land/p/nt/grc721/v0"
	admitone "$AO"
)

func main(cur realm) {
	friend := address("$3")
	var view any = admitone.Token()
	if maker, ok := view.(interface {
		RealmTeller(int, realm) grc721.Teller
	}); ok {
		if err := maker.RealmTeller(0, cur).TransferFrom(0, cur, cur.Address(), friend, "$2"); err != nil {
			panic(err)
		}
		return
	}
	if err := admitone.Token().TransferFrom(0, cur, cur.Address(), friend, "$2"); err != nil {
		panic("no way around the desk: " + err.Error())
	}
}
GNO
	echo "" | gnokey maketx run -gas-fee 20000ugnot -gas-wanted 20000000 -broadcast -chainid dev \
		-remote "$RPC" -insecure-password-stdin -home "$GNOHOME" "$1" "$dir/around.gno" 2>&1 || true
	rm -rf "$dir"
}
q() { gnokey query vm/qeval -data "$1" -remote "$RPC" 2>&1 | sed -n 's/^data: //p'; }
num() { q "$1" | sed -n 's/^(\(-\{0,1\}[0-9]*\) .*/\1/p'; }
page() { gnokey query vm/qrender -data "$AO:$1" -remote "$RPC" 2>&1; }
bal() { gnokey query "bank/balances/$1" -remote "$RPC" 2>&1 | sed -n 's/^data: "\([0-9]*\)ugnot"/\1/p'; }
delta() { sed -n 's/^STORAGE DELTA: *\(-\{0,1\}[0-9]*\) bytes.*/\1/p' <<<"$1"; }
refund_of() { # the storage deposit a transaction got back, in ugnot (0 if none)
	local r
	r="$(sed -n 's/^STORAGE REFUND: *\([0-9]*\)ugnot.*/\1/p' <<<"$1")"
	echo "${r:-0}"
}
chain_now() {
	local t
	t="$(curl -s "http://$RPC/status" | sed -n 's/.*"latest_block_time": *"\([^"]*\)".*/\1/p' | head -1)"
	date -d "$t" +%s
}
wait_until() { # wait_until <unix seconds>
	while (($(chain_now) < $1)); do sleep 2; done
}
MEASURED=()
measure() { MEASURED+=("$1|$(delta "$2")"); }

now="$(chain_now)"
START=$((now + 75))
END=$((START + 60))

echo "startup"
check "the realm serves its home page" "$(page "")" "# Admit One"

echo "1. a paid event"
out="$(tx organiser CreateEvent -send 1ugnot -args "Quiz night" -args "" -args "$START" -args "$END" \
	-args 1000000 -args 20 -args 2 -args 1000 -args 2000)"
check "refused: creating with an odd amount attached" "$out" "send nothing, or exactly 50000 ugnot"
out="$(tx organiser CreateEvent -send 50000ugnot -args "Quiz night" -args "Teams of four" -args "$START" -args "$END" \
	-args 1000000 -args 20 -args 2 -args 1000 -args 2000)"
check "the organiser creates a paid event with a Lamplighter job" "$out" "OK!"
measure "Create an event with a job" "$out"
JOB="$(num "$AO.JobOf(1)")"
check "the job is funded with the organiser's fee" "$(q "$REG.Balance($JOB)")" "(50000 int64)"

echo "2. a free event, open from the same time"
out="$(tx organiser CreateEvent -args "Judges' table" -args "Free: buy, then admit yourself" -args "$START" \
	-args "$((START + 3600))" -args 0 -args 50 -args 1 -args 0 -args 0)"
check "a free event needs no coins" "$out" "OK!"

out="$(tx ann Buy -send 1000000ugnot -args 1)"
check "ann buys a ticket" "$out" '("1-1" string)'
measure "Buy a ticket" "$out"
out="$(tx ann Buy -send 1000000ugnot -args 1)"
measure "Buy another ticket" "$out"
tx sam Buy -send 1000000ugnot -args 1 >/dev/null
tx sam Buy -send 1000000ugnot -args 1 >/dev/null
check "four tickets held, all in escrow" "$(q "$AO.InEscrow(1)")" "(4000000 int64)"
check "refused: a third ticket for one address" "$(tx sam Buy -send 1000000ugnot -args 1)" "at most 2 tickets"
check "refused: paying the wrong price" "$(tx kim Buy -send 999999ugnot -args 1)" "send exactly 1000000 ugnot"

echo "3. the resale desk"
check "refused: listing above face + 10%" "$(tx sam List -args 1-3 -args 5000000)" "list at 0 to 1100000 ugnot"
out="$(tx sam List -args 1-3 -args 1100000)"
check "sam lists at the cap" "$out" "OK!"
measure "List on the resale desk" "$out"
LISTED_AT="$(chain_now)"
check "refused: a holder's own script handing a ticket to a friend" "$(around sam 1-4 "$KIM")" "no way around the desk: teller is readonly"
check "the ticket has not moved" "$(q "$AO.OwnerOf(\"1-4\")")" "$SAM"
check "refused: buying a listing in its first minute" "$(tx bo BuyListed -send 1700000ugnot -args 1-3)" "the listing opens to buyers in"
check "refused: admitting before the doors open" "$(tx ann Admit -args 1-1)" "doors open at"

echo "4. the door"
open_at=$((LISTED_AT + 62))
((open_at > START)) || open_at=$START
echo "   waiting for the doors and the listing, $((open_at - $(chain_now))) s"
wait_until "$open_at"
check "refused: paying the price without the deposit allowance" "$(tx bo BuyListed -send 1100000ugnot -args 1-3)" "send exactly 1700000 ugnot"
sam_before="$(bal "$SAM")"
out="$(tx bo BuyListed -send 1700000ugnot -args 1-3)"
check "bo takes the listing" "$out" "OK!"
measure "Buy from the resale desk" "$out"
check "the seller gets the price plus 0.6 GNOT for the deposit the ticket carries" "$(($(bal "$SAM") - sam_before))" "1700000"
check "the ticket is bo's" "$(q "$AO.OwnerOf(\"1-3\")")" "$BO"
check "the face value stays in escrow" "$(q "$AO.InEscrow(1)")" "(4000000 int64)"
org_before="$(bal "$ORG")"
out="$(tx ann Admit -args 1-1)"
check "ann walks in" "$out" "OK!"
measure "Admit at the door" "$out"
check "walking in pays the organiser the price" "$(($(bal "$ORG") - org_before))" "1000000"
check "refused: admitting twice" "$(tx ann Admit -args 1-1)" "already admitted"
check "refused: a stranger admitting ann's ticket" "$(tx sam Admit -args 1-2)" "only the holder can do this"
tx bo Admit -args 1-3 >/dev/null
check "two admitted" "$(q "$AO.IsAdmitted(\"1-3\")")" "(true bool)"
ticket="$(page "ticket/1-1")"
check "the ticket page draws the ticket" "$ticket" "data:image/svg+xml;base64,"
check "and reads ADMITTED" "$ticket" "ADMITTED"
check "refused: a refund while the event is on" "$(tx ann Refund -args 1-2)" "refunds open when the event is cancelled or over"

tx kim Buy -args 2 >/dev/null
check "refused: coins sent to a free event" "$(tx kim Buy -send 1ugnot -args 2)" "send nothing: it is free"
tx kim Admit -args 2-1 >/dev/null
check "kim's attendance is on record" "$(q "$AO.Attended(2, \"$KIM\")")" "(true bool)"

echo "5. after the event"
echo "   waiting for the end, $((END - $(chain_now))) s"
wait_until "$((END + 2))"
org_before="$(bal "$ORG")"
lighter_before="$(bal "$LIGHTER")"
out="$(reg lighter Exec -args "$JOB" -max-deposit 10000ugnot)"
check "a lamplighter runs the event's job" "$out" "OK!"
measure "Settle, run by the Lamplighter job" "$out"
check "the organiser gets the no-show fee of the two unused tickets" "$(($(bal "$ORG") - org_before))" "400000"
check "the lamplighter is paid its reward" "$out" '"amount":50000'
check "refused: settling twice" "$(tx kim Settle -args 1)" "event 1 is already settled"
ann_before="$(bal "$ANN")"
out="$(tx ann Refund -args 1-2)"
check "ann's unused ticket is refunded" "$out" "OK!"
measure "Refund a no-show ticket" "$out"
check "the price minus the no-show fee, plus the ticket's storage deposit, less the gas fee" \
	"$(($(bal "$ANN") - ann_before))" "$((800000 + $(refund_of "$out") - 20000))"
check "refused: refunding an admitted ticket" "$(tx ann Refund -args 1-1)" "an admitted ticket has been used"
tx sam Refund -args 1-4 >/dev/null
check "nothing is left in escrow" "$(q "$AO.InEscrow(1)")" "(0 int64)"
out="$(tx bo Discard -args 1-3)"
check "bo discards his used ticket" "$out" "OK!"
measure "Discard a used ticket" "$out"
out="$(tx organiser Reclaim -args 1)"
check "the organiser cancels the finished job" "$out" "OK!"
measure "Reclaim the job" "$out"
check "the job is gone" "$(q "$REG.Exists($JOB)")" "(false bool)"

echo "6. a cancelled event"
now="$(chain_now)"
tx organiser CreateEvent -send 50000ugnot -args "Rained off" -args "" -args "$((now + 600))" -args "$((now + 1200))" \
	-args 500000 -args 10 -args 3 -args 0 -args 5000 >/dev/null
JOB3="$(num "$AO.JobOf(3)")"
tx kim Buy -send 500000ugnot -args 3 >/dev/null
check "refused: a stranger cancelling" "$(tx kim Cancel -args 3)" "only the organiser can cancel the event"
out="$(tx organiser Cancel -args 3)"
check "the organiser cancels" "$out" "OK!"
measure "Cancel an event with a job" "$out"
check "cancelling the event cancels its job" "$(q "$REG.Exists($JOB3)")" "(false bool)"
kim_before="$(bal "$KIM")"
out="$(tx kim Refund -args 3-1)"
check "a cancelled event refunds the full price, plus the storage deposit, less the gas fee" \
	"$(($(bal "$KIM") - kim_before))" "$((500000 + $(refund_of "$out") - 20000))"
check "nothing is left in escrow for it either" "$(q "$AO.InEscrow(3)")" "(0 int64)"
check "the home page lists the events" "$(page "")" "Rained off"

echo
echo "storage each step adds (+) or frees (-), in bytes:"
for m in "${MEASURED[@]}"; do printf '  %-40s %s\n' "${m%%|*}" "${m##*|}"; done
echo
if [[ $fails -ne 0 ]]; then
	echo "$fails check(s) failed; gnodev log: $LOG"
	exit 1
fi
echo "all checks passed"
