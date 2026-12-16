# Echo Sealer: The First Seal · Gno.land integration

*Gnome Tavern Hackathon submission.*

Echo Sealer is a 2D monster-sealing RPG you play in the browser. It is built with Godot 4. You explore continents, seal wild creatures called **Echoes**, raise them, and fight with them. Gno.land is the game's online layer: **The First Seal**, a world-wide race to be the first wallet to seal each of the 99 Echo species, plus daily check-ins, a GNOT shop, a player-to-player market with escrow, and cloud saves that follow your wallet.

What you can play today is **Season 1**: the first continent, about a month of play, in 5 languages (Korean, English, Japanese, Chinese, Spanish). The game is live and keeps growing: new continents, Echo species and bosses arrive season by season, and every new species opens a new First Seal race on chain.

This repository holds **only the Gno.land part of the game**: the two realms (smart contracts), their tests, and the code that connects the game to it. The rest of the game is closed source because we plan a commercial release. Art, audio, maps and other game code are not included.

- **Play (web build):** https://echosealer.itch.io/echo-sealer
- **Demo video (gameplay, 2:55):** https://youtu.be/vn6vfF8V3zM (the on-chain seal is at 0:15)
- **v2 realms (2026-12-17, after the judges' review; live once the mainnet deploy passes GPAS review):**
  - [`sealledger2`](https://gno.land/r/g1apjc9ahpuz6e3j7yauknvphapm04qlcs5a7j0z/sealledger2) — The First Seal with daily caps per wallet (60 seals, 15 new species, 3 boss clears a UTC day), a **48-hour challenge window** for every First Sealer and first clear (anyone `Challenge`s, the admin can `Void` inside the window with a public reason and the runner-up moves up), and team wallets marked `(team)` and kept out of the race.
  - [`echoshop3`](https://gno.land/r/g1apjc9ahpuz6e3j7yauknvphapm04qlcs5a7j0z/echoshop3) — **no price feed and no prediction stall**. Shop prices are fixed in GNOT. Market payments are **held in escrow**: the game calls `Confirm` after the item reaches the buyer's bag; otherwise the seller can `Claim` after 3 days, and the buyer can `Dispute` within those 3 days (the admin's `Resolve` refunds or pays out, reason on the page). The admin can withdraw shop income only, never escrow. Team wallets are marked and not counted in player stats.
- **Old versions (deployed code cannot be changed or deleted):** [`sealledger`](https://gno.land/r/g1apjc9ahpuz6e3j7yauknvphapm04qlcs5a7j0z/sealledger) and [`echoshop`](https://gno.land/r/g1apjc9ahpuz6e3j7yauknvphapm04qlcs5a7j0z/echoshop) stay on mainnet. The game no longer calls them. Do not `Deposit` into the old `echoshop`; its prediction stall is closed for good on our side.
- **Tests and how to check:** `cd realm/<name> && gno test -v .` — see [Run the realm tests](#run-the-realm-tests). Attack cases are tests: one wallet trying to seal all 99 species in a day, a 4th boss clear in a day, a team wallet trying to take a First Seal, a voided First Sealer replaced by the runner-up, a double payout, claiming a disputed payment, a non-admin `Resolve`.
- **World intro video:** https://youtu.be/SapqnSIAsQA

## The First Seal (sealledger realm)

Every time a player seals an Echo in the game, the game offers to write it on chain. The player signs `Seal(species, level, place)` in Adena. The first wallet in the world to record a species becomes its **First Sealer**, forever; the next two are kept as runners-up. Inside the game, the dex shows each species' First Sealer read live from the chain, and a banner celebrates when you take one.

| Path | What it shows |
|---|---|
| `sealledger` | Live stats, the First Sealer of every discovered species, top collectors, the latest 20 seals, first boss clears, call links |
| `sealledger:species/<id>` | One species: how many seals, and its first three sealers with level, place, block and time |
| `sealledger:player/<addr>` | One wallet: species recorded, which of them it was first to, bosses cleared |

| Function | Kind | What it does |
|---|---|---|
| `Seal(species, level, place)` | signed | Records a seal. Only the 99 known dex ids are accepted; level 1–999; one write per block per wallet; max 10,000 per wallet |
| `RecordClear(boss)` | signed | Records a boss clear; the first clear of each boss is kept |
| `FirstSealer(species)` · `SealedBy(addr)` · `Stats()` | read | What the game reads for the dex and banners |

Honest limit: levels and places come from the game client, so they are claims. Only a wallet's first seal of a species counts toward First Sealer and the rankings, which keeps spam from moving the race.

## The shop realm page

Open the realm in gnoweb to see live data. `Render` builds an English page with sub-pages:

| Path | What it shows |
|---|---|
| `echoshop` | What the game is, play link, live stats (players, check-ins today and in total, shop sales, open listings, trades, price feed, reward pool), top check-in streaks, newest listings, recent trades, call links |
| `echoshop:market` | Up to 30 newest open listings with a Buy link each, and the 20 most recent trades |
| `echoshop:shop` | Every shop item with its USD price, its GNOT price right now, the purchase limit and a Buy link |
| `echoshop:players` | Player count and the check-in streak leaderboard (top 10) |
| `echoshop:prediction` | Current GNOT price, when it was posted, reward pool, open predictions, and Predict / Settle / Deposit links |

The call links use gnoweb's `$help&func=...` page, so anyone can try `Attend`, `Buy` or `Predict` straight from the browser with Adena or a `gnokey` command. List lengths are capped so rendering stays cheap.

## How the game talks to the chain

```
 Godot game (WebAssembly in the browser)
   │  godot/gno.gd injects a small JS bridge and waits for each result
   ├── reads  ──► RPC  abci_query vm/qeval  "echoshop.Market()"     (no wallet needed)
   └── writes ──► Adena wallet  DoContract(/vm.m_call ...)            (player approves every tx)
                  or, on a phone without Adena, a delegated key kept in the browser (web/gnolocal)
```

- **Reads** go through RPC `vm/qeval`. The game reads things like `Account`, `Prices`, `Market`, `Mine`, `Purchases`, `Bets`, `Pool`, `Price` and `Now`.
- **Writes** are signed in Adena with `DoContract`. The player sees and approves every transaction.
- **Phones:** Adena has no mobile browser extension, so the PC wallet can `Delegate` a key that lives in the phone's browser. Calls signed by that key count as the main account. The PC can remove it at any time with `Undelegate`.
- **The realm decides.** Prices, purchase counts, saves and prediction results are computed on chain. The game never sends a price or a date that the realm trusts.
- The web build signs on **mainnet (gnoland-1)** and refuses to sign on any other network.

## Realm functions (v1 `sealledger` / `echoshop`; what v2 changes is listed at the top)

What is stored where:

- **On chain:** check-in dates and streaks, how many of each shop item an account bought, the save file text, market listings (who listed what, for how much, who bought it), the GNOT price feed, open predictions, the reward pool and win counts.
- **Only in the game save:** the actual items, Echoes, levels and map progress. The game reads the chain and then gives the player what is still owed (for example "bought 3 eggs, 2 delivered so far").

### Signed calls (transactions)

| Function | What it does | Stored on chain |
|---|---|---|
| `Attend()` | Daily check-in, once per UTC day. The game hands out the daily gift. | Last check-in date, current and best streak, totals |
| `Buy(name, n)` | Buys `n` of a shop item with the GNOT sent along. Prices are set in USD and converted with the posted GNOT price, rounded up to 0.01 GNOT. Change is refunded. Some items have a per-account limit. | Count bought per account and item, shop income |
| `SaveGame(data)` | Uploads the save (max 48,000 chars, overwrites). Load it on any device with the same wallet. | Save text and save time |
| `Delegate(phone)` | Registers a phone key that may act for this account. GNOT sent along goes to the phone key for gas. | Phone key → main account |
| `Undelegate(phone)` | Removes that phone key. | — |
| `List(item, n, price)` | Puts `n` of an in-game item on the market for `price` ugnot (max 10 open per account). Returns the listing id. | Listing: seller, item, count, price, state |
| `BuyListing(id)` | Buys a listing. Send exactly its price. The GNOT goes straight to the seller; the realm keeps nothing. | Buyer, state = sold |
| `Unlist(id)` | Seller cancels an open listing. | State = cancelled |
| `Predict(window, up)` | Stakes 0.1–10 GNOT on the GNOT price being higher (`up=true`) or lower after `window` seconds (30s to 24h). 5% goes to the reward pool. Max 3 open per account. | Open prediction |
| `Settle(id)` | Resolves a prediction on the newest price in the deployed v1; `echoshop3` (next version, in this repo) uses the first price posted after the window — see Known limits. Win pays 2× the net stake from the pool; same price returns the stake; no new price within 10 minutes after the window refunds everything. | Pool, win count |
| `Deposit()` | Adds the GNOT sent along to the reward pool. Anyone can fund it. | Pool |
| `PostPrice(micro)` | Admin or poster account posts the GNOT price in micro-USD. | Price and its time |
| `SetPoster(addr)` | Admin changes the price poster account. | Poster |
| `Withdraw(ugnot)` | Admin takes out shop income. The reward pool and open stakes cannot be withdrawn. | Income |

### Read-only (vm/qeval)

| Function | Returns |
|---|---|
| `Account(addr)` | `"attendedToday savedAt wins"` in one call |
| `AttendedToday(addr)`, `StreakOf(addr)` | Check-in state; `"current best"` streak days |
| `LoadGame(addr)`, `SavedAt(addr)` | Save text and its unix time |
| `Prices()`, `PriceOf(name)` | Shop prices in ugnot right now |
| `BoughtOf(addr, name)`, `Purchases(addr)` | What an account bought |
| `Market()`, `Mine(addr)` | Open listings; listings an account sold or bought (`id\|item\|n\|ugnot\|seller\|state\|buyer;…`) |
| `Bets(addr)`, `Pool()`, `WinsOf(addr)` | Open predictions, reward pool, wins |
| `Price()`, `PriceAt()`, `NeedPrice()`, `Now()` | Price feed, its time, whether a prediction waits for a new price, chain time |
| `MainOf(phone)` | The main account a phone key acts for |
| `Render(path)` | The gnoweb page described above |

## Files

```
realm/echoshop/         the realm (Gno) and its tests
godot/gno.gd            Godot ↔ browser bridge: injects the JS that talks to Adena and the RPC,
                        then waits for each result (also has a mock mode for headless tests)
web/gnolocal/           phone signing bundle (gno-js-client); the key stays in the browser's localStorage
```

## Run the realm tests

You need the `gno` CLI ([install guide](https://docs.gno.land/)).

```
cd realm/sealledger && gno test -v .
cd ../echoshop && gno test -v .
cd ../sealledger2 && gno test -v .   # v2
cd ../echoshop3 && gno test -v .     # v2
```

The seal ledger tests cover First Sealer order, repeat seals not counting twice, unknown species, bad levels and tags, the one-write-per-block limit, boss clears and every `Render` page. The v2 tests add daily caps, the challenge / void window and team wallets (`sealledger2/guard_test.gno`), and market escrow: confirm, claim after the hold, dispute and admin resolve (`echoshop3`). The v1 shop tests (`echoshop`) still cover the deployed v1 code, predictions included.

## Mainnet

- Mainnet deployment link: https://gno.land/r/g1apjc9ahpuz6e3j7yauknvphapm04qlcs5a7j0z/sealledger2
- Mainnet realm paths (v2): `gno.land/r/g1apjc9ahpuz6e3j7yauknvphapm04qlcs5a7j0z/sealledger2` and `gno.land/r/g1apjc9ahpuz6e3j7yauknvphapm04qlcs5a7j0z/echoshop3`
- Old (v1, no longer used by the game): `…/sealledger`, `…/echoshop`
- Network: `gnoland-1` · RPC `https://rpc.gno.land`

## Known limits (honest notes)

- **Seals and clears are claims from the game.** The chain cannot watch a battle. v2 limits what one wallet can claim per day and makes First Seals final only after a public 48-hour challenge window; it does not prove each battle happened. A verifier signature from a game server is the next step.
- **Market items live in the game save.** The chain does not hold the item; it holds the buyer's GNOT until the buyer confirms (or 3 days pass), so a buyer who never got the item can dispute and be refunded.
- **Admin role.** The admin can void a record or resolve a market dispute, always with a public reason, and can withdraw shop income only.
- **Usage so far is the team's own wallets.** v2 marks them `(team)` and leaves them out of the race and the stats.
- **The game client is not public.** This repository holds the realms and the game's chain bridge (`godot/gno.gd`, `web/gnolocal`) only.

## Roadmap

- **New continents.** The game starts on Verdan; harder lands such as Emberan and Mistra open later.
- **New characters** and companions with their own stories.
- **Echo riding:** ride your sealed Echoes on land and in the air.
- **Woodcutting and mining** as gathering skills that feed crafting.
- **Deeper cooking** with more real-world recipes and buffs.
- **Mini-games** around towns and Gnotopia.
- **The final battle against Nox.**

## Notes

- Most code comments are in Korean. Public function docs and the realm page are in English. The game itself has Korean and English.
- The addresses in the tests are dummy accounts.

## License

The code in this repository is MIT licensed (see `LICENSE`). The game "Echo Sealer", including its art, audio, characters and the rest of its code, is not covered by this license. All rights to the game are reserved.

---

**한국어 요약**: 에코 실러는 브라우저에서 하는 몬스터 봉인 RPG예요. 이 저장소에는 해커톤 심사용으로 Gno.land 연동 부분만 담았어요. 체인 계약(realm)과 테스트, 게임과 지갑을 잇는 코드, 폰 서명 묶음이에요. 게임 본체는 정식 출시를 위해 공개하지 않아요.
