class_name PlayerPhysics
extends Resource
## Tunable movement constants for the capybara.
##
## Values reproduce the reference platformer's ROM data (see docs/PHYSICS.md for
## the source of each one). Units match the original so numbers compare 1:1:
##   - 1 pixel = 16 subpixels
##   - speeds are in subpixels per frame (physics runs at 60 Hz)
##   - horizontal speed is a 16-bit style value: SPEED_ONE (256) "raw" units are
##     one subpixel per frame. Only the whole part moves the capybara; the
##     fraction just accumulates, exactly like the original's speed:sub-speed pair.
##   - horizontal accelerations are in raw units (1/256 subpixel) per frame

## Raw units per subpixel/frame (the original's sub-speed byte).
const SPEED_ONE := 256
const SUBPIXELS_PER_PIXEL := 16.0
const FRAMES_PER_SECOND := 60.0

@export_group("Horizontal top speeds (subpixels/frame)")
## Walking cap. ROM table $00D535.
@export var walk_cap: int = 20
## Cap while holding run. ROM table $00D535.
@export var run_cap: int = 36
## Cap with run held and a full P-meter. ROM table $00D535.
@export var sprint_cap: int = 48

@export_group("Horizontal acceleration (raw units per frame)")
## Acceleration in the held direction (1.5 subpx/frame), on the ground and in
## the air, walking or running. ROM table $00D345. ($00D43D, 0.5, is the ice table.)
@export var ground_accel: int = 384
## Deceleration while the speed points against the held direction (skid on the
## ground, turnaround in the air) without the run button. ROM table $00D3D5.
@export var turn_decel_walk: int = 640
## Same, with the run button held. ROM table $00D3D5.
@export var turn_decel_run: int = 1280
## Ground deceleration with no direction held, and when above the current cap
## (this is what makes the speed oscillate just under the cap). ROM table $00D2CD.
@export var ground_friction: int = 256
## Air acceleration in the held direction. Same ROM entries as the ground.
@export var air_accel: int = 384
## Air deceleration with no direction held. None in the ROM ($00D764).
@export var air_friction: int = 0

@export_group("Jump and gravity (subpixels/frame)")
## Initial upward speed for a normal jump, indexed by speed band (see
## jump_speed_for). ROM table $00D2BD, even entries.
@export var jump_speeds: PackedInt32Array = PackedInt32Array([80, 82, 85, 87, 90, 92, 95, 97])
## Spin jump speeds (odd entries of $00D2BD), same speed bands.
@export var spin_jump_speeds: PackedInt32Array = PackedInt32Array([74, 76, 78, 80, 82, 85, 87, 90])
## Gravity while the jump button is held (rising or falling). ROM table $00D7A5.
@export var gravity_held: int = 3
## Gravity while the jump button is released. ROM table $00D7A5.
@export var gravity_released: int = 6
## Terminal falling speed.
@export var max_fall_speed: int = 64
## The original picks the jump speed from the whole part of the speed only, so a
## P-speed jump randomly gets the 47 or 48 band (the famous inconsistent 6-tile
## jump). When true, a jump at full P-speed always uses the sprint cap's band.
@export var consistent_p_speed_jump: bool = false

@export_group("Kite form")
## Frames after a P-speed jump in which the kite takes off (ROM $00:D66C,
## 0x50); 0: it never flies, it only glides.
@export var kite_takeoff_frames: int = 0x50
## Slow fall while a jump button is held (ROM $00:D8E7).
@export var kite_float_fall_speed: int = 16
## Flight speed forward (ROM $00:D8A5, 48).
@export var kite_flight_cap: int = 48
## Fastest climb, taking off and pulling up out of a dive (ROM 0xC8 = -56).
@export var kite_climb_speed: int = 56
## Quality-of-life change from the original: each twirl in flight turns the
## capybara around once (so two quick twirls keep the flight's way). In the original the facing after the spin
## depends on the frame counter, so the turn-around is a coin toss.
@export var kite_turn_always_reverses: bool = true
## Quality-of-life change from the original ("8 frame float" patch by xHF01x):
## while a jump button is held the slow-fall timer is refilled to 8 every
## frame, so after releasing it the fast fall always starts the same number of
## frames later. In the original the timer only refills when it runs out, so
## the delay is anywhere from 0 to 16 frames.
@export var kite_consistent_float: bool = true

@export_group("Blocks")
## Fix for a quirk of the original, off by default: a coin right above a
## bumped block is collected, but the original puts an invisible solid block
## in its place (ROM $02:931A: the bounce block's first frame finds coin tile
## $2B above and generates tile 09 there, InvisSldFromBncSpr $02:91B8).
## On, the coin's cell is left empty.
@export var bump_coin_leaves_no_block: bool = false
## The original's block duplication, on by default: an object thrown up while
## held against a block's side, with its top 1-2 px above the block's top,
## hits the block one tile higher, so a copy of it appears there (ROM
## `$01:95A6` takes the row from the sprite's Y, not from its top point; see
## PillBug._ceiling_hit_inside_block). Off, the touched block is hit.
@export var block_dupe: bool = true

@export_group("Enemy interaction (subpixels/frame)")
## Upward speed after stomping an enemy. ROM $01:AA33 (0xD0).
@export var stomp_bounce: int = 48
## Same, while a jump button is held. ROM $01:AA33 (0xA8).
@export var stomp_bounce_held: int = 88
## Small upward speed after destroying an enemy with a spin jump. ROM $01:A928 (0xF8).
@export var spin_kill_bounce: int = 8

@export_group("P-meter")
## Full P-meter value. Research doc section 2.5 (0x70).
@export var p_meter_max: int = 112
## Added every frame while running at top run speed on the ground.
@export var p_meter_gain: int = 2
## Removed every frame on the ground when not running at top run speed.
@export var p_meter_drain: int = 1
## Minimum whole speed that counts as "running at top speed" for the P-meter.
@export var p_meter_speed_threshold: int = 35

@export_group("Abilities (a drawn character may turn them off or add new ones)")
## Spin jump; off: the spin button jumps normally.
@export var can_spin: bool = true
## Run speeds and the P-meter; off: walking speed only (the button still carries).
@export var can_run: bool = true
@export var can_duck: bool = true
## Picking up shells, keys and springboards.
@export var can_carry: bool = true
@export var can_climb: bool = true
@export var can_wall_run: bool = true
@export var can_ride: bool = true
## Floating: holding jump while falling stops the fall for this many frames,
## once per jump (0 = off).
@export var float_frames: int = 0
## Jumps in the air before landing again (0 = off).
@export var air_jumps: int = 0
## Ducking this many frames on the ground charges a jump (0 = off) ...
@export var charge_frames: int = 0
## ... that starts at this speed (subpixels/frame).
@export var charge_jump_speed: int = 128

@export_group("Forgiveness (not in the original; set to 0 for pure behavior)")
## Frames after leaving a ledge during which a jump is still accepted.
@export var coyote_frames: int = 0
## Frames a jump press is remembered before landing.
@export var jump_buffer_frames: int = 0
## Max horizontal nudge (pixels) when the head clips a ceiling corner.
@export var corner_correction_px: int = 4


## Converts subpixels/frame to Godot pixels/second.
static func to_pixels_per_second(subpixels_per_frame: float) -> float:
	return subpixels_per_frame / SUBPIXELS_PER_PIXEL * FRAMES_PER_SECOND


## Whole subpixels/frame of a raw horizontal speed (the original's high byte).
static func whole_speed(raw_speed: int) -> int:
	return floori(raw_speed / float(SPEED_ONE))


## Initial jump speed (positive, subpixels/frame) for a whole horizontal speed.
## Same banding as the original: index = (abs(speed) >> 2) & 0xFE, i.e. bands of 8.
func jump_speed_for(whole_horizontal_speed: int, spin := false) -> int:
	var table := spin_jump_speeds if spin else jump_speeds
	var index := clampi(absi(whole_horizontal_speed) >> 3, 0, table.size() - 1)
	return table[index]
