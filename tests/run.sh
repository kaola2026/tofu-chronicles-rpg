#!/bin/sh
# 跑规则测试并扫描脚本错误
# tests/run_tests_relic_map.gd 与 tests/run_tests_relic_tempo.gd 与 tests/run_tests_relic_shop.gd 与 tests/run_tests_dent_tell.gd 与 tests/run_tests_part_cripple.gd 由 tests/run_tests.gd 加载
cd "$(dirname "$0")/.." && OUT=$(timeout 180 ${GODOT:-godot} --headless --path . -s tests/run_tests.gd 2>&1); CODE=$?
echo "$OUT"
echo "$OUT" | grep -qE "SCRIPT ERROR|^ERROR:|Parse Error" && { echo "!! errors in output"; exit 1; }
[ $CODE -ne 0 ] && exit $CODE
# UI 冒烟(一局模式)
SM=$(timeout 120 ${GODOT:-godot} --headless --path . -s tests/smoke_game.gd 2>&1)
echo "$SM" | tail -1
echo "$SM" | grep -qE "SCRIPT ERROR|^ERROR:|Parse Error" && { echo "$SM" | grep -A3 ERROR | head -20; echo "!! smoke errors"; exit 1; }
echo "$SM" | grep -q "SMOKE GAME OK" || exit 1
echo "$SM" | grep -q "SMOKE MAP OVERLAY battle OK" && echo "$SM" | grep -q "SMOKE MAP OVERLAY shop OK" || { echo "!! map overlay smoke missing"; exit 1; }
exit 0
