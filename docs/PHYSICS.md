# Movement physics

The capybara's movement reproduces the *feel* of classic 16-bit platformer
physics. Game mechanics are not copyrightable; everything audiovisual in this
project is original.

## Units

Movement is simulated in the reference game's native units and converted to
Godot units only when calling `move_and_slide()`:

| Concept | Unit |
|---|---|
| Position | 1 pixel = 16 subpixels |
| Speed | subpixels per frame |
| Acceleration | subpixels per frame per frame |
| Frame | one physics tick; physics is locked to **60 Hz** |

`PlayerPhysics.to_pixels_per_second()` converts: `px/s = subpx/frame / 16 * 60`.
For example, walking at 24 subpx/frame is 1.5 px/frame, or 90 px/s.

Rendering stays smooth on high refresh rate screens through Godot's physics
interpolation (enabled in project settings).

## Where each value comes from

All values live in `scripts/player/player_physics.gd` and are editable in the
inspector. "Research doc" refers to the project's knowledge base, section 2.

| Value | Default | Source |
|---|---|---|
| Walk top speeds (5-frame cycle) | 24, 23, 24, 23, 25 | Research doc 2.2 (verified) |
| Run top speeds | 36, 35, 36, 35, 37 | Research doc 2.2 (verified) |
| Sprint top speeds | 48, 47, 48, 47, 49 | Research doc 2.2 (verified) |
| Air acceleration | 1.5 (384 / 256) | Research doc 2.3 (verified) |
| P-meter max | 112 | Research doc 2.5 (verified) |
| Jump speeds by horizontal speed | 80, 82, 85, 88, 90, 92, 95, 97 | Community documentation, **to verify** |
| Gravity, jump held while rising | 3 | Community documentation, **to verify** |
| Gravity, otherwise | 6 | Community documentation, **to verify** |
| Max fall speed | 64 | Community documentation, **to verify** |
| P-meter gain / drain per frame | +2 / -1 | Community documentation, **to verify** |
| Ground acceleration | 1.5 | Placeholder, tune by feel |
| Skid deceleration | 5.0 | Placeholder, tune by feel |
| Ground friction | 1.0 | Placeholder, tune by feel |
| Coyote time | 6 frames | Research doc 4.1 |
| Jump buffer | 6 frames | Research doc 4.1 |
| Corner correction | 4 px | Placeholder |

Note: the research doc says air acceleration is "significantly lower than on
the ground", but it does not give the ground value. The placeholder ground
acceleration should be checked against the detailed physics study before
tuning.

## How each mechanic works

### Speed oscillation
The top speed is not constant: it is read from a 5-entry table indexed by the
frame counter. While the direction is held at top speed, the speed snaps to the
table value every frame, producing the exact 23/24/25 (walk), 35/36/37 (run) and
47/48/49 (sprint) pattern. This subtle jitter is part of the characteristic
feel.

### Speed modes
- **Walk:** no run button.
- **Run:** run button held.
- **Sprint:** run button held *and* the P-meter is full.

### P-meter
While on the ground, holding run and moving at least 35 subpx/frame in the held
direction, the meter gains 2 per frame (full at 112, about one second). Otherwise
it drains by 1 per frame. The meter is frozen in the air, so a jump keeps
P-speed.

### Variable jump (dual gravity)
The initial jump speed grows with horizontal speed (faster runs jump higher).
While the jump button is held and the capybara is rising, gravity is 3; when
the button is released or the capybara starts falling, gravity is 6. Releasing
early therefore cuts the jump short.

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

## Not in this phase
Cape flight, swimming, slopes, power-ups and enemies are planned for phase 2.
