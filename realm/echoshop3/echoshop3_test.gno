package echoshop3

import (
	"strings"
	"testing"
)

const (
	alice = "g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5"
	bob   = "g1ecely4gjy0yl6s9kt409ll330q9hk2lj9ls3ec"
	phone = "g125elae0x5mhgeaqhkeqfp0wux85ug4wnvutqw3"
)

func reset() {
	agent = map[string]string{}
	lastDay = map[string]string{}
	bought = map[string]int{}
	saves = map[string]string{}
	savedAt = map[string]int64{}
	income, escrow = 0, 0
	team = map[string]bool{}
	listings = []listing{}
	openCount = map[string]int{}
	admin = bob
	players, streak, best, top = map[string]bool{}, map[string]int{}, map[string]int{}, []string{}
	checkins, dayKey, dayCount, sales, revenue = 0, "", 0, 0, 0
	openTotal, trades, volume = 0, 0, 0
}

func TestAttendOncePerDay(t *testing.T) {
	reset()
	must(attend(alice, "2026-12-05"))
	if err := attend(alice, "2026-12-05"); err != ErrAttended {
		t.Fatalf("same day must be blocked: %v", err)
	}
	must(attend(alice, "2026-12-06"))
}

func TestBuyWithGnot(t *testing.T) {
	reset()
	if cost("ticket") != 320_000 || cost("nope") != -1 {
		t.Fatal("prices are fixed in GNOT")
	}
	if _, err := buy(alice, "ticket", 1, 319_999); err != ErrInsufficient || bought[alice+"|ticket"] != 0 {
		t.Fatalf("underpay must be blocked: %v", err)
	}
	back, err := buy(alice, "ticket", 2, 1_000_000)
	if err != nil || back != 360_000 || bought[alice+"|ticket"] != 2 {
		t.Fatalf("buy 2 with change: back=%d err=%v", back, err)
	}
	if _, err := buy(alice, "nope", 1, 1_000_000); err != ErrUnknownItem {
		t.Fatalf("unknown item: %v", err)
	}
	if _, err := buy(alice, "ticket", 0, 1_000_000); err != ErrAmount {
		t.Fatalf("zero count: %v", err)
	}
	if _, err := buy(alice, "cos_halo", 2, 100_000_000); err != ErrLimit || bought[alice+"|cos_halo"] != 0 {
		t.Fatalf("limit: %v", err)
	}
}

func TestSaveLoad(t *testing.T) {
	reset()
	if err := save(alice, "", 1); err != ErrSaveSize {
		t.Fatalf("empty save: %v", err)
	}
	must(save(alice, "abc", 7))
	if LoadGame(alice) != "abc" || SavedAt(alice) != 7 || LoadGame(bob) != "" {
		t.Fatalf("save must be per account")
	}
}

func TestMarket(t *testing.T) {
	reset()
	if _, err := list(alice, "bad|name", 1, 5); err != ErrListing {
		t.Fatalf("bad name: %v", err)
	}
	if _, err := list(alice, "potion", 1, 0); err != ErrListing {
		t.Fatalf("zero price: %v", err)
	}
	id, err := list(alice, "potion", 2, 500_000)
	if err != nil || id != 1 || openCount[alice] != 1 {
		t.Fatalf("list: %d %v", id, err)
	}
	if _, err := buyListing(alice, 1, 500_000, 10); err != ErrOwnListing {
		t.Fatalf("own listing: %v", err)
	}
	if _, err := buyListing(bob, 1, 499_999, 10); err != ErrExact || listings[0].state != 0 {
		t.Fatalf("wrong amount must not close the listing: %v", err)
	}
	seller, err := buyListing(bob, 1, 500_000, 10)
	if err != nil || seller != alice || listings[0].state != 3 || escrow != 500_000 || listings[0].buyer != bob || openCount[alice] != 0 {
		t.Fatalf("buy: %s %v", seller, err)
	}
	if _, err := buyListing(bob, 1, 500_000, 10); err != ErrNoListing {
		t.Fatalf("sold listing: %v", err)
	}
	id2, _ := list(alice, "seal", 1, 200_000)
	if err := unlist(bob, id2); err != ErrNotSeller {
		t.Fatalf("only seller cancels: %v", err)
	}
	must(unlist(alice, id2))
	if _, err := buyListing(bob, id2, 200_000, 10); err != ErrNoListing {
		t.Fatalf("cancelled listing: %v", err)
	}
	if Market() != "" || Mine(bob) != "1|potion|2|500000|"+alice+"|3|"+bob+"|10" {
		t.Fatalf("views: %q %q", Market(), Mine(bob))
	}
	for i := 0; i < MaxOpen; i++ {
		must2(list(alice, "herb", 1, 1))
	}
	if _, err := list(alice, "herb", 1, 1); err != ErrTooMany {
		t.Fatalf("open limit: %v", err)
	}
}

func must2(_ int, err error) { must(err) }

func TestDelegate(t *testing.T) {
	reset()
	if err := delegate(alice, "short"); err != ErrPhone {
		t.Fatalf("bad address: %v", err)
	}
	if err := delegate(alice, alice); err != ErrPhone {
		t.Fatalf("self: %v", err)
	}
	must(delegate(alice, phone))
	if who(phone) != alice || who(alice) != alice || who(bob) != bob || MainOf(phone) != alice {
		t.Fatalf("phone must act as alice")
	}
	if err := delegate(phone, bob); err != ErrPhone {
		t.Fatalf("an agent cannot delegate: %v", err)
	}
	// 휴대폰이 올린 매물은 본 계정의 것
	id, _ := list(who(phone), "potion", 1, 100)
	if listings[id-1].seller != alice {
		t.Fatalf("listing must belong to the main account")
	}
	if err := undelegate(bob, phone); err != ErrPhone {
		t.Fatalf("only the main account removes: %v", err)
	}
	must(undelegate(alice, phone))
	if who(phone) != phone {
		t.Fatalf("removed agent must act as itself")
	}
}

func TestCrossingCallUsesSigner(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(address(alice)))
	SaveGame(cross(cur), "hello")
	if LoadGame(alice) != "hello" {
		t.Fatalf("signer must own the save")
	}
	Delegate(cross(cur), phone)
	testing.SetRealm(testing.NewUserRealm(address(phone)))
	SaveGame(cross(cur), "from phone")
	if LoadGame(alice) != "from phone" || LoadGame(phone) != "" {
		t.Fatalf("phone must write to the main account")
	}
}

func TestStreakLeaderboard(t *testing.T) {
	reset()
	for _, d := range []string{"2026-12-30", "2026-12-31", "2027-01-01"} { // 해 넘김도 이어짐
		must(attend(alice, d))
	}
	must(attend(bob, "2027-01-01"))
	if streak[alice] != 3 || best[alice] != 3 || len(top) != 2 || top[0] != alice || top[1] != bob {
		t.Fatalf("streak %d best %d top %v", streak[alice], best[alice], top)
	}
	must(attend(alice, "2027-01-03")) // 하루 건너뜀 → 끊김, 최고 기록은 그대로
	if streak[alice] != 1 || best[alice] != 3 {
		t.Fatalf("broken streak %d best %d", streak[alice], best[alice])
	}
	if liveStreak(alice, "2027-01-04") != 1 || liveStreak(bob, "2027-01-04") != 0 {
		t.Fatalf("live streak")
	}
	if checkins != 5 || dayKey != "2027-01-03" || dayCount != 1 || len(players) != 2 {
		t.Fatalf("counts %d %s %d %d", checkins, dayKey, dayCount, len(players))
	}
	// 순위표는 TopN 까지만, 더 긴 기록이 위로
	for i := 0; i < TopN+2; i++ {
		a := "g1" + string(rune('a'+i)) + "00000000000000000000000000000000000000"
		must(attend(a, "2027-01-03"))
	}
	if len(top) != TopN || top[0] != alice {
		t.Fatalf("top size %d first %s", len(top), top[0])
	}
}

func TestStats(t *testing.T) {
	reset()
	if _, err := buy(alice, "ticket", 2, 640_000); err != nil {
		t.Fatal(err)
	}
	id, _ := list(alice, "potion", 1, 500_000)
	list(alice, "herb", 1, 100)
	must2s(buyListing(bob, id, 500_000, 1))
	must(unlist(alice, 2))
	if trades != 0 || escrow != 500_000 {
		t.Fatal("not a trade until paid out")
	}
	must3(confirm(bob, id))
	if sales != 2 || revenue != 640_000 || trades != 1 || volume != 500_000 || openTotal != 0 || escrow != 0 || len(players) != 2 {
		t.Fatalf("stats %d %d %d %d %d", sales, revenue, trades, volume, openTotal)
	}
}

func must2s(_ string, err error) { must(err) }

func TestDec(t *testing.T) {
	for v, want := range map[int64]string{0: "0", 320_000: "0.32", 1_000_000: "1", 37_754: "0.037754", 12_500_000: "12.5", -50_000: "-0.05"} {
		if got := dec(v); got != want {
			t.Fatalf("dec(%d) = %s, want %s", v, got, want)
		}
	}
}

func has(t *testing.T, page, s, want string) {
	if !strings.Contains(s, want) {
		t.Fatalf("page %q must contain %q\n%s", page, want, s)
	}
}

func TestRender(t *testing.T) {
	reset()
	home := Render("")
	for _, w := range []string{"# Echo Sealer: The First Seal", PlayURL, RepoURL, "## Live stats", "No check-ins yet", "No open listings", "No trades yet", ":market)", "$help&func=Attend)"} {
		has(t, "home(empty)", home, w)
	}
	must(attend(alice, "2026-12-05"))
	must(attend(alice, "2026-12-06"))
	if _, err := buy(bob, "ticket", 1, 320_000); err != nil {
		t.Fatal(err)
	}
	id, _ := list(alice, "Moon`Fox", 2, 1_500_000)
	list(alice, "potion", 1, 250_000)
	must2s(buyListing(bob, id, 1_500_000, 1))
	must3(confirm(bob, id))
	home = Render("")
	for _, w := range []string{"| Players (team wallets not counted) | 2 |", "| Check-ins total | 2 |", "| Shop items sold | 1 (0.32 GNOT) |", "| Market: trades paid out | 1 (1.5 GNOT volume) |", "| Market: open listings | 1 |", "paid to seller", "`potion`", "`Moon'Fox`", "| 1 | `g1jg8mtu…sqf5` | 2 |"} {
		has(t, "home", home, w)
	}
	has(t, "market", Render("market"), "$help&func=BuyListing&id=2)")
	shop := Render("shop")
	has(t, "shop", shop, "| Gnotopia Entry Ticket | `ticket` | 0.32 GNOT | — |")
	has(t, "shop", shop, "$help&func=Buy&name=cos_halo&n=1)")
	if len(shopOrder) != len(catalog) {
		t.Fatalf("shopOrder must list every catalog item")
	}
	for _, n := range shopOrder {
		if catalog[n].label == "" {
			t.Fatalf("missing item %s", n)
		}
	}
	has(t, "players", Render("players"), "Check-in streak leaderboard")
	if strings.Contains(Render(""), "rediction") {
		t.Fatal("no prediction stall in v3")
	}
	has(t, "404", Render("nope"), "Page not found")
}

func must3(_ string, _ int64, err error) { must(err) }

func TestEscrowConfirmClaimDispute(t *testing.T) {
	reset()
	day := int64(86400)
	a, _ := list(alice, "sword", 1, 1_000_000)
	b, _ := list(alice, "shield", 1, 2_000_000)
	c, _ := list(alice, "helm", 1, 3_000_000)
	must2s(buyListing(bob, a, 1_000_000, 0))
	must2s(buyListing(bob, b, 2_000_000, 0))
	must2s(buyListing(bob, c, 3_000_000, 0))
	if escrow != 6_000_000 {
		t.Fatal("all three payments are held")
	}
	// 1) buyer confirms -> seller paid
	if _, _, err := confirm(alice, a); err != ErrNotBuyer {
		t.Fatal("only the buyer confirms")
	}
	if to, amt, err := confirm(bob, a); err != nil || to != alice || amt != 1_000_000 {
		t.Fatal("confirm pays the seller")
	}
	if _, _, err := confirm(bob, a); err != ErrHeld {
		t.Fatal("no double payout")
	}
	// 2) nobody confirms -> seller claims after the hold
	if _, _, err := claim(b, HoldDays*day-1); err != ErrHoldOpen {
		t.Fatal("seller waits for the hold")
	}
	if to, amt, err := claim(b, HoldDays*day); err != nil || to != alice || amt != 2_000_000 {
		t.Fatal("claim after hold")
	}
	// 3) item never arrived -> buyer disputes, admin refunds
	if dispute(bob, c, "", 10) != ErrReason || dispute(alice, c, "x", 10) != ErrNotBuyer || dispute(bob, c, "x", HoldDays*day) != ErrHoldOver {
		t.Fatal("dispute rules")
	}
	must(dispute(bob, c, "helm never showed up in my bag", 10))
	if _, _, err := claim(c, HoldDays*day+1); err != ErrHeld {
		t.Fatal("a disputed payment cannot be claimed")
	}
	if _, _, err := resolve(alice, c, true, "x"); err != ErrNotAdmin {
		t.Fatal("admin only")
	}
	if to, amt, err := resolve(bob, c, true, "seller did not answer"); err != nil || to != bob || amt != 3_000_000 || listings[c-1].state != 5 {
		t.Fatal("refund to buyer")
	}
	if escrow != 0 || trades != 2 || volume != 3_000_000 {
		t.Fatalf("books: %d %d %d", escrow, trades, volume)
	}
	if !strings.Contains(Render("market"), "refunded dispute: helm never showed up in my bag · admin: seller did not answer") {
		t.Fatal("dispute result is public")
	}
}

func TestTeamWalletsNotCounted(t *testing.T) {
	reset()
	team[alice] = true
	must(attend(alice, "2026-12-05"))
	must(attend(bob, "2026-12-05"))
	if nPlayers() != 1 || !strings.Contains(short(alice), "(team)") {
		t.Fatal("team wallets are marked and not counted")
	}
}
