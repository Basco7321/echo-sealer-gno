package echoshop

import "testing"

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
	bets = map[string][]bet{}
	betSeq, pool, reserved, held, income = 0, 0, 0, 0, 0
	wins = map[string]int{}
	price, priceAt = InitPrice, 0
	listings = []listing{}
	openCount = map[string]int{}
	admin = bob
	poster = InitPoster
}

func TestAttendOncePerDay(t *testing.T) {
	reset()
	must(attend(alice, "2026-12-05"))
	if err := attend(alice, "2026-12-05"); err != ErrAttended {
		t.Fatalf("same day must be blocked: %v", err)
	}
	must(attend(alice, "2026-12-06"))
}

func TestCostFollowsPrice(t *testing.T) {
	reset()
	// 입장권 $0.012, 시세 $0.037754 → 0.3178… GNOT → 0.01 단위로 올려 0.32 GNOT
	if c := cost("ticket"); c != 320_000 {
		t.Fatalf("ticket cost at init price: %d", c)
	}
	must(postPrice(bob, 75_508, 10)) // 시세가 두 배면 값은 절반
	if c := cost("ticket"); c != 160_000 {
		t.Fatalf("ticket cost at double price: %d", c)
	}
	if cost("nope") != -1 {
		t.Fatalf("unknown item must be -1")
	}
}

func TestBuyWithGnot(t *testing.T) {
	reset()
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
	if _, err := buyListing(alice, 1, 500_000); err != ErrOwnListing {
		t.Fatalf("own listing: %v", err)
	}
	if _, err := buyListing(bob, 1, 499_999); err != ErrExact || listings[0].state != 0 {
		t.Fatalf("wrong amount must not close the listing: %v", err)
	}
	seller, err := buyListing(bob, 1, 500_000)
	if err != nil || seller != alice || listings[0].state != 1 || listings[0].buyer != bob || openCount[alice] != 0 {
		t.Fatalf("buy: %s %v", seller, err)
	}
	if _, err := buyListing(bob, 1, 500_000); err != ErrNoListing {
		t.Fatalf("sold listing: %v", err)
	}
	id2, _ := list(alice, "seal", 1, 200_000)
	if err := unlist(bob, id2); err != ErrNotSeller {
		t.Fatalf("only seller cancels: %v", err)
	}
	must(unlist(alice, id2))
	if _, err := buyListing(bob, id2, 200_000); err != ErrNoListing {
		t.Fatalf("cancelled listing: %v", err)
	}
	if Market() != "" || Mine(bob) != "1|potion|2|500000|"+alice+"|1|"+bob {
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

func TestPredict(t *testing.T) {
	reset()
	if err := postPrice(alice, 100, 1); err != ErrNotAdmin {
		t.Fatalf("only admin or poster: %v", err)
	}
	must(postPrice(InitPoster, 100_000, 1000))
	if _, err := placeBet(alice, 7, true, 1_000_000, 1000); err != ErrWindow {
		t.Fatalf("window: %v", err)
	}
	if _, err := placeBet(alice, 60, true, 10, 1000); err != ErrStake {
		t.Fatalf("stake: %v", err)
	}
	// 풀이 비면 못 검 (수수료 5만으로는 95만을 못 떼어 둠)
	if _, err := placeBet(alice, 60, true, 1_000_000, 1000); err != ErrPoolEmpty {
		t.Fatalf("empty pool: %v", err)
	}
	pool = 3_000_000
	id1, err := placeBet(alice, 60, true, 1_000_000, 1000)
	if err != nil || pool != 2_100_000 || reserved != 950_000 || held != 950_000 {
		t.Fatalf("place: %v pool %d res %d", err, pool, reserved)
	}
	id2, _ := placeBet(alice, 60, false, 1_000_000, 1001)
	id3, _ := placeBet(alice, 30, true, 1_000_000, 1002)
	if _, err := placeBet(alice, 60, true, 1_000_000, 1003); err != ErrBetOpen {
		t.Fatalf("max open: %v", err)
	}
	if _, _, err := settle(alice, id1, 1030); err != ErrTooEarly {
		t.Fatalf("too early: %v", err)
	}
	if _, _, err := settle(alice, id1, 1070); err != ErrTooEarly || needPrice(1070) != 1032 {
		t.Fatalf("needs a newer price: %v %d", err, needPrice(1070))
	}
	must(postPrice(bob, 110_000, 1065))
	if needPrice(1070) != 0 {
		t.Fatalf("price came")
	}
	r, back, err := settle(alice, id1, 1070) // 올랐다 → 맞힘: 95만 ×2
	if err != nil || r != 1 || back != 1_900_000 || wins[alice] != 1 {
		t.Fatalf("win: %d %d %v", r, back, err)
	}
	r, back, _ = settle(alice, id2, 1070) // 내린다였음 → 빗나감: 건 몫은 풀로
	if r != 0 || back != 0 {
		t.Fatalf("lose: %d %d", r, back)
	}
	r, back, _ = settle(alice, id3, 1070)
	if r != 1 || back != 1_900_000 || held != 0 || reserved != 0 {
		t.Fatalf("win2: %d %d", r, back)
	}
	// 3백만 + 수수료 15만 + 빗나간 95만 − 맞혀 준 95만×2
	if pool != 3_000_000+150_000+950_000-1_900_000 {
		t.Fatalf("pool %d", pool)
	}
	// 시세가 안 오면 Grace 뒤 모두 돌려줌
	id4, _ := placeBet(alice, 60, true, 1_000_000, 2000)
	if _, _, err := settle(alice, id4, 2100); err != ErrTooEarly {
		t.Fatalf("wait grace: %v", err)
	}
	before := pool
	r, back, _ = settle(alice, id4, 2000+60+Grace)
	if r != 3 || back != 1_000_000 || pool != before+950_000-50_000+0*1 {
		t.Fatalf("refund: %d %d pool %d", r, back, pool)
	}
	if _, _, err := settle(alice, id4, 5000); err != ErrNoBet {
		t.Fatalf("no bet: %v", err)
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
