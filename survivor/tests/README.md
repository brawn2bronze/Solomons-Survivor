# tests/

Everything here is run with the Godot binary; none of it is part of the game. Run from the project root.
Tests are scenes, not bare scripts, so the autoloads exist. Wrap long runs in `timeout` (or `Start-Process` with a limit
on Windows): a script error inside a headless run can leave it hanging.

Set `G` to your Godot executable, for example `G=/path/Godot_v4.7.2-stable_linux.x86_64` or, in PowerShell,
`$G = "C:\Godot\Godot_v4.7.2-stable_win64.exe"`.

## Checks (pass or fail)

| Scene / script | What it checks | Command |
| --- | --- | --- |
| `script_sweep.tscn` | Every `.gd` file loads and compiles | `$G --headless --path . res://tests/script_sweep.tscn` |
| `smoke.tscn` | Each character starts a world and runs with both branch choices | `$G --headless --path . res://tests/smoke.tscn` |
| `unlock_check.tscn` | Survivor unlocks: every requirement, the save, the mystery slot (your save file is restored after) | `$G --headless --path . --fixed-fps 60 res://tests/unlock_check.tscn` |
| `tools/check_calls.py` | Calls to methods that do not exist on `EnemyManager`, `FxManager`, `World`, autoloads and the other project classes | `python tools/check_calls.py` |

`check_calls.py` is static and needs no engine. GDScript only fails on a missing method when the line runs, so the
other checks pass while it is wrong; this one reports the file and line.

## Measurements (print numbers, never fail)

| Scene | What it measures | Command |
| --- | --- | --- |
| `bot_run.tscn` | A full run with a scripted bot: kills, level, damage taken, boss kill times, act-clear times, picks | `$G --headless --path . --fixed-fps 60 res://tests/bot_run.tscn -- --char=paladin --mode=circle --immortal=1 --until=1700 --out=run.jsonl` |
| `dps_test.tscn` | Damage of every branch and evo combination of one character against 4000x-HP goblins | `$G --headless --path . --fixed-fps 60 res://tests/dps_test.tscn -- --char=ninja --dur=12 --out=dps_ninja.jsonl` |
| `stats_dump.tscn` | Effective ability parameters per character, branch, level and evo, with caps applied | `$G --headless --path . res://tests/stats_dump.tscn -- --out=stats.json` |

- `bot_run`: `--mode=circle` orbits at about 130 px and is the mode to compare builds with. `--mode=kite` flees and
  starves melee characters, so do not compare builds with it. `--immortal=1` adds 1e7 max HP so the whole run is measured.
  `--wb`, `--pb` pick the weapon and passive branch; `--we1`, `--we2`, `--pe1`, `--pe2` pick the level 8 and level 16 evo
  option (0 or 1). A full 22:30 run takes about 8 minutes. The `RESULT` line at the end of the log has the totals.
- `dps_test`: one JSON line per combination and scenario (`single`, `swarm_still`, `swarm_move`). Melee reads near zero in
  `single`, so compare the swarm scenarios. Summarise with `python tools/dps_report.py dps_ninja.jsonl`.
- Same seed does not mean same fight: boss kill times vary by several seconds between runs of one build.

## Screens

| Scene | What it does | Command |
| --- | --- | --- |
| `shots.tscn` | Renders one screen to a PNG: `menu`, `select`, `locked`, `unlock`, `hud`, `evo`, `levelup`, `boss`, `actclear`, `finale`, `gameover` | `$G --path . --resolution 1280x720 res://tests/shots.tscn -- --shot=boss --out=shots` |
| `fx_gallery.tscn` | The FX lab: pick a character and effect, preview kill, projectile, muzzle and arc skins, publish values into the `.tres` | Open in the editor and run the scene (F6) |
| `bard_druid_check.tscn` | Bard and Druid kits steered with real move input: `--mode=base`, `--mode=evos` (all 32 options, headless), `--mode=shots` (a picture of each) | `$G --headless --path . --fixed-fps 60 res://tests/bard_druid_check.tscn -- --mode=evos` |
| `anim_viewer.tscn` | Walk the Bard and Druid around with their 8-direction sheets: WASD, SPACE attacks, TAB swaps | Open in the editor and run the scene (F6); `-- --selftest` headless checks rows, columns and hit timing |

`shots` needs a renderer, so it does not take `--headless`. On Linux without a display, prefix it with
`xvfb-run -a -s "-screen 0 1280x720x24"` and add `--rendering-method gl_compatibility --rendering-driver opengl3`.
The overlays are opened with dev helpers, so a shot shows layout, not a real playthrough.

## Known state

`check_calls.py` is clean (it used to flag the missing `enemies.query_segment()` behind the Lightning Lance evo).

- `dps_test` runs 12 s per scenario, so abilities on a long timer (Pirate Crew every 14 s, Phantom Broadside every 18 s)
  land inside the window or miss it, and their rows swing between runs. Judge those with `bot_run` or a longer `--dur`.
- Percent-of-max-HP evos (Five-Point Palm, Lethal Dose, Final Judgement) read huge here because the pool has 4000x HP.
  Defensive evos (Faraday Cage, Man Overboard, Bulwark Stance) read low because the test only counts damage dealt.
