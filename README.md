# Capivara Maker

An original, collaborative maker-style 2D platformer starring a capybara.
Players build levels, share them online and play each other's creations.

- **Engine:** Godot 4.7 (GDScript, GL Compatibility renderer)
- **Targets:** PC (Steam) and Android (Google Play)
- **Languages:** English and Brazilian Portuguese from day one (see [docs/LOCALIZATION.md](docs/LOCALIZATION.md))
- **Status:** Phase 1, physics prototype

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
| Run (hold) / carry | X / Shift / J | X or Y (left / top face buttons) / RB |
| Reset position | R | Back / Select |
| Switch language | L | LB |
| Toggle debug HUD | F3 | |

Run in one direction while holding **Run** until the P-meter on the HUD is
full to reach sprint speed.

**Enemies (pill bugs):** stomp one to curl it into a ball (hold jump for a
higher bounce), or spin jump on it to destroy it. Walk into a ball while holding
**Run** to pick it up; release Run to kick it, hold **Up** while releasing to
throw it upward (catch it again by holding Run: regrab), or hold **Down** to
drop it. Kicked balls knock out other enemies. Touching a walking pill bug from
the side sends the capybara back to the start.

## Project layout

```
project.godot            Engine configuration
scenes/main.tscn         Physics test room (main scene)
scenes/player/           Capybara scene
scripts/autoload/        GameSettings: input bindings and language
scripts/player/          Movement code and tunable physics constants
scripts/camera/          Dead-zone platformer camera
scripts/level/           Text-map level builder and the test room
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

## Conventions

- Code, comments, commits and documentation are written in **English**.
- Every player-facing string goes through translation; never hard-code UI text.
- Placeholder art is drawn with primitives until final art lands (roadmap phase 4).

## Roadmap

1. **Physics prototype** (this phase): walk/run/sprint with speed oscillation,
   dual gravity variable jump, P-meter, coyote time, jump buffer, corner
   correction, dead-zone camera.
2. Core gameplay: power-ups, enemies, tile interactions.
3. Level editor: grid editor, palette, local save/load, test play.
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
