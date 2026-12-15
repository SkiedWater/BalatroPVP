# PvP Mode — Backend Ready + Pure-Lovely Mod Handoff

> **Status:** The backend routes, `src/lib/pvp.ts`, `supabase/migrations/002_pvp_mode.sql`, and `supabase/migrations/003_pvp_settings_update.sql` are **already integrated, fixed, and applied** to Supabase project `igiwvjeyrgepdmaggnae`.  
> **Sprites & Atlases:** Located in `pvp_assets/1x/`, `pvp_assets/2x/`, and `pvp_assets/atlas_positions.json` in this repository. Copy `pvp_assets/*` into `BalatroPvP/assets/` when building the mod.  
> **Mod Runtime:** **Pure Lovely 0.10.0 ONLY (NO Steamodded, NO Steamworks)** — works identically on official Steam Balatro and cracked/offline Balatro.

## Non-Destructive Modding Safety Rules (Do Not Break Vanilla Balatro)
When Claude Code writes or edits the Lua mod:
1. **Guard every PvP hook with `if G.BALATRO_PVP and G.BALATRO_PVP.in_match then ... end`**: Normal single-player Balatro runs must never override boss blinds, suppress game-over on failed blinds, alter hand/discard limits, or alter deck shuffle order.
2. **Never replace vanilla functions outright**: Always capture the original function (`local orig = ...`) and call it cleanly, and register new Jokers/Vouchers/Tarots/Blinds cleanly in `G.P_CENTERS`, `G.P_BLINDS`, and `G.ASSET_ATLAS` without mutating vanilla entries.
3. **Gate `pool: "versus"` items cleanly**: Only spawn Versus jokers/vouchers/tarot inside post-Versus PvP shops (`G.BALATRO_PVP and G.BALATRO_PVP.post_versus_shop`), so they never pollute vanilla single-player runs.
4. **Never block the main thread**: All network calls go through `net_thread.lua` (`love.thread.Channel`), wrapped in `pcall` so offline/timeout errors degrade gracefully instead of crashing Balatro.

## What's in this repo

| Path | What |
|---|---|
| `supabase/migrations/002_pvp_mode.sql` + `003_pvp_settings_update.sql` | 2–6 player lobbies, host settings (`3–10` hearts, `120–600s` timer, `1–8` char seed), hearts, Versus rounds, overtime, events (applied to Supabase `igiwvjeyrgepdmaggnae`). |
| `src/lib/pvp.ts` | Auth + RPC helpers wired to `authenticateBySecretToken` in `src/lib/balatro.ts`. |
| `src/app/api/...` | All auth, lobby, Versus round, and event routes. |
| `pvp_assets/1x`, `pvp_assets/2x`, `pvp_assets/atlas_positions.json` | Sprite atlases (71×95 / 142×190) for the 16 PvP jokers, 3 vouchers, and The Tithe. |

`/api/match/sync` remains active for legacy 1v1 / portal compatibility; the 2–6 player Versus mod uses `/api/lobbies/state`.

## API (all POST, JSON, `secret_token` in body)

| Route | Body | Returns |
|---|---|---|
| `/api/auth/register` | `display_name` (1–32 chars) | `custom_id, display_name, secret_token` |
| `/api/auth/login` | `custom_id, secret_token` | `ok: true, custom_id, display_name` |
| `/api/lobbies` (`GET`) | — | `[{ lobby_id, host_custom_id, host_name, seed }]` |
| `/api/lobbies/create` | `starting_hearts?` 3–10 (3), `versus_timer_seconds?` 120–600 (120), `max_players?` 2–6 (6), `seed?` (1–8 chars or omitted/empty for random) | `lobby_id, seed, settings` |
| `/api/lobbies/join` | `host_custom_id` | `ok, lobby_id, seed, seat, host_custom_id` · 409 `lobby_full` / `already_started` |
| `/api/lobbies/start` | `lobby_id` (host only, ≥2 players) | `ok, seed, players` |
| `/api/lobbies/state` | `lobby_id, since_event_id, public_state?, ante?, blind?` | `lobby, players[], events[], round, me` — **the one polling endpoint** (2 s normally, 1 s in Versus). Also keeps the waiting lobby listed. |
| `/api/match/heart` | `lobby_id, reason: blind_failed \| spare_heart` | `ok, hearts, eliminated` |
| `/api/versus/ready` | `lobby_id, ante, extra_hands, extra_discards, fogged, photo_finish, second_wind` | round |
| `/api/versus/hand` | `round_id, hand_index` (1-based), `score` (decimal string) | `best_score, hands_used, hands_allowed, first_hand` + round |
| `/api/versus/tick` | `round_id` | round (resumes a paused overtime if you're in it) |
| `/api/versus/event` | `lobby_id, type, to_custom_id?, round_id?, payload?` | `ok, id` |

**Round object:** `round_id, ante, overtime_index (0 = main), status (waiting|active|paused|resolved), seed (only once active), base_hands, base_discards, timer_seconds, deadline, server_now, first_hand_by, loser, result, entries[{custom_id, ready, hands_used, hands_allowed, discards_allowed, finished, fogged, personal_deadline, best_score (null if fogged & unresolved)}]`

**Events:** `heart_lost, eliminated, match_finished, round_resolved, overtime, overtime_resumed, second_wind` (server) · `joker_sold, static_hex, pickpocket, pickpocket_paid, blocked, reflect, mirror_shattered` (client-relayed).

### Server rules (already implemented)
- Round starts when all living players are ready, or 20 s after the first one is (stragglers still play, just with less time).
- Hands 3 + vouchers (cap 5), discards 2 + vouchers (cap 4). Hand submissions after deadline + 2 s are rejected.
- Best single hand counts. Lowest loses a heart.
- **Tie for lowest → overtime:** tied players only, 1 hand, 0 discards, fresh shared seed, fixed 30 s, repeats until there's a loser. If *nobody* plays an overtime, the next one starts **paused** and resumes (fresh seed + 30 s) when a tied player calls `tick` — so two AFK players can't loop forever.
- Second Wind (main round, sole loser): +1 hand, personal +30 s, then re-resolve. Photo Finish: a would-be loser ≥ 90 % of the top score is safe; next-lowest loses. Fog Lantern: score hidden until resolved. Early Bird: `first_hand: true` on the first hand anyone submits.
- Everyone in a round except its loser gets `versus_wins + 1` (Trophy Case). `hearts_lost` feeds Underdog. Spare Heart once per run, cap = starting hearts + 1.
- 1 player left alive → lobby `finished`, `winner_custom_id` set, `match_finished` event.

**Trust note:** scores come from the game client (the server can't run Balatro's engine). The server enforces timing, hand counts, order and all outcomes. Fine for friends.

---

## Prompt for Claude Code (Pure Lovely 0.10.0 Mod — No Steamodded)

```text
Build the complete BalatroPvP mod using PURE Lovely 0.10.0 ONLY (NO Steamodded / NO SMODS, NO Steamworks / NO luasteam). It must work identically on official Steam Balatro and cracked/offline Balatro.

Context:
- Backend contracts: API_CONTRACT.md and PVP_MODE.md (this file).
- Inspect ../lovely/dump for exact Balatro Lua function names, UI builders, G.P_CENTERS, G.P_BLINDS, G.ASSET_ATLAS, G.FUNCS, and Game:start_run before patching anything.
- Sprites & positions: assets/1x/, assets/2x/, and assets/atlas_positions.json.
- Never modify vanilla Balatro runs: guard every PvP hook with `if G.BALATRO_PVP and G.BALATRO_PVP.in_match then ... end` and always preserve original function calls.

0. NETWORKING WORKER (net_thread.lua — zero Steamodded, zero main-loop blocking)
   - Spawn a background love.thread communicating via love.thread.Channel queues (`outbox` / `inbox`).
   - Support BOTH http:// (via LÖVE's built-in `socket.http`) for local testing (`http://localhost:3000`) AND https:// (via LuaJIT `ffi` calling Windows `winhttp.dll` natively—zero console flash, zero extra DLLs) for the deployed Vercel URL.
   - Include a lightweight pure-Lua `json.lua` inside the mod folder so `net_thread.lua` has no external dependencies.

1. ACCOUNT GATE & AUTHENTICATION (Mandatory before entering PvP Mode)
   - On startup (and whenever entering PvP Mode), check `love.filesystem` for `pvp_credentials.json`.
   - If absent: require the player to register an account inside the mod UI (enter display_name -> POST /api/auth/register -> save `{ custom_id, display_name, secret_token }` to `pvp_credentials.json`).
   - Always validate `pvp_credentials.json` against the server with POST /api/auth/login (`{ custom_id, secret_token }`).
   - Players are ONLY allowed to access the PvP Mode room options (Create Room / Join Room Code) after their account is created via the mod and validated (`ok == true`). If validation fails or no account exists, block entry and show the Account Registration / Validation gate.

2. HOME SCREEN -> "PVP MODE" -> TWO OPTIONS IMMEDIATELY
   - Add a "PvP Mode" button on the Balatro main menu (`create_UIBox_main_menu_buttons`).
   - Clicking "PvP Mode" checks verified account status first; once verified, immediately presents 2 options:
     (A) "Create Room"
     (B) "Join Room Code"
   - Also show the player's verified `custom_id` (with a copy button using `love.system.setClipboardText`).

3. CREATE ROOM & JOIN ROOM CODE FLOW
   - Create Room screen lets the host configure:
     • Hearts: selector from 3 to 10 (default 3) -> `starting_hearts`
     • PvP Round Time Limit: selector from 2 mins to 10 mins (120 to 600 seconds, e.g. 2m / 3m / 4m / 5m / 7m / 10m or +/- 1m steps) -> `versus_timer_seconds`
     • Paste Seed: optional text input (1–8 alphanumeric chars, plus a paste button via `love.system.getClipboardText()`, or leave blank for a random 8-char seed) -> `seed`
     • Calls POST /api/lobbies/create `{ secret_token, starting_hearts, versus_timer_seconds, max_players = 6, seed }`.
   - Join Room Code screen lets the player:
     • Type/paste the 6-char room code (`host_custom_id`) and click Join (POST /api/lobbies/join), plus optionally view open broadcasting rooms (`GET /api/lobbies`).
   - Waiting Room: poll POST /api/lobbies/state every 2 s (which keeps the room listed and updates the 2–6 player roster). Host sees a "Start Match" button (enabled at >= 2 players -> POST /api/lobbies/start). When `lobby.status == "active"`, everyone launches a run with `lobby.seed`.

4. RUN STRUCTURE
   - Each ante = Small Blind -> Big Blind -> Versus Blind. Register the custom "Versus" boss blind in `G.P_BLINDS` and force it as every ante's boss during PvP matches. Its chip target is not used.
   - Failing a Small/Big Blind does NOT end the run: call POST /api/match/heart `{ reason = "blind_failed" }`, then continue to the shop. If eliminated -> spectator screen.
   - Keep polling POST /api/lobbies/state with `public_state = { money, jokers = [{ key, sell_value }], flags = { leaky_faucet, lockbox, mirror_shard_charges, fog_lantern } }` plus `ante` and `blind`, and process `events` by `since_event_id`.

5. VERSUS BLIND & OVERTIME
   - On entering Versus Blind: POST /api/versus/ready with `ante`, `extra_hands`, `extra_discards`, `fogged`, `photo_finish`, `second_wind`.
   - Wait screen until `round.status == "active"`, then set `hands = entry.hands_allowed` and `discards = entry.discards_allowed`.
   - SAME CARDS FOR EVERYONE: assign every playing card a stable `pvp_slot` (starting deck 1–52: Clubs A–K, Diamonds, Hearts, Spades; deleted cards leave empty slot; new cards take lowest empty slot, else 53+) saved in `card.ability`. Before dealing, sort deck by `pseudohash(round.seed .. "|" .. pvp_slot)` and draw in that exact order.
   - Timer HUD: `remaining = deadline - server_now` (using server clock offset, never local clock). Red pulse in last 10 s.
   - After each played hand finishes scoring, POST /api/versus/hand `{ round_id, hand_index, score = decimal string }`. Show opponent strip (`best_score` or `"???"` if fogged, `hands_used/hands_allowed`, `hearts`).
   - When out of hands or time: lock input and poll POST /api/versus/tick every 1 s until resolved.
   - OVERTIME: if `overtime` event or `overtime_index > 0`: 1 hand, 0 discards, new seed reorder, 30 s, "SUDDEN DEATH" banner. If `status == "paused"`, show "Waiting for opponent" and call POST /api/versus/tick every 2 s.
   - SECOND WIND: +1 hand + personal 30 s deadline; destroy Second Wind joker after use.
   - When resolved, continue to shop (where `pool: "versus"` items may appear).

6. PVP ITEMS (Registered cleanly in G.P_CENTERS & G.ASSET_ATLAS using assets/1x, assets/2x, atlas_positions.json)
   - Register the 16 jokers, 3 vouchers, and 1 tarot (`the_tithe`) cleanly in vanilla Balatro tables (gated to post-Versus PvP shops only, max 1 `is_sabotage` joker held):
     • Local-only: Underdog, Last Stand, Pressure Cooker, Trophy Case, Home Turf, Early Bird, Spyglass, Tell, Leaky Faucet, The Tithe.
     • Server-backed: Spare Heart (`/api/match/heart { reason = "spare_heart" }`), Fog Lantern / Photo Finish / Second Wind (flags in `/versus/ready`), Soul Scout (1% Soul in post-Versus shop).
     • Event-relayed: Scrap Collector (`joker_sold`), Static Hex (`static_hex` / Mirror Shard `reflect`), Pickpocket (`pickpocket` / Lockbox `blocked` / `pickpocket_paid`).

7. TESTS / CHECKS
   - Verify vanilla single-player run still works untouched when NOT in PvP Mode.
   - Verify unauthenticated user cannot enter Create Room / Join Room Code.
   - Test two local clients against http://localhost:3000 and Vercel https:// URL: register -> login -> create (3-10 hearts, 2-10m timer, pasted seed) -> join -> start -> Small/Big -> Versus -> tie -> overtime -> win/loss.
```
