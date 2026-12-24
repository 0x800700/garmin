# WatchCards — Technical Architecture

## 1. End-to-End `/w/<uid>` Pairing, No-Replay & Confirmation Flow

```text
[Garmin Venu 2]                         [FastAPI Backend]                      [Phone / Desktop Browser]
      |                                         |                                     |
      |-- Tap "+ Choose Loyalty"                |                                     |
      |-- POST /api/pair/start (or /relink) --->|                                     |
      |<-- { uid (7-char a-zA-Z0-9),            |                                     |
      |      device_token, pair_url: /w/{uid},  |                                     |
      |      qr_size, qr_bits } ----------------|                                     |
      |                                         |                                     |
      | (Renders QR for /w/{uid}, caches uid)   |<-- Scan QR -> GET /w/{uid} ---------|
      |                                         |    (noindex, no-referrer, no-store) |
      |                                         |<-- POST /api/pair/claim { code } ---|
      |                                         |--- { web_token, uid, is_pro } ----->|
      |                                         |                                     |
      |                                         |<-- POST /api/web/cards/preview -----|
      |                                         |--- { format, size, bits, masked } ->| (pre-save only)
      |                                         |                                     |
      |                                         |<-- POST /api/web/cards -------------|
      |                                         |    (stores ONLY masked_value + bits;|
      |                                         |     code_value = NULL in DB)        |
      |                                         |--- { card: { card_uid, label,       |
      |                                         |      masked_value: XXX***YYY } } -->| (no bits/raw code!)
      |                                         |                                     |
      |<-- GET /api/watch/cards ----------------|                                     |
      |    (X-Device-Token only; returns bits   |                                     |
      |     without plaintext value)            |                                     |
      |-- POST /api/watch/cards/ack ----------->| (optional clear if configured)      |
      |                                         |                                     |
      |   Critical mutation (edit/delete/rotate):                                     |
      |                                         |<-- DELETE /api/web/cards/{card_uid}-|
      |                                         |--- 202 Accepted { action_uid } ---->|
      |<-- pending_actions[] incl. 6-digit code-|                                     |
      |-- POST /api/watch/actions/{id}/confirm->| (OR browser enters 6-digit code)    |
      |                                         |    (applies change; rotate revokes  |
      |                                         |     old /w/{uid} + web_token)       |
```

---

## 2. Security Controls (`backend/app/security.py` & `main.py`)

- **UID (`uid`):** 7-char cryptographically strong **case-sensitive** string from `a-zA-Z0-9` ($62^7$ space), rejecting trivial/monotonic patterns.
- **Anti-indexing & Security Headers:** Global middleware sets `X-Robots-Tag: noindex, nofollow`, `Referrer-Policy: no-referrer`, `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Cache-Control: no-store, private` (on `/w/*`, `/api/*`). `GET /robots.txt` returns `User-agent: *\nDisallow: /`.
- **HTTPS:** When `FORCE_HTTPS=true`, non-HTTPS requests redirect `301` (`GET`/`HEAD`) or fail `403` (mutations), and `Strict-Transport-Security` is emitted.
- **Rate Limiting:** `InMemoryRateLimiter` (sliding 60s window) keyed by `(bucket, ip)` and hashed `uid` on `/w/*`; returns `429` + `Retry-After`. Note: single-process memory store (replace with Redis for multi-worker deployments).
- **Safe Logging:** Operational logs use `hash_for_log()` prefixes only — never card values, bitstrings, or tokens.
- **Data Minimization:**
  - `mask_card_value()`: `XXX***YYY` (len ≥ 7), `X***Y` (len 5–6), `***` (len ≤ 4).
  - Plaintext `code_value` is **never** stored for new cards (`NULL`) and never returned by any API endpoint.
  - Browser (`X-Web-Token` / `/w/{uid}`) never receives `encoded_bits`, `matrix_size`, or sequential DB `id`s (opaque `card_uid` and `action_uid` only).
  - Watch (`X-Device-Token`) receives `bits` only (no plaintext `value`). Set `CLEAR_BITS_AFTER_WATCH_ACK=true` to wipe `encoded_bits` after watch acknowledgement.

---

## 3. Server-Side Barcode & QR Matrix Protocol (`backend/app/encoder.py`)

- **QR Code (`format: "qr"`):** `size` = matrix width $N$, `bits` = row-major `"0"`/`"1"` string of length $N^2$ (`border=0`; watch draws quiet zone on pure white background).
- **1D Barcodes (`format: "barcode"`, `symbology`: `"ean13" | "code128" | "code39"`):** `size` = bar count, `bits` = 1D `"0"`/`"1"` string.
- **Auto-detection:** Honors explicit `requested_type`; otherwise respects store preset default (QR for `lidl`/`narvesen`), valid 12/13-digit EAN-13, short clean ASCII `code128`, or fallback `qr`.

---

## 4. Data Model (`backend/app/models.py`)

- **`devices`**: `uid` (unique, case-sensitive), `device_token` (watch auth), `web_token` (browser auth, rotated on `rotate_uid`), `last_claimed_at`, `is_pro`, `pro_source`, `stripe_session_id`, `sync_version`.
- **`loyalty_cards`**: `card_uid` (opaque public ID), `device_id` (FK cascade), `store_id`, `label`, `masked_value`, `code_value` (always `NULL` for new records), `requested_type`, `resolved_format`, `symbology`, `color_hex`, `sort_order`, `matrix_size`, `encoded_bits` (nullable), `delivered_at`.
- **`pending_actions`**: `action_uid`, `device_id` (FK cascade), `action_type` (`update_card | delete_card | rotate_uid | unpair_watch`), `target_card_uid`, `payload_json`, `summary`, `confirm_code_hash` (SHA-256 salted with `action_uid`), `confirm_code_watch_cache` (cleared once resolved), `attempts`, `status` (`pending | applied | rejected | expired`), `expires_at`.
- **Migrations:** `init_db()` calls idempotent `run_migrations()` on startup (handles SQLite legacy table rebuild when `code_value` was `NOT NULL`).

---

## 5. Monetization & Billing

- Free card limit (`FREE_CARD_LIMIT`, default `2`): enforced in `POST /api/web/cards` (`402 Payment Required`) and capped in `GET /api/watch/cards`.
- Stripe Checkout: `POST /api/billing/checkout` uses `success_url={base}/w/{uid}?paid=1&session_id={CHECKOUT_SESSION_ID}`.
- Dual unlock verification: instant `POST /api/billing/verify` + signed `POST /api/billing/webhook` (`checkout.session.completed`).
- Production checklist: `FORCE_HTTPS=true`, `ALLOW_DEMO_UNLOCK=false`, clear/rotate `PROMO_CODES`.
