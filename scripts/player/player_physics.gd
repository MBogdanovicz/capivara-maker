class_name PlayerPhysics
extends Resource
## Tunable movement constants for the capybara.
##
## All speeds are expressed in the reference platformer's native units so the
## numbers can be compared 1:1 with the research document:
##   - 1 pixel = 16 subpixels
##   - speeds are in subpixels per frame (the game runs physics at 60 Hz)
##   - accelerations are in subpixels per frame per frame
##
## See docs/PHYSICS.md for where each value comes from and how confident we are
## in it. Values marked "placeholder" are tuning starting points, not research
## data.

const SUBPIXELS_PER_PIXEL := 16.0
const FRAMES_PER_SECOND := 60.0

@export_group("Horizontal top speeds (5-frame oscillation)")
## Top speed while walking. Source: research doc section 2.2.
@export var walk_speeds: PackedFloat32Array = PackedFloat32Array([24, 23, 24, 23, 25])
## Top speed while holding the run button. Source: research doc section 2.2.
@export var run_speeds: PackedFloat32Array = PackedFloat32Array([36, 35, 36, 35, 37])
## Top speed once the P-meter is full. Source: research doc section 2.2.
@export var sprint_speeds: PackedFloat32Array = PackedFloat32Array([48, 47, 48, 47, 49])

@export_group("Horizontal acceleration")
## Acceleration on the ground while holding a direction. Placeholder.
@export var ground_accel: float = 1.5
## Deceleration on the ground when holding the opposite direction (skid). Placeholder.
@export var skid_decel: float = 5.0
## Deceleration on the ground with no direction held. Placeholder.
@export var ground_friction: float = 1.0
## Acceleration in the air. 384 / 256 = 1.5. Source: research doc section 2.3.
@export var air_accel: float = 1.5
## Deceleration in the air with no direction held (0 = keep momentum). Placeholder.
@export var air_friction: float = 0.0
## When speed is above the current top speed by at most this much, it snaps to
## the top speed. This is what makes the 5-frame oscillation pattern exact.
@export var oscillation_snap: float = 2.0

@export_group("Jump and gravity")
## Initial upward speed, indexed by abs(horizontal speed) / 8. Community-documented,
## to be verified against the physics study doc.
@export var jump_speeds: PackedFloat32Array = PackedFloat32Array([80, 82, 85, 88, 90, 92, 95, 97])
## Gravity while the jump button is held and the capybara is rising (dual gravity).
@export var gravity_held: float = 3.0
## Gravity when the jump button is released or the capybara is falling.
@export var gravity_released: float = 6.0
## Terminal falling speed.
@export var max_fall_speed: float = 64.0

@export_group("P-meter")
## Full P-meter value. Source: research doc section 2.5 (0x70).
@export var p_meter_max: int = 112
## Added every frame while running at top run speed on the ground.
@export var p_meter_gain: int = 2
## Removed every frame on the ground when not running at top run speed.
@export var p_meter_drain: int = 1
## Minimum speed that counts as "running at top speed" for the P-meter.
@export var p_meter_speed_threshold: float = 35.0

@export_group("Forgiveness")
## Frames after leaving a ledge during which a jump is still accepted.
@export var coyote_frames: int = 6
## Frames a jump press is remembered before landing.
@export var jump_buffer_frames: int = 6
## Max horizontal nudge (pixels) when the head clips a ceiling corner.
@export var corner_correction_px: int = 4


## Converts subpixels/frame to Godot pixels/second.
static func to_pixels_per_second(subpixels_per_frame: float) -> float:
	return subpixels_per_frame / SUBPIXELS_PER_PIXEL * FRAMES_PER_SECOND


## Converts Godot pixels/second to subpixels/frame.
static func to_subpixels_per_frame(pixels_per_second: float) -> float:
	return pixels_per_second * SUBPIXELS_PER_PIXEL / FRAMES_PER_SECOND


## Returns the initial jump speed (positive number, subpixels/frame) for a given
## horizontal speed.
func jump_speed_for(horizontal_speed: float) -> float:
	var index := clampi(int(absf(horizontal_speed) / 8.0), 0, jump_speeds.size() - 1)
	return jump_speeds[index]
