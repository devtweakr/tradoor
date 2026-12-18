# Desktop Mode Specification

## Overview

Desktop mode (`TRADOOR_DESKTOP_MODE=true`) runs tradoor as a **portable, zero-config trading terminal** — copy the repo to any machine and run it. Every browser gets its own account based on its persistent browser id (`x-tradoor-owner` header) — journal, training, flow, favourites, saved layouts, alerts, and Frost Scripts work immediately without any authentication step. Telegram/Discord sign-in is completely bypassed.

This is a **fork feature** distinct from upstream's "local mode" (which uses a shared account with password auth). Three modes coexist:

| Mode | Env Var | Account Model | Auth | Use Case |
|------|---------|---------------|------|----------|
| **Normal** (upstream) | (none) | Per-Telegram-user | Telegram sign-in | Production, multi-user |
| **Local** (upstream) | `TRADOOR_LOCAL_MODE` + `TRADOOR_LOCAL_PASSWORD` | One shared (`local/local`) | Password | Self-hosted personal server |
| **Desktop** (fork) | `TRADOOR_DESKTOP_MODE` | Per-browser (`x-tradoor-owner`) | None (auto-provision) | Portable, zero-config, manual sync |

## Branch Structure

| Branch | Purpose |
|--------|---------|
| `main` | **Clean mirror of upstream/main** — never modified directly |
| `desktop_mode` | **Fork work**: `main` + desktop-mode commits |

```
main (upstream)          desktop_mode (fork)
─────────────────        ──────────────────
● 11e690f (HEAD)         ● 11e690f
● 5b8d313 (local mode)   ● 5b8d313
● ...                    ● ...
                          ● <desktop-mode commits>
```

`desktop_mode` is a **regular branch** off `main`. Sync is trivial: `git rebase main` or `git merge main`.

## Server Configuration

### Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `TRADOOR_DESKTOP_MODE` | `false` | Enable desktop mode (no Telegram sign-in) |
| `TRADOOR_DESKTOP_WIPE` | `false` | Wipe journal and training data on boot (desktop mode only) |
| `TRADOOR_BIND` | `127.0.0.1:5439` | Server bind address (changed from upstream 8080) |
| `TRADOOR_API` | `http://127.0.0.1:5439` | Page's proxy target (must match BIND) |
| `TRADOOR_DATA_DIR` | `./data` | Data directory (partitions, postgres) |

### Ports (desktop_mode convention)

| Port | Service |
|------|---------|
| 5438 | PostgreSQL (container 127.0.0.1:5438 → 5432) |
| 5439 | tradoor-server API (`TRADOOR_BIND`) |
| 5173 | Vite dev (proxies `/api` and `/data` to `TRADOOR_API`) |

### Behavior Changes

1. **Auto-provision accounts**: Every valid `x-tradoor-owner` header (16-64 alphanumeric/dash) is treated as an account id
2. **Session middleware bypassed for desktop**: `desktop_mode_middleware` runs before `session::middleware`, writing the owner header directly
3. **Health endpoint**: Returns `{ "ok": true, "db": true, "localMode": false, "desktopMode": true }`
4. **Account status endpoint**: `GET /api/account` returns synthetic account for the browser id in desktop mode (`via: "desktop"`, `devices: 1`, empty keys)
5. **Desktop wipe**: On boot with `TRADOOR_DESKTOP_WIPE=true`, clears `journal`, `journal_leg`, `training_order`, `training_position`, `training_trade` tables

### Server Code Changes

| File | Purpose |
|------|---------|
| `bins/server/src/desktop.rs` (NEW) | Middleware: validates and writes `x-tradoor-owner` header directly |
| `bins/server/src/main.rs` | CLI args: `TRADOOR_DESKTOP_MODE`, `TRADOOR_DESKTOP_WIPE`; initializes desktop mode |
| `bins/server/src/api.rs` | `desktop_mode` in AppState; health returns `desktopMode`; middleware order |
| `bins/server/src/account.rs` | Status endpoint auto-provisions account in desktop mode |
| `bins/server/src/training.rs` | `account_only()` accepts `desktop_mode: bool` parameter |
| `bins/server/src/journal.rs` | `account_only()` accepts `desktop_mode: bool` parameter |
| `bins/server/src/favourites.rs` | `account()` allows `state.desktop_mode` |
| `bins/server/src/scripts.rs` | `account()` allows `state.desktop_mode` |
| `bins/server/src/workspaces.rs` | Layout save allows `state.desktop_mode` |

## Client (`web/`)

### Desktop Mode Signal

`web/src/lib/desktop-mode.ts`:
- `useDesktopMode()`: async hook, fetches `/api/health` once on mount, caches `desktopMode` boolean
- `initDesktopMode()`: direct async call for tests
- `isDesktopMode()`: synchronous check (`_desktopMode === true || desktopMode() === true`)
- `resetDesktopMode()`: clears cache for tests

**Important: Reactive vs Captured**

`useDesktopMode()` returns a **boolean** (current signal value), not the signal. In tracking scopes (`createResource`, `createEffect`, `createMemo`, callbacks), use `isDesktopMode()` which reads the signal reactively.

```tsx
// ❌ WRONG — captures initial false, never updates
const desktopMode = useDesktopMode();
const signedIn = () => session() !== null || desktopMode;

// ✅ CORRECT — reactive, re-evaluates when signal changes
import { isDesktopMode } from '../lib/desktop-mode';
const signedIn = () => session() !== null || isDesktopMode();
```

### Client Code Changes

| File | Purpose |
|------|---------|
| `web/src/lib/desktop-mode.ts` | `useDesktopMode()` / `isDesktopMode()` signal |
| `web/src/lib/desktop-mode.test.ts` | Tests for desktop mode signal |
| `web/src/app/App.tsx` | Calls `useDesktopMode()` on mount |
| `web/src/components/Settings.tsx` | Hides Telegram section in desktop mode; trading visible |
| `web/src/components/Account.tsx` | Shows browser id, hides Telegram sign-in in desktop mode |
| `web/src/components/LayoutsMenu.tsx` | Loads layouts in desktop mode (uses `isDesktopMode()`) |
| `web/src/components/TradePanel.tsx` | Allows trading in desktop mode |
| `web/src/training/Training.tsx` | Uses `isDesktopMode()` for immediate access |
| `web/src/components/IndicatorPicker.tsx` | Shows Favourites in desktop mode |
| `web/src/components/PositionTicket.tsx` | Shows journal in desktop mode |
| `web/src/lib/favourites.ts` | Local-only favourites (localStorage) |
| `web/src/lib/formulas.ts` | Local-only scripts (localStorage) |

## User Experience

### First Run (Desktop Mode)

```bash
cp .env.example .env
# Edit .env: set POSTGRES_PASSWORD, TRADOOR_DESKTOP_MODE=true
docker compose -f compose.desktop.yml up -d
./scripts/build-wasm.sh
cargo build --release
./build.sh          # or ./run.sh
```

Open http://127.0.0.1:5173:
1. No Telegram sign-in prompt
2. Settings → Account shows "Desktop mode" with browser id
3. Journal button opens empty journal — entries save to this browser's id
4. Training button opens paper trading — positions save to this browser's id
5. Layouts menu shows "Saved" section — click "Save the layout in use" to store layouts
6. Indicator Picker shows "Favourites" — star indicators to keep them locally
7. Frost Scripts (Formula Editor, Ctrl+K → Frost Script) opens — write and run your own indicators locally

### Persistence

| Data | Storage | Sync |
|------|---------|------|
| Journal | PostgreSQL (scoped by browser id) | Manual (copy id) |
| Training | PostgreSQL (scoped by browser id) | Manual (copy id) |
| Layouts | PostgreSQL (scoped by browser id) | Manual (copy id) |
| Favourites | localStorage + PostgreSQL (local only) | Manual (copy id) |
| Frost Scripts | localStorage + PostgreSQL (local only) | Manual (copy id) |
| Drawings | PostgreSQL (scoped by browser id) | Manual (copy id) |
| Alerts | PostgreSQL (scoped by browser id) | Manual (copy id) |
| Flow watches | PostgreSQL (scoped by browser id) | Manual (copy id) |
| Trading keys | Browser localStorage (never server) | Never (per-device) |

### Manual Cross-device Sync

1. **Device A**: Settings → Account → copy "This browser's id"
2. **Device B**: Settings → Account → paste id in "Use another id" → click "Use"
3. Both devices now share the same data scope
4. Repeat for additional devices

Data synced manually this way:
- Journal entries & reviews
- Training positions & trades
- Workspace layouts (default + saved)
- Indicator favourites
- Frost Scripts (source code)
- Chart drawings & workspace layout
- Price alerts
- Flow watched markets

Data NOT synced:
- Trading account API keys (never leave the device that added them)
- Username (bound to Telegram account)
- Public Frost Scripts in Community (require username)
- Flow "follow coin" (server resource)
- Telegram alert chats (no bot in desktop mode)

## Feature Matrix

| Feature | Desktop Mode | Notes |
|---------|--------------|-------|
| **Journal** | ✅ Works | Local browser id |
| **Training (paper trading)** | ✅ Works | Paper trading |
| **Flow (view)** | ✅ Works | Net taker flow |
| **Saved Layouts** | ✅ Works | Layouts menu shows saved |
| **Default Workspace** | ✅ Works | Auto-saves as `default` |
| **Favourites** | ✅ Local only | Stars stored in localStorage |
| **Frost Scripts** | ✅ Local only | Write/run locally, no sharing |
| **Settings → Account** | ✅ Shows browser id | Copy/paste to sync manually |
| **Trading accounts** | ✅ Works | Keys stored in browser (testnet) |

| Feature | Desktop Mode | Why Blocked |
|---------|--------------|-------------|
| **Flow (follow coin)** | ❌ Blocked | Server resource |
| **Favourites sync** | ❌ Blocked | Cross-device |
| **Username** | ❌ Blocked | Public identity |
| **Frost Scripts sharing** | ❌ Blocked | Community/public |
| **Telegram alerts** | ❌ Blocked | No bot |

## Differences from Upstream

| Aspect | Upstream Normal | Upstream Local Mode | Desktop Mode (Fork) |
|--------|-----------------|---------------------|---------------------|
| Account | Telegram user id | Shared (`local/local`) | Browser id (`x-tradoor-owner`) |
| Session | `x-tradoor-session` | `x-tradoor-session` | Not used |
| Auth | Telegram sign-in | Password (12+ chars) | None |
| Telegram alerts | Yes | No | No |
| Trading accounts | Yes (Telegram only) | Yes | Yes (keys in browser, testnet) |
| Data wipe | Manual SQL | `TRADOOR_LOCAL_WIPE=1` | `TRADOOR_DESKTOP_WIPE=true` |
| Ports | 8080, 5432 | 8080 | 5439, 5438 |

## Orchestration Scripts

### `build.sh`
- One-time setup: Postgres + WASM + cargo release build + optional short backfill
- `./build.sh [--short-backfill] [--force]`
- `--force`: stops services, removes docker volumes (clean DB), runs `cargo clean`, full rebuild

### `run.sh` behavior

| Component | Mode | Notes |
|-----------|------|-------|
| Postgres | Docker container | Persists in `data/postgres` |
| Recorder | Background (`nohup`) | Logs to `/tmp/tradoor-recorder.log` |
| Server | Background (`nohup`) | Logs to `/tmp/tradoor-server.log` |
| Web (Vite) | **Foreground** | `deno task dev` runs directly; **Ctrl+C stops web only** |

**Typical workflow:**
```bash
./run.sh          # starts postgres, recorder, server, then web in foreground
# ... work in browser at http://127.0.0.1:5173 ...
Ctrl+C            # stops web only; recorder + server keep running
./stop.sh         # stops recorder, server, and postgres
```

**Headless (API only):**
```bash
./run.sh --no-web   # starts postgres, recorder, server; no web
# API at http://127.0.0.1:5439
./stop.sh           # stops everything
```

### `stop.sh`
- Kills processes by port (5173, 5439) and by name pattern
- Falls back to `pgrep` for processes on different ports
- Stops docker compose

### `reset.sh`
- DESTRUCTIVE: removes `target/`, `data/`, `.env`, `.env.local`, docker volumes, web build outputs

## Docker Compose

### `compose.desktop.yml` (Desktop Mode)

```yaml
name: tradoor-desktop

x-app: &app
  build: .
  image: tradoor-desktop:latest
  restart: unless-stopped
  depends_on:
    postgres:
      condition: service_healthy
  environment:
    DATABASE_URL: postgres://${POSTGRES_USER:-tradoor}:${POSTGRES_PASSWORD}@postgres:5432/${POSTGRES_DB:-tradoor}
    MALLOC_ARENA_MAX: "2"
    TRADOOR_DESKTOP_MODE: "true"
    TRADOOR_DESKTOP_WIPE: ${TRADOOR_DESKTOP_WIPE:-false}
    TRADOOR_TELEGRAM_TOKEN: ${TRADOOR_TELEGRAM_TOKEN:-}
    TRADOOR_DISCORD_TOKEN: ${TRADOOR_DISCORD_TOKEN:-}
    TRADOOR_DISCORD_CLIENT_ID: ${TRADOOR_DISCORD_CLIENT_ID:-}
    TRADOOR_DISCORD_CLIENT_SECRET: ${TRADOOR_DISCORD_CLIENT_SECRET:-}
    TRADOOR_DISCORD_GUILD_ID: ${TRADOOR_DISCORD_GUILD_ID:-}
    TRADOOR_FOOTPRINT_HISTORY: ${TRADOOR_FOOTPRINT_HISTORY:-}
  volumes:
    - data:/data

services:
  postgres:
    image: postgres:18-alpine
    restart: unless-stopped
    environment:
      POSTGRES_USER: ${POSTGRES_USER:-tradoor}
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:?set POSTGRES_PASSWORD in .env}
      POSTGRES_DB: ${POSTGRES_DB:-tradoor}
    volumes:
      - pgdata:/var/lib/postgresql
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U $${POSTGRES_USER} -d $${POSTGRES_DB}"]
      interval: 5s
      timeout: 3s
      retries: 20

  server:
    <<: *app
    command: ["tradoor-server"]
    ports:
      - "127.0.0.1:5439:5439"

  recorder:
    <<: *app
    command: ["tradoor-recorder"]

volumes:
  pgdata:
  data:
```

### Upstream's `compose.local.yml` (KEPT)

Upstream's local mode uses port 8080, password auth. Both compose files coexist.

## Quickstart (User)

```bash
# 1. Copy env
cp .env.example .env
# Set POSTGRES_PASSWORD; TRADOOR_DESKTOP_MODE=true is already set

# 2. Start Postgres
docker compose -f compose.desktop.yml up -d

# 3. Build WASM (install Go first if you want Lighter trading support)
./scripts/build-wasm.sh

# 4. Build binaries
cargo build --release

# 5. Backfill history (optional)
./target/release/tradoor-backfill binance-perp:BTCUSDT --from 2021-09-01 --track

# 6. Run everything
./build.sh          # one-time full build
./run.sh            # daily: postgres + recorder + server + web

# 7. Open
http://127.0.0.1:5173
```

---

## Implementation Guide: From Clean Main Branch (AI Agent)

This section provides step-by-step instructions for an AI agent to implement desktop mode from a clean `main` branch (upstream).

### 1. Prepare Branch Structure

```bash
# From repo root
git checkout main
git fetch upstream
git reset --hard upstream/main  # Clean mirror

# Create desktop_mode branch
git checkout -b desktop_mode main
```

### 2. Add Server-Side Files

#### 2.1 Create `bins/server/src/desktop.rs` (NEW FILE)

```rust
//! Desktop mode middleware: validates and writes `x-tradoor-owner` header directly.

use axum::{
    extract::{Request, State},
    http::HeaderMap,
    middleware::Next,
    response::Response,
};
use crate::AppState;

pub async fn desktop_mode_middleware(
    State(state): State<AppState>,
    headers: HeaderMap,
    request: Request,
    next: Next,
) -> Response {
    if !state.desktop_mode {
        return next.run(request).await;
    }

    // In desktop mode, every browser id is its own account
    // Extract or generate the browser id
    let owner = headers
        .get("x-tradoor-owner")
        .and_then(|h| h.to_str().ok())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "anonymous");

    // Validate owner format: 16-64 alphanumeric/dash
    if owner.len() < 16 || owner.len() > 64 || !owner.chars().all(|c| c.is_ascii_alphanumeric() || c == '-') {
        return Response::builder()
            .status(400)
            .body("Invalid x-tradoor-owner".into())
            .unwrap();
    }

    // Add owner to request extensions for downstream handlers
    let mut request = request;
    request.extensions_mut().insert(DesktopOwner(owner.to_string()));

    next.run(request).await
}

#[derive(Clone, Debug)]
pub struct DesktopOwner(pub String);

impl DesktopOwner {
    pub fn as_str(&self) -> &str {
        &self.0
    }
}
```

#### 2.2 Update `bins/server/src/main.rs`

Add CLI args and initialize desktop mode:

```rust
// In Cli struct
#[arg(long, env = "TRADOOR_DESKTOP_MODE")]
desktop_mode: bool,

#[arg(long, env = "TRADOOR_DESKTOP_WIPE")]
desktop_wipe: bool,

// In main()
let desktop_mode = cli.desktop_mode;

// Conditional Telegram startup
let telegram = if cli.desktop_mode || token.is_empty() {
    None
} else {
    Some(telegram::Telegram::start(...))
};

// Pass to AppState
let state = AppState {
    desktop_mode,
    // ... other fields
};
```

#### 2.3 Update `bins/server/src/api.rs`

Add desktop mode to AppState and middleware order:

```rust
pub struct AppState {
    pub desktop_mode: bool,
    // ... other fields
}

// In router setup, add middleware ORDER MATTERS:
.layer(from_fn_with_state(state.clone(), desktop::desktop_mode_middleware))
// session middleware comes AFTER desktop middleware
.layer(from_fn_with_state(state.clone(), session::middleware))
```

#### 2.4 Update `bins/server/src/account.rs`

Status endpoint auto-provisions account in desktop mode:

```rust
pub async fn status(
    State(state): State<AppState>,
    headers: HeaderMap,
) -> ApiResult<Json<Value>> {
    let owner = owner(&headers)?;
    
    if state.desktop_mode {
        // Auto-provision: every browser id is its own account
        return Ok(Json(json!({
            "telegram": false,
            "bot": null,
            "discord": false,
            "local": null,
            "desktop": {"enabled": true},
            "account": {
                "name": owner,
                "since": now_ms(),
                "devices": 1,
                "username": null,
                "via": "desktop",
                "keys": []
            }
        })));
    }
    // ... existing normal/local mode logic
}
```

#### 2.5 Update Training, Journal, Favourites, Scripts, Workspaces

Each needs to accept `desktop_mode: bool` parameter and skip account checks:

```rust
// In training.rs, journal.rs, etc.
async fn account_only(client: &Client, owner: &str, desktop_mode: bool) -> ApiResult<()> {
    if desktop_mode { return Ok(()); }
    // ... existing account check
}
```

### 3. Add Client-Side Files

#### 3.1 Create `web/src/lib/desktop-mode.ts`

```typescript
import { createSignal, onMount } from 'solid-js';
import { api } from './api';

let _desktopMode: boolean | null = null;
const [desktopMode, setDesktopMode] = createSignal(false);

export function useDesktopMode(): boolean {
    onMount(async () => {
        if (_desktopMode === null) {
            await initDesktopMode();
        }
    });
    return desktopMode();
}

export async function initDesktopMode(): Promise<boolean> {
    if (_desktopMode !== null) return _desktopMode;
    const health = await api.health();
    _desktopMode = health.desktopMode ?? false;
    setDesktopMode(_desktopMode);
    return _desktopMode;
}

export function isDesktopMode(): boolean {
    return _desktopMode === true || desktopMode();
}

export function resetDesktopMode(): void {
    _desktopMode = null;
    setDesktopMode(false);
}
```

#### 3.2 Create `web/src/lib/desktop-mode.test.ts`

Tests for the signal behavior.

#### 3.3 Update Client Components

| File | Change |
|------|--------|
| `web/src/app/App.tsx` | Call `useDesktopMode()` on mount |
| `web/src/components/Settings.tsx` | Import `isDesktopMode`, hide Telegram section |
| `web/src/components/Account.tsx` | Show browser id, hide Telegram sign-in |
| `web/src/components/LayoutsMenu.tsx` | Use `isDesktopMode()` for layout loading |
| `web/src/components/TradePanel.tsx` | Allow trading in desktop mode |
| `web/src/training/Training.tsx` | Uses `isDesktopMode()` for immediate access |
| `web/src/components/IndicatorPicker.tsx` | Show Favourites in desktop mode |
| `web/src/components/PositionTicket.tsx` | Show journal in desktop mode |
| `web/src/lib/favourites.ts` | Local-only favourites (localStorage) |
| `web/src/lib/formulas.ts` | Local-only scripts (localStorage) |

**Key Pattern**: Use `isDesktopMode()` (reactive) in tracking scopes, NOT `useDesktopMode()` (captures boolean).

### 4. Update Configuration Files

#### 4.1 Update `.env.example`

Add desktop mode variables:

```bash
TRADOOR_DESKTOP_MODE=true
TRADOOR_DESKTOP_WIPE=false
TRADOOR_BIND=127.0.0.1:5439
TRADOOR_API=http://127.0.0.1:5439
```

#### 4.2 Create `compose.desktop.yml`

```yaml
name: tradoor-desktop

services:
  postgres:
    image: postgres:18-alpine
    restart: unless-stopped
    environment:
      POSTGRES_USER: ${POSTGRES_USER:-tradoor}
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:?set POSTGRES_PASSWORD in .env}
      POSTGRES_DB: ${POSTGRES_DB:-tradoor}
    volumes:
      - pgdata:/var/lib/postgresql
    ports:
      - "127.0.0.1:5438:5432"
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U $${POSTGRES_USER} -d $${POSTGRES_DB}"]
      interval: 5s
      timeout: 3s
      retries: 20

volumes:
  pgdata:
```

### 5. Update Orchestration Scripts

#### `build.sh`
- Postgres + WASM + cargo release build + optional backfill
- No docker image build needed (server/recorder run native)

#### `run.sh`
- Start Postgres (docker)
- `cargo build --release` (native binaries)
- Start recorder + server (nohup background)
- Start Vite dev server (foreground)

#### `stop.sh`
- Kill native processes by port/name
- Stop postgres docker

### 6. Verification Checklist

```bash
# 1. Health check
curl http://127.0.0.1:5439/api/health
# {"ok":true,"db":true,"localMode":false,"desktopMode":true}

# 2. Account status
curl -H "x-tradoor-owner: test-browser" http://127.0.0.1:5439/api/account
# {"desktop":{"enabled":true},"account":{"via":"desktop",...}}

# 3. UI checks
# - Settings → Account shows browser id (no Telegram)
# - Journal opens empty, entries save
# - Training opens paper trading
# - Layouts menu shows Saved section
# - Indicator Picker → Favourites works
# - Formula Editor opens
# - Duplicate tab works (layouts load)
```

---

## Implementation Notes for AI Agents

### Key Differences from Upstream

| Aspect | Upstream | Desktop Mode |
|--------|----------|--------------|
| Account | Telegram user id | Browser id (`x-tradoor-owner`) |
| Auth | Telegram sign-in | None (auto-provision) |
| Session | `x-tradoor-session` | Not used |
| Server/Recorder | Docker containers | Native binaries |
| Ports | 8080, 5432 | 5439, 5438 |

### Critical Patterns

1. **Reactive vs Captured**: `isDesktopMode()` in tracking scopes, NOT `useDesktopMode()`
2. **Middleware Order**: Desktop middleware BEFORE session middleware
3. **Auto-provision**: Every valid `x-tradoor-owner` = valid account
4. **Desktop Wipe**: `TRADOOR_DESKTOP_WIPE=true` clears journal/training on boot

### Common Pitfalls

- ❌ Using `useDesktopMode()` in `createResource`/`createEffect`
- ❌ Desktop middleware AFTER session middleware
- ❌ Forgetting `x-tradoor-owner` header in requests
- ❌ Building docker images for server/recorder (now native)
- ❌ Using `TRADOOR_BIND=8080` (must be 5439)

### Testing Commands

```bash
# Full test suite
cargo test --workspace --exclude tradoor-wasm --locked
cd web && deno task check && deno task test

# Health check
curl http://127.0.0.1:5439/api/health

# Account status with browser id
curl -H "x-tradoor-owner: test-browser" http://127.0.0.1:5439/api/account
```

## Verification

```bash
# Health check
curl http://127.0.0.1:5439/api/health
# {"ok":true,"db":true,"localMode":false,"desktopMode":true}

# Account status
curl -H "x-tradoor-owner: <your-browser-id>" http://127.0.0.1:5439/api/account
# {"telegram":false,"bot":null,"discord":false,"local":null,"desktop":{"enabled":true},"account":{"name":"<id>","since":...,"devices":1,"username":null,"via":"desktop","keys":[]}}

# Journal works without sign-in
# Training works without sign-in
# Settings → Account shows browser id (no Telegram)
# Settings → Trading accounts visible (testnet keys in browser)
# Layouts menu → Saved section visible
# Indicator Picker → Favourites tab works
# Formula Editor → can write scripts locally
```

## Feature Test Checklist

| Test | Expected Result |
|------|-----------------|
| Open Journal (pencil icon) | Opens empty, entries save |
| Open Training (indicators icon) | Paper trading works |
| Settings → Account | Shows browser id, copy/paste works |
| Settings → Trading accounts | Add Hyperliquid/Lighter account (wallet or paste key) |
| Layouts menu → Saved | "Save the layout in use" button works |
| Indicator Picker → Favourites | Star/unstar indicators, persists |
| Formula Editor (Ctrl+K → Frost Script) | New script runs on chart |
| Duplicate tab in new window | Layouts menu loads (not stuck on "Loading...") |

## Syncing from Upstream

```bash
# 1. Update main to match upstream (clean mirror)
git checkout main
git fetch upstream
git reset --hard upstream/main

# 2. Rebase desktop_mode onto updated main
git checkout desktop_mode
git rebase main
# If conflicts: resolve, then `git rebase --continue`

# 3. VERIFY fork files still exist (CRITICAL — rebase can silently drop commits)
echo "=== Fork files check ==="
for f in AGENTS.md README-desktop.md build.sh run.sh stop.sh reset.sh compose.desktop.yml docs/desktop_mode_spec.md bins/server/src/desktop.rs web/src/lib/desktop-mode.ts web/src/lib/desktop-mode.test.ts; do
  [ -f "$f" ] && echo "OK: $f" || echo "MISSING: $f"
done
# If any files are MISSING, stop and restore from history:
# git log --all --oneline -- <missing-file>
# git show <commit>:<path> > <path>

# 4. Verify fork changes are present (desktop_mode markers in code)
grep -q "desktop_mode" bins/server/src/main.rs && echo "OK: desktop_mode in main.rs" || echo "MISSING: desktop_mode in main.rs"
grep -q "desktopMode" web/src/lib/api.ts && echo "OK: desktopMode in api.ts" || echo "MISSING: desktopMode in api.ts"
grep -q "isDesktopMode" web/src/trade/present.ts && echo "OK: isDesktopMode in present.ts" || echo "MISSING: isDesktopMode in present.ts"
grep -q "TRADOOR_DESKTOP_MODE" .env.example && echo "OK: TRADOOR_DESKTOP_MODE in .env.example" || echo "MISSING: TRADOOR_DESKTOP_MODE in .env.example"

# 5. Verify tests pass
cargo test --workspace --exclude tradoor-wasm --locked
cd web && deno task check && deno task test

# 6. Run build to verify everything works
./build.sh

# 7. Push (force required after rebase) — ONLY AFTER USER APPROVAL
# git push --force-with-lease origin desktop_mode
```

**⚠️ CRITICAL WARNING**: Rebase can "succeed" (exit code 0) but silently drop fork commits if the fork's changes were already applied or if there's a subtle merge issue. **ALWAYS run step 3 (fork files check) and step 4 (fork changes check) after rebase.** If files are missing, restore from git history:

```bash
# Find where a file was lost
git log --all --oneline -- <missing-file>

# Restore from the last commit that had it
git show <commit>:<path> > <path>
git add <path>
git commit -m "chore: restore <file> lost during rebase"
```

### Key Files Defining Desktop Mode Changes

| File | Purpose |
|------|---------|
| `bins/server/src/desktop.rs` | Desktop mode middleware (new file) |
| `bins/server/src/main.rs` | CLI args: `TRADOOR_DESKTOP_MODE`, `TRADOOR_DESKTOP_WIPE` |
| `bins/server/src/api.rs` | `desktop_mode` in AppState; health returns `desktopMode`; middleware order |
| `bins/server/src/account.rs` | Status endpoint auto-provisions account in desktop mode |
| `bins/server/src/training.rs` | Skip account check in desktop mode |
| `bins/server/src/journal.rs` | Skip account check in desktop mode |
| `bins/server/src/favourites.rs` | Allow desktop_mode in account() |
| `bins/server/src/scripts.rs` | Allow desktop_mode in account() |
| `bins/server/src/workspaces.rs` | Allow desktop_mode for layouts |
| `bins/recorder/src/main.rs` | Recorder skips `db.migrate()` — the server owns migrations |
| `web/src/lib/desktop-mode.ts` | Client-side `useDesktopMode()` / `isDesktopMode()` signal |
| `web/src/lib/desktop-mode.test.ts` | Tests for desktop mode signal |
| `web/src/lib/api.ts` | Health response type includes `desktopMode` |
| `web/src/trade/present.ts` | `tradingOpen()` is true in desktop mode (feeds Settings, panel menus, Layout) |
| `web/src/app/App.tsx` | Calls `useDesktopMode()` on mount |
| `web/src/components/Settings.tsx` | Account section desktop copy; trading section opens via `tradingOpen()` |
| `web/src/components/Account.tsx` | `desktopServer()` signal; browser id shown, Telegram sign-in hidden |
| `web/src/panels/TradePanel.tsx` | Allows trading in desktop mode |
| `web/src/training/Training.tsx` | Uses `isDesktopMode()` for immediate access |
| `web/src/journal/Journal.tsx` | Uses `isDesktopMode()` for immediate access |
| `web/src/components/IndicatorPicker.tsx` | Shows Favourites in desktop mode |
| `web/src/components/LayoutsMenu.tsx` | Loads layouts in desktop mode |
| `web/src/components/PositionTicket.tsx` | Shows journal in desktop mode |
| `.env.example` | Adds `TRADOOR_DESKTOP_MODE`, `TRADOOR_DESKTOP_WIPE`; sets `TRADOOR_BIND=5439` |
| `README.md` | Desktop mode section in the main README |
| `build.sh` | Orchestration: Postgres + WASM + cargo release build + optional backfill |
| `run.sh` | Orchestration: starts Postgres (docker), builds native binaries, runs recorder/server, Vite |
| `stop.sh`, `reset.sh` | Orchestration scripts (Postgres docker only) |
| `compose.desktop.yml` | Desktop mode docker compose (Postgres only, ports 5438/5439/5173) |
| `docs/desktop_mode_spec.md` | Full specification (source of truth) |
| `AGENTS.md` | Agent instructions for this fork |

## Operational Gotchas

- **`.env` sourcing**: Binaries read `DATABASE_URL`, `POSTGRES_*`, `TRADOOR_BIND/PORT` from the environment, not the file. Sourcing `.env` is required when running anything outside `run.sh`/`build.sh`.
- **Port conflict**: Postgres container owns `127.0.0.1:5438`. Don't run a local Postgres there; don't run a second stack against the same volume.
- **Stale compose stacks**: `compose.desktop.yml` pins the project name `tradoor-desktop`. A script from an older version leaves its own containers/volumes/networks (e.g. `tradoor-postgres`, `tradoor_tradoor_pgdata`, `tradoor_default`) behind, which still bind `127.0.0.1:5438` and make the next `docker compose up` fail with `Bind for 127.0.0.1:5438 failed: port is already allocated`. `./reset.sh` sweeps every `tradoor*` container/volume/network that is not the current project; `./stop.sh` only stops the current project, so it leaves them alone.
- **WASM rebuild**: Any change in `crates/wasm` (or its deps: core, render, codec) requires `./scripts/build-wasm.sh` — `web/src/wasm/pkg/` is gitignored, so a fresh clone has no WASM until it's built; `deno task dev` fails without it. CI order matters for the same reason.
- **Migration order**: `V1..V37` applied sequentially on binary start. Never edit an existing migration — write a new `V{n}__*.sql`; deleting rows the live server already applied will break startup.
- **Recorder + server**: Recorder must run before or alongside the server or tracked partitions go stale (missing candles). The server does not record candles; footprint history for non-recorded markets is recorded **in the browser** (IndexedDB, `web/src/lib/fp-*`), never on the server.
- **Server port**: Desktop mode convention is `TRADOOR_BIND=127.0.0.1:5439`; `run.sh` health-checks it at `/api/health`. Vite proxy reads `TRADOOR_API`, not `TRADOOR_BIND` — keep both consistent in `.env`. If the server won't start, check `/tmp/tradoor-server.log` and Postgres reachability on 5438.
- **Size budgets are hard**: `deno task size` fails CI on budget breach. Prefer moving code out of the worker bundle (lazy imports, `venue-pack.ts` pattern) over shrinking style.
- **The page talks to exchanges directly** (CORS-allowed); the server only relays when a network blocks them (`/api/relay/*`, allow-listed hosts). Don't add server-proxied market data.
- **Logs**: `run.sh` writes `/tmp/tradoor-{server,recorder,web}.log`; PIDs are printed at startup.
- **Native binaries**: `run.sh` builds `tradoor-server` and `tradoor-recorder` with `cargo build --release` each time it runs (incremental). `./build.sh` does a full clean build.
- **AccountStatus desktop field**: Client reads `desktop.enabled` from `/api/account` to show desktop mode status in Settings. Server sets this via `account.rs` status endpoint.

## CI / Deploy Notes

- CI (`.github/workflows/ci.yml`) on every push/PR: test → WASM → web install/check/test/build/size. Fork PRs run tests only (no secrets).
- Push to `main` builds the Docker image (all three binaries + web app), pushes `ghcr.io/<owner>/tradoor:<sha>`, SSHes to the server, pins `TRADOOR_IMAGE` in the server's `.env`, `docker compose up -d`, waits for `/api/health`. Rollback = set `TRADOOR_IMAGE` to an earlier tag.
- Repo variables: `SITE_URL` (canonical URL, sitemap, Telegram links), `CF_BEACON` (Cloudflare analytics); unset = none. Server secrets for deploy: `VPS_HOST/PORT/USER/SSH_KEY/KNOWN_HOSTS`.
- Production path: nginx serves the web app statically and proxies `/api` + `/data` to the server, which is published on loopback only (it trusts `X-Real-IP`).

> **Future-proofing note**: The architecture is designed to support Flatpak/AppImage packaging in the future (keystore abstraction, configurable bind, single binary, no browser deps). Not actively implemented.