#!/usr/bin/env bash
# Полная сборка: карта -> проверки (параллельно) -> файл плейса. Нужны lune, rojo и python3 в PATH.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build assets
lune run tools/build_map.luau
pids=()
for part in nav brain life1 life2 life3 life4 life5 patrol corners1 corners2 corners3; do lune run tests/run.luau "$part" & pids+=($!); done
lune run tests/server.luau & pids+=($!)
lune run tests/rig.luau & pids+=($!)
lune run tests/pull.luau & pids+=($!)
lune run tests/hideout.luau & pids+=($!)
lune run tests/load.luau & pids+=($!)
( rojo build -o build/raw.rbxlx
python3 -B tools/zfight.py build/raw.rbxlx --fix build/LastGate.rbxlx # грани в одной плоскости мерцают
rm build/raw.rbxlx
lune run tests/reach.luau build/LastGate.rbxlx
lune run tests/decor.luau build/LastGate.rbxlx ) & pids+=($!)
lune run tests/lang.luau & pids+=($!)
lune run tests/hub.luau & pids+=($!)
lune run tests/ui.luau & pids+=($!)
lune run tests/music.luau & pids+=($!)
lune run tests/soundkit.luau & pids+=($!)
rojo build sound-kit/plugin.project.json -o build/SoundKit.rbxmx # панель для Studio
if command -v ffmpeg >/dev/null; then python3 -B tests/loud.py & pids+=($!); fi
for p in "${pids[@]}"; do wait "$p"; done
