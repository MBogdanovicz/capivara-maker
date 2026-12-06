# Movement physics

The capybara's movement reproduces the *feel* of classic 16-bit platformer
physics. Game mechanics are not copyrightable; everything audiovisual in this
project is original.

## Sources

1. **ROM study** (`SMW-Fisica-Detalhada-ROM.md`, Dec 2026): a disassembly of the
   reference ROM focused on speed caps, acceleration tables, jump and gravity.
   This is the primary source; values marked "ROM" below come from it.
2. **ROM verification** (Dec 2026): a second pass over the same ROM that read
   the indexing code around each table (`$00:D5F2-D7A4` for horizontal speed,
   `$01:A7DC-AA33` for character/enemy contact, `$03:B5xx-B72B` for clipping
   boxes). It found that the first study had taken the **ice** acceleration
   table (`$00D43D`) for the normal one, which made the character feel
   slippery. Values marked "ROM v2" come from this pass.
3. **ROM pass for blocks and power-ups** (Dec 2026): a third pass over the
   power-up sprites (bank 01), bounce blocks and extended sprites (bank 02),
   player damage and block interaction (bank 00). Values below cite the
   routines they come from.
4. **Research doc** (project knowledge base, section 2): the earlier overview.
   Where it disagrees with the ROM study (walk speed 24 and the "5-frame
   oscillation" tables), the ROM study wins: the oscillation is an effect of
   16-bit arithmetic around the cap, not a table.

## Units

Movement is simulated in the reference game's native units and converted to
Godot units only when calling `move_and_slide()`:

| Concept | Unit |
|---|---|
| Position | 1 pixel = 16 subpixels |
| Speed | subpixels per frame |
| Horizontal speed storage | 16-bit style: 256 raw units = 1 subpixel/frame |
| Frame | one physics tick at **60 Hz** (Godot's default tick rate) |

Horizontal speed is stored like the original's speed/sub-speed byte pair
(`x_raw` in `capybara.gd`). Accelerations are added to the raw value, but only
the whole part (`x_speed`, the original's `$7B`) moves the capybara and picks
the jump height. Vertical speed is a whole number of subpixels per frame.

`PlayerPhysics.to_pixels_per_second()` converts: `px/s = subpx/frame / 16 * 60`.
Rendering stays smooth on high refresh rate screens through Godot's physics
interpolation (enabled in project settings).

## Values

All values live in `scripts/player/player_physics.gd` and are editable in the
inspector.

| Value | Default | Source |
|---|---|---|
| Walk / run / sprint caps | 20 / 36 / 48 subpx/frame | ROM `$00D535` |
| Acceleration, ground and air, walk or run | 384 raw (1.5) | ROM v2 `$00D345` |
| Skid / air turnaround, run released | 640 raw (2.5) | ROM v2 `$00D3D5` |
| Skid / air turnaround, run held | 1280 raw (5.0) | ROM v2 `$00D3D5` |
| Ground friction (no input, or above the cap) | 256 raw (1.0) | ROM `$00D2CD` |
| Air friction (no input) | 0 | ROM v2 (`$00D764` returns early) |
| Ice (not modeled yet): accel 0.5 / 1.5, turn 0.25 / 2.5, friction 0.125 | | ROM v2 `$00D43D`, `$00D4CD`, `$00D309` |
| Normal jump speeds by speed band | 80, 82, 85, 87, 90, 92, 95, 97 | ROM `$00D2BD` |
| Spin jump speeds | 74, 76, 78, 80, 82, 85, 87, 90 | ROM `$00D2BD` |
| Gravity, jump button held | 3 | ROM `$00D7A5` |
| Gravity, jump button released | 6 | ROM `$00D7A5` |
| Terminal fall speed | 64 | ROM study |
| P-meter max | 112 | Research doc 2.5 |
| P-meter gain / drain per frame | +2 / -1 | ROM v2 `$00D5EB` |
| Coyote time / jump buffer | 6 / 6 frames | Not in the original (set to 0 for pure behavior) |
| Corner correction | 4 px | Not in the original (set to 0 for pure behavior) |

The ROM study also lists an "idle" friction of 32 raw units for residual
sub-speed when standing still; it has no visible effect and is not modeled.

## How each mechanic works

### Speed caps and the hover under the cap
Each frame with a direction held: if the speed is at or above the current cap,
friction (256) is applied; otherwise the acceleration (384) is added. This makes
the whole speed cycle around the cap with a period of 5 frames:

| Mode | Whole speed per frame |
|---|---|
| Walk | 19, 20, 19, 21, 20 ... |
| Run | 35, 36, 35, 37, 36 ... |
| Sprint (P-speed) | 47, 48, 47, 49, 48 ... |

From a standstill the capybara reaches walking speed in 14 frames and running
speed in 24.

### Speed modes
- **Walk:** no run button.
- **Run:** run button held.
- **Sprint:** run button held *and* the P-meter is full.

The mode follows the run button in the air too: releasing run mid-jump while
holding the direction brakes the capybara down to walking speed (1 per frame).

### Skid, friction and the air turnaround
While the speed points against the held direction the turn table is used, both
on the ground (skid) and in the air: 2.5 subpx/frame per frame, or 5.0 with run
held. With run held it takes **~10 frames** to stop from P-speed and **~8** from
run speed; without run, **~8** from walking speed. Letting go of the d-pad on the
ground removes exactly 1 per frame (48 / 36 / 20 frames). In the air with no
input the capybara keeps its momentum. The capybara turns to face the held
direction immediately.

Re-checked in the ROM (Dec 6): the skid index is `facing * 4 + 0x90` into the
acceleration table (`$00:D70E`), plus 2 with run held (`$00:D719`), with no
slope offset on flat ground (`$13E1` cleared at `$00:EAAB`). So `$00:D3D5`
gives 2.5 / 5.0 and a P-speed skid with run held lasts ~10 frames (about one
tile), as implemented.

### P-meter
While holding run and a direction with a whole speed of at least 35 (either
way, so the meter stays full through a skid), the meter gains 2 per frame
(full at 112). In the air it only gains during a jump that started with a full
meter (ROM `$72` = 0x0C, set at `$00:D66A`), so a P-speed jump keeps P-speed but
running off a ledge or a jump started before the meter filled drains it.
Otherwise it drains by 1 per frame. ROM `$00:D713-D737`, `$00:D968`.

### Jump
The initial jump speed comes from the whole horizontal speed in bands of 8
(`index = (abs(speed) >> 2) & 0xFE` in the ROM): 0-7 gives 80, 8-15 gives 82, ...,
48-55 gives 95. Each frame the capybara first moves by its vertical speed, then
gravity is added: **3 while the jump button is held** (rising *or* falling),
**6 when released**, up to 64.

| Jump | Apex frame | Height |
|---|---|---|
| Standing, button held | 27 | 1107 subpx = 69.2 px (4.3 tiles) |
| Standing, released on frame 5 | 16 | lower |
| P-speed (whole speed 48), held | 32 | 96.9 px (6.06 tiles) |
| Sprint (whole speed 47), held | 31 | 91.0 px (5.69 tiles) |

### The inconsistent 6-tile jump
At P-speed the whole speed reads 47 on two frames out of five, so a 6-tile jump
works only when the jump lands on a "48" or "49" frame. This is faithful to the original
and on by default. Set `consistent_p_speed_jump = true` to always use the 48
band while the P-meter is full.

### Coyote time and jump buffer
A jump is accepted for 6 frames after walking off a ledge, and a jump pressed up
to 6 frames before landing fires on the landing frame.

### Corner correction
When rising and only the edge of the head would hit a ceiling, the capybara is
nudged up to 4 px sideways so the jump continues instead of stopping.

### Camera
`DeadzoneCamera` keeps the capybara inside a dead zone that sits behind the
screen center in the facing direction (look-ahead). After turning around, the
zone slides to the other side at 1 px/frame. Vertically, the camera scrolls up
slowly (2 px/frame) only when the capybara stands on higher ground or goes far
above the zone, and scrolls down quickly (6 px/frame) when it falls below the
zone, so ordinary jumps do not move the camera.

## Spin jump
A separate button. It uses the spin jump table (74, 76, 78, 80, 82, 85, 87, 90,
ROM `$00D2BD` odd entries) with the same speed bands, so it is 6-7 units weaker
than a normal jump. Gravity is the same (3 while either jump button is held).
Spinning ends on landing. Like the original, pressing spin while carrying
something does a normal jump.

## Enemy interaction (pill bug)
The pill bug ("tatuzinho") is an original enemy with the behavior of the
reference game's basic walker. Values marked "to verify" are community-documented
and should be checked against the ROM like the movement values were.
Sprite gravity and max fall (3 / 64) were confirmed in the blocks pass
(`$01:9030`, `$01:902E`).

Contact boxes (ROM v2, `$03:B664` and sprite clipping 0 at `$03:B56C-B620`):

| Box | Size | Position |
|---|---|---|
| Capybara (like the small character) | 12 x 12 | sitting on the feet |
| Pill bug (like the basic walker) | 12 x 10 | bottom 3 px above its feet |

Touching edges already count as contact. After any contact the enemy ignores
the capybara for 8 frames (`$01:A886`).

| Value | Default | Source |
|---|---|---|
| Walk speed | 8 subpx/frame | To verify |
| Sprite gravity / max fall | 3 / 64 | To verify |
| Stomp bounce | 48 (88 with a jump button held) | ROM v2 `$01:AA33` |
| Spin kill bounce | 8 | ROM v2 `$01:A928` |
| Kick speed | 46 | To verify |
| Throw-up speed | 112 | To verify |
| Curled-up time | 360 frames | Placeholder |

Rules: a contact is a **stomp** (ROM v2 `$01:A897-A8C9`) when the capybara is
not moving up, the top of its contact box was at or above the top of the enemy's
box **at the start of the frame**, and they are not both standing on the ground.
Since the box is 12 px tall, the feet may sink up to ~12 px into the enemy and it
still counts, and a fast fall that ends deep inside the enemy is still a stomp. A normal stomp curls the bug into a ball and
bounces; a spin stomp destroys it with a small bounce. Touching a ball with Run
held picks it up (also mid-air: **regrab**); without Run it is kicked. A carried
ball is kicked when Run is released (Up: thrown upward with half the capybara's
speed, Down: dropped). A kicked ball slides, bounces off walls and knocks out
the enemies it touches; it cannot be touched for 12 frames after a release.
Touching a walking bug or a moving ball from the side hurts the capybara.

## Forms (power-ups)
The capybara has three forms, matching the original's three relevant power
states (`$19`). Names and art are original.

| Form | Body (blocks) | Contact box (enemies, items) | Extra |
|---|---|---|---|
| Small | 12 x 14 | 12 x 12 at the feet | |
| Big (guava) | 12 x 24 | 12 x 26 at the feet | breaks spinner blocks with a spin jump |
| Pepper | same as big | same as big | spits embers with Run |

Sources: contact boxes ROM `$03:B664` (offsets `$03:B65C`, heights `$03:B660`);
head points 16 px (small) and 24 px (big) above the feet, ROM `$00:E89C`/`$00:E8B4`.
The small body stays 14 px tall as in phase 1. The jump table is the same for
every form; a big capybara reaches one tile higher only because it is taller.

| Event | Behavior | Source |
|---|---|---|
| Guava while small | world frozen 47 frames, then big | ROM `$01:C561`, `$00:D156` |
| Guava while big or pepper | nothing (the original stores it in a reserve box, not modeled) | ROM `$01:C56F` |
| Pepper (any form) | pepper form at once, world frozen 32 frames | ROM `$01:C5EC` |
| Hit while big or pepper | straight back to small, world frozen 47 frames, then 127 invulnerable frames | ROM `$00:F5B7-F628`, `$00:D140` |
| Hit while small | dies (the test room respawns it and takes a life) | ROM `$00:F606` |
| 100 coins | +1 life, counter back to 0 | |

While the world is frozen (`WorldClock`), enemies, items, blocks and embers
stand still, and the capybara keeps its speed for when the animation ends.

### Embers (pepper form)
ROM `$00:FEB5-FF06` (spawn) and `$02:9FAF-A143` (motion and contact):

| Value | Default |
|---|---|
| Horizontal speed | 3 px/frame (48 subpx/frame) |
| Initial vertical speed | +48 (down) |
| Gravity / max fall | +4 / 48 |
| Bounce off flat ground | -48 |
| Touching a wall | put out |
| Max on screen | 2 |
| Enemy contact | checked every 4th frame; the enemy turns into a coin that hops at -48 and drifts at 8 |
| Enemy contact box | 12 x 19, from 2 px left / 4 px above the 8x8 sprite (`$02:A547`) |
| Spawn point | 4 px ahead of the capybara's center, 20 px above its feet (`$00:FE96`, `$00:FEA2`) |
| First frame | moves 3 px in the frame it is spawned (player runs at `$00:A2DF`, extended sprites at `$02:8AB1`) |
| Spin jump | spits one on its own every 16 frames, alternating sides; the first goes forward 4 frames into the spin (`$00:D090-D0AA`, start `$00:D5F0`) |

The capybara's contact with a walking enemy is checked every other frame,
alternating by the enemy's slot (`$01:A7EB`). With the bigger ember box the
ember's reach leads the capybara's by 7 px at P-speed, but since the ember only
checks every 4th frame, running flat out into an approaching enemy right after
spitting can still hurt sometimes, as in the original (about 1 in 4 in the
test sweep).

The horizontal speed is fixed (not added to the capybara's): at P-speed (about
48) the capybara keeps pace with its own embers, which stay ~7 px ahead of its
center, just like the original.

## Blocks and items
| Value | Default | Source |
|---|---|---|
| Block bump animation | 8 frames, -64 subpx/frame slowing by 19 per frame | ROM `$02:8869`, `$02:873A`, `$02:9072` |
| Coin from a block | hops at -48, +3 per frame, vanishes at +32 | ROM `$02:8AA5`, `$02:99F8` |
| Item rising out of a block | 4 subpx/frame for 62 frames, collectible after 8 | ROM `$02:8A11`, `$01:C3A4`, `$01:C48D` |
| Guava walking speed | 16 subpx/frame (8, doubled) | ROM `$01:8DBB`, `$01:C3DF` |
| Pepper | does not move sideways | ROM `$01:C3D0` |
| Item / sprite gravity, max fall | 3 / 64 | ROM `$01:9030`, `$01:902E` |
| Spinner block spin time | 255 frames | ROM `$02:8875` |
| Spinner block break | big + spin jump landing on it; the capybara keeps falling | ROM `$00:EE5C-EE76` |
| Head bonk | vertical speed set to 0 | ROM `$00:ED3B` |
| Item direction | always right | ROM `$07:F733` (clears direction), `$01:858B`, `$01:8DBB` |
| Item contact box | 16 x 16 | Approximation |
| Enemy on a bumped block | curls up and hops at -48 | Approximation |

Rules:
- Only the block above the middle of the head is hit, like the original's single
  head point; the edge of the head counts only when nothing is above the middle.
- A **surprise block** holds a coin, a guava (`G`), or a power item (`P`): a guava
  when the capybara is small, a pepper otherwise. Once emptied it becomes a used block.
- A **spinner block** hit from below spins for 255 frames and lets everything
  through, then becomes solid again. Only a big capybara landing on it with a
  spin jump breaks it; it does not stop and drills through stacks of them.
- A bumped block also curls up enemies standing on it and collects a coin tile
  right above it.
- Coin tiles are collected by touching them with the body.

## Not in this phase
Cape flight, swimming, slopes, ducking, the reserve item box and more enemies
are still to come.
