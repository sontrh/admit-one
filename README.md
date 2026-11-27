<p align="center">
  <img src="docs/logo.png" alt="Admit One logo: a ticket with a green admitted stamp" width="180">
</p>

<h1 align="center">Admit One</h1>

<p align="center"><strong>Event tickets on gno.land that pay at the door.</strong></p>

<p align="center">
  <a href="https://github.com/sontrh/admit-one/actions/workflows/ci.yml"><img src="https://github.com/sontrh/admit-one/actions/workflows/ci.yml/badge.svg" alt="ci"></a>
</p>

A ticket's price waits in the realm until its holder walks in. Admitting yourself at the door is what pays the organiser. If the event is cancelled, every ticket is refunded in full; if you never show up, you get the price back minus a no-show fee the event states up front. Tickets cannot be passed around privately: they move only through a resale desk capped at face value plus a small markup, first come, first served.

An entry for the [Gnome Tavern hackathon](https://dorahacks.io/hackathon/gnome-tavern/detail).

| | |
|---|---|
| Realm | `gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/admitone/v1` |
| Network | Onyx testnet (`onyx-1`) |
| Status | Submitted to Onyx in block 1448819 (2026-11-27); Onyx enables new code after its approver passes it. |
| Try it | the standing free event "Judges' table": buy a ticket, admit yourself, watch it get stamped |
| Demo video | not recorded yet |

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
- [Layout](#layout)

## The problem

Buying a ticket today means paying a stranger in advance and hoping. The organiser holds your money whether or not the event happens; a cancelled show becomes a refund you have to chase. Scalpers buy the seats and resell them at whatever the market bears. And the organiser, for their part, cannot tell how many of the people who paid will actually turn up.

On gno.land the gno.land team lists "Event page with RSVP" and "Proof-of-attendance badge" among the dapps it wants to see built ([gnolang/gno#6102](https://github.com/gnolang/gno/issues/6102)). Admit One is both, with the money handled so that neither side has to trust the other more than the event says.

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

- **A ticket is a GRC721 token** (`gno.land/p/nt/grc721/v0`). Its page draws it as an SVG ticket with a stamp: valid, for resale, admitted, unused, or cancelled. Whoever checks the door looks at the stamp.
- **Escrow until admitted.** The organiser is paid ticket by ticket, as people walk in. Money for tickets that are not used never passes through the organiser's hands.
- **No-show fee.** Fixed at creation (0 to 100% of the price). It is the only amount a buyer trusts the organiser with: even if the event silently never happens, a holder gets the price minus that fee back once the end time has passed.
- **Capped resale.** A holder who cannot go lists the ticket at no more than face value plus the event's markup (0 to 50%). A listing opens to buyers a minute after it is posted, and then the first buyer takes it, so a seller cannot list and sell to a chosen buyer in one transaction. The buyer pays the listed price plus 0.6 GNOT, all of it to the seller: the 0.6 GNOT stands for the storage deposit the ticket already carries, which the chain will hand to the buyer when the ticket is finally refunded or discarded. The face value stays in escrow with the ticket. There is no transfer or gift.
- **Per-address cap.** An event says how many tickets one address may hold, counting resale purchases.
- **Free events** (price 0) are an RSVP list with an attendance stamp.
- **On time without anyone remembering.** An organiser who sends 0.05 GNOT with `CreateEvent` gets a one-shot [Lamplighter](https://github.com/sontrh/lamplighter) job due at the end of the event: whoever runs it settles the event and is paid the 0.05 GNOT. Cancelling the event cancels the job and returns the fee.
- **Stamps can be thrown away.** After the event, an admitted holder may `Discard` the ticket to take back the storage deposit buying it locked.

## Try it

On Onyx, open the realm and the event "Judges' table". It is free and stays open: click **Buy a ticket**, open your ticket from the door list, click **Admit me**, and reload: the ticket is stamped ADMITTED. Your tickets are listed under `:u/<your address>`.

Locally (needs git, make and Go 1.25.9 or newer):

```sh
make tools   # builds gno, gnokey and gnodev at v1.8.0-rc.1, the version Onyx runs, and fetches the Lamplighter registry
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

**What a buyer risks: the no-show fee.** If the event happens, you admit yourself and the organiser is paid. If it is cancelled, you get everything back. If it simply does not happen and the organiser does not cancel, you get the price minus the no-show fee back after the end. The event page states that amount before you buy.

**What the door has to check: the ticket page.** Admission is the holder's own transaction, from their own wallet; the stamp on the ticket's page, with the time it was admitted, is the proof. A door can also look the ticket up on the event's door list.

**What the realm checks on every call.** Paying functions accept only a direct call from a user (`runtime.AssertOriginCall`) and exactly the right amount. Every state change happens before any coins are sent. The Lamplighter callback is unexported and acts only for the registry and only for a job this realm posted. If somebody settles an event by hand first, the job still completes and pays its runner, so it never sits stuck in the registry's queue.

## Where the storage deposit goes

gno.land locks 100 ugnot per byte of state from whoever sends the transaction that adds it, and pays it back to whoever frees it. Measured with `make smoke` on a local chain running gno v1.8.0-rc.1:

| Step | State | Paid by / refunded to |
|---|---|---|
| Create an event with a job | +7,952 bytes | the organiser |
| Buy a ticket | +5,729 to +7,651 bytes | the buyer |
| List on the resale desk | +12 bytes | the seller |
| Buy from the resale desk | +2,061 bytes | the new holder (who also pays the seller 0.6 GNOT for the ticket's existing deposit) |
| Admit at the door | +12 bytes | the holder |
| Settle, run by the Lamplighter job | +20 bytes | the runner (paid 0.05 GNOT for it) |
| Refund an unused ticket | −7,642 bytes | back to the holder |
| Discard a used ticket | −9,718 bytes | back to the holder |
| Reclaim the job | −5,233 bytes | back to the organiser |
| Cancel an event with a job | −5,243 bytes | back to the organiser |

The size of a purchase varies with the shape of the realm's trees at that moment.
So a ticket costs its buyer about 0.6 to 0.8 GNOT of deposit on top of the price, and refunding or discarding the ticket gives it back. The event page says so next to the Buy link.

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

`admitone.Token()` is a read-only GRC721 teller over every ticket.

## Tests

- **Unit** (`make test`, 11 tests): the whole night (buying, the per-address cap, a capped resale after the listing delay, admissions, two no-shows settled by a Lamplighter job, refunds, discarding, reclaiming), a cancelled event with a ticket still listed, no cancelling once started, a free event, refunds before settling, a manual settle that still lets the job finish, resale rules and holder-only calls, every refusal of `CreateEvent` including invisible names, the callback's caller check, and the pages with paging. Every money test ends by checking that the realm holds exactly the escrow of its live tickets.
- **End to end** (`make smoke`, 45 checks): the same story with real transactions on a local chain, including the refusals a direct call must hit, and the storage measurements above.

## Limits

- **One person, many wallets.** The per-address cap does not stop someone with several addresses, and a wallet key can be sold with the ticket in it.
- **A resale can still be arranged.** The minute's wait makes a pre-arranged resale a race the seller can lose, not impossible: a seller and a buyer who are both watching can still be first.
- **Self check-in.** A holder could admit themselves without being there; that pays the organiser, so it harms nobody but makes `Attended` mean "admitted", not "seen".
- **A phone wallet at the door.** Admission needs the holder's own transaction.
- **Time comes from block time.** Doors open and close with the chain's clock.
- **Not audited.**

## Prior art

- [`r/gnoland/events`](https://gno.land/r/gnoland/events) lists gno.land's own events, and [Zenao](https://github.com/samouraiworld/zenao) is an event platform from the gno.land community. Admit One is about the ticket and the money: escrow until admitted, a capped resale desk, and refunds that need nobody's permission.
- POAP and similar attendance badges prove presence after the fact; here the badge is the ticket itself, stamped at the door.
- Ticketing systems with face-value resale (Twickets, GET Protocol) cap prices off-chain or per platform; here the cap is part of the ticket.

## Layout

```
gno.land/r/<address>/admitone/v1/   the realm: logic, pages, the SVG ticket, tests
scripts/                            toolchain bootstrap, Lamplighter fetch, smoke test, Onyx deploy
```

## License

[MIT](LICENSE)
