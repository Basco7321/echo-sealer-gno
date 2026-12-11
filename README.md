# Echo Sealer — The First Seal · Gno.land integration

*Gnome Tavern Hackathon submission.* Echo Sealer is a 2D monster-sealing RPG built in Godot 4. It runs in the browser.

This repository holds **only the Gno.land part of the game**: the on-chain realm and the code that connects the game to it. The rest of the game is closed-source because we plan a commercial release. Art, audio, maps and other game code are not included.

- **Play (web build):** https://echosealer.itch.io/echo-sealer
- **Demo video:** *(link added at submission)*
- **Realm (testnet onyx-1):** [`gno.land/r/g18qrtx2wz4q7pzaryu9ceesmh35wgrh05wczgcp/echoshop2`](https://gno.land/r/g18qrtx2wz4q7pzaryu9ceesmh35wgrh05wczgcp/echoshop2)

## What the chain does in the game

| In the game | Realm call |
|---|---|
| Connect the Adena wallet at the title screen, in Settings, or with Gigi in Gnotopia | `adena.AddEstablish` / `GetAccount` |
| Daily attendance stamp | `Attend`, `AttendedToday` |
| G-Shop: buy cosmetics and items with GNOT | `Buy`, `BoughtOf`, `Prices`, `Purchases` |
| Cloud save: save on chain, load on any device | `SaveGame`, `LoadGame`, `SavedAt` |
| Gnome Market: players list items and echoes and buy from each other | `List`, `BuyListing`, `Unlist`, `Market`, `Mine` |
| Oracle stall: an UP/DOWN prediction on the GNOT price, 5% fee, shared reward pool | `Predict`, `Settle`, `Bets`, `Pool`, `Deposit` |
| Price feed for the oracle (posted by a poster account) | `PostPrice`, `Price`, `NeedPrice` |
| Phone play without Adena: the PC wallet delegates a key stored in the phone's browser | `Delegate`, `Undelegate`, `MainOf` |

The game calls the realm in two ways:
- **Reads** go through RPC `vm/qeval`. No wallet is needed for these.
- **Writes** are signed in Adena (`DoContract`). The player approves every transaction in the wallet.

The build is testnet-only. The game refuses to sign on any other network.

## Files

```
realm/echoshop/         the realm (Gno) and its tests
godot/gno.gd            Godot ↔ browser bridge: injects the JS that talks to Adena and the RPC,
                        then waits for each result (also has a mock mode for headless tests)
web/gnolocal/           phone signing bundle (gno-js-client); the key stays in the browser's localStorage
```

### Run the realm tests

```
cd realm/echoshop
gno test .
```

## Notes

- Comments in the code are in Korean. The game itself has Korean and English.
- The addresses in the tests are dummy accounts.

## License

The code in this repository is MIT licensed (see `LICENSE`). The game "Echo Sealer", including its art, audio, characters and the rest of its code, is not covered by this license. All rights to the game are reserved.

---

**한국어 요약**: 에코 실러는 브라우저에서 하는 몬스터 봉인 RPG예요. 이 저장소에는 해커톤 심사용으로 Gno.land 연동 부분만 담았어요. 체인 계약(realm), 게임과 지갑을 잇는 코드, 폰 서명 묶음이에요. 게임 본체는 정식 출시를 위해 공개하지 않아요.
