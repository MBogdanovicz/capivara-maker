# Movement physics

The capybara's movement reproduces the *feel* of classic 16-bit platformer
physics. Game mechanics are not copyrightable; everything audiovisual in this
project is original.

## Sources

1. **ROM study** (`SMW-Fisica-Detalhada-ROM.md`, Dec 2026): a disassembly of the
   reference ROM focused on speed caps, acceleration tables, jump and gravity.
   This is the primary source; values marked "ROM" below come from it.
2. **Research doc** (project knowledge base, section 2): the earlier overview.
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
| Ground acceleration | 128 raw (0.5) | ROM `$00D43D` |
| Ground skid (opposite direction) | 384 raw (1.5) | ROM `$00D43D` |
| Ground friction (no input, or above the cap) | 256 raw (1.0) | ROM `$00D2CD` |
| Air acceleration, any direction (incl. turning) | 384 raw (1.5) | ROM `$00D345` |
| Air friction (no input) | 0 | ROM study found none |
| Normal jump speeds by speed band | 80, 82, 85, 87, 90, 92, 95, 97 | ROM `$00D2BD` |
| Spin jump speeds (not used yet) | 74, 76, 78, 80, 82, 85, 87, 90 | ROM `$00D2BD` |
| Gravity, jump button held | 3 | ROM `$00D7A5` |
| Gravity, jump button released | 6 | ROM `$00D7A5` |
| Terminal fall speed | 64 | ROM study |
| P-meter max | 112 | Research doc 2.5 |
| P-meter gain / drain per frame | +2 / -1 | Not in the ROM study yet, **to verify** |
| Coyote time / jump buffer | 6 / 6 frames | Not in the original (set to 0 for pure behavior) |
| Corner correction | 4 px | Not in the original (set to 0 for pure behavior) |

The ROM study also lists an "idle" friction of 32 raw units for residual
sub-speed when standing still; it has no visible effect and is not modeled.

## How each mechanic works

### Speed caps and the hover under the cap
Each frame with a direction held: if the speed is at or above the current cap,
ground friction (256) is applied; otherwise the acceleration is added. Starting
from multiples of 128, this produces the ROM's cycle just under the cap:

| Mode | Whole speed per frame |
|---|---|
| Walk | 19, 19, 20 ... |
| Run | 35, 35, 36 ... |
| Sprint (P-speed) | 47, 47, 48 ... |

### Speed modes
- **Walk:** no run button.
- **Run:** run button held.
- **Sprint:** run button held *and* the P-meter is full.

### Skid, friction and the air turnaround
Holding the opposite direction removes 1.5 subpx/frame both on the ground (skid)
and in the air, so the whole speed drops alternately by 2 and 1. From P-speed it
takes **32 frames** to stop, from run **24**, from walk **13**. Letting go of the
d-pad on the ground removes exactly 1 per frame (48 / 36 / 20 frames). In the air
with no input the capybara keeps its momentum. The capybara turns to face the
held direction immediately; only the momentum is slow to reverse.

### P-meter
While on the ground, holding run and moving at a whole speed of at least 35 in
the held direction, the meter gains 2 per frame (full at 112). Otherwise it
drains by 1 per frame. The meter is frozen in the air, so a jump keeps P-speed.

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
At P-speed the whole speed reads 47 on two frames out of three, so a 6-tile jump
works only when the jump lands on a "48" frame. This is faithful to the original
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

| Value | Default | Source |
|---|---|---|
| Walk speed | 8 subpx/frame | To verify |
| Sprite gravity / max fall | 3 / 64 | To verify |
| Stomp bounce | 48 (88 with a jump button held) | To verify |
| Spin kill bounce | 8 | To verify |
| Kick speed | 46 | To verify |
| Throw-up speed | 112 | To verify |
| Curled-up time | 360 frames | Placeholder |

Rules: a contact is a **stomp** when the capybara is falling and its feet are at
most 8 px below the enemy's top. A normal stomp curls the bug into a ball and
bounces; a spin stomp destroys it with a small bounce. Touching a ball with Run
held picks it up (also mid-air: **regrab**); without Run it is kicked. A carried
ball is kicked when Run is released (Up: thrown upward with half the capybara's
speed, Down: dropped). A kicked ball slides, bounces off walls and knocks out
the enemies it touches; it cannot be touched for 12 frames after a release.
Touching a walking bug or a moving ball from the side hurts the capybara.

## Not in this phase
Cape flight, swimming, slopes, power-ups and more enemies are planned for phase 2.
