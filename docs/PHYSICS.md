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
| Terminal fall speed | 64 before gravity: 70 (67 holding jump) | ROM `$00:D930-D94C` |
| P-meter max | 112 | Research doc 2.5 |
| P-meter gain / drain per frame | +2 / -1 | ROM v2 `$00D5EB` |
| Coyote time / jump buffer | 0 / 0 frames (optional, not in the original) | ROM `$00:D5F2` |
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
Order within a frame (ROM `$00:D5F2`): jump check (using the speed before
this frame's acceleration), then the meter, then the acceleration, whose cap
already sees this frame's meter; the jump frame itself follows the air rules.
In the air, letting go of run for a moment does not end the P-jump state: once
run is held again at 35 or more, the meter refills and the cap returns to 48.

### Jump
The initial jump speed comes from the whole horizontal speed in bands of 8
(`index = (abs(speed) >> 2) & 0xFE` in the ROM): 0-7 gives 80, 8-15 gives 82, ...,
48-55 gives 95. Gravity is added every frame, on the ground too, right after
the jump code and before the move: **3 while the jump button is held** (rising
*or* falling), **6 when released**, up to 64. Frame order in the ROM: move and
collide (`$00:DC2D`, `$00:E92B`), then horizontal speed and jump (`$00:D5F2`),
then gravity (`$00:D7E4`, value at `$00:D948`); the next frame moves by the
result. So the first rising move of a jump is already the jump speed + 3.

| Jump | Apex frame | Height |
|---|---|---|
| Standing, button held | 27 | 1027 subpx = 64.2 px (4.0 tiles) |
| Standing, released on frame 5 | 16 | lower |
| P-speed (whole speed 48), held | 32 | 1457 subpx = 91.1 px (5.69 tiles) |
| Sprint (whole speed 47), held | 31 | 1365 subpx = 85.3 px (5.33 tiles) |

### The inconsistent 6-tile jump
At P-speed the whole speed reads 47 on two frames out of five, so a 6-tile jump
works only when the jump lands on a "48" or "49" frame: the feet peak 4.9 px
below the top of a 6-tile wall and step onto it (see "Feet, step-up"), while
the 47 band falls 10.7 px short. This is faithful to the original
and on by default. Set `consistent_p_speed_jump = true` to always use the 48
band while the P-meter is full.

### Jump input: no coyote time, no buffer
Like the original (ROM `$00:D5F2`), a jump starts only on a button pressed in
that very frame while standing (`$72` = 0, bit 7 of `$16`/`$18`). A press just
before landing is ignored even if the button is still held on landing, and a
press after walking off a ledge does nothing. `coyote_frames` and
`jump_buffer_frames` (default 0) can add forgiveness for testing.

### Corner correction
When rising and only the edge of the head would hit a ceiling, the capybara is
nudged up to 4 px sideways so the jump continues instead of stopping.

### Feet, step-up and one-tile holes

The original tests blocks at a few points, not with a box (ROM $00:E830 X
offsets, $00:E89C Y offsets). The feet are two points 3 px either side of the
center; the side points are 6 px either side and sit 6 px above the feet. A
foot that is inside a block by less than that, while not moving up, lands on
its top ($00:EDF7-EE3A, Y speed set to 0).

The capybara copies this with a narrow 6x6 feet box under a full-width body
box, plus two rules:
- Step-up: moving sideways into a block whose top is less than 6 px above the
  feet *after this frame's move*, while not moving up, puts the feet on top of
  it and zeroes the Y speed (`_try_step_up`).
- Leaving a ledge: when the feet are over air after the sideways move, the fall
  starts in that same frame (`_leave_ledge`). No floor snapping: gravity pushes
  into the floor every frame instead.
- Landing inside a ledge: a foot that is less than 8 px inside a stand-on-top
  tile while not moving up lands on its top (`AsciiLevel.ledge_landing_y`,
  ROM $00:EE11). Without it a low jump that peaks with the feet just below a
  ledge top let the feet sink and the body box rest 6 px inside.
- Ledge corners: when only the body box rests on a ledge corner and the feet
  are over air, it is pushed off the ledge and keeps falling, like the side
  points push the player out (`_rests_on_body_edge`).

Result over a one-tile hole (10 px with no support under the feet):
- P-speed (3 px/frame): always crosses, jump held or not.
- Run (2.25 px/frame) with jump held (gravity 3): always crosses, sinking under 4 px.
- Run alone (gravity 6): sinks 3.75 px and crosses, or reaches 7.9 px and falls
  in, depending on where the steps land (about 4 in 10 fall in the ROM math).
- Walk (1.25 px/frame): always falls in, even with jump held.

### Camera
Horizontally the camera is the original's (`DeadzoneCamera.rom_horizontal_scroll`,
on by default; off = the old dead zone with look-ahead). Values are on the
original's 256 px screen, centered on the wider one; player X is the left of
its 16 px cell.

| What | Value | Source |
|---|---|---|
| Scroll point | $80 at the start; the box is the point -12 / +12 px; the camera moves only when the player pushes past it, by that much, so turning around or walking back inside it moves nothing | ROM `$00:A7B9`, UpdateScreenPosition `$00:F6DB` |
| Point slide | a scroll the way the player faces (facing right with the point at $60 or more, or left with it below $90) adds 1 px to the scroll; next frame the point slides 2 px against the motion (never past $20 / $D0), stopping when it hits $60 / $90; facing right it rests at $5E | ROM `$00:F8AB`, `$00:CE4C`, tables `$00:F6B3-F6CF` |

The facing read is the raw one, spin and climbing flips included (`$76`).
Vertically, the camera scrolls up slowly (2 px/frame) only when the capybara
stands on higher ground or goes far above the zone, and scrolls down quickly
(6 px/frame) when it falls below the zone, so ordinary jumps do not move the
camera.

## Spin jump
A separate button. It uses the spin jump table (74, 76, 78, 80, 82, 85, 87, 90,
ROM `$00D2BD` odd entries) with the same speed bands, so it is 6-7 units weaker
than a normal jump. Gravity is the same (3 while either jump button is held).
Spinning ends on landing. Like the original, pressing spin while carrying
something does a normal jump.

While spinning the facing is rewritten every frame from the frame counter:
4 frames left, 4 frames right (ROM `$00:CF1C`, table `$00:CEA1` indexed by
the counter AND 6). A carried object swings around with it, and the capybara
lands facing whichever side the spin was on. The camera follows `view_facing`,
which ignores these flips (the held direction, if any, sets it).

A rising spin jump grabs a stunned object when run is held (ROM `$01:AA42`:
only a falling spin destroys it, otherwise the usual pick-up check runs); the
spin goes on while carrying it.

## Ducking
| Rule | Source |
|---|---|
| Down held on the ground sets the duck flag; it is only updated on the ground, so it lasts through a jump until the next landing | ROM `$00:D5FA` |
| Ducking on the ground ignores left/right: no turn, no-direction friction (slides to a stop), P-meter drains | ROM `$00:D61E` -> `$00:D764` |
| A big capybara ducking uses the small block points (head 16 px up) and the small contact box (12x12) | ROM `$00:EB7D`, `$03:B674` |
| The small form only changes its pose | same |
| Jumping from a duck keeps the duck; a spin jump ends it | ROM `$00:D630`, `$00:CF1E` |
| No embers while ducking; carried objects are held as when small | ROM `$00:D085`, `$01:A10B` |
| Standing up with the head point (24 px up) at least 8 px into a block, on the ground: pushed 1 px left per frame, speed cleared, no jump | ROM `$00:ED17-ED24`, `$00:EA0D`, `$00:D614` |
| Block at the head point | hit every frame it holds the big head point, whatever the speed: standing up in a 1-block gap hits the block above; a spinner that stops around the head is hit again; a ducked spin jump unducks with the big head point inside the block above: next frame it moves up, is pushed down by the head's depth (feet 7 px into the floor) and bonked, but the landing reads the feet's depth from before the push ($90 PlayerYPosInBlock, set once at the start of DoPlayerCollision), so it does not land; the frame after it lands unless that move (Y speed = gravity, 3 held) carries the Y subpixel over a pixel (feet 8 px in): only then it falls through ("spin jump through the floor", lethal over thick ground). Depends on the subpixel (`y_sub`, $13DC): about 3 times in 16. Falling, it passes through blocks until its body is clear, at least one block below | ROM `$00:EC86` -> `$00:F127`, `$00:ED3B`, `$00:CF4E`, `$00:EE57` |

## Enemy interaction (pill bug)
Enemies collide with blocks with a 12 x 14 box: the original's sprite top
point is 14 px above the feet (ROM `$01:9284`, clipping 0), so in a one-tile
tunnel a hop meets the ceiling at once and the bounce dies out.

The pill bug ("tatuzinho") is an original enemy with the behavior of the
reference game's round walker (sprite `$0F`), checked in the ROM code
(Dec 6). Its main routine is shared with the shelled walkers (`$01:8AFC`);
its tweaker bytes are `$1656`=10, `$1662`=00, `$167A`=18, `$1686`=00,
`$190F`=80 (`$07:F26C` + sprite tables).

Contact boxes (ROM v2, `$03:B664` and sprite clipping 0 at `$03:B56C-B620`):

| Box | Size | Position |
|---|---|---|
| Capybara (like the small character) | 12 x 12 | sitting on the feet |
| Pill bug (like the basic walker) | 12 x 10 | bottom 3 px above its feet |

Touching edges already count as contact. After any contact the enemy ignores
the capybara for 8 frames (`$01:A886`); after a kick or release, 16.

| Value | Default | Source |
|---|---|---|
| Walk speed | 8 subpx/frame, set only while on the ground | ROM `$01:88EC`, `$01:8B0A` |
| Spawn direction | faces the player | ROM `$01:8575` |
| Sprite gravity / max fall | 3 / 64 | ROM `$01:9030`, `$01:902E` |
| Stomp bounce | 48 (88 with a jump button held) | ROM v2 `$01:AA33` |
| Spin kill bounce | 8 | ROM v2 `$01:A928` |
| Stun timer | 255, runs at half speed (+1 on even frames), wakes at 3: 502-503 frames | ROM `$01:AA28`, `$01:965C-96D7` |
| Kick by touch | x 46 away from the capybara, y -16, restarts the timer | ROM `$01:AA8A-AAB1`, `$01:9F6B`, `$01:AA0B` |
| Kick from the hands | x 46 (+ half the capybara's speed if moving the same way), y -20 if on the ground, restarts the timer | ROM `$01:A079-A0A4` |
| Throw up | y -112, x half the capybara's speed, keeps the timer | ROM `$01:A068-A075` |
| Drop (Down) | placed 13 px ahead, x 4 forward plus the capybara's whole speed, keeps the timer | ROM `$01:A047-A064` |
| Stunned on the ground | X speed halves every frame; bounces by its landing speed (64 -> -48, ..., <16 -> 0) | ROM `$01:97D5`, table `$01:97AF`+$13 |
| Stunned hits a wall / ceiling | X reversed and divided by 4, and the block there is hit (side points are only checked while it moves sideways) / Y = +16, and the block above is hit (the top point is only checked while rising) | ROM `$01:95DB-95F0`, `$01:999E`, `$01:959D-95D6`, `$01:9288`, `$01:92CB` |
| Stunned rises by a block corner | the ceiling is checked with that one top point (its center, 14 px above the feet), so a block over only the body's edge is not touched: it rises past the corner and the block is not hit (e.g. knocked up by the dive quake). A block over its center is hit | ROM `$01:92C9`, `$01:90BA`/`$01:90F7` |
| Block duplication | an object thrown up from inside a block's side (held against it) moves first; while rising only its top point (8, 2 px into its 16 px box) is checked, so with that point above the block it rises on through it (never put on top of it); with the point in the block, Y speed 16 and the hit goes to (X + 8, Y & $F0), the row of the object's top: with its top 1-2 px above the block's top a copy of the block (tile and contents) is hit one tile higher and the block itself stays. Level rule "Block duplication" (on by default); off, the touched block is hit | ROM `$01:9032`, `$01:92C9`, `$01:90BA`/`$01:90F7` (clipping set 0), `$01:95A6-95D2` -> `$00:F160` |
| Thrown or carried bug hits an enemy | both die: y -48, x 16 (the thrower bounces back) | ROM `$01:A555`, `$01:A685` |

Rules (ROM `$01:A7E4-AAB1`):
- **Stomp** (`$01:A897-A8C9`): the capybara is not moving up, its feet were at
  most 12 px below the top of the enemy's box **at the start of the frame**
  (player Y `$D3` <= box top - 20, feet = player Y + 32, same for every form), and they are not both on the ground. Moving up still counts once it
  has bounced off an enemy since it last landed (`$1697`, cleared on landing at
  `$00:EF95`). A stomp flips the bug onto its back (stunned) and bounces; a spin
  stomp destroys it with a small bounce.
- **Hit**: touching a walking bug otherwise hurts the capybara, and the bug turns
  to face it (`$01:A903`), so touching it from behind turns it around. While the
  capybara is invulnerable nothing happens.
- **Stunned bug**: it is never stomped. A falling spin jump destroys it, Run
  held picks it up (also mid-air: regrab), and any other touch kicks it, also
  landing on it from above (no bounce). A kicked bug hops, stops a few frames
  after landing and only kills enemies while in the air.
- **Carrying**: picking it up keeps its X/Y speed (`$01:AA66`); only a release
  sets new ones. A carried object's feet are 1 px (small) or 3 px (big) above
  the capybara's (`$01:A107-A11D`). It is placed from the capybara's position
  at the start of the frame (`$D1`/`$D3`), so it trails the move by a frame.
  X offset from the center (`$01:9F5B`, picked at `$01:A0B1`): 11 in front;
  0 while a direction is held against the speed (turning pose `$13DD`, ground
  or air). Turning around while carrying starts an 8-frame front pose (`$1499`,
  `$00:D6DB`): the object sits 4 px on the old side for 4 frames, then 4 px on
  the new side for 4 frames, drawn in front of the capybara; no new turn is
  possible during the pose. A kick or upward throw leaves the object where it
  was last held (`$01:A00D`); a drop places it 13 px ahead of the frame-start
  position (`$01:A047`).
- **Waking up**: when the timer runs out it simply walks again, also in the air
  or in the hands. Woken in the hands on the ground it hurts the capybara; if
  it was caught while falling at 32 or more, it drops at least 2 px in its first
  frame and the next contact is a stomp, a bounce straight from the hands. Waking up
  right under the capybara at the top of a jump turns the next contact into a
  stomp and a new bounce (the classic "walker jump" trick).

## Enemy-to-enemy contact
Checked by each enemy against the lower sprite slots, every other frame by
slot parity (ROM `$01:A40D`): centers less than 16 px apart sideways and
12 px vertically. Slots are handed out in spawn order. Outcomes (status matrix
`$01:A4BA`):

| Pair | Result | Source |
|---|---|---|
| Two walkers, or a walker and a stunned enemy on the ground | turn away from each other; one with `$1686` bit 4 (the monkey, the winged jabuti) keeps its way | `$01:A56D` |
| Anything and a carried enemy; two thrown/sliding ones | both die, bouncing apart at 16 | `$01:A685` |
| A thrown/sliding one (kicked shell, or a stunned enemy in the air) and a walker or a stunned enemy on the ground | the one hit dies (y -48, x 16 in the thrown one's direction); the thrown one goes on. Reading `$01:A5C4` literally the lower slot would die, but the original never does that (checked in play), so that reading is wrong | `$01:A5C4`, `$01:A625`, `$01:A642` |
| A stunned pill bug in the air and anything | both die | `$01:A4E9`, `$01:A561` |
| A shell-less jabuti walking toward an empty shell | jumps in (see Jabuti) | `$01:A6D9` |

A new enemy spawned by another one (a jabuti leaving its shell) does nothing,
and touches nothing, in its first frame: the original gives it the highest
free slot and runs slots from the highest down.

## Jabuti (shelled walker)
The jabuti (a Brazilian tortoise, original art) has the behavior of the
reference game's green shelled walker (sprite `$04`, walks off ledges) and its
shell-less form (sprite `$00`), checked in the ROM code (Dec 7). Map letter `J`.
Tweakers: shelled `$1656`=10, `$1662`=40, `$167A`=00, `$1686`=02, `$190F`=A0;
shell-less `$1656`=70 (enters shells, squashed by a stomp).

| Value | Default | Source |
|---|---|---|
| Walk speed | 8, set only on the ground (both forms) | ROM `$01:88EC`, flags `$01:88F0` = 40 / 00 |
| Stomp on a walker | becomes a shell with timer 2: next frame the jabuti slides out | ROM `$01:AA14-AA2F`, `$01:96A5`, `$01:9747-9762` |
| Slide out | x 64 away from the capybara, no contact with enemies for 16 frames | ROM `$01:97AD`, `$01:975D`, `$01:9718` |
| Just slid out | cannot be touched by the capybara for 16 frames. Deviation: the ROM sets this timer ($154C = 16) but the sliding touch check ignores it; in the original's gameplay a deep running stomp never kicks the new jabuti, so the timer is honored | ROM `$01:975D`, `$01:8931` |
| Slide friction | -2 per frame on the ground; below 2 it stops | ROM `$01:89C5-8A0F` |
| Dazed | 127 frames (timer 255 down to 128), then faces the capybara, hops at -32 and walks | ROM `$01:8A02`, `$01:8957-8968` |
| Touched while sliding or dazed | kicked away: x 16 away from the capybara, y -32, falls off the screen; never hurts | ROM `$01:8931`, `$01:B12A` |
| Stomp on the shell-less jabuti | squashed, gone after 32 frames | ROM `$01:A9D3-A9E1` |
| Empty shell | stunned with no timer: lies there for good | ROM `$01:969C` |
| Kick (touch) | x 46 away from the capybara, no hop | ROM `$01:AA94-AAB1`, `$01:9F6B` |
| Kick from the hands | x 46 (+ half the capybara's speed if moving the same way), y 0 | ROM `$01:A079-A0A4`, `$01:A018` |
| Sliding shell | constant speed; on the ground y = 16; a wall reverses it at full speed and hits the block there; slower than 32 it stops | ROM `$01:9913-998F`, `$01:999E` |
| Stomp on a sliding shell | stops it (stunned, keeps its speed, which halves on the ground); a jabuti inside slides out | ROM `$01:AA01-AA0B` |
| Stunned shell landing | bounce by falling speed / 4: 0,0,0,-8 x6,-9..-14,-24 | ROM `$01:97AF` (no offset) |
| Stunned shell at a wall | X divided by 4, no turn, no block hit (sprites below `$0D`) | ROM `$01:95E0-95F0` |
| Bumped walking jabuti | hides in its shell upside down, timer 255 (about 502 frames); a winged one loses its wings for good (sprite $09 -> $04, SpriteToSpawn) | ROM `$02:9443`, `$02:9480`, `$02:9497` |
| Bumped / kite-spun lapwing | can't be stunned (`$1662` bit 7): dies at once, flipped, hopping 8 away; no kite comes out | ROM `$02:9404-94BD` |
| Timer runs out (3) | a shell-less jabuti hops out at -48 and walks away from the capybara; the shell stays empty (also in the hands) | ROM `$01:96E1-9745` |
| Entering a shell | both on the ground, at least 8 px apart, facing the shell, shell empty: hop -32, 24 frames; if it then overlaps the shell (not moving up) it disappears into it and 16 frames later the shell walks again, facing the capybara | ROM `$01:A6D9-A777`, `$01:8A9B-8AD9`, `$01:9664-969B` |
| Shell upside down | the shell-less jabuti flips it first: shell hops at -32 (no enemy contact for 32 frames), the jabuti stands still for 32 frames | ROM `$01:A741-A759`, `$01:8A88` |

Approximations: the original keeps the sub-pixel part of the position when a
sprite lands, which ends a stunned shell's chain of small -8 hops after one or
two; here a landing slower than 16 right after a bounce stops it. The shaking
and peeking feet before a jabuti climbs out are placeholder art.

## Lapwing (flier) and the blue shell-less jabuti
The lapwing (quero-quero, original art) has the behavior of the reference
game's caped fliers (sprites `$71`-`$73`, main `$02:EB31`). Tweakers:
71: 10/80/0B/01/10/10, 72: 10/80/09/01/10/10, 73: 30/00/07/01/50/10.

| Value | Default | Source |
|---|---|---|
| Diver ($71/$72) | starts facing the capybara at x 24, y 40; y -1 every other frame while >= -16 (settles at -17) | ROM `$02:EB49-EB7D` |
| Take-off ($73) | runs 48 frames, x +1 per frame up to 24, hops at -48, then y +2 per frame until >= 20, then y decays 1 per frame to 0 | ROM `$02:EB8D-EBF8` |
| Kite carrier | a $73 on an even tile column (tweaker $1686 bit $40); a carrier shows a striped tail | ROM sprite init, tweaker `$07:F590` |
| Stomp on a carrier | the kite pops out (y -48, rises 48 frames and cannot be caught until it swings, $154C checked at `$01:C4BA`); the flier becomes the blue shell-less jabuti (sprite $02), y 0, x kept. Checked by Marcelo in the original: it keeps walking the way it flew | ROM `$02:EAF2`, feather spawn `$02:EADA` |
| Stomp on another flier | falls straight off the screen (status 2) | ROM stomp tweakers, `$01:A947-AA2F` |
| Blue shell-less jabuti | walks at 12 and stays on ledges: once in the air at an edge it turns back (8-frame turn pose), touched like any walker (not kicked away) | ROM `$01:88EC`, `$01:88F0` = 03 |
| Blue kicks what lies still | any sprite lying still (status 09) that touches sprites, not only shells (the green one only jumps into shells, numbers below $0F): both on the ground, at least 8 px apart, facing it: it stands 32 frames, then kicks it at 48 if it is still lying still less than 18 px away (no enemy contact for 8 frames). A shell slides; a stunned pill bug ($167A bit 4, can't slide like a shell) also hops at -32 and lies still again the next frame with a fresh stun timer | ROM `$01:A6D9-A71D`, `$01:8952-89B4`, `$01:A6D7`, HandleSprKicked -> `$01:AA0B` |
| Blue catches a sliding shell | a shell coming at its front is put 16 px ahead and nobody dies; on the ground both slow by 2 per frame (the shell's "slower than 32 stops" rule is skipped while held), a wall stops both; below 2 the shell lies still (a jabuti inside stays a full timer), then the kick rule above sends it back. Its ground push-down speed is dropped when it stops, so it does not hop: a hopping shell would knock out the jabuti, which never happens in the original | ROM `$01:A77C-A7C1`, `$01:8A15-8A87`, HandleSprKicked |

## Winged jabuti, jumping bromeliad and fire lily
Original art and names for the reference game's green bouncing flier
(sprite `$09`), jumping plant (`$4F`) and volcano plant (`$99`).

| Value | Default | Source |
|---|---|---|
| Winged jabuti | x 8 its way (0 against a wall), gravity 3 then -1 per frame; on landing it hops at -48 if placed on an odd tile row, else -80; a wall turns it; faces the capybara when placed | ROM GreenParaKoopa (to `$01:8CB7`), InitGrnBounceKoopa |
| Stomp on a winged jabuti | loses the wings (becomes the walking jabuti, y 0) | ROM `$01:A998` (SpriteToSpawn) |
| Bromeliad placement | centered on the 2-tile pipe, 1 px up, drawn behind the pipe | ROM InitPiranha (bank $01) |
| Bromeliad jump | waits until the capybara is not within 27 px (low byte of the X distance), then y -64, +2 per frame until -16 | ROM `$02:E13C-E176` |
| Bromeliad float | +1 every 4th frame up to 8; lands when its top point is in the top 5 px of a solid tile, then waits 64 frames | ROM `$02:E17F-E1A3`, `$01:93B0` |
| Not stompable (bromeliad, fire lily) | landing on them hurts; a spin jump bounces off without hurting them | ROM `$01:A8C9-A8E3` (tweaker $1656 bit 4) |
| Fire lily cycle | glow 64 frames (flashing), spit 64, rest 128; at spit timer $38 four sparks leave (none off screen) | ROM `$02:DFC9-DFFF` |
| Fire lily sparks | x 16, -16, 6, -6 and y -20, -20, -24, -24 from its top, 4 px in; through blocks; y +1 every 4th frame up to 24; while falling x ±8, switching every 8 frames; 1 x 1 box at (3, 3) hurts; gone off screen | ROM `$02:E071-E0C4`, VolcanoLotusFire, `$02:A519` |
| Embers | pass through the fire lily (tweaker $166E bit 4) | ROM fireball loop (FireRtLoopStart) |
| Kite spin vs sparks | the kite's spin (odd frames) puts out lily sparks in its box | ROM `$02:9631` |
| Kite spin vs bromeliad and lily | knocked out like walkers, but not within 8 frames of touching the capybara ($154C). Gameplay override: a spin jump landing on them bounces off and the kite never hurts them (checked in the original by Marcelo) | ROM `$02:93B0`, `$01:A886` |
| Turning on touch | an enemy that hurts the capybara turns to face it, except with tweaker $1686 bit 4: lapwings, the fire lily and the winged jabuti keep their direction | ROM `$01:A903` |

## Macaco (pitching and charging enemy)
Reference sprite $98 (Pitchin' Chuck), shared main ChucksMain `$02:C1F5`.
Tweakers: $1656=00, $1662=0D, $166E=0B, $167A=F9 (own player contact, every
frame), $1686=11, $190F=48 (takes 5 embers). Speeds in subpixels/frame.

| What | Value | Source |
|---|---|---|
| Contact box | sprite clipping $0D: x 0..15, from 4 px above its tile top, 16 tall | ROM `$03:B56C+` |
| Stomp | any touch with the feet (frame start) more than 4 px above its feet, rising or spinning too; bounce like a stomp; capybara pushed away at 32; 5 frames without contact ($1564) | ROM `$02:C79D-C80F` |
| Life | 3 stomps; stomps while dizzy only bounce. Embers count in the same counter ($1528): the 5th hit kills (y -48) | ROM `$02:C7E5`, `$02:A333` |
| Dizzy | 3 frames, then steps of 16, 16, 4, 8, 16, 24 frames; then waits 48 frames and rushes fast | ROM `$02:C74A-C793`, `$02:C743` |
| Kite spin, quake, bumped block | kills it at once (cannot be stunned) | ROM `$02:9404-94BD` |
| Movement | gravity +3 up to 64; ceiling: y 16; wall on the ground: jump at -64 (y moves twice that frame); rushing ($187B set) it breaks a spinner block and the one above instead; on the ground speeds reset each frame | ROM `$02:C25B-C32B` |
| Pitching | burst timer from x & $30: $7F, $BF, $FF, $DF (2, 4, 6, 5 nuts), runs at 7/8 speed; below $40 it rests; throws when timer & $1F = 6 (8 frames apart, not off screen vertically); faces the capybara every 64 frames | ROM `$02:C3CB-C439`, `$02:C3B3` |
| Pitcher jump | capybara's feet more than 32 px above its feet: y -56, timer $3E; y speed 0 while the timer is $20-$2F; throws at $26 | ROM `$02:C3D0-C45E` |
| Nut | 16 px past its left edge facing right (-8 facing left), at its tile top; x ±24, no gravity, through blocks; moves in its spawn frame; 1 x 1 box at (3, 3) hurts; the kite's spin knocks it away; gone when off screen ahead or vertically | ROM `$02:C466-C4B4`, Baseball `$02:A254`, `$02:A519`, `$02:9631` |
| Looking around | every 16 frames, capybara feet between 24 px above and 56 px below its feet: face it, rush fast; timer end: turn and rush slow | ROM `$02:C63B-C69D` |
| Rushing | 16 (slow) or 24 (fast); seeing the capybara ahead (feet 32 px above to 64 below) keeps it rushing 32 frames; then looks around 64-127 frames | ROM `$02:C6A7-C724` |

## Pipes
Actions follow the original's $89: action & 3 = direction (0 left, 1 right,
2 up, 3 down); 0-3 go in, 4-7 come out. Level entrance types 1-4 are the
coming-out actions 4-7.

| What | Value | Source |
|---|---|---|
| Vertical pipe end | enterable tiles $137/$138: down held standing on it, or up held with the head against it; the capybara's center must be 5 px left to 4 px right of the pipe's middle | ROM `$00:F3E9-F43E` ((x + 8) & 15 in 11-15 / 0-4) |
| Sideways pipe mouth | tile $13F: standing (the ground state at the start of the frame, `$72` copied to TempPlayerAir at `$00:E938`, so standing on a key counts and a mouth one tile up can be entered from on top of a key), facing and holding toward it, at the side point (7 px out, 6 px above the feet) | ROM `$00:F3C4`, `$00:EC4E`, `$00:E938` |
| Going in | vertical 32 frames; sideways (distance to the tile edge) * 2 + 32 frames; sprites frozen; then the screen's exit decides the destination | ROM `$00:F406`, `$00:F3D3`, `$00:D273` |
| Speed in a pipe | sideways 8 (0.5 px/frame), up/down 16 (1 px/frame); no input, behind the level | ROM `$00:D17B` PipeSpeed |
| Coming out | sideways 28 frames, up 30, down 15 small / 28 big; vertical exits centered on the pipe (x \| 8) | ROM `$00:A740-A770` |
| Screen exits | every pipe on a 256 px screen leads to that screen's exit: a level (its main entrance) or a secondary exit (level, position, entrance type) | ROM level data, `$05:D7F0-D83B`, tables `$05:F800-FE00` |

### Sprite loading (reference level)
Every other frame, the column at camera -$30 (scrolling left) or camera +256
+$20 (scrolling right) loads its sprites (ROM `$02:A7FC`). A sprite more than
$40 left or $30 right of the screen (measured from the left of its 16 px cell)
is erased. It can load again only if it was alive (status 8 and up: walking,
stunned, kicked); a dying one is gone for good (`$01:AC80`, load status
`$1938`). A sprite that turns into another keeps its entry (the original
changes the sprite number in the same slot, `$01:A998`): the blue walker a
stomped kite carrier becomes, erased off screen, lets the carrier load again. Sprites the level did not place are erased for good. A sprite held
in the mount's mouth and the key (`$167A` bit 2) are never erased. New sprites
reset physics interpolation, or they flash for a frame between the level
origin and their spot.

## Vines, hidden points and message blocks

| What | Value | Source |
|---|---|---|
| Vine block | bumped, it lets out a vine that rises 1 px/frame with no gravity; after 30 frames it stops at a solid block or the top of the level; every 16 px it leaves a vine tile | ROM `$01:C183` (sprite $79, timer $3E, checks below $20) |
| Climbing, start | not carrying; body and head on a vine; up or down held (in the air either; on the ground up) | ROM `$00:CD39` |
| Climbing | 16 (1 px/frame) up/down/sideways, no gravity; up needs the head on the vine, sideways and down need the body on it, else it lets go; up wins over down; a new jump press leaves at -80 (spin does nothing: only the jump button is read); landing ends it | ROM `$00:DB17`, `$00:EF60` |
| Climbing, facing | moving on the vine flips the facing every 8 frames (animation timer $1496 gets bit 3, flip when its low 3 bits are 0); shows after jumping off | ROM `$00:DC16`, timers `$00:C508` |
| Hidden 1-up points | tiles $6F-$72, seen only by the center point (8 px above the feet small or ducking, 14 big); point n is next: count up; the last one touched: nothing; any other: start over; all four: a 1-up from the capybara, popping at -64, collectable after 16 frames | ROM `$00:F28C`, `$00:E830`/`$00:E89C`, `$03:C2D9` |
| Hidden guava | touching an invisible spot (12 x 10, 3 px above its feet) pops a guava 15 px higher at -64, walking the way the capybara moves; collectable after 32 frames | ROM `$03:C30F` (sprite $C7) |
| Kite placed in a level | stays put while it touches a block; with nothing around it, it swings down from there; collectable at once | ROM InitPowerUp ($C2 = 1), `$01:C6ED` |
| Wall-run triangle | 45 degree ramp at the foot of a wall (surface 15 - x or x in the cell, at the center point) | ROM tiles $1B4/$1B5, slope types $0E/$0F, SlopeHeights |
| Wall run, start | standing on the ramp, facing the wall, center in the half next to it, \|X speed\| >= 35, not carrying or ducking | ROM `$00:F005`, `$00:EAB9` |
| Wall run | vertical move = X speed (up), X move goes on, no gravity or blocks; up the ramp until the feet reach the cell above, then X snaps next to the wall; a solid block along the body is hit and ends it; when the wall ends it goes on until the feet are in the upper half of a cell | ROM `$00:DC2D`, `$00:EAE9-EB40` |
| Butt slide | down held on a slope (the triangle) starts it; left/right or a jump end it; it goes on in the air | ROM `$00:EEEF` ($13ED = $1C), `$00:D6B1`, `$00:D7E4` |
| Belly slide | the kite form landing from a flight that is not a dive; left/right do nothing; a jump or the air end it | ROM `$00:EF99` ($13ED bit 7), `$00:D682` |
| Sliding speed | on the triangle toward 40 downhill at 0.5 per frame; elsewhere -1 per frame; stopped on flat ground ends the slide | ROM `$00:D692`, `$00:D742` (MarioAccel_ $78/$7A, $00:D535 $88/$89), `$00:EEE1` |
| Sliding into an enemy | knocks it out (falls off the screen), no hurt | ROM `$01:A8E6`, `$01:A847` |
| Falling off the wall | below 35, a jump, carrying, ducking or getting hurt: X speed 32 away from the wall, 8 px away, 8 (small) / 16 (big) px down, Y speed -32, in the air | ROM `$00:EB48` |
| Message block | solid; after its bump it shows one of the level's two messages (picked by x & 16); jump, spin or run closes it after 16 frames | ROM `$03:8D6F` (sprite $B9) |

## Anteater (mount)

The reference game's rideable mount (sprite $35) and its egg ($2C); names
and art are original.

| What | Value | Source |
|---|---|---|
| Egg from the block | leaves at -48, sprite gravity; landing: cracks 32 frames, then hatches | ROM `$02:8A0D`, `$01:9590`, `$01:F751` |
| Egg when an anteater is out | a 1-up instead | ROM `$02:89E1-89FB` |
| Hatching | anteater feet at the egg's; grows 64 frames, world and capybara frozen | ROM `$01:A2B5`, `$01:EC14` |
| Alone | hops: Y speed -16 every frame on the ground, wall-run triangles included (bottom center point on the ramp) | ROM `$01:ECEC-ECFC`, object clipping 5 `$01:9134` |
| Mounting | 8x8 saddle box (4 px in, 19 px below its top) touches the capybara's box; capybara in the air, falling, carrying nothing; speeds cleared, feet shared | ROM `$01:ED10-ED40`, `$01:EDCE` |
| Rider | 16 px higher; anteater 2 px ahead; head points 29 / 32 px (body 28 / 31: a point only hits a block once inside it, so a big rider fits under a block 32 px up), contact box 24 / 32 px, center point 19 / 22 px (small / big) | ROM `$01:EB48`, `$00:E89E` +$30, `$03:B65C` |
| Turning | other direction held: 16-frame timer, flips at 8; the capybara faces with it | ROM `$01:ED78`, `$01:EE6C` |
| Getting off | spin button: -96 in the air; on the ground -64, spin jump, 16 subpx/frame away; rider feet 4 px above the anteater's; the anteater takes the rider's X speed and keeps it until it lands (then hops in place) | ROM `$01:ED9E-EDCB`, `$00:D656`, `$01:ECE1` |
| Stomps while riding | like a spin jump (spiky tops bounce, others vanish) with the plain stomp bounce; enemies never hurt the rider | ROM `$01:A8D3`, `$01:A91F`, `$01:AA45`, `$01:A8FE` |
| Riding blocks | no spin jump, embers, kite spin, wall run, climbing or picking up | ROM `$00:D06E`, `$00:D087`, `$00:EAFE`, `$00:CD51`, `$01:AA61` |
| Kite while riding | no take-off: a P-speed jump climbs at the take-off speed while the window runs and jump is held, then floats down (no dive, quake or belly slide); knocked off by a hit, the window is still open, so it takes off as soon as it falls | ROM `$00:D7EE`, `$00:D8E7-D91B` |
| Hit | enemy box top at most 13 px below the body box (20x30 from 2 px left, 8 px down); sliding shells only toward it; stunned never; each enemy every other frame; 32 frames of grace after mounting | ROM `$01:F622-F70E` |
| After a hit | rider -64, no X speed, 48 frames blinking; anteater runs away at 24 | ROM `$01:F70E-F74B` (`$01:F726`) |
| Projectile on the rider | hits the anteater instead | ROM `$02:A46E` |
| Spring off a wall-run triangle | riding onto it facing the wall, center in the half next to the wall (any speed): Y speed -128, no landing | ROM `$00:F01A-F02D` |
| Tongue start | ridden, new run press, nothing in the mouth: timer 18 (-1 a frame); at 16 a 6-frame wait; then out (on the 9th frame counting the press) | ROM `$01:F1DF`, `$01:F309`, `$01:F0B1`, `$01:F1C2` |
| Tongue out and back | +3 a frame; at 32+ it holds 8 frames, then -4 a frame; the anteater cannot turn while it is out | ROM `$01:F314`, `$01:F332`, `$01:EB00` |
| Tongue tip | 8x4 px. High pose (in the air, up held, first frame): 22 px above the feet, from 11 + length px ahead of the center. Low pose (out, on the ground): 11 px up, from 16 + length | ROM `$01:F524`, tables `$01:F60A` / `$01:F61A` (pose 7 = low) |
| Catching | first sprite touched (status 8+); inedible ($1686 bit 0: the monkey) only bonks; caught: speeds 0, the tongue holds 10 frames and comes back; the sprite rides 15 / 20 + length px ahead, feet 12 / 1 px up (high / low) | ROM `TryEatSprite` `$01:F5DA-F609`, `$01:F4B2` |
| Back in the mouth | eaten for a coin; items collected instead ($167A bit 6, no coin); jabuti (any) and key kept ($1686 bit 1), a jabuti as an empty shell | ROM `$01:F344-F3F7`, `$01:F0D3` (`$05:B34A`) |
| Swallowing | kept sprite swallowed after 255 steps of 4 frames, with the coin | ROM `$01:F1A2` |
| Spitting | run press with something in the mouth: 16 px ahead, feet 16 px above the anteater's; kicked at 48, or stunned at 16 while ducking; Y speed 0; the tongue rests 16 frames | ROM `$01:F1F0-F2DF`, `DATA_01F301` |

## Key and keyhole

| What | Value | Source |
|---|---|---|
| Key | carryable, lies like a stunned walker but never wakes; picked up with run; its player contact runs every frame | ROM sprite $80: init status 9 `$01:8435`, StunKey, $167A = $3E |
| Key is solid | from above (feet 8+ px above its feet, falling): the capybara stands with its feet 15 px above the key's feet; from below (feet 24+ px below): pushed down at 16; at the sides: pushed out 1 px a frame, whole X speed cleared | ROM `$01:AAB7-AB45` |
| Letting go of the key | up: thrown up; left/right: kicked (slides like a kicked walker, $167A bit 4); no direction: dropped beside the capybara; no hop | ROM `$01:A015-A0A6` (sprites $15 and up) |
| Key and other sprites | no contact at all, both ways (a thrown key passes through enemies); lands with the low bounce table (at most -24) | ROM $1686 bit 3 at `$01:A421`, `$01:97D5` (table `$01:97AF`, no offset) |
| Key vs kite spin, quake, bumped block | ignored (tweaker $166E bit 5) | ROM `$02:93BE`, `$02:94DC` |
| Landing on a solid sprite | counts as ground: ends a spin jump or a flight | ROM `$00:EE1D` |
| Key landing | it keeps the subpixel Y it sank into the floor, so a small bounce can touch down a frame early and the bounces die out | ROM sprite Y fraction $14EC |
| Key in a wall | let go with its middle inside a block (e.g. spat by the anteater facing a wall): it uses the original's points instead of the body; standing still it checks one side point per frame (right on even, left on odd; 2 and 14 px into its cell, 8 px up) and a block there pushes it 4 px away, so inside a wall it shakes and stays; its bottom point in a block lands it on that block's top | ROM `$190F` bit 7, `$01:91BE`, `$01:9278`, SpriteObjClipping set 0 |
| Key jump | the key handles the capybara's contact in its own turn after its move: standing on a falling key, the capybara falls with it and can jump off | ROM `$01:AAB7` from the key's routine |
| Carrying through a pipe | what the capybara holds goes in and comes out with it | reference game |
| Keyhole with the key in the anteater's mouth | the riding capybara's own box opens it | ROM `$01:E1DB-E1F1` (`YoshiHasKey`, `$01:F15D`) |
| Keyhole | opens when the key in the capybara's hands touches its 1 x 2 px box (3 px right of its left edge, 7 px below its top): everything stops and the level ends through its secret exit | ROM `$01:E1C8-E239`, clipping 10 |

## Springboard (carryable)

| What | Value | Source |
|---|---|---|
| Springboard | moves, falls, lands, slides, is carried and let go like the key (same landing table, wall bounce, dropped with no direction); no contact with sprites; embers, kite spins, quakes and bumped blocks pass it; kept in the mount's mouth; the goal turns it into a coin | ROM sprite $2F `SpringBoard` `$01:E623`; $166E = 3A, $167A = BE, $1686 = 0A, $190F = C4, clipping 0 |
| Contact | d = sprite Y - player Y + 4 (ROM positions). d < 28: run picks it up, and the capybara is pushed 1 px out with the whole byte of its X speed cleared; d >= 28 and falling: squash timer 17; below and rising: Y speed 0 | ROM `$01:E6B0-E6EE`, `$01:AB31` |
| Squash | while the timer (16..1) runs the capybara stands on it, its feet 30 - DATA_01E61A[timer / 2] px (14, 11, 8, 8, 8, 10, 12, 13, 14) above the board's feet (18 px higher riding), whole byte of X speed cleared; timer < 7: Y speed -80, -128 with jump held, -128 and spin with spin held | ROM `$01:E640-E6AC`, tables `$01:E611`, `$01:E61A` |
| Double carry | the board's grab leaves the carrying flag ($1470) clear; the flag is set by other grabs at once and by each carried object in its own turn, and reset at each frame start to whether something was held. So an item touched after the board in the same frame (or before the board's first carried turn) is grabbed too; both are held and let go together. The board's (and key's) 1 px side push moves the position the next sprites check, and the box test uses whole pixels with touching edges counting, so walking slowly into two stacked boards grabs one, running in deeper can grab both | ROM `$01:E6D7`, `$01:AA42`, `$01:A111`, `$01:808C`, `$01:AB31`, `$03:B72B` |

The box (ROM `$0DC2`) keeps one item, shown on the HUD. It is cleared only
by a new game, so it survives a lost life.

| Event | Behavior | Source |
|---|---|---|
| Touching an item | the box gets, by item and form before the touch (small/big/kite/pepper): guava -/guava/guava/guava; pepper -/guava/kite/pepper; kite -/guava/kite/pepper. A new item replaces the old one | ROM `$01:C540` (ItemBoxSprite) |
| Select (Q / O / Back) | drops the item; checked every frame, also while the world is frozen | ROM `$00:C569-C58C` |
| Hurt while big, pepper or kite (not while flying) | drops the item | ROM `$00:F5F3` (PowerDown) |
| The dropped item | appears at the screen's middle column, 48 px below the top (sprite top-left at screen + $78, $20) | ROM `$02:8008` |
| Guava or pepper falling | 1 px per frame straight down through everything, hidden when frame & $0C is 0 (flicker), can be caught at once | ROM `$01:C383-C38D` |
| Kite falling | swings down like any kite (its routine ignores the drop flag) | ROM `$01:C6ED` |

## Forms (power-ups)
The capybara has three forms, matching the original's three relevant power
states (`$19`). Names and art are original.

| Form | Body (blocks) | Contact box (enemies, items) | Extra |
|---|---|---|---|
| Small | 12 x 14 | 12 x 12 at the feet | |
| Big (guava) | 12 x 24 | 12 x 26 at the feet | breaks spinner blocks with a spin jump |
| Pepper | same as big | same as big | spits embers with Run |
| Kite | same as big | same as big | slow fall, take-off, flight, kite spin (see "Kite form") |

Sources: contact boxes ROM `$03:B664` (offsets `$03:B65C`, heights `$03:B660`);
head points 16 px (small) and 24 px (big) above the feet, ROM `$00:E89C`/`$00:E8B4`.
The small body stays 14 px tall as in phase 1. The jump table is the same for
every form; a big capybara reaches one tile higher only because it is taller.

| Event | Behavior | Source |
|---|---|---|
| Guava while small | world frozen 47 frames, then big | ROM `$01:C561`, `$00:D156` |
| Guava while big, pepper or kite | no form change; a guava goes to the reserve box | ROM `$01:C56F` |
| Pepper (any form) | pepper form at once, world frozen 32 frames | ROM `$01:C5EC` |
| Kite (any form) | kite form at once (also from small), world frozen 24 frames | ROM `$01:C598-C5B5` |
| Hit while big or pepper | straight back to small, world frozen 47 frames, then 127 invulnerable frames | ROM `$00:F5B7-F628`, `$00:D140` |
| Hit while small | dies (the test room respawns it and takes a life) | ROM `$00:F606` |
| 100 coins | +1 life, counter back to 0 | |

While the world is frozen (`WorldClock`), enemies, items, blocks and embers
stand still, and the capybara keeps its speed for when the animation ends.

## Kite form
The flying power (the original's cape; here a paper kite, *pipa*, provisional
name). Code: `scripts/player/kite_cape.gd`. ROM `$00:D7E4-D94E` (vertical),
`$00:D6B1` (flight speed), `$00:D062` (spin), `$02:94F5` (spin hits).

| Rule | Value | Source |
|---|---|---|
| Normal gravity, all forms | a fall is capped at 64 *before* the gravity is added: fastest fall 70 (67 holding jump) | ROM `$00:D930-D94C` |
| Slow fall | a jump button held starts a 16-frame float timer; while it runs the fall is capped at 16 (rising is normal) | ROM `$00:D8FF-D924`, `$14A5` |
| Take-off window | a jump with a full P-meter starts an 80-frame timer (any form) | ROM `$00:D66C`, `$149F` |
| Take-off climb | kite form, P-jump, timer above 1, float active: rising speed pinned at -56 (also with a spin jump) | ROM `$00:D8EF`, table `$00:D7B9` |
| Flight start | in the air, falling, not carrying, not spinning, window open, run held: phase 1 | ROM `$00:D7E4-D822` |
| Phases | 1 nose up, 2-3 glide, 4-6 dive; one step per 8 frames (2 after a full-speed dive), at once when the input changes | ROM `$00:D824-D87E` |
| Phase input | back -> 1, forward -> 6, none -> 3 (from a dive: back down to 3), rising -> 1, run released -> 0 (flight ends) | tables `$00:D7D4`, `$00:D7CF` |
| Fall cap / gravity per phase 1-6 | 16/-12*, 48/1, 48/3, 56/4, 56/5, 64/6; climbs capped at -56 | tables `$00:D7C8`, `$00:D7A5` |
| *Pull-up | phase 1 adds -12 only while a dive's climb is left (fall speed / 8: 24+ -> -8, 48+ -> -12, 56+ -> -16, 64+ -> -56) and moving the way it faces; else +1 | ROM `$00:D94F`, `$00:D89C-D8C4`, table `$00:D7D9` |
| Flight speed | forward +4/frame up to 48; holding back does not turn; back + jump press -6 up to 8 backward; else unchanged | ROM `$00:D6B1-D6CB`, tables `$00:D345`/`$00:D535` (0x68/0x70) |
| Kite spin | a Run press (not ducking or spin jumping): 18 frames, facing alternates every 4 frames | ROM `$00:D062`, `$00:CF1C` |
| Spin hits | box 20 x 16 behind the capybara (2-22 px off center, lowest 16 px), enemies on odd frames: knocked over, hop -80; block point 8 px up alternating 2/14 px into the kite hits blocks | ROM `$00:D044`, `$02:9696`, `$02:9540` |
| Landing from flight | phase 5-6: quake (enemies standing on screen knocked over, 48-frame shake); else a belly slide (see Slides) | ROM `$00:EF99-EFB8`, `$02:9475` |
| Hit while flying | no power loss: the flight breaks into a spin jump, 48 invulnerable frames | ROM `$00:F5C9-F5D7` |
| Kite item | out of a block at -48, +1/frame for 44 frames, collectible after 8; then swings: X +-2 per frame to +-32; Y 16 swinging right, -4 swinging back, 14 past the middle; no block collision | ROM `$02:8A11`, `$01:C6ED-C73E` |

Gameplay options (on by default, `PlayerPhysics`, meant to become level
settings):
- `kite_turn_always_reverses`: each twirl in flight turns around once; a
  second press during a twirl turns back, so the kaizo double twirl keeps
  the flight's way. In the original the facing after the spin depends on the frame
  counter, so the turn-around is a coin toss.
- `kite_consistent_float`: the "8 frame float" patch (xHF01x): while jump is
  held the float timer is refilled to 8 every frame, so the fast fall always
  starts 6 frames after releasing jump (0-16 in the original).

### Embers (pepper form)
ROM `$00:FEB5-FF06` (spawn) and `$02:9FAF-A143` (motion and contact):

| Value | Default |
|---|---|
| Horizontal speed | 3 px/frame (48 subpx/frame) |
| Initial vertical speed | +48 (down) |
| Gravity / max fall | +4 / 48 |
| Bounce off flat ground | -48 |
| Touching a wall | put out |
| Leaving the screen | erased as soon as its left edge is off either side, its top above the screen or 16 px below it (`$02:A1A7`); no distance limit from the capybara |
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
| Spinner block break | big + spin jump landing on it: the block breaks, the capybara hops up at 48 and keeps spinning (no landing that frame) | ROM `$00:EE5C-EE76`, `$02:876F` |
| Bounce slots | 4, shared by every hit block (a bump holds one 8 frames, a spinner until it stops); with all taken a hit reuses one, cycling 3, 2, 1, 0 (a run of hits stops the oldest first): a spinner thrown out turns solid at once, a bump thrown out keeps its invisible solid tile; a spinner is solid (invisible) during its 8 bounce frames | ROM `$02:87A4-87B6` (`$18CD`), `$02:9082`, `$02:9090` |
| Inside a block | when a block turns solid around the body, points instead of the body: side point (6 px left or right of the middle, on the side of its cell the middle is in; 6 and 10/17 px above the feet) pushes 1 px a frame the other way unless the middle is 10 / 5 px into its cell, and stops a speed into it; head point (16 / 24 px up): a spinner is hit, another block pushes it down to just below it in the air (15 - depth px) or 1 px left on the ground when less than 9 px in; feet less than 8 px in land on top, deeper keep falling. With four spinners going, a fifth stops one around the capybara: re-hit, bounce block solid, pushed down into the next one, about a block a frame ("turn block zip"); inside a whole block it shakes 1 px each way | ROM `$00:EC4E`, `$00:EA0D`, `$00:E90A-E912`, `$00:ED0A-ED3B`, `$00:EE11`, `$00:E832`/`$00:E89E` |
| Block quake (hit from below or spin break) | touches items 4-5 frames after the hit, box 24 x 24 from 4 px left of / above the block; enemies on top of a broken block are bumped too | ROM `$02:8731`, `$02:9398`, `$02:9663` |
| Coin on top of a bumped block | collected (coin sprite, Y speed -48), but its cell becomes an invisible solid block, so one can walk on air there (only the plain coin tile $2B, only under a bounce block: a spinner's bounce, TurnBlockSpr, leaves the coin; not on a spin break). Level rule "No invisible block from a bumped coin" (off by default) leaves the cell empty | ROM `$02:9265`, `$02:931A`, InvisSldFromBncSpr `$02:91B8`, `$02:9356` |
| Item on a hit block | hops at -64, turns away from the capybara (X speed -8 if the capybara is at or right of it, +8 otherwise); the guava keeps walking at 16, the pepper does not move sideways | ROM `$02:94A2-94BE`, `$01:C3CD` |
| Head bonk | vertical speed set to 0 | ROM `$00:ED3B` |
| Item direction | always right | ROM `$07:F733` (clears direction), `$01:858B`, `$01:8DBB` |
| Item contact box | 16 x 16 | Approximation |
| Enemy on a bumped block | stunned upside down (full stun timer if it was walking or had something inside), hops at -64 and 8 away from the capybara; a shell-less jabuti dies | ROM `$02:9404-94BD` |

Rules:
- Only the block above the middle of the head is hit, like the original's single
  head point; the edge of the head counts only when nothing is above the middle.
- A **surprise block** holds a coin, a guava (`G`), or a power item (`P`): a guava
  when the capybara is small, a pepper otherwise. Once emptied it becomes a used block.
- A **spinner block** hit from below spins for 255 frames and lets everything
  through, then becomes solid again. Only four blocks bounce or spin at once:
  a fifth hit stops the oldest spinner. Only a big capybara landing on it with a
  spin jump breaks it with a small hop, so a stack is broken one hop at a time.
- A bumped block also curls up enemies standing on it and collects a coin tile
  right above it.
- Coin tiles are collected by touching them with the body.

## Level pieces
| Value | Default | Source |
|---|---|---|
| Tile classes | page 0 tiles never block (coins, decoration); $100-$110 stand on top only (ledge tops, clouds); $111-$16D solid | ROM `$00:EC8F-ECB9`, `$00:ED4C-ED62` |
| Raised ground | one-way top (`_`), the fill below has no collision; edge columns of some ledges are solid | ROM `$0D` OBJLedge (top $100, fill $3F), OBJLedgeEdges |
| Big coin | two tiles; counts one coin; the 5th and later in a level give a life | ROM `$00:F332-F35F`, `$00:F377` |
| Midway tape | touching it removes it, sets the checkpoint and makes a small capybara big at once (no animation) | ROM `$00:F2D8-F2EA` |
| Midway restart point | same entrance height, on the screen given by the level's entrance table | ROM `$05:D9F0` (`$05:F400` high nibble) |
| Level time | one second = 41 frames ($28, then below 0); stops while the world is frozen; at 0 the capybara dies | ROM `$00:8E1A-8E6A` |
| Goal tape | moves 1 px/frame, turns every 124 frames, starts going up; the goal counts when the player is in the tape's 16 px column and not below the tape's start height; touching box 48 x 32 from (-32, -8) breaks the tape | ROM `$01:C09E-C12C`, clipping $1E at `$03:B58A` |
| Goal: enemies to coins | living sprites on screen (not the key or power-ups, `$1686` bit 5) become 16 frames of smoke fixed on the screen, then a coin rising from -48, +2 a frame, collected by itself at 32; living sprites off screen, embers, nuts and sparks are erased (simplified: no points, no power-up for a carried sprite) | ROM `$00:FA80` TriggerGoalTape, `$00:FBCB` LvlEndSprCoins |
| After the goal | the capybara walks right for 256 frames, then the level restarts (simplified: no bonus count or fade) | ROM `$01:C0F1` (EndLevelTimer) |
| Level sides | the capybara cannot leave the level to the left or right | Approximation of the screen edges |

## Not in this phase
Swimming, slopes and more enemies are still to come.
