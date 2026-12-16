package sealledger2

import (
	"strings"
	"testing"
)

func resetGuard() {
	reset()
	team, perDay, disputes, admin = map[string]bool{}, map[string]int{}, []string{}, bob
}

const day0 = int64(20_000 * 86400)

func TestCannotGrabAll99InOneDay(t *testing.T) {
	resetGuard()
	h := int64(1)
	for _, sp := range species {
		seal(alice, sp[0], 5, "village", h, day0+h)
		h++
	}
	if len(mine[alice]) != MaxNewDay || len(firsts) != MaxNewDay {
		t.Fatalf("only %d new species a day count: %d %d", MaxNewDay, len(mine[alice]), len(firsts))
	}
	// 다음 날 이어서
	if _, first, _ := seal(alice, species[MaxNewDay][0], 5, "village", h, day0+86400); !first {
		t.Fatal("next day the race continues")
	}
	for i := 0; i < MaxSealsDay; i++ {
		seal(carol, "dolkong", 1, "", h+int64(i)+1, day0)
	}
	if _, _, err := seal(carol, "dolkong", 1, "", h+999, day0); err != ErrDaily {
		t.Fatal("daily seal cap")
	}
}

func TestBossClearsCappedPerDay(t *testing.T) {
	resetGuard()
	for i, b := range []string{"b1", "b2", "b3"} {
		if _, err := recordClear(alice, b, int64(i+1), day0); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := recordClear(alice, "b4", 9, day0); err != ErrDaily {
		t.Fatal("at most 3 boss clears a day")
	}
}

func TestChallengeAndVoidPromotesRunnerUp(t *testing.T) {
	resetGuard()
	now := day0 + 100
	seal(alice, "dolkong", 5, "", 1, now)
	seal(carol, "dolkong", 5, "", 2, now+1)
	if challenge(carol, "dolkong", alice, "") != ErrReason || challenge(carol, "dolkong", "g1x", "why") != ErrNoRecord {
		t.Fatal("challenge rules")
	}
	must(challenge(carol, "dolkong", alice, "sealed 99 species in 2 minutes"))
	if void(carol, "dolkong", alice, "x", now) != ErrNotAdmin {
		t.Fatal("only admin voids")
	}
	if void(bob, "dolkong", alice, "x", now+ChallengeSec) != ErrFinal {
		t.Fatal("after 48 h it is final")
	}
	must(void(bob, "dolkong", alice, "no game progress behind it", now+60))
	if firsts["dolkong"][0].addr != carol || len(mine[alice]) != 0 {
		t.Fatal("runner-up becomes First Sealer, voided wallet loses the credit")
	}
	if d := renderDisputes(); !strings.Contains(d, "voided by admin: dolkong / "+alice) || !strings.Contains(d, "challenge by "+carol) {
		t.Fatalf("public: %s", d)
	}
}

func TestTeamWalletsStayOutOfTheRace(t *testing.T) {
	resetGuard()
	if setTeam(alice, alice, true) != ErrNotAdmin {
		t.Fatal("admin only")
	}
	must(setTeam(bob, bob, true))
	if _, first, _ := seal(bob, "dolkong", 5, "", 1, day0); first || len(firsts["dolkong"]) != 0 {
		t.Fatal("team wallet cannot become First Sealer")
	}
	if ok, _ := recordClear(bob, "narin", 2, day0); ok {
		t.Fatal("team wallet cannot take a first clear")
	}
	if !strings.Contains(who("", bob), "(team)") {
		t.Fatal("team wallets are marked")
	}
}
