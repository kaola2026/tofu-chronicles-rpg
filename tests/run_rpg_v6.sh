#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
EVIDENCE=${RPG_EVIDENCE_DIR:-/tmp/tofu-rpg-v6-evidence}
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
run zones-model tests/test_zones.gd 'RPG ZONES OK'
run zones-ui tests/smoke_zones.gd 'RPG ZONES UI OK'
run env-skills-ui tests/smoke_env_skills.gd 'RPG ENV SKILLS UI OK'
run env-cast-ui tests/smoke_env_cast.gd 'RPG ENV CAST UI OK'
run playstyles tests/test_rpg_playstyles.gd 'RPG PLAYSTYLES OK'
run chapters tests/test_rpg_chapters.gd 'RPG CHAPTERS OK'
run controls tests/test_rpg_controls.gd 'RPG CONTROLS OK'
run controls-ui tests/smoke_rpg_controls.gd 'RPG CONTROLS UI OK'
run tree tests/test_rpg_tree.gd 'RPG TREE OK'
run climate tests/test_rpg_climate.gd 'RPG CLIMATE OK'
run bodysoak tests/test_rpg_bodysoak.gd 'RPG BODYSOAK OK'
run fieldhold tests/test_rpg_fieldhold.gd 'RPG FIELDHOLD OK'
run climatebreak tests/test_rpg_climatebreak.gd 'RPG CLIMATEBREAK OK'
run opentele tests/test_rpg_opentele.gd 'RPG OPENTELE OK'
run expose tests/test_rpg_expose.gd 'RPG EXPOSE OK'
run armordrill tests/test_rpg_armordrill.gd 'RPG ARMORDRILL OK'
run prologueopen tests/test_rpg_prologueopen.gd 'RPG PROLOGUEOPEN OK'
run openact tests/test_rpg_openact.gd 'RPG OPENACT OK'
run menddivert tests/test_rpg_menddivert.gd 'RPG MEND DIVERT OK'
run chapter1loop tests/test_rpg_chapter1loop.gd 'RPG CHAPTER1LOOP OK'
run droploot tests/test_rpg_droploot.gd 'RPG DROPLOOT OK'
run etchloot tests/test_rpg_etchloot.gd 'RPG ETCHLOOT OK'
run cripptell tests/test_rpg_cripptell.gd 'RPG CRIPPTELL OK'
run chapter2loop tests/test_rpg_chapter2loop.gd 'RPG CHAPTER2LOOP OK'
run riftloop tests/test_rpg_riftloop.gd 'RPG RIFTLOOP OK'
run lessonloop tests/test_rpg_lessonloop.gd 'RPG LESSONLOOP OK'
run robecover tests/test_rpg_robecover.gd 'RPG ROBECOVER OK'
run inspecttell tests/test_rpg_inspecttell.gd 'RPG INSPECTTELL OK'
run tellonce tests/test_rpg_tellonce.gd 'RPG TELLONCE OK'
run aimtell tests/test_rpg_aimtell.gd 'RPG AIMTELL OK'
run riftloot tests/test_rpg_riftloot.gd 'RPG RIFTLOOT OK'
printf 'RPG V6 HEADLESS SUITE OK logs=%s\n' "$RUN"
