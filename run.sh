#!/usr/bin/env bash
# @StartSection: run.sh
# @StartSection: Metadata
# File: run.sh
# Description: Daily run script — starts Postgres (docker), builds and runs recorder/server natively, optionally Vite dev server. Recorder and server run in background; web runs in foreground (Ctrl+C stops web only). Use ./stop.sh to stop all.
# Version: 1.0.0
# Project: tradoor
# Role: orchestrator — coordinates full stack runtime
# Target: Linux / bash 5+ / Docker / cargo / deno
# Usage: ./run.sh [--no-web]
# Depends-On: .env, cargo, deno, docker compose
# Notes: Requires .env (run ./build.sh first for initial build). Sources .env.local if present. Postgres stays in docker. Logs: /tmp/tradoor-{recorder,server,web}.log
# @EndSection: Metadata

set -euo pipefail

# Ensure we run from the repo root (fixes desktop launchers that don't set cwd)
cd "$(dirname "$(readlink -f "$0")")"

# @StartSection: config
NO_WEB=false
for arg in "$@"; do
    case $arg in
        --no-web) NO_WEB=true ;;
        *) echo "Unknown option: $arg"; exit 1 ;;
    esac
done
# @EndSection: config

# @StartSection: env
if [[ ! -f .env ]]; then
    echo "No .env found. Run ./build.sh first."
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
echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Checking Postgres..."
# Check if desktop-mode postgres is already running and healthy
if docker compose -f compose.desktop.yml ps postgres 2>/dev/null | grep -qi "(healthy)"; then
    echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Postgres already running and healthy on 127.0.0.1:5438"
else
    echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Starting Postgres..."
    docker compose -f compose.desktop.yml up -d
    # Wait for docker compose health check to pass
    for i in {1..60}; do
        if docker compose -f compose.desktop.yml ps postgres 2>/dev/null | grep -qi "(healthy)"; then
            echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Postgres ready on 127.0.0.1:5438"
            break
        fi
        sleep 1
        [[ $i -eq 60 ]] && { echo "Postgres did not become healthy in time"; exit 1; }
    done
fi
# @EndSection: postgres

# @StartSection: cargo
echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Building Rust binaries (recorder, server)..."
cargo build --release
# @EndSection: cargo

# @StartSection: recorder
# Check if recorder is already running
if pgrep -f "tradoor-recorder" >/dev/null 2>&1; then
    echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Recorder already running"
else
    echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Starting recorder..."
    set -a; source .env; set +a
    nohup ./target/release/tradoor-recorder >/tmp/tradoor-recorder.log 2>&1 &
    RECORDER_PID=$!
    echo "Recorder PID: $RECORDER_PID (log: /tmp/tradoor-recorder.log)"
fi
# @EndSection: recorder

# @StartSection: server
# Check if server is already healthy
if curl -sf "http://127.0.0.1:5439/api/health" >/dev/null 2>&1; then
    echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Server already healthy on 127.0.0.1:5439"
else
    echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Starting server..."
    nohup ./target/release/tradoor-server >/tmp/tradoor-server.log 2>&1 &
    SERVER_PID=$!
    echo "Server PID: $SERVER_PID (log: /tmp/tradoor-server.log)"

    # health check
    for i in {1..30}; do
        if curl -sf "http://127.0.0.1:5439/api/health" >/dev/null 2>&1; then
            echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Server healthy on 127.0.0.1:5439"
            break
        fi
        sleep 1
        [[ $i -eq 30 ]] && { echo "Server did not become healthy"; cat /tmp/tradoor-server.log; exit 1; }
    done
fi
# @EndSection: server

# @StartSection: web
if [[ $NO_WEB == false ]]; then
    echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Starting Vite dev server (foreground — Ctrl+C to stop)..."
    # Ensure TRADOOR_API is set for Vite proxy (vite.config.ts reads this)
    export TRADOOR_API="${TRADOOR_API:-http://127.0.0.1:5439}"
    cd web
    echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Open http://127.0.0.1:5173"
    deno task dev  # runs in foreground; Ctrl+C here stops web only
    cd ..
else
    echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Skipping web (--no-web). API at http://127.0.0.1:5439"
    echo "Recorder & server still running in background. Stop with: ./stop.sh"
fi
# @EndSection: web

echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Web stopped. Recorder & server still running."
echo "Stop everything with: ./stop.sh"
# @EndSection: run.sh