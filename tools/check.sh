#!/usr/bin/env bash
# One command for all automated checks: lint, format, import, smoke run, unit tests.
# Exit code is non-zero if any step fails. Used locally, in cloud sessions and in CI.
set -euo pipefail
# shellcheck source=tools/godot_env.sh
source "$(dirname "${BASH_SOURCE[0]}")/godot_env.sh"
cd "$REPO_ROOT"

GDLINT="gdlint"
GDFORMAT="gdformat"
if [ -x .venv/bin/gdlint ]; then
  GDLINT=".venv/bin/gdlint"
  GDFORMAT=".venv/bin/gdformat"
fi

# Our own GDScript files (third-party addons are excluded on purpose).
mapfile -t GD_FILES < <(find . -name '*.gd' \
  -not -path './addons/*' -not -path './.godot/*' -not -path './.venv/*' -not -path './build/*' \
  -not -path './.claude/*' | sort)

# Godot prints these markers for script and resource problems but may still exit 0.
ERROR_PATTERN='SCRIPT ERROR|Parse Error|Failed to load script|ERROR: '
# Known exit-time report caused by Dialogue Manager keeping a resource (KNOWN_ISSUES #2).
IGNORE_PATTERN='resources still in use at exit'
has_errors() { grep -E "$ERROR_PATTERN" "$1" | grep -vEq "$IGNORE_PATTERN"; }

# Time per step (the check is a cost on every push; the table at the end shows where it goes).
STEP_NAMES=()
STEP_SECONDS=()
STEP_NAME=""
STEP_T0=$SECONDS
end_step() {
  if [ -n "$STEP_NAME" ]; then
    STEP_NAMES+=("$STEP_NAME")
    STEP_SECONDS+=($((SECONDS - STEP_T0)))
  fi
}
step() {
  end_step
  STEP_NAME="$*"
  STEP_T0=$SECONDS
  echo; echo "== $*"
}
print_timings() {
  end_step
  STEP_NAME=""
  echo
  echo "== timings (seconds)"
  local i
  for i in "${!STEP_NAMES[@]}"; do
    printf '%6d  %s\n' "${STEP_SECONDS[$i]}" "${STEP_NAMES[$i]}"
  done
  printf '%6d  total\n' "$SECONDS"
}
trap print_timings EXIT

step "gdlint (${#GD_FILES[@]} files)"
"$GDLINT" "${GD_FILES[@]}"

step "gdformat --check"
"$GDFORMAT" --check "${GD_FILES[@]}"

step "adr index"
python3 tools/adr_index.py --check

# Nobody can listen in CI: the mix is measured (loudness per sound group, steps, soundscapes,
# sound classes over the bed). Needs numpy, a dev-only dependency (requirements-art.txt).
step "audio levels"
PYTHON="python3"
[ -x .venv/bin/python ] && PYTHON=".venv/bin/python"
if "$PYTHON" -c "import numpy" >/dev/null 2>&1; then
  "$PYTHON" tools/audio/check_levels.py
else
  echo "audio levels: SKIPPED, numpy is missing (.venv/bin/pip install -r requirements-art.txt)"
fi

step "map stamps"
# Every baked ground image is as new as its map (standard library only, ADR-052).
python3 tools/art/map_stamp.py
python3 -m unittest discover -s tools/art -p 'test_*.py' -q

step "writing lint"
# Vocabulary, numbers, status tags and the ID lock of the story text; `note:` lines are to be
# worked off, `error:` lines fail (standard library only, ADR-053).
python3 tools/writing/lint.py
python3 tools/writing/motifs.py
python3 -m unittest discover -s tools/writing -p 'test_*.py' -q

step "godot import"
# Warm-up import: on a fresh checkout Godot loads the project theme before the font
# is imported and logs spurious errors. Only the second, warm import must be clean.
tools/godot.sh --headless --import >/dev/null 2>&1 || true
import_log="$(mktemp)"
tools/godot.sh --headless --import >"$import_log" 2>&1 || { cat "$import_log"; exit 1; }
if has_errors "$import_log"; then
  grep -E "$ERROR_PATTERN" "$import_log" | grep -vE "$IGNORE_PATTERN"
  echo "check: import reported errors" >&2
  exit 1
fi
echo "import ok"

# Each start target runs a few hundred frames headless and must log its ready line.
# --profile=smoke keeps saves and settings of these runs away from real ones.
# (the scene list lives in core/scene_registry.gd, SMOKE)
for target in "" $(python3 tools/scene_keys.py smoke); do
  step "smoke: ${target:-main menu}"
  smoke_log="$(mktemp)"
  args=(--headless --quit-after 240 -- --profile=smoke)
  [ -n "$target" ] && args+=("--start=$target")
  tools/godot.sh "${args[@]}" >"$smoke_log" 2>&1 || { cat "$smoke_log"; exit 1; }
  if has_errors "$smoke_log"; then
    grep -E "$ERROR_PATTERN" "$smoke_log" | grep -vE "$IGNORE_PATTERN"
    echo "check: smoke run reported errors" >&2
    exit 1
  fi
  if [ -n "$target" ] && ! grep -q "scene ready" "$smoke_log"; then
    cat "$smoke_log"
    echo "check: scene '$target' did not report ready" >&2
    exit 1
  fi
  echo "smoke ok"
done

# Loading for real: the smoke runs above autosaved; --continue must load it and
# rebuild the saved scene (scene change, position, state).
step "smoke: continue (load newest save)"
smoke_log="$(mktemp)"
tools/godot.sh --headless --quit-after 240 -- --profile=smoke --continue >"$smoke_log" 2>&1 || { cat "$smoke_log"; exit 1; }
if has_errors "$smoke_log" || ! grep -q "SAVE: loaded" "$smoke_log" || ! grep -q "scene ready" "$smoke_log"; then
  cat "$smoke_log"
  echo "check: continue did not load a save" >&2
  exit 1
fi
echo "smoke ok"

# Performance test, short: all look scenes in a row, saving blocked, report written.
step "smoke: benchmark (quick)"
smoke_log="$(mktemp)"
tools/godot.sh --headless --quit-after 20000 -- --profile=smoke --benchmark=quick --quit-after-benchmark >"$smoke_log" 2>&1 || { cat "$smoke_log"; exit 1; }
if has_errors "$smoke_log" || ! grep -q "benchmark done" "$smoke_log"; then
  cat "$smoke_log"
  echo "check: benchmark did not finish" >&2
  exit 1
fi
echo "smoke ok"

# The whole vertical slice without a hand (autopilot, instant text, fixed frame rate): every
# beat in order up to the end. Starts on a fresh profile, so "Neues Spiel" asks nothing.
step "smoke: full slice (autopilot)"
case "$(uname -s)" in
  Darwin) user_root="$HOME/Library/Application Support/REAL" ;;
  MINGW* | MSYS* | CYGWIN*) user_root="${APPDATA:-$HOME/AppData/Roaming}/REAL" ;;
  *) user_root="${XDG_DATA_HOME:-$HOME/.local/share}/REAL" ;;
esac
rm -rf "$user_root/profiles/slice_check"
smoke_log="$(mktemp)"
tools/godot.sh --headless --fixed-fps 30 --quit-after 13800 -- --profile=slice_check --text=instant \
  --autopilot=res://tools/autopilot/slice_full.json >"$smoke_log" 2>&1 || { cat "$smoke_log"; exit 1; }
rm -rf "$user_root/profiles/slice_check"
if has_errors "$smoke_log" || ! grep -q "vertical slice finished" "$smoke_log"; then
  grep -E "beat|WARN|ERROR" "$smoke_log" | tail -40
  echo "check: the slice did not reach its end" >&2
  exit 1
fi
grep -o '"beat":"[a-z_]*"' "$smoke_log" | cut -d'"' -f4 | paste -sd' ' -
echo "smoke ok"

# The segments of Acts I to VI (docs/akt1/REGIONSBRIEFE.md ...): each plays its
# own script from its own scene on a fresh profile and has to reach its marks.
# "script:scene:frames:mark mark ..."; a mark is a beat (the log line "beat":"<id>") or, with a dot in
# it, a flag that was set ("flag":"<id>","value":true). A scene written "@<name>" starts from the frozen
# save tests/fixtures/saves/<name>.json instead (the profile gets it as its autosave, "--continue"):
# akt2_full begins where akt1_full ended, akt4_full where akt3_full ended. What is in that save never shows up as a mark.
segments=(
  "akt1_gasthaus:gasthaus:2400:inn_enter inn_fed inn_room inn_slept elysia.inn_book_signed"
  "akt1_markt:markt:2500:market_enter market_board market_bread market_board_done market_melody elysia.market_greeted"
  "akt1_spiegelhalle:spiegelhalle:1300:hall_enter hall_room_1 hall_room_2 hall_mirror perception elysia.hall_leaf_taken"
  "akt1_fest:markt:1100:feast_enter feast elysia.feast_invited elysia.feast_toast elysia.loops"
  "akt1_wiederholung:markt:900:feast irritation elysia.loops elysia.loops_1"
  "akt1_kind_spur_markt:markt:600:trail_hallway fragment.hallway"
  "akt1_kind_spur_gasthaus:gasthaus:600:trail_door fragment.closed_door"
  "akt1_kind_spur_spiegelhalle:spiegelhalle:600:trail_room fragment.empty_room"
  "akt1_anschluss:elysia:2800:stone elysia.stone_taken child child_melody rift_found elysia.rift_open elysia.rift_crossed valley_arrival"
  "akt2_ankunft:tal:1500:valley_arrival chapter.act1 arrival_echo"
  "akt2_nein:haus:4500:act2_nein act2_blick house.antreiber_refused house.antreiber_by_fire house.mira_visited house.prints_seen"
  "akt2_feuer:haus:2400:act2_safe act2_werte melody.house_hum value.freedom house.mira_left fragment.beam_herbs"
  "akt2_richter:tal:1800:act2_richter valley.fell_in valley.fell_twice"
  "akt2_abend:tal:2400:ending chapter.act2 chapter.slice value.calm"
  "akt2_bachlauf:bachlauf:4500:bachlauf_enter bachlauf_hook bachlauf_blick bachlauf_float bachlauf_weir bachlauf_freed bachlauf_back fragment.bank_table fragment.dry_bed valley.weight_taken valley.glass_taken valley.goat_prints_seen valley.view_back_seen"
  "akt3_aufbruch:@v2_akt2_end:3600:act3_morning valley.mira_gone waldweg_enter"
  "akt3_waldweg:waldweg:4500:waldweg_enter forest_rest waldweg_marks waldweg_tea forest.rested forest.fire_1 forest.fire_2 forest.cone_taken forest.antreiber_met forest.antreiber_sat fragment.hang_steps"
  "akt3_huette:waldweg:4200:forest_rest huette_enter huette_stay forest.rested forest.hut_tea forest.hut_met forest.hermit_invited forest.hut_stay_1 forest.hut_stay_2 forest.hut_stay_3 melody.hermit_flute forest.pipe_taken forest.pebble_taken fragment.clothesline"
  "akt3_flutlichtung:waldweg:3000:forest_rest flut_enter flut_mark flut_tea forest.rested forest.antreiber_ahead forest.flood_seen forest.flood_sat forest.antreiber_met forest.nest_taken forest.nest_placed forest.driftwood_taken fragment.stepping_stones"
  "akt3_nachtwald:nachtwald:1500:nachtwald_enter act3_waiting forest.waited forest.foxfire_taken"
  "akt3_heimkehr:@v2_akt2_end:2400:act3_home house.workbench house.guest_hermit chapter.act3"
  "akt3_full:@v2_akt2_end:9000:act3_morning waldweg_enter forest_rest waldweg_marks huette_enter huette_stay flut_enter flut_mark nachtwald_enter act3_waiting act3_home valley.mira_gone forest.rested forest.fire_1 forest.fire_2 forest.cone_taken forest.hut_tea forest.hut_met forest.hermit_invited forest.hut_stay_1 forest.hut_stay_2 forest.hut_stay_3 melody.hermit_flute forest.pipe_taken forest.pebble_taken fragment.clothesline fragment.hang_steps forest.flood_seen forest.night_way forest.nest_taken forest.nest_placed forest.driftwood_taken fragment.stepping_stones forest.waited forest.foxfire_taken house.workbench house.guest_hermit chapter.act3"
  "akt4_strasse:@v2_akt3_end:2400:strasse_enter strasse_view fragment.milestone city.bell_taken stadt_enter"
  "akt4_platz:@v2_akt3_end:6000:stadt_enter stadt_lio rathaus_enter rathaus_lost rathaus_day city.gef_met melody.lio_street fragment.fountain_rim city.day_wreath city.day_lectern city.day_table city.lost_glove city.lost_key city.lost_buttons city.lost_cup"
  "akt4_blumenladen:@v2_akt3_end:5000:blumenladen_enter blumenladen_duck blumenladen_letter city.orin_met city.duck_seen city.duck_passed city.feather_taken city.letter_told"
  "akt4_werkstatt:@v2_akt3_end:6000:werkstatt_enter werkstatt_board city.tess_met melody.tess_whistle city.asked_help city.board_done city.sat_with_tess"
  "akt4_liste:@v2_akt3_end:7000:list.opened list.closed list.sat list.kitchen_seen list.take_bouquet list.take_stage list.take_bread list.done_bouquet list.done_stage list.done_bread"
  "akt4_konzert:@v2_akt3_end:16000:stadt_abend city_concert city.concert_invited city.string_snapped melody.lio_concert city.string_taken fragment.stage_scratch city.poster_taken"
  "akt4_streit:@v2_akt3_end:18000:stadt_abend city_concert city.mira_gate stadt_richter city.richter_met stadt_tor city.mira_parted_boundary"
  "akt4_heimkehr:@v2_akt3_end:24000:stadt_tor strasse_dawn act4_home chapter.act4 house.shelves house.bread house.guest_tess"
  "akt4_full:@v2_akt3_end:16000:strasse_enter strasse_view fragment.milestone city.bell_taken stadt_enter stadt_lio rathaus_enter rathaus_lost rathaus_day blumenladen_enter blumenladen_duck blumenladen_letter werkstatt_enter werkstatt_board stadt_abend city_concert stadt_richter stadt_tor strasse_dawn act4_home city.gef_met melody.lio_street fragment.fountain_rim city.day_wreath city.day_lectern city.day_table city.lost_glove city.lost_key city.lost_buttons city.lost_cup city.orin_met city.duck_seen city.duck_passed city.feather_taken city.letter_told city.tess_met melody.tess_whistle city.asked_help city.board_done city.sat_with_tess list.opened list.closed list.sat list.kitchen_seen list.take_bouquet list.take_stage list.take_bread list.done_bouquet list.done_stage list.done_bread city.concert_invited city.string_snapped melody.lio_concert city.string_taken fragment.stage_scratch city.poster_taken city.mira_gate city.richter_met city.mira_parted_boundary chapter.act4 house.shelves house.bread house.guest_tess"
  "akt5_aufstieg:@v2_akt4_end:6000:pass_enter pass_view fragment.iron_ring mountain.slate_taken mountain.view_seen"
  "akt5_hochtal:@v2_akt4_end:9000:grat_enter grat_hand fragment.hand grat.stone_taken grat.stone_try_1 grat.stone_try_2 grat.stone_try_3 grat.thimble_taken grat.quartz_taken"
  "akt5_anlage:@v2_akt4_end:12000:grat_enter grat.gate_open maschine_enter plant.probe maschine_probe plant.probe_done fragment.worn_dial"
  "akt5_last:@v2_akt4_end:24000:maschine_load plant.load plant.wave_two plant.wave_three plant.wave_four maschine_overload plant.overload"
  "akt5_letgo:@v2_akt4_end:30000:maschine_overload plant.overload plant.defect melody.machine_count plant.letgo maschine_letgo plant.potato_taken"
  "akt5_verstecken:@v2_akt4_end:12000:grat_enter grat_ledge grat_cleft grat_hiding fragment.hiding grat.candle_taken"
  "akt5_kind:@v2_akt4_end:12000:grat_enter grat_child grat.child_gone house.garden_sprout"
  "akt5_urhaus:@v2_akt4_end:16000:grat_enter urhaus_enter urhaus_look urhaus_house grat.summit_read fragment.summit_book urhaus.chalk_taken fragment.first_house"
  "akt5_heimkehr:@v2_akt4_end:16000:grat_enter act5_home chapter.act5"
  "akt5_full:@v2_akt4_end:48000:pass_enter pass_view fragment.iron_ring mountain.slate_taken grat_enter grat_hand fragment.hand grat.stone_taken grat.stone_try_1 grat.stone_try_2 grat.stone_try_3 grat.thimble_taken grat.quartz_taken grat.gate_open maschine_enter plant.probe maschine_probe plant.probe_done fragment.worn_dial maschine_load plant.load plant.wave_two plant.wave_three plant.wave_four maschine_overload plant.overload plant.defect melody.machine_count plant.letgo maschine_letgo plant.potato_taken grat_ledge grat_cleft grat_hiding fragment.hiding grat.candle_taken grat_child grat.child_gone house.garden_sprout grat.summit_read fragment.summit_book urhaus_enter urhaus_look urhaus_house fragment.first_house urhaus.chalk_taken act5_home chapter.act5 house.guest_waechter"
  "akt6_leere:@v2_akt5_end:14000:act6_morning act6_mira valley.mira_left act6_quiet valley.rift_light"
  "akt6_spalt:@v2_akt5_end:24000:act6_morning act6_mira valley.mira_left act6_quiet valley.rift_light elysia.returned act6_return"
  "akt6_garten:@v2_akt5_end:14000:act6_morning valley.rift_light elysia.returned act6_return elysia.back_gift"
  "akt6_markt:@v2_akt5_end:20000:act6_morning valley.rift_light elysia.returned act6_return hall.richter_first hall_richter_first hall.richter_late hall_richter_late"
  "akt6_gasthaus:@v2_akt5_end:20000:act6_morning valley.rift_light elysia.returned act6_return act6_inn elysia.stay_1 elysia.stay_2 elysia.stay_3 inn_stay"
  "akt6_aufstehen:@v2_akt5_end:24000:act6_morning valley.rift_light elysia.returned act6_return act6_inn elysia.stay_1 elysia.stay_2 elysia.stay_3 inn_stay elysia.stood_up inn_stood"
  "akt6_ausgang:@v2_akt5_end:20000:act6_morning valley.rift_light elysia.returned act6_return elysia.left act6_exit"
  "akt6_heimkehr:@v2_akt5_end:30000:act6_morning valley.rift_light elysia.returned act6_return elysia.left act6_exit house.guest_host melody.elysia_home act6_home chapter.act6"
  "akt6_sammlung:@v2_akt5_end:20000:act6_morning valley.rift_light elysia.returned act6_return fragment.empty_camp fragment.still_shadow elysia.coin_taken elysia.pencil_taken fragment.table_rings"
  "akt6_tanz:@v2_akt5_end:20000:act6_morning valley.rift_light elysia.returned act6_return elysia.dance_asked elysia.danced"
  "akt6_plan:@v2_akt6_end:12000:house.plan_done"
  "akt6_full:@v2_akt5_end:30000:act6_morning act6_mira valley.mira_left act6_quiet valley.rift_light elysia.returned act6_return elysia.back_gift hall.richter_first hall_richter_first hall.richter_late hall_richter_late act6_inn elysia.stay_1 elysia.stay_2 elysia.stay_3 inn_stay elysia.stood_up inn_stood elysia.left act6_exit house.guest_host melody.elysia_home act6_home chapter.act6"
  "akt7_kueste:@v2_akt6_end:9000:act7_morning kueste_enter coast.sea_seen kueste_view"
  "akt7_mira:@v2_akt6_end:12000:act7_morning kueste_enter coast.mira_met kueste_mira"
  "akt7_sammlung:@v2_akt6_end:20000:act7_morning coast.shell_taken kueste_enter coast.mira_met fragment.keel_furrow coast.splinter_taken coast.float_taken coast.salt_taken coast.compass_taken coast.christened fragment.dark_lighthouse fragment.forgotten_net melody.mira_whistle"
  "akt7_meer:meer:9000:meer_enter sea_start sea_section_1"
  "akt7_heimkehr:@v2_akt6_end:20000:act7_morning act7_home chapter.act7 act7_credits"
  "akt7_full:@v2_akt6_end:60000:act7_morning kueste_enter coast.mira_met kueste_mira sea_section_1 sea_section_2 sea_section_3 sea_section_4 act7_home chapter.act7 act7_credits"
  "akt1_full:elysia:40000:elysia_start butterflies_caught inn_slept elysia.inn_stayed market_melody market_hall_open hall_mirror feast irritation trail_hallway trail_door trail_room stone child_melody rift_found valley_arrival elysia.feast_toast elysia.rift_crossed"
  "akt2_full:@v2_akt1_end:16000:arrival_echo first_no act2_richter crossed house_entered shed_path wood fire act2_safe act2_nein mira_visit act2_werte act2_blick evening bachlauf_enter bachlauf_hook bachlauf_blick bachlauf_float bachlauf_weir bachlauf_freed bachlauf_back ending valley.mira_met valley.fell_in valley.fell_twice valley.crossed valley.wood_needed valley.wood_taken valley.antreiber_rests house.fire_lit house.rested melody.house_hum house.antreiber_refused house.antreiber_by_fire house.mira_visited house.mira_left value.freedom fragment.beam_herbs house.prints_seen house.spoon_found house.shelf_filled house.shelf_stone house.cat_fed fragment.bank_table fragment.dry_bed valley.weight_taken valley.glass_taken valley.knot_seen valley.goat_prints_seen valley.view_back_seen valley.trap_freed valley.shell_seen valley.berries_eaten valley.flower_smelled valley.reflection_seen valley.goat_met valley.potato_taken valley.goat_traded valley.mountains_seen valley.ending chapter.act2 chapter.slice"
)
for segment in "${segments[@]}"; do
  IFS=: read -r name scene frames marks <<<"$segment"
  step "smoke: segment $name (autopilot)"
  rm -rf "$user_root/profiles/segment_check"
  smoke_log="$(mktemp)"
  start_args=("--start=$scene")
  if [[ "$scene" == @* ]]; then
    mkdir -p "$user_root/profiles/segment_check/saves"
    cp "tests/fixtures/saves/${scene#@}.json" "$user_root/profiles/segment_check/saves/autosave.json"
    start_args=(--continue)
  fi
  tools/godot.sh --headless --fixed-fps 30 --quit-after "$frames" -- --profile=segment_check --text=instant \
    "${start_args[@]}" --autopilot="res://tools/autopilot/$name.json" >"$smoke_log" 2>&1 || { cat "$smoke_log"; exit 1; }
  rm -rf "$user_root/profiles/segment_check"
  if has_errors "$smoke_log"; then
    grep -E "$ERROR_PATTERN" "$smoke_log" | grep -vE "$IGNORE_PATTERN"
    echo "check: segment $name reported errors" >&2
    exit 1
  fi
  for mark in $marks; do
    case "$mark" in
      *.*) pattern="\"flag\":\"$mark\",\"value\":true" ;;
      # the beat record itself ("beat":"x","minute":...), not the autopilot's line that waits for it
      *) pattern="\"beat\":\"$mark\",\"minute\"" ;;
    esac
    if ! grep -q "$pattern" "$smoke_log"; then
      grep -E "beat|WARN|ERROR|autopilot" "$smoke_log" | tail -30
      echo "check: segment $name never reached '$mark'" >&2
      exit 1
    fi
  done
  echo "segment ok: $marks"
done

step "unit tests (GUT)"
# Fixed frame rate: game time runs as fast as the machine can step it (a day of waits in the story
# tests takes seconds, not minutes). GUT_FIXED_FPS=0 runs in real time, e.g. to hunt a timing bug.
gut_fps="${GUT_FIXED_FPS:-60}"
gut_args=()
[ "$gut_fps" != "0" ] && gut_args+=(--fixed-fps "$gut_fps")
gut_xml="$(mktemp)"
gut_log="$(mktemp)"
tools/godot.sh --headless "${gut_args[@]}" -s addons/gut/gut_cmdln.gd -gjunit_xml_file="$gut_xml" -gexit 2>&1 | tee "$gut_log"
python3 tools/gut_times.py "$gut_xml" 5 || true
rm -f "$gut_xml"
# A coroutine that waits on a signal of the tree (get_tree().physics_frame) outlives its node when the
# scene goes: the engine logs "instance is gone" at the next frame. GUT fails only the test that runs at
# that moment, so a green run can hide it; the log is searched as well.
if grep -E "after await, but (class instance|script) is gone" "$gut_log"; then
  echo "check: a coroutine outlived its node (await on the tree's signals; see CLAUDE.md)" >&2
  exit 1
fi
# A test script that does not parse or does not extend GutTest is skipped with a warning, and the run
# stays green with fewer tests: the log is searched for that as well.
if grep -E "Ignoring script|Failed to load script \"res://tests" "$gut_log"; then
  echo "check: GUT did not load a test script (parse error or no 'extends GutTest')" >&2
  exit 1
fi
rm -f "$gut_log"

echo
echo "check: all green"
