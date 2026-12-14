#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
EVIDENCE=${RPG_EVIDENCE_DIR:-/tmp/tofu-rpg-v5-evidence}
mkdir -p "$EVIDENCE"
RUN=$(mktemp -d "$EVIDENCE/run-XXXXXX")
run() {
    name=$1; script=$2; marker=$3
    XDG_DATA_HOME="$RUN/userdata-$name" timeout 180 "${GODOT:-godot}" --headless --path . -s "$script" > "$RUN/$name.log" 2>&1
    if rg -n 'SCRIPT ERROR|^ERROR:|Parse Error|^FAIL ' "$RUN/$name.log"; then exit 1; fi
    rg -q "$marker" "$RUN/$name.log"
    printf 'PASS %s\n' "$name"
}
run original-rules tests/run_tests.gd 'RESULT: OK'
run original-smoke tests/smoke_game.gd 'SMOKE GAME OK'
run growth tests/test_rpg_growth.gd 'RPG GROWTH OK'
run skills tests/test_rpg_skills.gd 'RPG SKILLS OK'
run runtime tests/test_rpg_runtime.gd 'RPG RUNTIME OK'
run continuous-model tests/test_continuous.gd 'CONTINUOUS MODEL OK'
run continuous-store tests/test_continuous_store.gd 'CONTINUOUS STORE OK'
run continuous-growth tests/test_rpg_campaign.gd 'RPG CAMPAIGN OK'
run scenery tests/test_scenery.gd 'RPG SCENERY OK'
run mimic-model tests/test_mimic.gd 'RPG MIMIC OK'
run mimic-ui tests/smoke_mimic.gd 'RPG MIMIC UI OK'
printf 'RPG V5 HEADLESS SUITE OK logs=%s\n' "$RUN"
