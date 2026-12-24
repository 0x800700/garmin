# WatchCards — Loyalty Cards for Garmin (FastAPI + Connect IQ)

Accountless loyalty card wallet for Garmin smartwatches (targeted at **Garmin Venu 2** and compatible Connect IQ watches), supporting **Lidl Plus**, **Mans Rimi**, **Maxima**, **IKI**, **Narvesen**, and custom QR / EAN-13 / Code 128 / Code 39 cards.

Key features:
- Persistent case-sensitive **`/w/<7-char uid>`** watch session URLs (FomoTicker-style).
- **One-time code display:** QR/barcode preview only before saving; saved browser list shows only masked values (`XXX***YYY`), plaintext numbers are never stored in DB.
- **Two-step confirmation** for edit, delete, and UID rotation (watch approval or 6-digit one-time code from watch, 15-min TTL).
- `noindex`/`nofollow`, `robots.txt`, `Referrer-Policy: no-referrer`, per-IP/UID rate limiting, and production HTTPS/HSTS enforcement.

See [HANDOFF.md](HANDOFF.md) for current deployment status and continuation notes, and [ARCHITECTURE.md](ARCHITECTURE.md) for technical details.

## Source of Truth & Deployment Workflow
- **Primary repository (single source of truth):** `https://github.com/0x800700/garmin` (`git@github.com:0x800700/garmin.git`, branch `main`).
- **Deployment:** Railway deploys directly from GitHub (`main`) using `Dockerfile` and `railway.json`.
- **Working rule:** All project changes are made via this Git repository and pushed to GitHub (`origin/main`). Do not treat local dev copies (`192.168.88.200`) as a source of truth or deploy manually outside GitHub.

## Legacy / Optional Local Dev (`192.168.88.200`)
- Kept only for reference; not used as primary deployment source.
- Web UI & Venu 2 Simulator: http://192.168.88.200:8000
- Healthcheck: http://192.168.88.200:8000/health
- Remote path: `192.168.88.200:/home/bcdl_dev/garmin-cards`

## Quick Start (100% Docker)

### 1. Run Backend + Web UI + Venu 2 Simulator & Tests
```bash
docker compose up --build -d backend
docker compose exec backend pytest -v
```

### 2. Build Garmin Binary Inside Docker (`venu2` `.prg` or store `.iq`)
Garmin requires a developer account once to download the Connect IQ SDK & device files into `garmin_sdk_cache`:
```bash
GARMIN_USERNAME="your@email.com" GARMIN_PASSWORD="your-password" \
  docker compose --profile garmin run --rm --build garmin-builder
```
Subsequent `.prg` builds (default `GARMIN_DEVICE=venu2`):
```bash
docker compose --profile garmin run --rm garmin-builder
```
Export `.iq` package for Garmin Connect IQ Store:
```bash
BUILD_MODE=iq docker compose --profile garmin run --rm garmin-builder
```
Outputs are written to `garmin-app/bin/`. Back up `garmin-app/developer_key.der` safely once generated.

## Deploy to Railway.app
Railway is connected directly to `0x800700/garmin` (`main`) and deploys automatically from GitHub (`Dockerfile` and `railway.json` are preconfigured).

Initial setup checklist:
1. Add a Railway PostgreSQL database (`DATABASE_URL` is injected automatically).
2. Configure env vars from `.env.example` (`PUBLIC_BASE_URL`, `FORCE_HTTPS=true`, `STRIPE_SECRET_KEY`, `STRIPE_PRICE_ID`, `STRIPE_WEBHOOK_SECRET`, `ALLOW_DEMO_UNLOCK=false`).
3. Set `serverUrl` in `garmin-app/resources/properties/properties.xml` to your Railway HTTPS URL before exporting `WatchCards.iq`.
