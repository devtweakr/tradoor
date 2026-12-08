# AGENTS.md — tradoor (desktop_mode fork)

*Compact instruction file for AI agents. Every line answers "Would an agent miss this without help?" — deeper detail lives in `docs/architecture.md` and `docs/format.md`.*

## What this repo is

A browser trading terminal: SolidJS UI, a Rust/WASM chart engine in a Web Worker (WebGL2 on OffscreenCanvas), and a Rust/Axum server with PostgreSQL 18 for metadata only — candles never enter it, they live in immutable columnar partition files under `data/`.

**This is a fork** of upstream `rsalianto/tradoor` (v0.10.11, AGPL-3.0). Every fork addition serves one purpose: **mobility** — copy the whole repo to any machine and simply run it (scripts, ports 5438/5439/5173 to dodge 8080/5432 collisions, single-container docker, DB travels in `data/postgres`). The fork's defining feature is `TRADOOR_DESKTOP_MODE=true` in `.env`: it bypasses Telegram sign-in and auto-provisions one local account per browser id (journal, training, layouts, scripts, favourites, alerts work without auth). Fork-only files: `AGENTS.md`, `build.sh`, `run.sh`, `stop.sh`, `reset.sh`, `docs/desktop_mode_spec.md` (desktop-mode spec). Everything else tracks upstream — keep changes upstream-compatible to stay mergeable.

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
                          ● d650a2d "feat(desktop_mode): desktop mode — zero-config portable trading terminal"
```

`desktop_mode` is a **regular branch** off `main` (not orphan). This makes sync trivial: `git rebase main` or `git merge main` works cleanly.

## Three Modes Coexist

| Mode | Env Var | Account Model | Auth | Use Case |
|------|---------|---------------|------|----------|
| **Normal** (upstream) | (none) | Per-Telegram-user | Telegram sign-in | Production, multi-user |
| **Local** (upstream) | `TRADOOR_LOCAL_MODE` + `TRADOOR_LOCAL_PASSWORD` | One shared (`local/local`) | Password | Self-hosted personal server |
| **Desktop** (fork) | `TRADOOR_DESKTOP_MODE` | Per-browser (`x-tradoor-owner`) | None (auto-provision) | Portable, zero-config, manual sync |

## Quickstart

| Step | Command |
|------|---------|
| 1. Copy env | `cp .env.example .env` (set `POSTGRES_PASSWORD`; `run.sh` defaults `TRADOOR_BIND`/`TRADOOR_API` to 5439) |
| 2. Start Postgres | `docker compose -f compose.desktop.yml up -d` (PostgreSQL 18 alpine, container `tradoor-postgres` on 127.0.0.1:5438) |
| 3. Build WASM | `./scripts/build-wasm.sh` |
| 4. Build binaries | `cargo build --release` (produces `tradoor-server`, `tradoor-recorder`, `tradoor-backfill` in `target/release/`) |
| 5. Backfill history | `./target/release/tradoor-backfill binance-perp:BTCUSDT --from 2021-09-01 --track` |
| 6. Run everything | `./build.sh` once, then `./run.sh [--no-web]` (Postgres docker + native recorder/server + Vite dev) |
| 7. Stop | `./stop.sh` — `./reset.sh` is DESTRUCTIVE (removes target/, data/, volumes) |
| 8. Open | `http://127.0.0.1:5173` (Vite proxies `/api` and `/data` to the server) |

## Toolchain pins (mismatches break the build)

| Tool | Version | Note |
|------|---------|------|
| Rust | `1.95` (edition 2024) | needs target `wasm32-unknown-unknown` |
| wasm-bindgen | `=0.2.128` **exact** | crate pin in `crates/wasm/Cargo.toml` must match `wasm-bindgen-cli`; mismatch breaks the JS glue |
| wasm-opt (binaryen) | CI uses `version_132` | optional locally; without it the size-budget check may fail |
| Deno | `2.x` (CI: 2.9.6) | runs the web app, installs node_modules |
| PostgreSQL | `18-alpine` | only dev dependency; port `127.0.0.1:5438` → 5432 |

## Ports (desktop_mode)

| Port | Service | Notes |
|------|---------|-------|
| `5438` | PostgreSQL | container maps 127.0.0.1:5438 → 5432; DB in repo `data/postgres` (bind mount, travels with folder copies) |
| `5439` | tradoor-server API | set via `TRADOOR_BIND` in `.env` (upstream default was 8080) |
| `5173` | Vite dev | proxies `/api` (ws:true) and `/data` to `TRADOOR_API` in env (vite.config.ts) |

## Build pipeline (CI order — each step depends on the previous)

1. `cargo test --workspace --exclude tradoor-wasm --locked` — Rust unit/integration tests (WASM crate is excluded: it builds via the script below)
2. `./scripts/build-wasm.sh` — chart engine into `web/src/wasm/pkg/` (runs `wasm-opt -Oz` when binaryen is present; prints size stats)
3. `cd web && deno install`
4. `deno task check` — `tsc --noEmit` type check (TypeScript 7)
5. `deno task test` — `deno test --quiet`, replays recorded exchange payloads through the stream hub
6. `deno task build` — Vite build (worker built as one file, code-splitting off for Safari)
7. `deno task size` — bundle budget: app JS < 59 kB, worker JS < 25 kB, WASM < 134 kB gzip (enforced in CI)

## Local build (desktop_mode)

```bash
./scripts/build-wasm.sh      # WASM engine
cargo build --release        # Native binaries: tradoor-server, tradoor-recorder, tradoor-backfill
./build.sh [--short-backfill] [--force] # Full build: postgres + WASM + cargo + optional backfill; --force = clean rebuild
```

## Monorepo layout

| Directory | Purpose |
|---|---|
| `crates/core` | Candles, timeframes, indicators & studies — no I/O, no deps; shared by server + WASM (one engine, so a chart number = a backtest number) |
| `crates/codec` | TDC1 partition format (`docs/format.md`); decoding has no extra deps; gzip feature via flate2 |
| `crates/venues` | Exchange URL lists & response parsers (Binance/Bybit/…) — pure shapes, no networking |
| `crates/render` | Chart as a pure model: scales, layout, interaction, TPO, footprint, triangle/text frames for any backend |
| `crates/wasm` | Browser worker engine — WebGL2, text, decoding, live-bar folding |
| `crates/store` | Partition files on disk + Postgres index + migrations refinery |
| `crates/ingest` | Fetch closed candles from archives/REST, roll up, persist (only backfill + recorder write partitions) |
| `bins/server` | `tradoor-server` — API, `/data`, optional built-in web app; modules per domain (`signals.rs`, `journal.rs`, `flow.rs`, `limits.rs`, `relay.rs`, …) |
| `bins/backfill` | `tradoor-backfill` — download history (`--from YYYY-MM-DD --track`) |
| `bins/recorder` | `tradoor-recorder` — keep tracked markets current |
| `web/` | SolidJS app (Deno 2 + Vite): `src/app` shell, `src/engine` worker/streams/history, `src/panels`, `src/workspace` (layout doc), `src/journal`, `src/training`, `src/lib` (api, alerts, catalog, recordings), `src/components` |
| `migrations/` | PostgreSQL schema `V1..V37` — applied auto by every binary on start |
| `data/` | Partition files (`{venue}/{SYMBOL}/{1m|1h|1d}/….tdc.gz` + manifest.json); gitignored |
| `deploy/` | `compose.yml` + nginx config + systemd units for production |
| `docs/` | `architecture.md` (how everything fits, server routes, DB tables), `format.md` (TDC1), `desktop_mode_spec.md` (desktop-mode spec) |

## Key conventions

- **Market identifiers**: `venue:SYMBOL`, e.g. `binance-perp:BTCUSDT`, `bybit-spot:ETHUSDT`, `index:TOTAL` (server-computed indices: TOTAL/TOTAL2/TOTAL3, dominances, VIX). Markets not backfilled chart from exchange REST instead of partitions.
- **Backfill/record venues**: partitions exist for a handful of venues (Binance/Bybit archives are the source of truth; minutes are stored, hours/days rolled up). Only closed periods are written — a file never changes once it exists, which is what lets browsers/CDNs cache it a year.
- **Env**: `cp .env.example .env`, then source before running binaries directly: `set -a; . ./.env; set +a`. Never read/commit `.env` — use `.env.example` as the template. Personal/local overrides go in `.env.local` (gitignored): `run.sh` sources it after `.env`, so they win. `TRADOOR_DESKTOP_MODE=true` is the fork's desktop-account mode.
- **Rust tests**: unit tests live in-module; `cargo test --workspace --exclude tradoor-wasm --locked`.
- **Web tests**: colocated `*.test.ts` (`engine/`, `lib/`, `journal/`, `training/`, `workspace/`); run under `deno task test`. Type check is `deno task check` — run it before declaring TS work done.
- **Sectioning**: shell scripts and plan docs use `@StartSection`/`@EndSection` anchors (see `run.sh`, `build.sh`); follow the code-structure skill when editing files with sections.
- **License**: AGPL-3.0 — do not add non-compatible deps.
- **Git**: conventional commits (`feat:`, `fix:`, `chore:`); never commit/push/PR unless asked.

## Syncing from Upstream (when upstream/main updates)

**Current branch structure:** `desktop_mode` = `main` + desktop-mode commits. This makes sync straightforward.

**Full procedure** (see `docs/desktop_mode_spec.md` for file reference table):

```bash
# 1. Update main to match upstream (clean mirror)
git checkout main
git fetch upstream
git reset --hard upstream/main

# 2. Rebase desktop_mode onto updated main
git checkout desktop_mode
git rebase main
# If conflicts: resolve, then `git rebase --continue`
# (Conflicts are rare since desktop_mode changes are isolated to specific files)

# 3. Verify tests pass
cargo test --workspace --exclude tradoor-wasm --locked
cd web && deno task check && deno task test

# 4. Run build to verify everything works
./build.sh

# 5. Push (force required after rebase) — ONLY AFTER USER APPROVAL
# git push --force-with-lease origin desktop_mode
```

**Conflict resolution guide:** Use `docs/desktop_mode_spec.md` "Key Files Defining Desktop Mode Changes" table to identify which files are fork-specific vs upstream. Upstream changes to those files need manual merge.

**Key files that define desktop_mode changes** (for reference during conflict resolution):

| File | Purpose |
|------|---------|
| `bins/server/src/desktop.rs` | Desktop mode middleware (new file) |
| `bins/server/src/main.rs` | CLI args: `TRADOOR_DESKTOP_MODE`, `TRADOOR_DESKTOP_WIPE` |
| `bins/server/src/api.rs` | `desktop_mode` in AppState; health returns `desktopMode`; middleware order |
| `bins/server/src/account.rs` | `status` endpoint auto-provisions account in desktop mode |
| `bins/server/src/training.rs` | Skip account check in desktop mode |
| `bins/server/src/journal.rs` | Skip account check in desktop mode |
| `bins/server/src/favourites.rs` | Allow desktop_mode in account() |
| `bins/server/src/scripts.rs` | Allow desktop_mode in account() |
| `bins/server/src/workspaces.rs` | Allow desktop_mode for layouts |
| `web/src/lib/desktop-mode.ts` | Client-side `useDesktopMode()` / `isDesktopMode()` signal |
| `web/src/lib/desktop-mode.test.ts` | Tests for desktop mode signal |
| `web/src/lib/api.ts` | Health response type includes `desktopMode` |
| `web/src/app/App.tsx` | Calls `useDesktopMode()` on mount |
| `web/src/components/Settings.tsx` | Hides Telegram section in desktop mode |
| `web/src/components/Account.tsx` | Shows browser id, hides Telegram sign-in in desktop mode |
| `web/src/components/LayoutsMenu.tsx` | Loads layouts in desktop mode (uses `isDesktopMode()`) |
| `web/src/components/TradePanel.tsx` | Allows trading in desktop mode |
| `web/src/components/Training.tsx` | Uses `isDesktopMode()` for immediate access |
| `web/src/components/Journal.tsx` | Uses `isDesktopMode()` for immediate access |
| `web/src/components/IndicatorPicker.tsx` | Shows Favourites in desktop mode |
| `web/src/components/PositionTicket.tsx` | Shows journal in desktop mode |
| `web/src/lib/favourites.ts` | Local-only favourites |
| `web/src/lib/formulas.ts` | Local-only scripts |
| `.env.example` | Adds `TRADOOR_DESKTOP_MODE`, `TRADOOR_DESKTOP_WIPE`; sets `TRADOOR_BIND=5439` |
| `scripts/build-wasm.sh` | Go optional for lighter signer |
| `build.sh` | Orchestration: `--force` stops services, removes volumes, runs `cargo clean`, full rebuild |
| `run.sh`, `stop.sh`, `reset.sh` | Orchestration scripts (all use `compose.desktop.yml`) |
| `compose.desktop.yml` | Desktop mode docker compose (ports 5438/5439/5173) |
| `docs/desktop_mode_spec.md` | Full specification (source of truth) |

**If rebase fails catastrophically** (unlikely with current structure), fallback:
```bash
git checkout --orphan desktop_mode_new main
# Re-apply changes from docs/desktop_mode_spec.md as guide
git add -A && git commit -m "feat(desktop_mode): desktop mode — zero-config portable trading terminal"
git branch -D desktop_mode
git branch -m desktop_mode_new desktop_mode
```

## Operational gotchas

- **`.env` sourcing**: binaries read `DATABASE_URL`, `POSTGRES_*`, `TRADOOR_BIND/PORT` from the environment, not the file. Sourcing `.env` is required when running anything outside `run.sh`/`build.sh`.
- **Port conflict**: Postgres container owns `127.0.0.1:5438`. Don't run a local Postgres there; don't run a second stack against the same volume.
- **WASM rebuild**: any change in `crates/wasm` (or its deps: core, render, codec) requires `./scripts/build-wasm.sh` — `web/src/wasm/pkg/` is gitignored, so a fresh clone has no WASM until it's built; `deno task dev` fails without it. CI order matters for the same reason.
- **Migration order**: `V1..V37` applied sequentially on binary start. Never edit an existing migration — write a new `V{n}__*.sql`; deleting rows the live server already applied will break startup.
- **Recorder + server**: recorder must run before or alongside the server or tracked partitions go stale (missing candles). The server does not record candles; footprint history for non-recorded markets is recorded **in the browser** (IndexedDB, `web/src/lib/fp-*`), never on the server.
- **Server port**: desktop_mode convention is `TRADOOR_BIND=127.0.0.1:5439`; `run.sh` health-checks it at `/api/health`. Vite proxy reads `TRADOOR_API`, not `TRADOOR_BIND` — keep both consistent in `.env`. If the server won't start, check `/tmp/tradoor-server.log` and Postgres reachability on 5438.
- **Size budgets are hard**: `deno task size` fails CI on budget breach. Prefer moving code out of the worker bundle (lazy imports, `venue-pack.ts` pattern) over shrinking style.
- **The page talks to exchanges directly** (CORS-allowed); the server only relays when a network blocks them (`/api/relay/*`, allow-listed hosts). Don't add server-proxied market data.
- **Logs**: `run.sh` writes `/tmp/tradoor-{server,recorder,web}.log`; PIDs are printed at startup.
- **Native binaries**: `run.sh` builds `tradoor-server` and `tradoor-recorder` with `cargo build --release` each time it runs (incremental). `./build.sh` does a full clean build.

## Useful scripts

| Script | What it does |
|---|---|
| `./scripts/build-wasm.sh` | Build WASM engine + JS glue into `web/src/wasm/pkg`, wasm-opt if present, size stats |
| `./build.sh [--short-backfill] [--force]` | Postgres + WASM + cargo release build + optional quick history load; `--force` = clean rebuild |
| `./run.sh [--no-web]` | Full stack from pre-built artifacts: Postgres + recorder + server (+ Vite dev) |
| `./stop.sh` | Stop background jobs |
| `./reset.sh` | DESTRUCTIVE reset (target/, data/ incl. the Postgres DB, .env, .env.local, docker state, web build outputs) |
| `scripts/export-signals.sh` | Export signal DB tables as CSV tar.gz on stdout (runs on the server) |
| `scripts/export-rsalianto-drawings.sh` | Export `trading.drawing` rows as JSONL for `import-drawings` (set `RSALIANTO_DATABASE_URL`) |
| `./target/release/tradoor-server signal-research out.jsonl` | Replay screener rules over ~500 days of bars, offline (no DB) |

## CI / deploy notes

- CI (`.github/workflows/ci.yml`) on every push/PR: test → WASM → web install/check/test/build/size. Fork PRs run tests only (no secrets).
- Push to `main` builds the Docker image (all three binaries + web app), pushes `ghcr.io/<owner>/tradoor:<sha>`, SSHes to the server, pins `TRADOOR_IMAGE` in the server's `.env`, `docker compose up -d`, waits for `/api/health`. Rollback = set `TRADOOR_IMAGE` to an earlier tag.
- Repo variables: `SITE_URL` (canonical URL, sitemap, Telegram links), `CF_BEACON` (Cloudflare analytics); unset = none. Server secrets for deploy: `VPS_HOST/PORT/USER/SSH_KEY/KNOWN_HOSTS`.
- Production path: nginx serves the web app statically and proxies `/api` + `/data` to the server, which is published on loopback only (it trusts `X-Real-IP`).

## Reactive Pattern (Critical)

**`useDesktopMode()` returns a boolean, not a signal.** In tracking scopes (`createResource`, `createEffect`, `createMemo`, `setInterval` callbacks), use `isDesktopMode()` which reads the signal reactively.

```tsx
// ❌ WRONG — captures initial false, never updates
const desktopMode = useDesktopMode();
const signedIn = () => session() !== null || desktopMode;

// ✅ CORRECT — reactive, re-evaluates when signal changes
import { isDesktopMode } from '../lib/desktop-mode';
const signedIn = () => session() !== null || isDesktopMode();
```

This applies to any use in `createResource`, `createEffect`, `createMemo` source functions, or callbacks that run later (intervals, timeouts, event handlers).

## Flatpak / AppImage Readiness (Documented Future Direction)

> **Note**: Flatpak and AppImage packaging are **not actively implemented** and will not be in the near term. This section exists so AI agents and contributors keep the architectural direction in mind during development — every change should preserve the path to native desktop packaging.

The desktop mode architecture is intentionally designed to enable future Flatpak and AppImage desktop app packaging:

| Current (Browser) | Native Target | Abstraction Needed |
|-------------------|---------------|-------------------|
| `localStorage` (favourites, formulas) | System keyring / encrypted config | `Keystore` trait |
| `IndexedDB` (trading keys) | SQLite / encrypted file / keyring | `KeyStore` trait |
| `WebWorker` (trade worker) | Native thread / spawned process | `Worker` trait |
| HTTP server on 5439 | Unix socket OR single port | `BindConfig` enum |
| Web assets served by Vite | Embedded in binary | `AssetSource` enum |
| Browser sandbox | None — direct syscalls | Capability-based |

**Key principles for maintainers:**
- **Keystore isolation**: `web/src/lib/keystore.ts` already isolates storage — swap `BrowserKeystore` for `DesktopKeystore` (keyring/SQLite) when packaging
- **Configurable bind**: `TRADOOR_BIND` already supports `host:port`; add `unix:///path` parsing for single-port/socket deployments
- **Single binary**: `cargo build --release` produces `tradoor-server`, `tradoor-recorder`; future `tradoor-desktop` embeds web assets
- **No browser deps**: Trading keys use IndexedDB + WebCrypto — replace with platform keyring without changing trade worker logic

See `plan/desktop_mode/08_platpak_readiness.md` (deferred) — implementation plan preserved in git history.