#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
sh tests/run_rpg_v3.sh
EVIDENCE=${RPG_EVIDENCE_DIR:-/tmp/tofu-rpg-v4-evidence}
RUN=$(mktemp -d "$EVIDENCE/scenery-XXXXXX")
XDG_DATA_HOME="$RUN/userdata" timeout 120 "${GODOT:-godot}" --headless --path . -s tests/test_scenery.gd > "$RUN/scenery.log" 2>&1
if rg -n 'SCRIPT ERROR|^ERROR:|Parse Error|^FAIL ' "$RUN/scenery.log"; then exit 1; fi
rg -q 'RPG SCENERY OK' "$RUN/scenery.log"
printf 'PASS scenery\nRPG V4 SUITE OK scene_logs=%s\n' "$RUN"
