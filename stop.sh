#!/usr/bin/env bash
# @StartSection: stop.sh
# @StartSection: Metadata
# File: stop.sh
# Description: Stops all background jobs started by run.sh — web server, API server, recorder, and docker compose postgres. Uses port-based and process-name-based killing for robustness.
# Version: 1.0.0
# Role: orchestrator
# Target: Linux / bash
# Usage: ./stop.sh
# Depends-On: docker compose
# @EndSection: Metadata

# @StartSection: Configuration
set -euo pipefail

# Ensure we run from the repo root (fixes desktop launchers that don't set cwd)
cd "$(dirname "$(readlink -f "$0")")"
# @EndSection: Configuration

# @StartSection: Main Execution
echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Stopping background jobs..."

# Kill processes by port (primary method)
for port in 5173 5439; do
    pid=$(lsof -ti tcp:"$port" 2>/dev/null || true)
    if [[ -n $pid ]]; then
        kill "$pid" 2>/dev/null && echo "  Stopped process on port $port (PID $pid)" || true
    fi
done

# Kill by process name (fallback for processes on different ports)
for pattern in "tradoor-server" "tradoor-recorder" "vite.*tradoor" "deno.*vite.*tradoor"; do
    pids=$(pgrep -f "$pattern" 2>/dev/null || true)
    if [[ -n $pids ]]; then
        echo "$pids" | xargs kill 2>/dev/null && echo "  Stopped $pattern" || true
    fi
done

# Stop docker compose postgres (new: postgres only; old: had server/recorder too)
docker compose -f compose.desktop.yml down 2>/dev/null || true
# Also stop any old docker project that had server/recorder (from previous architecture)
docker compose -f compose.desktop.yml down --remove-orphans 2>/dev/null || true
docker compose down 2>/dev/null || true

echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Done."
# @EndSection: Main Execution
# @EndSection: stop.sh