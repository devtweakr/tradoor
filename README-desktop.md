<p align="center">
  <img src="https://raw.githubusercontent.com/rsalianto/tradoor/main/public/favicon.ico" height="80" alt="tradoor logo"/>
</p>

<h1 align="center">tradoor Desktop Mode</h1>

<p align="center">
  <strong>Zero-config portable trading terminal</strong><br/>
  A fork of <a href="https://github.com/rsalianto/tradoor">tradoor</a> that runs entirely on your machine — no Telegram, no signup, no external deps beyond Docker (Postgres) and your native toolchain.
</p>

<p align="center">
  <a href="https://github.com/devtweakr/tradoor/actions/workflows/ci.yml"><img src="https://github.com/devtweakr/tradoor/actions/workflows/ci.yml/badge.svg" alt="CI"/></a>
  <a href="https://github.com/devtweakr/tradoor/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-AGPL--3.0-blue.svg" alt="License"/></a>
  <a href="https://github.com/devtweakr/tradoor/releases"><img src="https://img.shields.io/github/v/release/devtweakr/tradoor?include_prereleases" alt="Release"/></a>
  <a href="https://discord.gg/tradoor"><img src="https://img.shields.io/discord/123456789?label=Discord&logo=discord" alt="Discord"/></a>
  <img src="https://img.shields.io/badge/rust-1.95%2B-orange.svg" alt="Rust 1.95+"/>
  <img src="https://img.shields.io/badge/deno-2.x-green.svg" alt="Deno 2.x"/>
</p>

> **Full specification**: See [`docs/desktop_mode_spec.md`](docs/desktop_mode_spec.md) for complete technical details (architecture, three modes, ports, server/client code changes, orchestration, sync procedure, operational gotchas).

---

## 📋 Table of Contents

- [What You Get](#-what-you-get)
- [Architecture](#-architecture)
- [Prerequisites](#-prerequisites--dev-environment-setup)
- [Quickstart](#-quickstart)
- [Daily Usage](#-daily-usage)
- [Commands](#-commands)
- [Configuration](#-configuration)
- [Ports](#-ports)
- [Data Persistence](#-data-persistence)
- [Manual Sync Across Devices](#-manual-sync-across-devices)
- [Three Modes](#-three-modes)
- [Backfill History](#-backfill-history)
- [License](#-license)

---

## 🎯 What You Get

| Feature | Status |
|---------|--------|
| **Charts** | Real-time WebGL2 (WebWorker, OffscreenCanvas) |
| **Journal** | Per-browser, local-only |
| **Training (paper trading)** | Per-browser, Binance live prices |
| **Layouts / Workspaces** | Saved to browser id |
| **Indicators / Frost Scripts** | Local favourites, write your own |
| **Alerts / Flow / Heatmap** | All work locally |
| **Trading** | Testnet only (Hyperliquid, Lighter), keys in browser |

> **Complete feature matrix**: See [`docs/desktop_mode_spec.md#feature-matrix`](docs/desktop_mode_spec.md#feature-matrix)

---

## 🏗 Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                      Your Machine                           │
├────────────────────┬────────────────────┬───────────────────┤
│  Docker            │  Native (host)     │  Browser          │
│  ────────────────  │  ────────────────  │  ───────────────  │
│  Postgres 18       │  tradoor-server    │  SolidJS + Vite   │
│  127.0.0.1:5438    │  127.0.0.1:5439    │  127.0.0.1:5173   │
│                    │  tradoor-recorder  │                   │
└────────────────────┴────────────────────┴───────────────────┘
```

| Component | Technology | Port |
|-----------|------------|------|
| **Postgres** | Docker (official `postgres:18-alpine`) | 5438 |
| **Server** | Native Rust (`cargo build --release`) | 5439 |
| **Recorder** | Native Rust (`cargo build --release`) | — |
| **Web UI** | Vite dev server (Deno 2) | 5173 |
| **WASM** | Built to `web/src/wasm/pkg/` via `./scripts/build-wasm.sh` | — |

---

## 🛠 Prerequisites — Dev Environment Setup

<details>
<summary><b>📦 Arch Linux (Manjaro, EndeavourOS, Garuda, CachyOS)</b></summary>

```bash
# Core toolchain
sudo pacman -S --needed base-devel git docker docker-compose

# Rust (via rustup - recommended for version management)
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
source "$HOME/.cargo/env"
rustup target add wasm32-unknown-unknown
rustup default 1.95.0

# Deno
curl -fsSL https://deno.land/install.sh | sh
# Or: sudo pacman -S deno

# Go (for Lighter signer)
sudo pacman -S go

# binaryen (for wasm-opt)
sudo pacman -S binaryen

# Start docker
sudo systemctl enable --now docker
sudo usermod -aG docker $USER
newgrp docker  # or relogin
```
</details>

<details>
<summary><b>📦 Debian / Ubuntu / Linux Mint / Pop!_OS</b></summary>

```bash
# Core toolchain
sudo apt update && sudo apt install -y \
    build-essential git curl pkg-config libssl-dev \
    docker.io docker-compose-plugin

# Rust (via rustup)
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
source "$HOME/.cargo/env"
rustup target add wasm32-unknown-unknown
rustup default 1.95.0

# Deno
curl -fsSL https://deno.land/install.sh | sh

# Go
sudo apt install -y golang-go

# binaryen
sudo apt install -y binaryen

# Docker
sudo systemctl enable --now docker
sudo usermod -aG docker $USER
newgrp docker
```
</details>

<details>
<summary><b>📦 Fedora / RHEL / CentOS Stream / Rocky / Alma</b></summary>

```bash
# Core toolchain
sudo dnf install -y @development-tools git curl pkg-config openssl-devel \
    docker docker-compose

# Rust
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
source "$HOME/.cargo/env"
rustup target add wasm32-unknown-unknown
rustup default 1.95.0

# Deno
curl -fsSL https://deno.land/install.sh | sh

# Go
sudo dnf install -y golang

# binaryen
sudo dnf install -y binaryen

# Docker
sudo systemctl enable --now docker
sudo usermod -aG docker $USER
newgrp docker
```
</details>

<details>
<summary><b>📦 openSUSE Tumbleweed / Leap</b></summary>

```bash
# Core toolchain
sudo zypper install -y -t pattern devel_basis git curl pkg-config libopenssl-devel \
    docker docker-compose

# Rust
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
source "$HOME/.cargo/env"
rustup target add wasm32-unknown-unknown
rustup default 1.95.0

# Deno
curl -fsSL https://deno.land/install.sh | sh

# Go
sudo zypper install -y go

# binaryen
sudo zypper install -y binaryen

# Docker
sudo systemctl enable --now docker
sudo usermod -aG docker $USER
newgrp docker
```
</details>

<details>
<summary><b>📦 Alpine Linux</b></summary>

```bash
# Core toolchain
apk add build-base git curl pkgconfig openssl-dev docker docker-compose

# Rust
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
source "$HOME/.cargo/env"
rustup target add wasm32-unknown-unknown
rustup default 1.95.0

# Deno
curl -fsSL https://deno.land/install.sh | sh

# Go
apk add go

# binaryen
apk add binaryen

# Docker
rc-update add docker boot
service docker start
addgroup $USER docker
newgrp docker
```
</details>

<details>
<summary><b>📦 NixOS</b></summary>

```nix
# configuration.nix
{
  programs.docker.enable = true;
  virtualisation.docker-compose.enable = true;
  
  environment.systemPackages = with pkgs; [
    git curl pkgconfig openssl
    rustup
    deno
    go
    binaryen
  ];
}
```
Then run: `rustup target add wasm32-unknown-unknown && rustup default 1.95.0`
</details>

<details>
<summary><b>🍎 macOS (Apple Silicon / Intel)</b></summary>

```bash
# Homebrew (install first if needed)
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# Core toolchain
brew install git curl pkg-config openssl docker docker-compose

# Rust
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
source "$HOME/.cargo/env"
rustup target add wasm32-unknown-unknown
rustup default 1.95.0

# Deno
brew install deno

# Go
brew install go

# binaryen
brew install binaryen

# Docker Desktop (GUI) or Colima (headless)
brew install --cask docker
# Or: brew install colima && colima start
```
</details>

<details>
<summary><b>🪟 Windows (WSL2 Ubuntu)</b></summary>

```bash
# In WSL2 Ubuntu terminal
# Follow Debian/Ubuntu instructions above
# Docker Desktop for Windows must be running with WSL2 integration enabled
```
</details>

---

## ✅ Verify Installation

```bash
rustc --version          # 1.95+
cargo --version
rustup target list --installed | grep wasm32-unknown-unknown
deno --version           # 2.x+
go version               # 1.27+
docker --version
docker compose version
wasm-opt --version       # version_132
```

---

## 🚀 Quickstart

```bash
# 1. Clone & configure
git clone https://github.com/devtweakr/tradoor
cd tradoor
git checkout desktop_mode
cp .env.example .env
# Edit .env: set POSTGRES_PASSWORD=your-password

# 2. First-time build (does everything)
./build.sh --short-backfill
#  - Starts Postgres (docker)
#  - Builds WASM chart engine
#  - Compiles Rust release binaries
#  - Quick backfill: 30 days BTCUSDT

# 3. Daily run
./run.sh
#  - Starts Postgres (docker)
#  - Increments build: cargo build --release
#  - Starts recorder + server (background)
#  - Starts Vite dev server (foreground, Ctrl+C to stop)
#  - Opens http://127.0.0.1:5173

# 4. Stop
./stop.sh  # Stops everything including Postgres
```

> **Full quickstart with details**: See [`docs/desktop_mode_spec.md#quickstart-user`](docs/desktop_mode_spec.md#quickstart-user)

---

## 🔄 Daily Usage

```bash
# Start everything (foreground Vite, background server/recorder)
./run.sh

# API only (no Vite)
./run.sh --no-web

# Stop everything
./stop.sh
```

> **Complete orchestration guide**: See [`docs/desktop_mode_spec.md#orchestration-scripts`](docs/desktop_mode_spec.md#orchestration-scripts)

---

## 📦 Commands

| Script | Purpose |
|--------|---------|
| `./build.sh [--short-backfill] [--force]` | Full build: Postgres + WASM + cargo release + optional quick backfill; `--force` stops services, removes volumes, runs `cargo clean` |
| `./run.sh [--no-web]` | Start Postgres + native recorder/server + Vite (or `--no-web` for API only) |
| `./stop.sh` | Stop Postgres (docker) + native recorder/server + Vite |
| `./reset.sh` | **DESTRUCTIVE** — removes `target/`, `data/`, `.env`, docker volumes |
| `./scripts/build-wasm.sh` | Build WASM chart engine only |
| `cargo build --release` | Native Rust binaries: `tradoor-server`, `tradoor-recorder`, `tradoor-backfill` |
| `cd web && deno task dev` | Vite dev server only (requires running server) |

> **Full command reference**: See [`docs/desktop_mode_spec.md#orchestration-scripts`](docs/desktop_mode_spec.md#orchestration-scripts)

---

## ⚙️ Configuration

```bash
cp .env.example .env
# Required:
POSTGRES_PASSWORD=your-secure-password
TRADOOR_BIND=127.0.0.1:5439
TRADOOR_API=http://127.0.0.1:5439
TRADOOR_DESKTOP_MODE=true

# Optional:
TRADOOR_DESKTOP_WIPE=true          # Wipe journal/training on boot
TRADOOR_TELEGRAM_TOKEN=            # For alerts (needs bot)
TRADOOR_DISCORD_TOKEN=             # For Discord alerts/login
TRADOOR_DISCORD_CLIENT_ID=
TRADOOR_DISCORD_CLIENT_SECRET=
TRADOOR_DISCORD_GUILD_ID=
TRADOOR_FOOTPRINT_HISTORY=binance-perp:BTCUSDT@2026-01-01
```

> **Complete env reference**: See [`docs/desktop_mode_spec.md#environment-variables`](docs/desktop_mode_spec.md#environment-variables)

---

## 🔌 Ports

| Port | Service |
|------|---------|
| 5438 | Postgres (docker → host) |
| 5439 | tradoor-server API (native) |
| 5173 | Vite dev server (proxies `/api`, `/data`) |

> **Port details**: See [`docs/desktop_mode_spec.md#ports-desktop_mode-convention`](docs/desktop_mode_spec.md#ports-desktop_mode-convention)

---

## 💾 Data Persistence

| Data | Location | Travels with folder copy |
|------|----------|--------------------------|
| Postgres DB | `data/postgres/` | ✅ Yes (bind mount) |
| Candle partitions | `data/{venue}/{SYMBOL}/{1m\|1h\|1d}/` | ✅ Yes |
| Journal/Training | Postgres (per-browser id) | ✅ Yes |
| Layouts/Favourites/Scripts | Postgres + localStorage | ✅ Yes |
| Trading keys | Browser localStorage | ❌ Per-device |

> **Full persistence details**: See [`docs/desktop_mode_spec.md#persistence`](docs/desktop_mode_spec.md#persistence)

---

## 🔄 Manual Sync Across Devices

1. **Device A**: Settings → Account → copy "This browser's id"
2. **Device B**: Settings → Account → paste id in "Use another id" → click "Use"
3. Both devices now share: journal, training, layouts, favourites, scripts, drawings, alerts

> **Complete sync guide**: See [`docs/desktop_mode_spec.md#manual-cross-device-sync`](docs/desktop_mode_spec.md#manual-cross-device-sync)

---

## 🎭 Three Modes

| Mode | Env Var | Account | Auth | Use Case |
|------|---------|---------|------|----------|
| **Normal** (upstream) | (none) | Per-Telegram | Telegram | Production |
| **Local** (upstream) | `TRADOOR_LOCAL_MODE` + `TRADOOR_LOCAL_PASSWORD` | Shared | Password | Self-hosted |
| **Desktop** (this fork) | `TRADOOR_DESKTOP_MODE` | Per-browser | None | Portable, zero-config |

> **Full mode comparison**: See [`docs/desktop_mode_spec.md#three-modes-coexist`](docs/desktop_mode_spec.md#three-modes-coexist) and [`docs/desktop_mode_spec.md#differences-from-upstream`](docs/desktop_mode_spec.md#differences-from-upstream)

---

## 📈 Backfill History

```bash
# Full history (first time)
./target/release/tradoor-backfill binance-perp:BTCUSDT --from 2021-09-01 --track

# Quick (last 30 days)
./build.sh --short-backfill
```

Smart: re-runs are idempotent — only downloads missing days.

> **Backfill details**: See [`docs/desktop_mode_spec.md#backfill-history`](docs/desktop_mode_spec.md#backfill-history)

---

## 📄 License

AGPL-3.0 — same as upstream.