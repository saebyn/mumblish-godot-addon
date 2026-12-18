# Mumblish

Wordless character voices for Godot 4.7. The editor synthesizes and bakes a
cast. At runtime the two player nodes perform new lines and reactions using
those samples. Both paths run offline in GDScript.

## Hear the example

Import `project.godot`, then press **F5**. Select a voice, enter a line and
press Enter. Move the speaker while it talks, try a reaction, or interrupt
it with **Panic × 6**. The group button replays a fixed mono audition.

```sh
godot --headless --path . --import
godot --path .
```

`demo/` includes the editable `recipe.tres`, the baked `cast.tres`, and
96 WAVs with import settings. The project runs with the plugin disabled.

## Install and bake

1. Copy `addons/mumblish/` into your project's `addons/`. Keep the `.uid`
   files. Enable **Mumblish** in **Project Settings → Plugins**. Select the
   new **Mumblish** main screen.
2. **New** starts with 16 voices. Set a bank seed and use **Regenerate
   unlocked**. For a quick first bake set **Voices** to 2 and click **Resize**.
   The seed affects new candidates, not voices already on screen.
3. Select a slot, edit its timbre or delivery, and try **Play**, **Vowel**
   and **React**. **Replay** repeats the last plan. **New Take** advances
   the performance seed. Lock favorites before regenerating. Shrinking
   removes unlocked slots from the end; it cannot remove a locked slot.
4. **Save** the recipe, e.g. `res://voices/recipe.tres`. Choose a separate
   destination such as `res://voices/cast.tres` and click **Bake**.
   After success, save the recipe again to remember the bake destination
   and change baseline. **Save As** starts a separate bank with a fresh ID.
5. Add a `MumblishPlayer` or `MumblishPlayer3D` node. Assign the baked
   **cast.tres** to **Bank** in the Inspector. Use a slot ID, not its label,
   in the host script.

```gdscript
extends Node3D

@onready var voice: MumblishPlayer = $MumblishPlayer
@onready var speaker: MumblishPlayer3D = $MumblishPlayer3D
var profile: MumblishVoiceProfile

func _ready() -> void:
    # Assign the same bank to both nodes.
    profile = voice.bank.create_profile(&"slot-01", 205)
    if not profile:
        push_error(voice.bank.last_error)
        return
    if voice.speak("The moon is bright, are you awake?", profile, 4217) != OK:
        push_error(voice.last_error)

func startled() -> void:
    speaker.react(&"Startled", profile, 4218)
```

## Runtime API

| Entry point | Contract |
| --- | --- |
| `bank.create_profile(slot_id, delivery_seed = null)` | Omit the seed to use baked defaults; `0` is a real seed. Unknown slot returns `null` and sets `bank.last_error`. `bank.slots` is keyed by stable ID. |
| `player.speak(text, profile, take_seed = 0, mood = "Calm", intensity = 80, ms = 48, pause_ms = 135)` | Final plain text. Intensity is percent; `ms` is the base interval per grapheme. Delivery rate and mood scale both reveal and sound. Split takes longer than 120 s. |
| `player.react(name, profile, take_seed = 0, intensity = 80)` | Uses the ordered beats of a `MumblishReaction` in `bank.reactions`. Negative `gap` values overlap the previous beat. |
| `player.stop()` | Interrupts the active take, including queued work. Starting another take also interrupts. Fade is frame-driven, targeting 12 ms. |
| `player.started`, `player.finished` | Start of playback after rendering; natural completion only. On validation failure, playback methods return an `Error` and set `player.last_error`. |
| `player.current_score`, `player.get_playback_position()` | Available during playback. `MumblishScore.chars` and `.times` pair graphemes with reveal times in seconds. `.events` include `v`, `t`, `d` and pitch controls. `.duration` is in seconds. |

For synchronized UI, update while `current_score` is non-null:

```gdscript
var score := voice.current_score
if score:
    var count := score.times.bsearch(voice.get_playback_position(), false)
    $Label.text = "".join(score.chars.slice(0, count))
```

Moods: Calm, Curious, Excited, Frustrated, Sleepy, Terrified. Reactions:
Startled, Confused, Alarmed, Pleading, Frustrated, Complaining, Panicking,
Terrified, Hurt, Relieved and Celebrating. Vowel groups use the Latin
`aeiouy` mapping, including accented forms. Other text still reveals on
the same Unicode grapheme timeline. The scorer is not a phonetic translator.

Set `bus` and `volume_db` per player. Use Godot's inherited **Process →
Mode** to choose pause behavior. Both nodes are `Node3D`s; only the 3D
version uses spatial audio. A player retains one render and at most one
pending replacement. The bank shares read-only sample buffers; each render
owns its own cursors. Players render complete takes before starting.

### Persistence

The host chooses which character gets which profile. Save `profile.to_dict()`
with the host's save data (e.g. `FileAccess.store_var`), then call
`MumblishVoiceProfile.from_dict(saved)` after loading. It stores the bank ID,
slot ID and concrete delivery. Labels and order aren't identity. Rerolling a
slot changes its sound for existing saves. Profile delivery is independent of
the identity seed and of per-call take seeds. Keep a given take seed to replay
or supply a new one for a different performance.

## Storage and export

`addons/mumblish/runtime/` contains all playback dependencies. `editor/`
contains the recipe, panel, synth, previews and baker. Nothing in the runtime
needs editor APIs, the demo, an autoload or a particular audio layout.

Commit the baked `.tres` and adjacent `*-samples/` folder, including `.import`
sidecars. Each slot adds 16 mono PCM16 WAVs (24 kHz, 28,800 frames each),
921,600 bytes of PCM. A 16-voice bank contains 14,745,600 bytes of PCM.
Delivery-only edits reuse source files. Old unreferenced samples are left in
place. The baker stages PCM in memory and restores replaced sources on
handled failures or cancellation. This is not crash recovery.

The demo uses vowel synth v2. To update an older bank, open its recipe and
click **Bake** once. The first bake refreshes the vowel WAVs with the existing
voice seeds and file IDs. Save the recipe to update the changed-slot list.

The bank references WAVs as native resources. Include the bank in the
export, especially when loading by path dynamically. `export_presets.cfg`
includes a Linux pack preset excluding tests and authoring files. To verify
the pack without a platform template:

```sh
godot --headless --path . --export-pack Linux /tmp/mumblish.pck
godot --main-pack /tmp/mumblish.pck
```

## Checks

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/run.gd
```

The Godot suite uses the small `tests/voice.json` reference fixture and known
waveform points. It prints wall-clock times from submission to `started`,
not hardware output latency. No Node installation is needed.

On Linux, two additional checks use Bash and standard command-line tools:

```sh
bash tests/integration.sh
bash tests/mutate.sh
```

The integration test creates a disposable project, enables and cycles the
plugin, auditions and bakes through the real editor, checks reimports,
rollback and UIDs, then runs both player types with the plugin disabled and
from an exported PCK. The mutation script introduces targeted regressions
in temporary copies and requires the relevant assertion to catch each one.
See [the editor smoke checklist](tests/SMOKE.md) for interactive checks.
