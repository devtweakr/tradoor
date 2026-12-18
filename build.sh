#!/usr/bin/env bash
# @StartSection: build.sh
# @StartSection: Metadata
# File: build.sh
# Description: One-shot build script — starts Postgres, builds WASM engine, compiles Rust release binaries, optional quick backfill. Run once after fresh clone; then use run.sh for daily starts.
# Version: 1.0.0
# Project: tradoor
# Role: orchestrator — coordinates multi-step build pipeline
# Target: Linux / bash 5+ / Docker / cargo / deno
# Usage: ./build.sh [--short-backfill] [--force]
# Depends-On: .env.example, scripts/build-wasm.sh, compose.desktop.yml, Cargo.toml
# Notes: Requires .env with POSTGRES_PASSWORD. Sources .env.local if present. Idempotent for Postgres/WASM/cargo; backfill only runs with --short-backfill flag. --force stops running services and runs cargo clean before building.
# @EndSection: Metadata

set -euo pipefail

# Ensure we run from the repo root (fixes desktop launchers that don't set cwd)
cd "$(dirname "$(readlink -f "$0")")"

# --- sections ---------------------------------------------------------------
# @StartSection: config
SHORT_BACKFILL=false
FORCE_BUILD=false
for arg in "$@"; do
    case $arg in
        --short-backfill) SHORT_BACKFILL=true ;;
        --force) FORCE_BUILD=true ;;
        *) echo "Unknown option: $arg"; exit 1 ;;
    esac
done
# @EndSection: config

# @StartSection: force-stop
if [[ $FORCE_BUILD == true ]]; then
    echo -e "\e[1;33m[$(date +%H:%M:%S)]\e[0m --force: stopping any running services..."
    # Stop docker compose services (removes volumes for clean DB)
    docker compose -f compose.desktop.yml down -v 2>/dev/null || true
    # Kill any native processes on our ports (server, recorder, vite)
    for port in 5439 5173; do
        pid=$(lsof -ti:"$port" 2>/dev/null || true)
        if [[ -n $pid ]]; then
            kill -9 $pid 2>/dev/null || true
            echo "  Killed process on port $port (PID: $pid)"
        fi
    done
    # Kill by name pattern
    for pattern in "tradoor-server" "tradoor-recorder" "tradoor-backfill"; do
        pids=$(pgrep -f "$pattern" 2>/dev/null || true)
        if [[ -n $pids ]]; then
            kill -9 $pids 2>/dev/null || true
            echo "  Killed $pattern (PIDs: $pids)"
        fi
    done
    sleep 2
fi
# @EndSection: force-stop

# @StartSection: env
if [[ ! -f .env ]]; then
    echo "No .env found. Copy .env.example and set POSTGRES_PASSWORD."
    echo "Working directory: $(pwd)"
    exit 1
fi
# shellcheck disable=SC1091
set -a; source .env; set +a
if [[ -f .env.local ]]; then
    # shellcheck disable=SC1091
    set -a; source .env.local; set +a
fi
# @EndSection: env

# @StartSection: postgres
echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Starting Postgres..."
docker compose -f compose.desktop.yml up -d
# wait for pg - check health status first, then pg_isready
for i in {1..60}; do
    # Check docker health status
    HEALTH=$(docker compose -f compose.desktop.yml ps --format json postgres 2>/dev/null | jq -r '.Health // "unknown"' 2>/dev/null || echo "unknown")
    if [[ "$HEALTH" == "healthy" ]]; then
        echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Postgres ready on 127.0.0.1:5438 (health check)"
        break
    fi
    # Fallback to pg_isready
    if docker compose exec -T postgres pg_isready -U "${POSTGRES_USER:-tradoor}" -d "${POSTGRES_DB:-tradoor}" >/dev/null 2>&1; then
        echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Postgres ready on 127.0.0.1:5438 (pg_isready)"
        break
    fi
    sleep 1
    [[ $i -eq 60 ]] && { echo "Postgres did not start in time"; exit 1; }
done
# @EndSection: postgres

# @StartSection: wasm
if [[ $FORCE_BUILD == true ]]; then
    echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Building WASM engine (forced)..."
    ./scripts/build-wasm.sh
else
    echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Building WASM engine..."
    ./scripts/build-wasm.sh
fi
# @EndSection: wasm

# @StartSection: cargo
if [[ $FORCE_BUILD == true ]]; then
    echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Building Rust binaries (forced, clean)..."
    cargo clean
    cargo build --release
else
    echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Building Rust binaries..."
    cargo build --release
fi
# @EndSection: cargo

# @StartSection: backfill
if [[ $SHORT_BACKFILL == true ]]; then
    echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Quick backfill (BTCUSDT 30d)..."
    set -a; source .env; set +a
    ./target/release/tradoor-backfill binance-perp:BTCUSDT --from "$(date -d '30 days ago' +%F)" --track
fi
# @EndSection: backfill

echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m === Build complete ==="
echo "To run:"
echo "  ./run.sh"
echo "  # or components:"
echo "  ./target/release/tradoor-server"
echo "  ./target/release/tradoor-recorder"
echo "  cd web && deno task dev"
# @EndSection: build.sh