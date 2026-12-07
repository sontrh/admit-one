// PKGPATH: gno.land/r/test/outside
package outside

// A realm that is not Admit One, standing in for a `gnokey maketx run` script
// (on chain, such a script's realm has the signer's own address). It holds a
// ticket and tries to hand it to a friend without the resale desk, through
// the one thing the realm gives it: what Token returns. It tries to make a
// teller that writes out of it, which worked in admitone/v1, and then each
// write GRC721 has.

import (
	"chain"
	"testing"
	"time"

	"gno.land/p/nt/grc721/v0"
	"gno.land/p/nt/testutils/v0"
	admitone "gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/admitone/v2"
)

var realmAddr = chain.PackageAddress("gno.land/r/g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx/admitone/v2")

// pay attaches coins to the next call, as -send does. The test banker does not
// move them by itself, so they are issued to the realm.
func pay(amount int64) {
	coins := chain.Coins{{"ugnot", amount}}
	testing.IssueCoins(realmAddr, coins)
	testing.SetOriginSend(coins)
}

func main(cur realm) {
	holder := cur.Address()
	friend := testutils.TestAddress("friend")
	now := time.Now().Unix()
	event := admitone.CreateEvent(cross(cur), "Gig", "", now+60, now+3660, 1000000, 10, 1, 0, 2000)
	pay(1000000)
	ticket := grc721.TokenID(admitone.Buy(cross(cur), event))
	testing.SetOriginSend(nil)

	var view any = admitone.Token()
	_, ok := view.(interface {
		RealmTeller(int, realm) grc721.Teller
	})
	println("the view can make a teller that writes:", ok)
	_, ok = view.(interface {
		RealmSubTeller(int, realm, string) grc721.Teller
	})
	println("or one for a sub-account:", ok)
	println("it is the grc721 package's own teller:", grc721.IsCanonicalTeller(admitone.Token()))

	println("transfer:", admitone.Token().TransferFrom(0, cur, holder, friend, ticket))
	println("approve:", admitone.Token().Approve(0, cur, friend, ticket))
	println("approve for all:", admitone.Token().SetApprovalForAll(0, cur, friend, true))

	println("the holder still holds it:", admitone.OwnerOf(string(ticket)) == holder)
	held, _ := admitone.Token().BalanceOf(friend)
	println("tickets the friend holds:", held)
}

// Output:
// the view can make a teller that writes: false
// or one for a sub-account: false
// it is the grc721 package's own teller: false
// transfer: teller is readonly
// approve: teller is readonly
// approve for all: teller is readonly
// the holder still holds it: true
// tickets the friend holds: 0
