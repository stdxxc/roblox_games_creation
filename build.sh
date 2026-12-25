#!/usr/bin/env bash
# Полная сборка: карта -> проверки (параллельно) -> файл плейса. Нужны lune и rojo в PATH.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build assets
lune run tools/build_map.luau
pids=()
for part in nav brain patrol; do lune run tests/run.luau "$part" & pids+=($!); done
lune run tests/server.luau & pids+=($!)
lune run tests/lang.luau & pids+=($!)
for p in "${pids[@]}"; do wait "$p"; done
rojo build -o build/LastGate.rbxlx
