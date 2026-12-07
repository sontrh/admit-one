<p align="center">
  <img src="docs/logo.png" alt="Admit One logo: a ticket with a green admitted stamp" width="180">
</p>

<h1 align="center">Admit One</h1>

<p align="center"><strong>Event tickets on gno.land that pay at the door.</strong></p>

<p align="center">
  <a href="https://github.com/sontrh/admit-one/actions/workflows/ci.yml"><img src="https://github.com/sontrh/admit-one/actions/workflows/ci.yml/badge.svg" alt="ci"></a>
</p>

A ticket's price waits in the realm until its holder walks in. Admitting yourself at the door is what pays the organiser. If the event is cancelled, every ticket is refunded in full; if you never show up, you get the price back minus a no-show fee the event states up front. The realm has no transfer or gift: a ticket changes hands through a resale desk capped at face value plus a small markup, first come, first served. (Version 1 leaves one way around the desk open to accounts that may send run scripts; see [Limits](#limits).)

An entry for the [Gnome Tavern hackathon](https://dorahacks.io/hackathon/gnome-tavern/detail).

| | |
|---|---|
| Realm | `gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/admitone/v1` |
| Network | Onyx testnet (`onyx-1`) |
| Status | Live on Onyx since 2026-11-27 (submitted in block 1448819, enabled in block 1448827) |
| Live pages | [All events](https://onyx.testnets.gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/admitone/v1) · [Solstice Supper](https://onyx.testnets.gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/admitone/v1:event/5) (0.5 GNOT, open until 2026-12-22: seats in escrow, one admitted, one on the resale desk) · [Open Mic](https://onyx.testnets.gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/admitone/v1:event/4) (a short paid night, settled on time by [Lamplighter job 10](https://onyx.testnets.gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/lamplighter/registry/v2:job/10)) · [Judges' table](https://onyx.testnets.gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/admitone/v1:event/1) (free, open until 2027-02-24) · [Quiz night](https://onyx.testnets.gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/admitone/v1:event/2) · [an admitted ticket](https://onyx.testnets.gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/admitone/v1:ticket/2-1) |
| Demo video | [youtu.be/eZUCVWMy2w8](https://youtu.be/eZUCVWMy2w8) (1:58, whiteboard, English captions) |

## Contents

- [The problem](#the-problem)
- [How it works](#how-it-works)
- [Try it](#try-it)
- [API](#api)
- [Trust model](#trust-model)
- [Where the storage deposit goes](#where-the-storage-deposit-goes)
- [Use it from your realm](#use-it-from-your-realm)
- [Tests](#tests)
- [Limits](#limits)
- [Prior art](#prior-art)
- [Deployment on Onyx](#deployment-on-onyx)
- [Layout](#layout)

## The problem

Buying a ticket today means paying a stranger in advance and hoping. The organiser holds your money whether or not the event happens; a cancelled show becomes a refund you have to chase. Scalpers buy the seats and resell them at whatever the market bears. And the organiser, for their part, cannot tell how many of the people who paid will actually turn up.

A gno.land team member's list of dapp ideas for launch names "Event page with RSVP" and "Proof-of-attendance badge" ([gnolang/gno#6102](https://github.com/gnolang/gno/issues/6102)). Admit One is both, with the money handled so that neither side has to trust the other more than the event says.

## How it works

```
organiser --CreateEvent(name, start, end, price, seats, caps, no-show fee)--> realm
buyer     --Buy, sending the price---------------------------------------->  realm keeps the price in escrow
holder    --Admit, at the door (between start and end)--------------------->  realm --price--> organiser
          after the end, for each ticket that never came in:
anyone    --Settle (or the event's Lamplighter job)------------------------>  realm --no-show fee--> organiser
holder    --Refund------------------------------------------------------->   realm --price - fee--> holder
          if the organiser cancels before the start:
holder    --Refund------------------------------------------------------->   realm --full price--> holder
```

<p align="center">
  <img src="docs/tickets.png" alt="Three tickets as their pages draw them: valid, for resale, and admitted" width="420">
</p>

- **A ticket is a GRC721 token** (`gno.land/p/nt/grc721/v0`). Its page draws it as an SVG ticket, stamped once it is for resale, admitted, unused or cancelled. Whoever checks the door looks at the stamp.
- **Escrow until admitted.** The organiser is paid ticket by ticket, as people walk in. Money for tickets that are not used never passes through the organiser's hands.
- **No-show fee.** Fixed at creation (0 to 100% of the price). It is the only amount a buyer trusts the organiser with: even if the event silently never happens, a holder gets the price minus that fee back once the end time has passed.
- **Capped resale.** A holder who cannot go lists the ticket at no more than face value plus the event's markup (0 to 50%). A listing opens to buyers a minute after it is posted, and then the first buyer takes it, so a seller cannot list and sell to a chosen buyer in one transaction. The buyer pays the listed price plus 0.6 GNOT, all of it to the seller: the 0.6 GNOT stands for the storage deposit the ticket already carries, which the chain will hand to the buyer when the ticket is finally refunded or discarded. The face value stays in escrow with the ticket. There is no transfer or gift.
- **Per-address cap.** An event says how many tickets one address may hold, counting resale purchases.
- **Free events** (price 0) are an RSVP list with an attendance stamp.
- **On time without anyone remembering.** An organiser who sends 0.05 GNOT with `CreateEvent` gets a one-shot [Lamplighter](https://github.com/sontrh/lamplighter) job due at the end of the event: whoever runs it settles the event and is paid the 0.05 GNOT. Cancelling the event cancels the job and returns the fee.
- **Stamps can be thrown away.** After the event, an admitted holder may `Discard` the ticket to take back the storage deposit buying it locked.

## Try it

On Onyx you need a gnokey key with test GNOT from the [faucet](https://faucet.gno.land). Two events are open through the judging days:

```sh
AO=gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/admitone/v1
ONYX="-gas-fee 30000ugnot -gas-wanted 30000000 -broadcast -chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443"

# Solstice Supper (event 5): 0.5 GNOT a seat, open until 2026-12-22 12:00 UTC.
gnokey maketx call -pkgpath $AO -func Buy -args 5 -send 500000ugnot $ONYX <your key>   # prints your ticket, e.g. ("5-4" string)
gnokey maketx call -pkgpath $AO -func Admit -args 5-4 $ONYX <your key>                 # pays the organiser; the ticket is stamped ADMITTED
# or take the seat on the resale desk: its listed price, 0.55 GNOT, plus 0.6 GNOT for the deposit it carries
gnokey maketx call -pkgpath $AO -func BuyListed -args 5-3 -send 1150000ugnot $ONYX <your key>

# Judges' table (event 1): free, open until 2027-02-24. Buy with -args 1 and no -send, then Admit.
```

Each call costs its 0.03 GNOT fee. Buying also locks a storage deposit of 0.6 to 1 GNOT with the ticket, which comes back when the ticket is refunded or discarded, and that is possible only after the event has ended (2026-12-22 for the supper, 2027-02-24 for the Judges' table). Your tickets are listed under `:u/<your address>`.

The links on the realm's pages (**Buy a ticket**, **Admit me**) open gnoweb's form for the same calls. Two things to know there: the command gnoweb prints asks for a fee of 1 GNOT a call (`-gas-fee 1000000ugnot`; the chain charges the fee asked for, not the gas used), and for a paid call you must switch on "Add to the command" for the coins, or the realm answers "send exactly ... ugnot".

Locally (needs git, make and Go 1.25.9 or newer):

```sh
make tools   # builds gno, gnokey and gnodev at v1.8.0-rc.1, what Onyx ran when this was deployed, and fetches the Lamplighter registry
make test    # unit tests
make smoke   # the whole story with real transactions on a throwaway local chain (about three minutes)
make dev     # a local chain with gnoweb at http://127.0.0.1:8899
```

## API

| Function | Who | What it does |
|---|---|---|
| `CreateEvent(name, details, start, end, price, capacity, maxPerAddr, markupBps, noShowBps) uint64` | anyone (becomes the organiser); send nothing, or 50,000 ugnot for a Lamplighter job | Puts an event on sale. Times are unix seconds. |
| `Buy(eventID) string` | a user, sending exactly the price | Mints the next ticket to the caller and returns its id, e.g. `3-17`. |
| `List(ticketID, price)` / `Unlist(ticketID)` | the holder, before the end | Puts the ticket on, or takes it off, the resale desk. |
| `BuyListed(ticketID)` | a user, a minute after the listing, sending the listed price + 600,000 ugnot | Buys from the desk; the seller is paid both at once. |
| `Admit(ticketID)` | the holder, between start and end | Stamps the ticket and pays the organiser its price. |
| `Cancel(eventID)` | the organiser, before the start | Makes every ticket refundable in full; cancels the job. |
| `Settle(eventID)` | anyone, after the end | Pays the organiser the no-show fee of every ticket still unused. |
| `Refund(ticketID)` | the holder of an unused ticket | Full price if cancelled; price minus the fee after the end. Burns the ticket. |
| `Discard(ticketID)` | the holder of an admitted ticket, after the end | Burns it and returns its storage deposit. |
| `Reclaim(eventID)` | the organiser, after settling | Cancels the finished job and recovers its storage deposit. |
| `Token()`, `OwnerOf`, `IsAdmitted`, `Attended(eventID, addr)`, `Seats`, `InEscrow`, `JobOf` | query | Read the state. The home page lists events 20 a page (`:page/<n>`). |

Bounds: names up to 60 bytes and details up to 280 bytes of printable text; an event starts within a year and lasts 1 minute to 90 days; 1 to 1,000 seats; price up to 1,000,000 GNOT.

## Trust model

**What the organiser can do with your money: nothing until you walk in.** The organiser cannot withdraw escrow, cannot cancel once the event has started, and cannot move or revoke tickets.

**What a buyer risks: the no-show fee.** If the event happens, you admit yourself and the organiser is paid. If it is cancelled, you get the ticket's price back in full. If it simply does not happen and the organiser does not cancel, you get the price minus the no-show fee back after the end. The event page states that amount before you buy.

**What the door has to check: the ticket page.** Admission is the holder's own transaction, from their own wallet; the stamp on the ticket's page, with the time it was admitted, is the proof. A door can also look the ticket up on the event's door list. The page is public, so the door notes which tickets it has let in: the stamp shows that a ticket was used, not who is showing it.

**What the realm checks on every call.** Paying functions accept only a direct call from a user (`runtime.AssertOriginCall`) and exactly the right amount. Coins leave only after the state that decides them is written (in `CreateEvent` the job's fee goes to the registry before the event is stored; if anything after it fails, the whole transaction is undone). The Lamplighter callback is unexported and acts only for the registry and only for a job this realm posted. If somebody settles an event by hand first, the job still completes and pays its runner, so it never sits stuck in the registry's queue.

## Where the storage deposit goes

gno.land locks 100 ugnot per byte of state from whoever sends the transaction that adds it, and pays it back to whoever frees it. Measured on Onyx on 2026-11-27, in the rehearsal described under [Tests](#tests):

| Step | State | Paid by / refunded to |
|---|---|---|
| Create an event with a Lamplighter job | +10,891 to +10,988 bytes | the organiser |
| Buy a ticket | +5,731 to +9,707 bytes | the buyer |
| List on the resale desk | +12 bytes | the seller |
| Buy from the resale desk | +2,055 bytes | the new holder, who also pays the seller 0.6 GNOT for the ticket's existing deposit |
| Admit at the door | +12 bytes | the holder |
| Settle, run by the Lamplighter bot | +1 byte (100 ugnot) | the runner, paid 0.05 GNOT for it: fee 13,837, net +36,063 ugnot |
| Refund an unused ticket | −7,627 to −9,692 bytes | back to the holder |
| Discard a used ticket | −9,706 bytes | back to the holder |
| Reclaim the job | −7,231 bytes | back to the organiser |
| Cancel an event with a job | −7,237 bytes | back to the organiser |

So a ticket costs its buyer between 0.57 and 0.97 GNOT of deposit on top of the price, depending on the shape of the realm's trees at that moment; refunding or discarding the ticket gives it back. The event page's Buy link says "about 0.6 GNOT", which is the low end of that range.

## Use it from your realm

```go
import "gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/admitone/v1"

// Only people who were at event 3 may claim this.
func Claim(cur realm) {
	if !admitone.Attended(3, cur.Previous().Address()) {
		panic("you were not there")
	}
	// ...
}
```

`Attended` is true for the address that bought the ticket through the realm, once the ticket is admitted. For a check that follows the ticket itself, use `OwnerOf(ticketID) == addr && IsAdmitted(ticketID)`.

`admitone.Token()` is a GRC721 teller over every ticket, meant for reading (see [Limits](#limits)).

## Tests

- **Unit** (`make test`, 10 tests): the whole night (buying, the per-address cap, a capped resale after the listing delay, admissions, two no-shows settled by a Lamplighter job, refunds, discarding, reclaiming), a cancelled event with a ticket still listed, no cancelling once started, a free event, refunds before settling, a manual settle that still lets the job finish, resale rules and holder-only calls, every refusal of `CreateEvent` including invisible names, the callback's caller check, and the pages with paging. Every money test ends by checking that the realm holds exactly the escrow of its live tickets.
- **On Onyx** (2026-11-27): a rehearsal with four separate accounts (an organiser, two buyers, a resale buyer) and the Lamplighter bot: 45 checks passed. Four tickets bought, one resold through the desk after its minute, two holders admitted at the door, the bot settling the event at its end, two no-shows refunded, a used ticket discarded, the job reclaimed, and a second event cancelled and refunded. 15 refusals were checked by simulation, among them a listing above the cap, buying a listing in its first minute or without the deposit allowance, admitting before the doors open or twice or with someone else's ticket, a refund while the event is on, a stranger cancelling, and a second ticket for one address. One check first failed because a test account ran out of coins before the realm was reached; it passed when repeated. The script that drove the rehearsal also took the screenshots for the video and is not in this repository; its transactions are on chain: the quiz night and its job in block 1448934, the four purchases in 1448937 to 1448940, the listing and the resale in 1448942 and 1448963, the admissions in 1449053 and 1449054, the settlement by the job in 1449192, the no-show refunds in 1449196 and 1449197, and the cancelled event in 1449203 to 1449206. The quiz night's job (8) reads "cancelled" on the registry today because its organiser reclaimed the deposit after it ran.
- **For the judging days** (2026-12-07), with the author's demo accounts: the Open Mic (event 4), a paid night of eighteen minutes with one seat admitted and one no-show, which the Lamplighter bot settled at its end and whose job was left in place to show its run; and the Solstice Supper (event 5), open until 2026-12-22, with one seat admitted, one held and one on the resale desk. The bot makes a pass every 30 minutes until then.
- **End to end** (`make smoke`, 45 checks): the same story with real transactions on a local chain, including the refusals a direct call must hit, and the storage measurements above.

## Limits

- **One person, many wallets.** The per-address cap does not stop someone with several addresses, and a wallet key can be sold with the ticket in it.
- **A resale can still be arranged.** The minute's wait makes a pre-arranged resale a race the seller can lose, not impossible: a seller and a buyer who are both watching can still be first.
- **Self check-in.** A holder could admit themselves without being there; that pays the organiser, so it harms nobody but makes `Attended` mean "admitted", not "seen".
- **A phone wallet at the door.** Admission needs the holder's own transaction.
- **Time comes from block time.** Doors open and close with the chain's clock.
- **The deposit estimate on the page is low.** The Buy link says "about 0.6 GNOT"; on Onyx a purchase locked 0.57 to 0.97 GNOT (see above).
- **Transfers around the desk (v1).** `Token()` returns the ticket ledger's teller, and a caller that is itself a realm at the holder's own address, which is what a `maketx run` script is, can reach the ledger's `TransferFrom` through it. A holder who may send run scripts can so move a ticket without the desk, its price cap, its minute's wait and the per-address cap; `Attended` then still names the buyer. The escrowed money is not at risk: refunds, admissions and resale payouts follow the ledger's owner. On Onyx one address may send run scripts (`vm:p:run_submitters`), so ordinary accounts cannot do this there. The fix is a transfer hook that only the desk opens, in the next version of the realm.
- **Refunds are of the face value.** Someone who bought on the resale desk paid up to the markup more, and the 0.6 GNOT for the deposit; a cancellation or a no-show refund returns the ticket's price, not the markup.
- **Not audited.** Two reviews by AI reviewers that were given only the code, one before deployment and one on 2026-12-07, found no way to take or strand escrowed money. The first one's findings were fixed before publishing; the second found the transfer limit above.

## Prior art

- [gno.land/events](https://gno.land/events) lists gno.land's own events, and [Zenao](https://github.com/samouraiworld/zenao) is an event platform from the gno.land community. Admit One is about the ticket and the money: escrow until admitted, a capped resale desk, and refunds that need nobody's permission.
- POAP and similar attendance badges prove presence after the fact; here the badge is the ticket itself, stamped at the door.
- Ticketing systems with face-value resale (Twickets, GET Protocol) cap prices off-chain or per platform; here the cap is part of the ticket.

## Deployment on Onyx

Published from `g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx` with [`scripts/deploy-onyx.sh`](scripts/deploy-onyx.sh), which also opened the standing free event:

| | |
|---|---|
| Realm | [`gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/admitone/v1`](https://onyx.testnets.gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/admitone/v1) |
| Submitted | block 1448819, 2026-11-27 |
| Enabled by the approver | block 1448827, 2026-11-27 10:29 UTC |
| Uses | [Lamplighter registry](https://onyx.testnets.gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/lamplighter/registry/v2), live since 2026-11-24 |

## Layout

```
gno.land/r/<address>/admitone/v1/   the realm: logic, pages, the SVG ticket, tests
scripts/                            toolchain bootstrap, Lamplighter fetch, smoke test, Onyx deploy
```

## License

[MIT](LICENSE)
