#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
GODOT=${GODOT:-godot}
EVIDENCE=${RPG_EVIDENCE_DIR:-/tmp/tofu-rpg-v3-evidence}
mkdir -p "$EVIDENCE"
RUN=$(mktemp -d "$EVIDENCE/run-XXXXXX")
export RPG_EVIDENCE_DIR="$RUN"
run() {
    name=$1; user=$2; script=$3; marker=$4; shift 4
    if ! XDG_DATA_HOME="$RUN/userdata/$user" timeout 240 "$GODOT" --headless --path . -s "$script" "$@" > "$RUN/$name.log" 2>&1; then
        printf 'FAIL %s log=%s\n' "$name" "$RUN/$name.log"; exit 1
    fi
    if rg -n 'SCRIPT ERROR|^ERROR:|Parse Error|^FAIL ' "$RUN/$name.log"; then exit 1; fi
    rg -q "$marker" "$RUN/$name.log"
    printf 'PASS %s\n' "$name"
}
run original-rules original tests/run_tests.gd 'RESULT: OK'
run original-smoke original-smoke tests/smoke_game.gd 'SMOKE GAME OK'
run growth growth tests/test_rpg_growth.gd 'RPG GROWTH OK'
run skills skills tests/test_rpg_skills.gd 'RPG SKILLS OK'
run runtime runtime tests/test_rpg_runtime.gd 'RPG RUNTIME OK'
run continuous-model model tests/test_continuous.gd 'CONTINUOUS MODEL OK'
run continuous-store store tests/test_continuous_store.gd 'CONTINUOUS STORE OK'
run continuous-growth growth-route tests/test_rpg_campaign.gd 'RPG CAMPAIGN OK'
for phase in initial restart reload victory afterwin; do
    run "ui-$phase" ui-restart tests/smoke_continuous.gd "CONTINUOUS UI $phase OK" -- "--phase=$phase"
done
for phase in mouse_layout touch_layout; do
    run "ui-$phase" "$phase" tests/smoke_continuous.gd "CONTINUOUS UI $phase OK" -- "--phase=$phase"
done
if [ "${RPG_RENDER:-0}" = 1 ]; then
    for phase in initial mouse_layout touch_layout; do
        if ! XDG_DATA_HOME="$RUN/userdata/render-$phase" timeout 120 xvfb-run -a "$GODOT" --path . --rendering-method gl_compatibility --rendering-driver opengl3 -s tests/smoke_continuous.gd -- "--phase=$phase" > "$RUN/render-$phase.log" 2>&1; then
            printf 'FAIL render-%s log=%s\n' "$phase" "$RUN/render-$phase.log"; exit 1
        fi
        if rg -n 'SCRIPT ERROR|^ERROR:|Parse Error|^FAIL ' "$RUN/render-$phase.log"; then exit 1; fi
        rg -q "CONTINUOUS UI $phase OK" "$RUN/render-$phase.log"
        printf 'PASS render-%s\n' "$phase"
    done
fi
printf 'RPG V3 SUITE OK logs=%s\n' "$RUN"
