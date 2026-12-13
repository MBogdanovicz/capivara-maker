# Capivara Maker

An original, collaborative maker-style 2D platformer starring a capybara.
Players build levels, share them online and play each other's creations.

- **Engine:** Godot 4.7 (GDScript, GL Compatibility renderer)
- **Targets:** PC (Steam) and Android (Google Play)
- **Languages:** English and Brazilian Portuguese from day one (see [docs/LOCALIZATION.md](docs/LOCALIZATION.md))
- **Status:** Phase 2, core gameplay (blocks, power-ups, enemies)

All art, audio, names and characters are original. Only the *feel* of the
movement is modeled on classic 16-bit platformer physics; see
[docs/PHYSICS.md](docs/PHYSICS.md) for the numbers and their sources.

## Running the prototype

1. Install [Godot 4.7](https://godotengine.org/download) or newer (standard build, not .NET). On Linux the Flathub package `org.godotengine.Godot` works well.
2. Open Godot, choose **Import**, and select this folder's `project.godot`.
3. Press **F5** to run the physics test room.

### Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Move | Arrows / WASD | D-pad / left stick |
| Jump (hold for higher) | Z / Space / K | A (bottom face button) |
| Spin jump | C / I | B (right face button) |
| Run (hold) / carry / spit an ember (pepper form) | X / J, or Shift / U | Left face button, or top face button / RB |
| Drop the reserve item | Q / O | Back / Select |
| Reset position | R | Start |
| Switch language | L | LB |
| Toggle debug HUD | F3 | |
| Level editor / back from a playtest | F2 | |
| Test-only reference level (see `dev/README.md`) | F4 | |

Run in one direction while holding **Run** until the P-meter on the HUD is
full to reach sprint speed.

Hold **Down** on the ground to duck. A big capybara ducks down to the small
size, so it can slide (or duck jump) into a one-tile tunnel; standing up in
there pushes it slowly to the left until its head is free, like the original.

**Enemies (pill bugs):** stomp one to flip it onto its back (hold jump for a
higher bounce), or spin jump on it to destroy it. A flipped pill bug is kicked
by any touch, also by landing on it; walk into it while holding **Run** to pick
it up. Release Run to kick it, hold **Up** while releasing to throw it upward
(catch it again by holding Run: regrab), or hold **Down** to drop it. Thrown
pill bugs knock out the enemies they hit in the air. After about 8 seconds it
gets up and walks again. Touching a walking pill bug hurts the capybara, and it
turns to face you.

**Enemies (jabutis, map letter `J`):** a tortoise. Stomp it and it slides out of
its shell, sits dazed, then walks again; touch it while it slides or sits to
kick it away, or stomp it to squash it. The empty shell stays put: kick it, carry
it (like a pill bug) or let a shell-less jabuti jump back into it. A kicked shell
slides until something stops it, bounces off walls, hits blocks from the side
and knocks out enemies. Hit a block under a jabuti to flip it into its shell;
it climbs out after about 8 seconds.

**Blocks and power-ups:** hit the teal surprise blocks from below for coins or
items. The guava makes the capybara big; the pepper gives the pepper form, which
spits bouncing embers with **Run** (embers turn enemies into coins). There are
two Run buttons, like the original: hold one to run and tap the other to spit. A hit makes
a big or pepper capybara small again; a hit while small costs a life. Golden
spinner blocks spin when hit from below and break under a spin jump from a big
capybara. 100 coins give an extra life.

**Kite form (provisional name):** the `K` block gives a paper kite (*pipa*).
With it, hold jump to fall slowly, tap Run for a kite spin that knocks over
enemies behind you, and take off by jumping with a full P-meter while holding
jump and Run. In flight, hold Run: push forward to dive, pull back to climb
(a dive builds up speed for a bigger climb), tap the other Run button to turn
around. Landing from a steep dive shakes the ground.

## Project layout

```
project.godot            Engine configuration
scenes/main.tscn         Physics test room (main scene)
scenes/player/           Capybara scene
scripts/autoload/        GameSettings: input bindings and language
scripts/player/          Movement code, tunable physics constants and embers
scripts/items/           Power-up items, coin pops and block debris
scripts/enemies/         Enemies
scripts/camera/          Platformer camera (original scroll box, optional dead zone)
scripts/data/            Level file format (LevelFormat), rooms, block and sprite ids
scripts/editor/          Level editor (scene: scenes/editor/level_editor.tscn)
scripts/level/           Room builder (blocks), sprite spawning, world freeze, level runner
levels/                  The game's own level files (JSON, see docs/EDITORS.md)
scripts/ui/              Debug HUD
locale/                  Translations (gettext .po files)
tests/                   Headless movement tests
docs/                    Design and technical documentation
```

## Tests

The movement tests run real physics frames headlessly:

```sh
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 res://tests/physics_tests.tscn
```

CI (GitHub Actions) runs `gdlint` and these tests on every pull request.
`tools/dev/run_checks.sh` runs both with short output (set `GODOT_BIN` to your
Godot binary, e.g. `flatpak run org.godotengine.Godot`).

## Conventions

- Code, comments, commits and documentation are written in **English**.
- Every player-facing string goes through translation; never hard-code UI text.
- Placeholder art is drawn with primitives until final art lands (roadmap phase 4).

## Roadmap

1. **Physics prototype** (done): walk/run/sprint with speed oscillation,
   dual gravity variable jump, P-meter, ROM-exact jump input, corner
   correction, dead-zone camera.
2. **Core gameplay** (in progress): surprise and spinner blocks, coins,
   guava, pepper and kite forms (flight), ducking, the pill bug and the
   jabuti. Next: more enemies, the reserve item box.
3. **Editors** (in progress, plan in `docs/EDITORS.md`): level, blocks and
   graphics, sprites, overworld, bosses and music, all on one shared level
   and pack format. Done: the level file format and a first level editor
   (F2) with rooms, pipe exits, level settings and gameplay rules.
4. Art and audio.
5. Online sharing (Supabase): upload, browse, rate.
6. Polish and release: touch controls, Steam integration, store submissions.

## Troubleshooting

**Gamepad not detected on Linux (Flatpak Godot).** Godot reads some
controllers (for example Nintendo Switch Online controllers) through
`/dev/hidraw*`, which may only be readable by root. Add a udev rule that grants
access to the logged-in user, replacing the vendor/product id with your
controller's (see `lsusb` or `bluetoothctl info`):

```sh
echo 'KERNEL=="hidraw*", KERNELS=="*057E:2017*", MODE="0660", TAG+="uaccess"' \
  | sudo tee /etc/udev/rules.d/70-gamepad-hidraw.rules
sudo udevadm control --reload && sudo udevadm trigger
```

Then reconnect the controller. If Steam is running, Steam Input may also grab
the controller; close Steam or disable Steam Input for it.

**Keys stop responding when several are pressed.** Many membrane keyboards
cannot register some combinations of three or more keys (ghosting). Try the
alternative bindings (WASD + J/K) or a gamepad.
