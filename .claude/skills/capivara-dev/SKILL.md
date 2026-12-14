---
name: capivara-dev
description: Workflow and code map for Capivara Maker (Godot 4.7 platformer). Use at the start of any coding task in this repo to find the right files fast, test cheaply and open a PR.
---

# Capivara Maker: working efficiently

Priorities: 1) game quality, above all gameplay feel faithful to the original
(verify values in the ROM, test the behavior); 2) spend fewer tokens: small
reads, short outputs, one test run per fix. Never save tokens by skipping a
ROM check or a test. Talk to Marcelo in Portuguese; code, comments, commits
and docs in English (CLAUDE.md).

## Read less
- Do not read whole files. `grep -n "^func \|^const \|^var " FILE` first, then
  read only the function you change (Read with offset/limit).
- `docs/PHYSICS.md` has every gameplay value and its ROM source; grep it for
  the mechanic instead of reading it all. Values missing there: use the
  `rom-lookup` skill.
- Project memory (`/channel_private/`) has the history; the repo has the facts.

## Code map
| File | Owns |
|---|---|
| `scripts/player/capybara.gd` (~690 lines) | `step()` runs one frame in the original's order: timers, horizontal speed, P-meter, jump, move, gravity, `_resolve_collisions` (head bonk `_bonk_blocks`, spin break `_try_spin_break`), coin tiles, carry, shooting, enemy contacts. Forms: `Power`, `set_power`, `collect_item`, `_get_hurt`, `_start_transform`. |
| `scripts/player/player_physics.gd` | Exported movement constants (Resource), unit helpers |
| `scripts/player/player_input.gd` | One frame of input; tests fill it by hand |
| `scripts/player/ember.gd` | Pepper-form projectile |
| `scripts/enemies/pill_bug.gd` | Walker enemy: modes WALK/STUNNED/CARRIED/KICKED/DEAD |
| `scripts/items/power_item.gd` | Guava, pepper, kite, loose coin (`Kind`); reserve drop fall |
| `scripts/player/reserve_box.gd` | Reserve item box (store table, drop) |
| `scripts/player/kite_cape.gd` | Kite form: flight, float, spin, kite art |
| `scripts/player/pipe_travel.gd`, `capybara_art.gd` | Going into/out of pipes (`capybara.pipe`, `entered` signal, room switch in physics_test_room); the capybara's drawing |
| `scripts/enemies/quero_quero.gd`, `jabuti_bare.gd` | Lapwing fliers; shell-less jabuti (also the blue one) |
| `scripts/enemies/anteater.gd`, `scripts/items/anteater_egg.gd` | Mount (`Anteater`: hatch, hop, mount, turn, dismount, hit by enemies; rider via `Capybara.mount`; tongue in `anteater_tongue.gd`, sprites say what it does with them via `PillBug.tongue_kind()`) and its egg; tests in `tests/anteater_tests.gd` |
| `scripts/player/enemy_contact.gd` | Capybara vs enemies (stomp, spin kill, hurt, grab), moved out of capybara.gd |
| `scripts/items/gold_key.gd`, `scripts/level/keyhole.gd` | Key (`GoldKey`, a never-waking carryable you can stand on) and keyhole (tests in `tests/key_tests.gd`) |
| `scripts/player/wall_run.gd`, `slope_slide.gd` | Butt and belly slides (`capybara.slide`); wall-run triangles: standing on the ramp, running up the wall (`capybara.wall_run`, tests in `tests/wall_run_tests.gd`) |
| `scripts/player/climbing.gd`, `scripts/level/vine_sprout.gd`, `hidden_guava.gd`, `scripts/ui/message_box.gd` | Climbing (`capybara.climb`), growing vine, invisible guava, message box; hidden 1-up points and message blocks live in `ascii_level.gd` (tests in `tests/vine_tests.gd`) |
| `scripts/enemies/jumping_bromeliad.gd`, `fire_lily.gd`, `lily_spark.gd` | Pipe plant, fire-spitting lily and its sparks (winged jabuti lives in `jabuti.gd`) |
| `scripts/enemies/macaco.gd`, `thrown_nut.gd` | Pitching/charging enemy (own player contact via `has_own_player_contact`/`touch_capybara`) and its nut; tests in `tests/monkey_tests.gd` |
| `scripts/player/block_overlap.gd` | The capybara inside a block that turned solid around it: original point rules, blocks lose collision meanwhile (`AsciiLevel.set_ghosts`); bounce slots (4 at once) live in `ascii_level.gd` |
| `scripts/level/moving_platform.gd` | Moving platform sprite with creator properties (sprite `props`; the original's falling platform is a preset); tests in `tests/platform_tests.gd` |
| `scripts/level/sprite_spawner.gd`, `sprite_factory.gd` | Loads/erases level sprites at the screen edges; the factory turns a placed sprite (`type`, `cell`, `extra`) into its node |
| `scripts/data/` (`level_format.gd`, `level_data.gd`, `room_data.gd`, `block_ids.gd`, `sprite_ids.gd`) | Level file format (validated JSON, `levels/*.json`), rooms, block/sprite ids; a new block or sprite type needs its id here plus a case in `AsciiLevel._place_block` / `SpriteFactory.make`. Editor plan: `docs/EDITORS.md` |
| `scripts/items/coin_pop.gd`, `block_debris.gd` | Visual effects |
| `scripts/editor/` (`level_editor.gd`, `editor_panel.gd`, `editor_overlay.gd`, `edit_history.gd`, `editor_session.gd`, `edit_selection.gd`, `level_windows.gd`, `block_editor.gd`, `pixel_canvas.gd`, `rules_window.gd`, `state_window.gd`, `platform_window.gd`) | Level editor: tools/strokes/undo, rooms and exits (level-wide changes undo as before/after snapshots) and input (editor), UI built in code (panel; header and rules windows), grid and markers (overlay), state kept across playtests (session), blocks editor (pixel art for `scripts/data/block_art.gd`, behavior rules run by `scripts/level/block_rules.gd` with switches/counters/timers in `scripts/level/level_state.gd`, tests in `tests/block_tests.gd`); level options in `scripts/data/game_rules.gd`; tests in `tests/editor_tests.gd` |
| `scripts/level/ascii_level.gd` | RoomData -> tiles (`load_room`; tests' text maps via `build`, legend in its header and `BlockIds`), blocks: `hit_from_below`, `break_block`, `collect_coins`; spawned objects go under its `Effects` child |
| `scripts/level/goal_tape.gd` | Goal tape (reached signal) |
| `dev/`, `tools/rom/dump_level.py` | Test-only reference level from the ROM (git-ignored `dev/levels/`, F4 in game); delete after the comparison |
| `scripts/level/world_clock.gd` | `WorldClock.freeze_frames`: every moving object returns early while frozen |
| `scripts/level/physics_test_room.gd` | Level runner (main scene): plays a LevelData (`levels/test_room.json`, F4 reference level), rooms/pipe exits, respawn, lives |
| `scripts/ui/debug_hud.gd` | HUD (all text through `tr()`) |
| `tests/physics_tests.gd` | Headless test runner and helpers; more tests in `tests/*_tests.gd` (level pieces: `level_tests.gd`) |

Units: speeds in subpixels/frame (16 per px), 60 Hz, horizontal speed stored as
`x_raw` (256 = 1 subpx/frame). Groups: `player`, `enemies`, `items`, `embers`, `level`.

## Adding things
- Player text: add the key to `locale/messages.pot`, `en.po`, `pt_BR.po`.
- New enemy/item/projectile: freeze check first in `_physics_process`
  (`if WorldClock.is_frozen(): return`), add to its group, cite ROM addresses.
- Art: primitives in `_draw()`, original designs only, no names from the
  reference game.
- Collision with blocks: sprites use `collision_mask = AsciiLevel.SPRITE_MASK`,
  the capybara `PLAYER_MASK` (never a bare 1: drawn blocks can be solid for
  one kind only); tile point checks use `level.solid_tile(cell, for_player)`,
  `is_block`/`is_solid(point, for_player)`, not `tile_at`.
- New `.gd` files need their `.gd.uid`: the import step in the checks creates it; commit it.

## Tests
Write a test per behavior in `tests/physics_tests.gd` and register it in
`_run_all()`. Helpers: `_setup(rows)`, `_flat_map(w)`, `_block_room("?")`,
`_spawn_bug(feet, dir)`, `_frames(n)`, `_press_jump()`, `_wait_for(fn, max)`,
`_first_item()`, `_check(cond, msg)`. Drive input through `_input`. In
lambdas capture instance ids, not nodes that may be freed.

Run checks (installs Godot 4.7.2 in the cloud if missing, prints only failures):
```sh
tools/dev/run_checks.sh            # lint + tests
tools/dev/run_checks.sh --tests    # tests only
```
Fix, then rerun once. Use `--verbose` only when a failure needs context.

Screenshot (only when the change is visual): write a throwaway scene in
`tests/zz_*.gd` that instantiates `scenes/main.tscn`, scripts `PlayerInput`
and saves `get_viewport().get_texture().get_image()`; run it with
`xvfb-run -a ~/godot/godot --path . --rendering-driver opengl3 --fixed-fps 60 res://tests/zz_x.tscn`,
look at one crop, delete the files.

## Ship
Branch per the session rules, one commit with a summary of behavior and
sources, PR body: summary + testing (check counts). CI runs the same checks.
Update `docs/PHYSICS.md` (values) and `README.md` (controls/legend) when they change.
