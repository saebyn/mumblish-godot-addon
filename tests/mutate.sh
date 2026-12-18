#!/usr/bin/env bash
# Focused, single-change mutants in an isolated checkout. A compile error or
# timeout is not a kill: the failed assertion must identify the regression.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/mumblish-mutants.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cp -R project.godot export_presets.cfg addons tests demo "$work/"
godot --headless --path "$work" --import > "$work/import.log"
total=0
misses=0
mutate() {
    file="addons/mumblish/$1.gd"
    total=$((total+1))
    sed "$2" "$file" > "$work/$file"
    if cmp -s "$file" "$work/$file"; then
        echo "Mutation no longer applies: $1 $2"
        exit 1
    fi
    if [ "${4:-runtime}" = editor ]; then
        cmd=(bash "$work/tests/integration.sh")
    else
        cmd=(godot --headless --path "$work" --script res://tests/run.gd)
    fi
    if "${cmd[@]}" > "$work/result.log" 2>&1; then
        echo "SURVIVED $1: $2"
        misses=$((misses+1))
    elif grep -Fq "ERROR: $3" "$work/result.log"; then
        echo "Caught $1: $3"
    else
        tail -20 "$work/result.log"
        exit 1
    fi
    cp "$file" "$work/$file"
}
mutate runtime/renderer 's/>= 3.5/> 3.5/' 'register boundary'
mutate runtime/renderer 's/pos -= 20640/pos -= 20400/' 'sustained high cry'
mutate runtime/renderer 's/softened += 0.55/softened += 1.0/' 'held vowel: soften'
mutate runtime/renderer 's/0.30\*(1.0-rise)/0.0/' 'held vowel: swell'
mutate runtime/renderer 's/0.42\*fall/0.0/' 'held vowel: ease back'
mutate runtime/renderer 's/0.08 if e.join=="catch"/0.28 if e.join=="catch"/' 'sustained high cry'
mutate runtime/renderer 's/var contour := .*/var contour := 1.0/' 'line point'
mutate runtime/score 's/var duration := 0.026/var duration := 0.036/' 'Human phrasing'
mutate runtime/random 's/0x6D2B79F5/0x6D2B79F6/' '7910'
mutate runtime/bank 's/delivery_seed != null/delivery_seed != null and delivery_seed != 0/' 'delivery zero'
mutate runtime/player 's/finished.emit()/pass/' 'only replacement completes'
mutate runtime/player 's/_job.cancelled.post()/pass/' 'short replacement'
mutate runtime/profile 's/pace := floori(6/pace := floori(3/' 'profile 205'
mutate runtime/audition 's/0.093/0.103/' 'panic 4'
mutate runtime/reaction 's/1050,8/950,8/' 'sustained high cry'
mutate editor/synth 's/0.16 \/ sqrt/0.12 \/ sqrt/' '7910'
mutate editor/synth 's/strength = 1 +/strength = (1.25 if int(t*pitch)%2 else 0.75) +/' 'high ah: suppress'
mutate editor/synth 's/var brightness := .*/var brightness := 0.0/' 'high ee: keep'
mutate editor/synth 's/jaw +=/jaw = 0.0 */' '7910'
mutate editor/recipe 's/if not slot.locked:/if true:/' 'locked identity saved'
mutate editor/preview 's/slot.bases\[register\]/slot.bases[register]+1/' 'panic 4'
mutate editor/panel 's/_restore(_history,_future)/pass/' 'undo' editor
mutate editor/panel '0,/_progress_row.hide()/s/_progress_row.hide()/pass/' 'opening the tab' editor
mutate editor/panel 's/_progress_row.show()/pass/' 'show progress and cancel' editor
mutate editor/panel '/func _bake()/,$s/_progress_row.hide()/pass/' 'hide bake controls after cancellation' editor
mutate editor/baker 's/prev.seeds\[key\] != slot.seeds\[key\]/false/' 'one timbre' editor
mutate editor/baker 's/or old_synth or/or/' 'rebake old vowel sources' editor
echo "$total mutants, $misses survivors"
exit "$misses"
