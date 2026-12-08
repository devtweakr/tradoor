#!/usr/bin/env bash
# @StartSection: reset.sh
# @StartSection: Metadata
# File: reset.sh
# Description: DESTRUCTIVE reset script — removes all build artifacts, data partitions, postgres database, .env config, docker volumes, and web build outputs. Requires explicit 'yes' confirmation.
# Version: 1.0.0
# Role: orchestrator
# Target: Linux / bash
# Usage: ./reset.sh
# Depends-On: stop.sh, docker compose, .env.example
# @EndSection: Metadata

# @StartSection: Configuration
set -euo pipefail
# @EndSection: Configuration

# @StartSection: Main Execution
echo -e "\e[1;31m[$(date +%H:%M:%S)]\e[0m \e[1;31mDESTRUCTIVE RESET\e[0m"
echo "This will remove:"
echo "  target/              (all Rust build artifacts)"
echo "  data/                (partitions, postgres DB)"
echo "  .env                 (your configuration)"
echo "  .env.local           (local overrides)"
echo "  docker volumes       (postgres data)"
echo "  web/node_modules     (Deno/Node deps)"
echo "  web/dist             (Vite production build)"
echo "  web/src/wasm/pkg     (WASM glue)"
echo "  web/src/wasm/*       (all WASM crate outputs)"
echo "  *.log                (log files)"
echo ""
read -rp "Type 'yes' to continue: " confirm
[[ $confirm == "yes" ]] || { echo "Aborted."; exit 1; }

echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Stopping everything..."
./stop.sh 2>/dev/null || true

echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Removing target/..."
rm -rf target/

echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Removing data/..."
rm -rf data/

echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Removing .env..."
rm -f .env

echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Removing .env.local..."
rm -f .env.local

echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Removing web build outputs..."
rm -rf web/node_modules
rm -rf web/dist
rm -rf web/src/wasm/pkg
rm -rf web/src/wasm/footprint
rm -rf web/src/wasm/frost-script
rm -rf web/src/wasm/heatmap
rm -rf web/src/wasm/rules
rm -rf web/src/wasm/trade
rm -rf web/src/wasm/lighter

echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Removing log files..."
rm -f *.log

echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m Removing docker volumes..."
docker compose -f compose.desktop.yml down -v 2>/dev/null || true
docker volume rm tradoor_postgres_data 2>/dev/null || true

echo -e "\e[1;32m[$(date +%H:%M:%S)]\e[0m === Reset complete ==="
echo "Next steps:"
echo "  cp .env.example .env"
echo "  # edit .env (set POSTGRES_PASSWORD)"
echo "  ./build.sh"
# @EndSection: Main Execution
# @EndSection: reset.sh