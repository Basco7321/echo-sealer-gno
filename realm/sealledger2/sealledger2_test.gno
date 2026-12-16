package sealledger2

import (
	"strings"
	"testing"
)

const (
	alice = "g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5"
	bob   = "g1ecely4gjy0yl6s9kt409ll330q9hk2lj9ls3ec"
	carol = "g1w3jhxapjta047h6lta047h6lta047h6l9xmcqh"
)

func reset() {
	firsts, counts, mine = map[string][]record{}, map[string]int{}, map[string][]string{}
	firstAt, nseals, lastH = map[string]record{}, map[string]int{}, map[string]int64{}
	bosses, clears, bossIDs = map[string][]string{}, map[string]record{}, []string{}
	top, latest, serial, nclears = []string{}, []record{}, 0, 0
	team, perDay, disputes = map[string]bool{}, map[string]int{}, []string{}
}

func TestSpeciesList(t *testing.T) {
	if len(species) != 99 || len(index) != 99 {
		t.Fatalf("species %d index %d (ids must be unique)", len(species), len(index))
	}
	for _, s := range species {
		if tag(s[0], false) != nil || s[1] == "" {
			t.Fatalf("bad species %v", s)
		}
	}
}

func TestFirstSealer(t *testing.T) {
	reset()
	n, first, err := seal(alice, "ash_wolf", 12, "ember_road", 10, 1000)
	if err != nil || n != 1 || !first {
		t.Fatalf("first seal: %d %v %v", n, first, err)
	}
	if _, first, _ = seal(bob, "ash_wolf", 30, "", 11, 1001); first {
		t.Fatalf("bob is not first")
	}
	if FirstSealer("ash_wolf") != alice+" 10 1000" || FirstSealer("dolkong") != "" {
		t.Fatalf("FirstSealer: %q", FirstSealer("ash_wolf"))
	}
	if len(firsts["ash_wolf"]) != 2 || counts["ash_wolf"] != 2 {
		t.Fatalf("runners-up %d count %d", len(firsts["ash_wolf"]), counts["ash_wolf"])
	}
	// 같은 종을 또 봉인: 번호는 늘지만 종 수·앞선 봉인자 표는 그대로
	n, first, err = seal(alice, "ash_wolf", 40, "", 12, 1002)
	if err != nil || n != 3 || first || len(mine[alice]) != 1 || len(firsts["ash_wolf"]) != 2 || nseals[alice] != 2 {
		t.Fatalf("repeat seal: %d %v %v %v", n, first, err, mine[alice])
	}
	// FirstN 까지만
	for i, a := range []string{"g1a000000000000000000000000000000000000a", "g1b000000000000000000000000000000000000b"} {
		seal(a, "ash_wolf", 1, "", int64(20+i), 0)
	}
	if len(firsts["ash_wolf"]) != FirstN {
		t.Fatalf("firsts capped at %d: %d", FirstN, len(firsts["ash_wolf"]))
	}
	if Stats() != "5 1 99 4 0" {
		t.Fatalf("stats %q", Stats())
	}
}

func TestSealGuards(t *testing.T) {
	reset()
	if _, _, err := seal(alice, "nope", 1, "", 1, 0); err != ErrSpecies {
		t.Fatalf("unknown species: %v", err)
	}
	for _, lv := range []int{0, -1, MaxLevel + 1} {
		if _, _, err := seal(alice, "dolkong", lv, "", 1, 0); err != ErrLevel {
			t.Fatalf("level %d: %v", lv, err)
		}
	}
	for _, p := range []string{"Village", "a|b", "x y", "a`b", strings.Repeat("a", MaxTag+1)} {
		if _, _, err := seal(alice, "dolkong", 1, p, 1, 0); err != ErrTag {
			t.Fatalf("place %q: %v", p, err)
		}
	}
	must2(seal(alice, "dolkong", 1, "village", 5, 0))
	if _, _, err := seal(alice, "leafbunny", 1, "", 5, 0); err != ErrRate {
		t.Fatalf("same block must be blocked: %v", err)
	}
	must2(seal(bob, "leafbunny", 1, "", 5, 0)) // 다른 주소는 같은 블록도 됨
	nseals[alice] = MaxSeals
	if _, _, err := seal(alice, "leafbunny", 1, "", 6, 0); err != ErrFull {
		t.Fatalf("cap: %v", err)
	}
	if serial != 2 {
		t.Fatalf("rejected seals must not count: %d", serial)
	}
}

func must2(_ int, _ bool, err error) {
	if err != nil {
		panic(err.Error())
	}
}

func TestRankingAndLatest(t *testing.T) {
	reset()
	h := int64(1)
	for _, sp := range []string{"dolkong", "leafbunny"} {
		must2(seal(alice, sp, 1, "", h, 0))
		h++
	}
	for _, sp := range []string{"dolkong", "leafbunny", "dewmoth"} {
		must2(seal(bob, sp, 1, "", h, 0))
		h++
	}
	if len(top) != 2 || top[0] != bob || top[1] != alice {
		t.Fatalf("top %v", top)
	}
	for i := 0; i < LatestN+5; i++ {
		must2(seal(alice, "dolkong", 1, "", h, 0))
		h++
	}
	if len(latest) != LatestN || latest[LatestN-1].serial != serial {
		t.Fatalf("latest %d", len(latest))
	}
	for i := 0; i < TopN+3; i++ {
		a := "g1" + string(rune('a'+i)) + "00000000000000000000000000000000000000"
		must2(seal(a, "dolkong", 1, "", h, 0))
	}
	if len(top) != TopN || top[0] != bob {
		t.Fatalf("top capped %d %v", len(top), top[0])
	}
}

func TestClear(t *testing.T) {
	reset()
	first, err := recordClear(alice, "narin", 1, 0)
	if err != nil || !first {
		t.Fatalf("first clear %v %v", first, err)
	}
	if first, err = recordClear(alice, "narin", 2, 0); err != nil || first || nclears != 1 {
		t.Fatalf("repeat clear is a no-op: %v %v %d", first, err, nclears)
	}
	if first, _ = recordClear(bob, "narin", 2, 0); first || nclears != 2 || clears["narin"].addr != alice {
		t.Fatalf("bob second clear")
	}
	if _, err = recordClear(alice, "", 3, 0); err != ErrTag {
		t.Fatalf("empty boss: %v", err)
	}
}

func TestCrossingCallUsesSigner(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(address(alice)))
	if n := Seal(cross(cur), "thunderfox", 9, "forest"); n != 1 {
		t.Fatalf("serial %d", n)
	}
	if !strings.HasPrefix(FirstSealer("thunderfox"), alice+" ") || SealedBy(alice) != "thunderfox" {
		t.Fatalf("signer must own the seal: %q", FirstSealer("thunderfox"))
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
	for _, w := range []string{"# The First Seal", PlayURL, "| Species discovered world-wide | 0 / 99 |", "No species sealed yet", "$help&func=Seal&", "Fair play"} {
		has(t, "home(empty)", home, w)
	}
	must2(seal(alice, "ash_wolf", 12, "ember_road", 10, 0))
	must2(seal(bob, "ash_wolf", 13, "", 11, 0))
	must(func() error { _, e := recordClear(bob, "narin", 12, 0); return e }())
	home = Render("")
	for _, w := range []string{"| Seals recorded | 2 |", "| Species discovered world-wide | 1 / 99 |", "[Emberwolf](/r/", ":species/ash_wolf) | [`g1jg8mtu…sqf5`](", ":player/" + alice + ")", "| 1 | [`g1jg8mtu…sqf5`]", "| narin |", "ember_road"} {
		has(t, "home", home, w)
	}
	sp := Render("species/ash_wolf")
	has(t, "species", sp, "Emberwolf")
	has(t, "species", sp, "**First Sealer**")
	has(t, "species", sp, "Seals recorded: 2")
	has(t, "species?", Render("species/nope"), "Unknown species")
	pl := Render("player/" + alice)
	has(t, "player", pl, "Species: 1 / 99")
	has(t, "player", pl, "★")
	has(t, "player(bob)", Render("player/"+bob), "Bosses cleared: narin")
	has(t, "404", Render("nope"), "Page not found")
}
