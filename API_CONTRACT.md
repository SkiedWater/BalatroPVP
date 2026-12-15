# Balatro PvP REST API Contract

Stateless JSON-over-HTTP API designed for Lua game clients (e.g., Love2D / Steamodded / `luasocket` / `https`) and the Next.js web portal. No cookies, CSRF tokens, Steamworks IDs, or browser sessions are required — making it compatible with both official Steam and offline/cracked Balatro builds.

---

## Base URL

Replace the placeholder below with your deployed Vercel domain (or local Next.js server during development):

```text
https://YOUR_VERCEL_APP.vercel.app
```

Local development:

```text
http://localhost:3000
```

> **Lua Client Transport Note:** Vercel deployments serve over `https://` (redirecting `http://` to `https://`), whereas local `next dev` serves over `http://`. Ensure the Lua worker uses an HTTPS-capable client (e.g. Steamodded's `https` library / `luasec`) for deployed Vercel URLs, and falls back cleanly for `http://localhost:3000`.

---

## Common Headers

All `POST` requests must send a JSON body with `Content-Type: application/json`. All endpoints return `application/json` with `Cache-Control: no-store, max-age=0` and permissive CORS headers.

| Header | Required | Value |
| :--- | :--- | :--- |
| `Content-Type` | Required on `POST` | `application/json` |
| `Accept` | Recommended | `application/json` |

---

## Standard Error Schema

All `4xx` and `5xx` responses return a JSON object:

```json
{
  "error": "Human-readable error summary",
  "details": "Optional diagnostic message"
}
```

| HTTP Status | Meaning |
| :--- | :--- |
| `200` | Request succeeded |
| `400` | Invalid JSON body or field validation failure |
| `401` | Invalid or unrecognized `secret_token` / `custom_id` |
| `403` | Authenticated player is not a participant in the requested lobby |
| `404` | Lobby not found or no waiting lobby open for `host_custom_id` |
| `409` | Lobby was already claimed by another player |
| `500` | Unexpected database error |
| `503` | Supabase environment variables are not configured or ID allocation failed |

---

## Endpoints

### 1. Register Player

`POST /api/auth/register`

Creates a new player identity, allocates a unique 6-character uppercase `custom_id` (format: 3 uppercase letters + 3 digits, e.g. `JMB482`), generates a UUID `secret_token`, and persists the record in `players`.

#### Request Body

```json
{
  "display_name": "JimboMain"
}
```

| Field | Type | Constraints |
| :--- | :--- | :--- |
| `display_name` | `string` | Required, trimmed length `1..32` characters |

#### Response (`200 OK`)

```json
{
  "custom_id": "JMB482",
  "display_name": "JimboMain",
  "secret_token": "3f9a1c42-7e6b-4c21-9b83-1029384756ab"
}
```

| Field | Type | Description |
| :--- | :--- | :--- |
| `custom_id` | `string` | Unique 6-char uppercase player code (`^[A-Z0-9]{6}$`) |
| `display_name` | `string` | Trimmed player display name |
| `secret_token` | `string` | UUID credential to store locally in the Lua client |

---

### 2. Login / Verify Credentials

`POST /api/auth/login`

Verifies a `(custom_id, secret_token)` pair and updates `players.last_seen` to the current timestamp.

#### Request Body

```json
{
  "custom_id": "JMB482",
  "secret_token": "3f9a1c42-7e6b-4c21-9b83-1029384756ab"
}
```

| Field | Type | Constraints |
| :--- | :--- | :--- |
| `custom_id` | `string` | Required, 6-char uppercase alphanumeric (case-insensitive on input, normalized to uppercase) |
| `secret_token` | `string` | Required, valid UUID |

#### Response (`200 OK`)

```json
{
  "ok": true,
  "custom_id": "JMB482",
  "display_name": "JimboMain"
}
```

| Field | Type | Description |
| :--- | :--- | :--- |
| `ok` | `boolean` | Always `true` on valid login |
| `custom_id` | `string` | Verified 6-char uppercase Custom ID |
| `display_name` | `string` | Stored player display name |

---

### 3. List Broadcasting Lobbies

`GET /api/lobbies`

Returns all `waiting` lobbies whose `updated_at` timestamp is within the last **60 seconds**, ordered newest first. Hosts keep their broadcast alive by periodically calling `POST /api/match/sync` while waiting.

#### Request Body

None.

#### Response (`200 OK`)

Returns a JSON array:

```json
[
  {
    "lobby_id": "9c21d48a-4e11-4f92-b78c-0a1b2c3d4e5f",
    "host_custom_id": "JMB482",
    "host_name": "JimboMain",
    "seed": "K9M4P2TX"
  }
]
```

| Field | Type | Description |
| :--- | :--- | :--- |
| `lobby_id` | `string` | Lobby UUID |
| `host_custom_id` | `string` | Host's 6-char Custom ID |
| `host_name` | `string` | Host's `display_name` |
| `seed` | `string` | 8-character uppercase Balatro run seed |

---

### 4. Create Waiting Lobby

`POST /api/lobbies/create`

Authenticates the caller via `secret_token`, retires any previous `waiting` lobbies owned by that host, uses an optional pasted custom seed (or generates a random 8-character Balatro seed), and creates a new `waiting` lobby.

#### Request Body

```json
{
  "secret_token": "3f9a1c42-7e6b-4c21-9b83-1029384756ab",
  "starting_hearts": 3,
  "versus_timer_seconds": 120,
  "max_players": 6,
  "seed": "K9M4P2TX"
}
```

| Field | Type | Constraints |
| :--- | :--- | :--- |
| `secret_token` | `string` | Required, valid UUID matching a registered player |
| `starting_hearts` | `number` | Optional integer `3..10` (default `3`) |
| `versus_timer_seconds` | `number` | Optional integer `120..600` (2 mins to 10 mins, default `120`) |
| `max_players` | `number` | Optional integer `2..6` (default `6`) |
| `seed` | `string` | Optional `1..8` alphanumeric chars (`^[A-Z0-9]{1,8}$`, case-insensitive). Omit or send `""` to auto-generate a random 8-char seed. |

#### Response (`200 OK`)

```json
{
  "lobby_id": "9c21d48a-4e11-4f92-b78c-0a1b2c3d4e5f",
  "seed": "K9M4P2TX",
  "settings": {
    "starting_hearts": 3,
    "versus_timer_seconds": 120,
    "max_players": 6
  }
}
```

| Field | Type | Description |
| :--- | :--- | :--- |
| `lobby_id` | `string` | Created lobby UUID |
| `seed` | `string` | Custom or generated Balatro seed (`1..8` uppercase alphanumeric) |
| `settings` | `object` | Applied `{ starting_hearts, versus_timer_seconds, max_players }` |

---

### 5. Join Lobby

`POST /api/lobbies/join`

Authenticates the joining player via `secret_token`, locates the target host's open `waiting` lobby by `host_custom_id`, and assigns them a seat (`1..max_players`). The lobby remains in `waiting` status until the host calls `POST /api/lobbies/start`.

#### Request Body

```json
{
  "secret_token": "7b12e8f0-1a2b-4c3d-9e8f-abcdef123456",
  "host_custom_id": "JMB482"
}
```

| Field | Type | Constraints |
| :--- | :--- | :--- |
| `secret_token` | `string` | Required, valid UUID matching the joining player |
| `host_custom_id` | `string` | Required, 6-char Custom ID of the host |

#### Response (`200 OK`)

```json
{
  "ok": true,
  "seat": 2,
  "seed": "K9M4P2TX",
  "lobby_id": "9c21d48a-4e11-4f92-b78c-0a1b2c3d4e5f",
  "host_custom_id": "JMB482"
}
```

| Field | Type | Description |
| :--- | :--- | :--- |
| `ok` | `boolean` | `true` on join |
| `seat` | `number` | Assigned seat number (`2..6`) |
| `seed` | `string` | Lobby Balatro seed for all players |
| `lobby_id` | `string` | Joined lobby UUID |
| `host_custom_id` | `string` | Host's 6-char Custom ID |

---

### 6. Sync Match State

`POST /api/match/sync`

Updates the caller's live score, lives, ante, and blind in the specified lobby, refreshes `updated_at`, and returns the current match status alongside the opponent's latest state.

- While the host is still waiting for a guest (`status === "waiting"`), calling this endpoint acts as a broadcast heartbeat (keeping the lobby visible in `GET /api/lobbies`) and returns `null` for `opponent_*` fields.
- While `status === "active"`, if either player's `lives` reaches `0`, the lobby transitions automatically to `"finished"`.

#### Request Body

```json
{
  "secret_token": "3f9a1c42-7e6b-4c21-9b83-1029384756ab",
  "lobby_id": "9c21d48a-4e11-4f92-b78c-0a1b2c3d4e5f",
  "score": 24800,
  "lives": 3,
  "ante": 3,
  "blind": "Boss Blind"
}
```

| Field | Type | Constraints |
| :--- | :--- | :--- |
| `secret_token` | `string` | Required, valid UUID matching either `host_custom_id` or `guest_custom_id` |
| `lobby_id` | `string` | Required, valid lobby UUID |
| `score` | `number` | Required, finite number `>= 0` (truncated to integer) |
| `lives` | `number` | Required, integer `>= 0` |
| `ante` | `number` | Required, integer `>= 1` |
| `blind` | `string` | Required, non-empty string (`1..64` chars, e.g. `"Small Blind"`, `"Big Blind"`, `"Boss Blind"`) |

#### Response (`200 OK` — Active / Finished Match)

```json
{
  "status": "active",
  "opponent_custom_id": "KLP901",
  "opponent_score": 19400,
  "opponent_lives": 4,
  "opponent_ante": 3,
  "opponent_blind": "Big Blind"
}
```

#### Response (`200 OK` — Waiting Host Heartbeat, No Guest Yet)

```json
{
  "status": "waiting",
  "opponent_custom_id": null,
  "opponent_score": null,
  "opponent_lives": null,
  "opponent_ante": null,
  "opponent_blind": null
}
```

| Field | Type | Description |
| :--- | :--- | :--- |
| `status` | `string` | `"waiting"` \| `"active"` \| `"finished"` |
| `opponent_custom_id` | `string \| null` | Opponent's 6-char Custom ID, or `null` if waiting |
| `opponent_score` | `number \| null` | Opponent's latest score, or `null` if waiting |
| `opponent_lives` | `number \| null` | Opponent's remaining lives, or `null` if waiting |
| `opponent_ante` | `number \| null` | Opponent's current ante, or `null` if waiting |
| `opponent_blind` | `string \| null` | Opponent's current blind label, or `null` if waiting |

---

### 7. Health Check

`GET /api/health`

Lightweight connectivity and database readiness check for Lua clients on startup.

#### Response (`200 OK`)

```json
{
  "ok": true,
  "configured": true,
  "db_ok": true,
  "timestamp": "2026-12-09T05:15:00.000Z"
}
```

---

## 2–6 Player Versus Mode Extension

For the full multi-player Versus mode (2–6 seats, hearts, timed Versus blinds, overtime, and cross-player sabotage/events), see [PVP_MODE.md](./PVP_MODE.md). All auth endpoints (`/api/auth/register`, `/api/auth/login`), `/api/lobbies`, and `/api/health` above remain identical; `/api/lobbies/create` and `/api/lobbies/join` now also accept optional Versus settings and return `settings` / `seat` alongside `lobby_id`, `seed`, and `host_custom_id`.

---

## Web Portal Endpoint (Internal UI Feed)

`GET /api/portal`

Used by the `/` Next.js dark-mode web portal to poll waiting lobbies, active match scoreboards, and recently finished matches without exposing any player's `secret_token`.
