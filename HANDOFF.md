# WatchCards — Project Handoff

**Last Updated:** 2026-12-25  
**Primary Source of Truth (GitHub):** `git@github.com:0x800700/garmin.git` (branch `main`)  
**Production Deployment:** **Railway.app** (deploys directly from GitHub `main`)  
**Local Source:** `/Users/0x800700/Documents/CODE/vas/garmin-cards`  
**Legacy Dev Server (`rpi5`, `aarch64`, secondary/reference only):** `192.168.88.200:/home/bcdl_dev/garmin-cards`  
**SSH Access:** `ssh -i ~/.ssh/antigravity_bcdl bcdl_dev@192.168.88.200`  
**Legacy Dev URLs:** `http://192.168.88.200:8000` · `/health` · `/robots.txt` · `/docs`  
**Target Watch:** Garmin Venu 2 (`venu2`, plus `venu2s`, `venu2plus`, `venu3`, `vivoactive5`, `fenix7`, `epix2`, `fr265`, `fr965`)  
**Product Model:** Accountless Garmin loyalty card wallet (Lidl Plus, Mans Rimi, Maxima, IKI, Narvesen, custom QR/barcodes) with FomoTicker-style persistent `/w/<uid>` sessions, strict no-replay privacy model, hosted on Railway.app with Stripe freemium monetization.

> [!IMPORTANT]
> **GitHub-only workflow:** `0x800700/garmin` (`main`) is the single source of truth. Everything deploys to Railway from GitHub — work exclusively through commits/pushes to GitHub (do not treat `192.168.88.200` as primary or rsync-deploy to it for production).

---

## 1. Current Status (Done & Verified)

### Implemented
1. **Hardened `/w/<uid>` Session & Security Architecture (per user ТЗ):**
   - **UID format (`backend/app/security.py`):** Cryptographically strong **7-char case-sensitive** `uid` from `a-zA-Z0-9` ($62^7$ combinations) rejecting trivial/sequential patterns.
   - **Anti-indexing & Security Headers (global middleware in `main.py`):** `X-Robots-Tag: noindex, nofollow`, `Referrer-Policy: no-referrer`, `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Cache-Control: no-store, private` on `/w/*` and `/api/*`, plus `GET /robots.txt` (`Disallow: /`).
   - **HTTPS Enforcement:** `FORCE_HTTPS=true` redirects `GET`/`HEAD` (`301`), rejects non-HTTPS mutations (`403`), and emits `Strict-Transport-Security`. Kept `false` on LAN dev (`192.168.88.200:8000`).
   - **Rate Limiting:** Thread-safe sliding-window `InMemoryRateLimiter` keyed by bucket (`read`, `write`, `auth`), IP, and hashed `uid`; returns `429` + `Retry-After` and logs only non-PII hashes/prefixes.
   - **Strict Data Minimization & No Replay:**
     - Card numbers are masked via `mask_card_value()` as `XXX***YYY` (`X***Y` for 5–6 chars, `***` for ≤4 chars).
     - `LoyaltyCard.code_value` is **never stored** for new cards (`NULL` in DB); pre-existing cards were scrubbed during automatic migration.
     - Preview (`POST /api/web/cards/preview`) returns QR/barcode `bits` **strictly before saving** (and omits plaintext `normalized_value`).
     - `POST /api/web/cards` and `GET /api/web/state` **never** return plaintext numbers, `encoded_bits`, `matrix_size`, or internal numeric DB `id`s (uses opaque `card_uid`).
     - Browser UI has **no** button/modal to re-view a saved card's QR/barcode; input and preview canvas are cleared immediately after save.
     - `GET /api/watch/cards` (authenticated strictly by watch-only `X-Device-Token`) returns pre-encoded `bits` without plaintext `value`. Optional `CLEAR_BITS_AFTER_WATCH_ACK=true` wipes `encoded_bits` after `POST /api/watch/cards/ack`.
   - **Two-Step Confirmation for Critical Mutations (`PendingAction` table, 15-min TTL):**
     - `PATCH /api/web/cards/{card_uid}`, `DELETE /api/web/cards/{card_uid}`, and `POST /api/web/actions/rotate-uid` return `202 Accepted` and queue a `PendingAction` with a SHA-256-hashed 6-digit one-time confirmation code.
     - Owner confirms either **on the watch** (`POST /api/watch/actions/{action_uid}/confirm` via `X-Device-Token`) or by entering the **6-digit code shown on the watch** in the browser (`POST /api/web/actions/{action_uid}/confirm`, max 5 attempts).
     - `rotate_uid` revokes the old `/w/<old_uid>` and rotates `web_token` immediately.
2. **Database & Idempotent Migration (`backend/app/models.py`):**
   - `Device` (`uid` unique case-sensitive, `last_claimed_at`, legacy nullable `pairing_code`), `LoyaltyCard` (`card_uid`, `masked_value`, nullable `code_value`, `delivered_at`), `PendingAction`.
   - `init_db()` runs `run_migrations()` automatically on startup, backfilling `uid`/`card_uid`/`masked_value`, scrubbing `code_value`, and rebuilding legacy SQLite `loyalty_cards` tables where `code_value` was `NOT NULL`.
3. **Mobile Web UI + Embedded Venu 2 Simulator (`backend/static/index.html`):**
   - Case-sensitive `/w/<7-char uid>` routing, copy-link bar, manual UID/URL input, `<meta name="robots" content="noindex, nofollow">`, `<meta name="referrer" content="no-referrer">`.
   - Camera scanner (`html5-qrcode`) + photo/screenshot upload + clipboard paste + live pre-save preview.
   - Masked card list (`XXX***YYY`), rename/delete buttons creating pending actions, pending-actions confirmation panel (with live polling + 6-digit code input + cancel), and `rotate-uid` button.
   - Interactive **Garmin Venu 2 Simulator** (`⌚ Venu 2`): Glance tile, `+ Choose Loyalty` QR for `/w/<uid>`, `CONFIRM` screen showing pending action summary + 6-digit code + `OK`/`NO` buttons, and offline scan view.
   - Stripe Checkout (`success_url`/`cancel_url` updated to `/w/{uid}?paid=1&session_id=...`) + promo unlock (`GARMINVIP` / `DEMO` when `ALLOW_DEMO_UNLOCK=true`).
4. **Garmin Connect IQ Monkey C App (`garmin-app/source/`):**
   - `ApiService.mc`: persistent `KEY_UID` (never wiped after `paired=true`), `pending_actions` parsing, `confirmAction()`, automatic QR cache invalidation on UID rotation, null-checks on `substring()`.
   - `WatchCardsView.mc` & `WatchCardsDelegate.mc`: displays `/w/<uid>` under QR, adds `MODE_CONFIRM_ACTION` screen with `OK`/`NO` tap boxes and `SELECT` button support.
5. **Docker & Railway Config:**
   - `Dockerfile` + `railway.json` ready for Railway deployment.
   - `docker-compose.yml` uses `${PUBLIC_BASE_URL:-http://localhost:8000}` and `${FORCE_HTTPS:-false}` (`garmin-builder` under `profiles: ["garmin"]`).
   - `.env.example` updated with `FORCE_HTTPS=true`, `UID_LENGTH=7`, `ACTION_TTL_MINUTES=15`, `CLEAR_BITS_AFTER_WATCH_ACK=false`, `RATE_LIMIT_*_PER_MIN`, `ALLOW_DEMO_UNLOCK=false`.

### Verified on `192.168.88.200` (2026-12-24)
- Container `garmin-cards-backend-1` rebuilt natively for `aarch64` and running on `0.0.0.0:8000->8000/tcp`.
- Local `rpi5` `.env` contains `PUBLIC_BASE_URL=http://192.168.88.200:8000` (do **not** overwrite it during `rsync`!).
- Existing Docker volume `garmin-cards_watchcards_data` migrated cleanly on startup:
  - 3 test simulator devices received 7-char case-sensitive UIDs (e.g. `4Q0KLzI`, `wZDgTf5`, `r8mUvSX`).
  - All 5 stored cards received opaque `card_uid`, masked values (`XXX***YYY`), and `code_value = NULL`.
- `docker compose exec -T backend pytest -v`: **8 passed in 4.48s**:
  - `test_encoder_qr_ean13_code128`
  - `test_masking_rules`
  - `test_uid_format_case_sensitivity_robots_and_headers`
  - `test_no_plaintext_or_bits_replay_in_web_api`
  - `test_pending_actions_watch_confirm_code_confirm_and_uid_rotation`
  - `test_rate_limiting_and_force_https`
  - `test_stripe_verify_checkout_unlocks_pro`
  - `test_legacy_db_migration_scrubs_code_value_and_backfills_uid`
- Live HTTP checks from Mac:
  - `GET /health` → `200 {"status":"ok","app":"WatchCards"}`
  - `GET /robots.txt` → `200 User-agent: *\nDisallow: /`
  - `GET /w/Invalid` → `404` with `X-Robots-Tag: noindex, nofollow`, `Referrer-Policy: no-referrer`, `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Cache-Control: no-store, private`.

### Dev Test Hints
- **Promo codes active on dev (`192.168.88.200`):** `GARMINVIP`, `DEMO` (since `ALLOW_DEMO_UNLOCK=true`, `PROMO_CODES=GARMINVIP`).
- **Pre-existing migrated simulator sessions:** `http://192.168.88.200:8000/w/4Q0KLzI` and `http://192.168.88.200:8000/w/r8mUvSX`.
- **Other services on `192.168.88.200`:** `3x-ui` (`2053`, `2096`), `usque-socks` (`127.0.0.1:1080`), `bcdl-app` (`8085`), `ai-bridge` (`8088`), `ab-variant-a-wg` (`8091`), `q3_fastdl` (`8099`). Do not collide with these ports.

---

## 2. Not Yet Done / Known Gotchas

### Pending Tasks
1. **Garmin Connect IQ `.prg` / `.iq` compilation:** Monkey C files (`garmin-app/source/*.mc`) have **not** been compiled by `monkeyc` yet. `garmin-builder` needs a one-time Garmin developer login to populate `garmin_sdk_cache` (let the user run it in their own terminal — never ask for their password in chat). Also consider running `garmin-builder` on the Mac or check whether `connect-iq-sdk-manager-cli` / Garmin SDK works better on x86_64 vs `aarch64` (`rpi5`) before attempting SDK download on `rpi5`.
2. **Railway.app production configuration (deployed from GitHub `0x800700/garmin`, `main`):**
   - Git repo is initialized and pushed to `origin` (`git@github.com:0x800700/garmin.git`, branch `main`).
   - Ensure Railway env vars are set: `PUBLIC_BASE_URL`, `DATABASE_URL` (Railway PostgreSQL), `FORCE_HTTPS=true`, `ALLOW_DEMO_UNLOCK=false`, `PROMO_CODES` (clear or rotate), `STRIPE_SECRET_KEY`, `STRIPE_PRICE_ID`, `STRIPE_WEBHOOK_SECRET`.
   - Update `serverUrl` in `garmin-app/resources/properties/properties.xml` from placeholder to the Railway HTTPS URL before exporting `.iq`.
3. **Physical Garmin Venu 2 test:** Install Beta `.iq` / sideload `.prg`, verify QR scanning at Lidl/Rimi/Maxima checkouts and test `MODE_CONFIRM_ACTION` touch hitboxes on a real 416×416 screen.
4. **Optional hardening decisions:**
   - Enable `CLEAR_BITS_AFTER_WATCH_ACK=true` once watch calls `POST /api/watch/cards/ack` (strict zero-retention after delivery).
   - `InMemoryRateLimiter` is single-process only; if scaling to multiple uvicorn workers/replicas, swap for Redis-backed rate limiting.
   - Mobile browser live camera API requires HTTPS (upload/clipboard paste works over plain `http://192.168.88.200:8000`).

### Subtle Gotchas
- **Always exclude `.env` when syncing to `rpi5`:**
  ```bash
  rsync -avz --exclude '__pycache__' --exclude '.pytest_cache' --exclude '.DS_Store' --exclude '.env' --exclude 'garmin-app/bin' \
    -e "ssh -i ~/.ssh/antigravity_bcdl" \
    /Users/0x800700/Documents/CODE/vas/garmin-cards/ \
    bcdl_dev@192.168.88.200:/home/bcdl_dev/garmin-cards/
  ```
- **Case sensitivity:** `uid` is strictly case-sensitive (`[a-zA-Z0-9]{7}`). Never call `.upper()` on `uid`.
- **`curl -I` sends `HEAD`:** FastAPI `@app.get("/w/{uid}")` returns `405` for `HEAD`; verify with `curl -sS -o /dev/null -D - http://192.168.88.200:8000/w/Invalid`.
- **SQLite legacy DBs:** If upgrading an old DB, `run_migrations()` handles rebuilding `loyalty_cards` so `code_value` becomes nullable.

---

## 3. File Inventory

| Path | Purpose |
| --- | --- |
| `backend/app/security.py` | UID generator, masking (`XXX***YYY`), confirmation code hashing, sanitization, `InMemoryRateLimiter`, safe log hashing |
| `backend/app/config.py` | `pydantic-settings` env configuration |
| `backend/app/models.py` | SQLAlchemy `Device`, `LoyaltyCard`, `PendingAction` + idempotent `run_migrations()` |
| `backend/app/encoder.py` | QR & 1D barcode (`EAN-13`, `Code 128`, `Code 39`) bitstring encoder + store presets |
| `backend/app/main.py` | FastAPI routes, security/HTTPS/rate-limit middleware, `/w/{uid}`, `/robots.txt`, watch/web APIs, Stripe |
| `backend/static/index.html` | Phone web UI, masked cards list, pending-action panel, barcode scanner, interactive Venu 2 simulator |
| `backend/tests/test_api.py` | 8 pytest tests (encoder, masking, UID/headers, no-replay, pending actions/rotation, rate limit/HTTPS, Stripe, legacy migration) |
| `garmin-app/manifest.xml` | Connect IQ manifest (`venu2` + 8 other watches) |
| `garmin-app/resources/properties/properties.xml` | `serverUrl` setting (replace placeholder before store `.iq` export) |
| `garmin-app/source/ApiService.mc` | `Communications.makeWebRequest`, `Application.Storage` cache, `KEY_UID`, `confirmAction()` |
| `garmin-app/source/WatchCardsView.mc` | List, `/w/<uid>` QR pairing screen, `MODE_CONFIRM_ACTION`, full-screen white barcode/QR scanner |
| `garmin-app/source/WatchCardsDelegate.mc` | Touch/button/menu input including `MODE_CONFIRM_ACTION` |
| `garmin-app/source/WatchCardsGlanceView.mc` | Glance tile |
| `garmin-app/source/WatchCardsApp.mc` | `AppBase` entry point |
| `docker-compose.yml` | `backend` + `garmin` profile `garmin-builder` |
| `Dockerfile` / `railway.json` | Production container & Railway deployment config |
| `docker/garmin-builder/Dockerfile` & `build.sh` | Connect IQ SDK builder image & `.prg`/`.iq` build script |
| `.env.example` | Production env template (`FORCE_HTTPS=true`, `ALLOW_DEMO_UNLOCK=false`) |
| `ARCHITECTURE.md` | Current technical architecture & API protocol |
| `README.md` | Quick start (remote dev + local + Railway) |

---

## 4. Common Operations

```bash
# Check status / logs / tests on 192.168.88.200
ssh -i ~/.ssh/antigravity_bcdl bcdl_dev@192.168.88.200 "cd /home/bcdl_dev/garmin-cards && docker compose ps && docker compose logs --tail=30 backend"
ssh -i ~/.ssh/antigravity_bcdl bcdl_dev@192.168.88.200 "cd /home/bcdl_dev/garmin-cards && docker compose exec -T backend pytest -v"

# Rebuild & restart after syncing changes
ssh -i ~/.ssh/antigravity_bcdl bcdl_dev@192.168.88.200 "cd /home/bcdl_dev/garmin-cards && docker compose up --build -d backend"

# First-time Garmin SDK download & Venu 2 .prg compile (run locally in user's own terminal)
cd /Users/0x800700/Documents/CODE/vas/garmin-cards
GARMIN_USERNAME="your@email" GARMIN_PASSWORD="your-password" \
  docker compose --profile garmin run --rm --build garmin-builder
```

### Ready-to-Paste Prompt for Next Agent
> Continue the **WatchCards (`garmin-cards`)** project. Local workspace: `/Users/0x800700/Documents/CODE/vas/garmin-cards`. **Primary source of truth is GitHub (`git@github.com:0x800700/garmin.git`, branch `main`), from which everything deploys to Railway.app — work only through GitHub.** First read `HANDOFF.md` and `ARCHITECTURE.md`. All `/w/<uid>` security requirements are implemented and 8/8 pytest tests pass. Ask me what to tackle next: compiling the Connect IQ app (`garmin-builder`), UI polish, or Railway + Stripe + HTTPS configuration.
