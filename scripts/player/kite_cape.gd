class_name KiteCape
extends RefCounted
## The kite form's cape-like powers: slow fall, take-off, flight with dives and
## climbs, the kite spin that hits things behind the capybara, and the dive
## landing quake. One instance per capybara holds the state.
##
## Every rule follows the reference game's cape code (ROM bank 00 `$00:D7E4-
## D94E` for vertical motion, `$00:D6B1-D6CB` for flight speed, `$00:D062`
## for the spin, `$00:D044` and `$02:94F5-9696` for what the spin hits);
## the item, the form and the art are original.
##
## Flight phases (ROM `$1407`): 0 not flying, 1 nose up (climbs when it has
## built up speed in a dive), 2-3 gliding, 4-6 diving.

## Frames of the take-off window after a jump with a full P-meter (ROM
## `$00:D673`, `$149F` = 0x50).
const TAKEOFF_FRAMES := 0x50
## Slow-fall timer started while jump is held (ROM `$00:D909`, `$14A5`).
const FLOAT_FRAMES := 0x10
## Value the consistent-float option writes every frame while jump is held.
const CONSISTENT_FLOAT_FRAMES := 8
## Slow fall cap and the steady take-off climb (ROM table `$00:D7B9`).
const FLOAT_FALL_SPEED := 16
const TAKEOFF_CLIMB_SPEED := -56
## Kite spin length (ROM `$00:D073`, `$14A6` = 0x12).
const SPIN_FRAMES := 0x12
## Frames between flight phase steps (ROM `$00:D872`, `$14A4`), shorter after
## a full-speed dive.
const PUMP_FRAMES := 8
const PUMP_FRAMES_AFTER_FAST_DIVE := 2
## Fastest climb in flight (ROM `$00:D888`, 0xC8).
const FLIGHT_MAX_CLIMB := -56
## Per phase 0-6: fall speed cap (ROM `$00:D7C8`).
const PHASE_MAX_FALL: Array[int] = [1, 16, 48, 48, 56, 56, 64]
## Per phase 0-6: gravity added after the cap (ROM `$00:D7A5`, index phase + 3).
## Phase 1 only pulls up (-12) while a dive's speed is being paid back.
const PHASE_GRAVITY: Array[int] = [0, -12, 1, 3, 4, 5, 6]
## Climb limit earned by a dive, by fall speed / 8 (ROM `$00:D7D9`).
const DIVE_STAGE: Array[int] = [0, 0, 0, -8, -8, -8, -12, -16, -56, 2, 1]
## Phase targets and steps by input (ROM `$00:D7D4` and `$00:D7CF`):
## 0 pull back, 1 push forward, 2 glide (no direction), 3 rising or leaving a
## dive, 4 run released (the flight ends).
const PHASE_TARGET: Array[int] = [1, 6, 3, 1, 0]
const PHASE_STEP: Array[int] = [-1, 1, 1, -1, -1]
## Flight speed (ROM `$00:D6C3` -> tables `$00:D345` and `$00:D535` at the
## flight entries 0x68/0x70): forward 4 subpx/frame per frame up to 48; a jump
## press while holding back pushes 6 backward, up to 8 backward.
const FLIGHT_ACCEL_FORWARD := 0x400
const FLIGHT_ACCEL_BACK := 0x600
const FLIGHT_CAP_FORWARD := 48
const FLIGHT_CAP_BACK := 8
## Landing from phase 5 or 6 shakes the ground (ROM `$00:EFA0`, `$02:9475`):
## enemies standing on the ground on screen are knocked over.
const QUAKE_PHASE := 5
const QUAKE_FRAMES := 0x30
## Hop of things hit by the spin or the quake (ROM `$02:94A2`: 0xB0).
const HIT_HOP_SPEED := 80.0
## Kite hit box, relative to the capybara's feet and center, on the side
## behind it (ROM `$00:D034`/`$00:D03C` and `$02:9696`: 20 x 16 px, from 2 to
## 22 px off center, the lowest 16 px).
const HIT_BOX_NEAR := 2.0
const HIT_BOX_WIDTH := 20.0
const HIT_BOX_HEIGHT := 16.0
## Block points of the spin (ROM `$02:9540`, `$02:953C/953E`): 8 px above the
## feet, 2 px (even frames) or 14 px (odd frames) right of the kite's left
## edge, which is 4 px right of the center facing left, 20 px left of it
## facing right (ROM `$00:D034`, the player's X being 8 px left of center).
const BLOCK_POINTS_X: Array[float] = [2.0, 14.0]
const KITE_LEFT_EDGE: Array[float] = [-20.0, 4.0]
const BLOCK_POINT_Y := -8.0
## Invulnerability after a hit in flight (ROM `$00:F5D1`, 0x30).
const FLIGHT_HIT_FRAMES := 0x30

var takeoff_timer: int = 0
var float_timer: int = 0
var pump_timer: int = 0
var spin_timer: int = 0
var phase: int = 0
## Input class of the last phase step (ROM `$1408`).
var phase_input: int = 0
## Climb limit earned by the last dive (ROM `$1409`).
var dive_stage: int = 0
## Facing the current twirl ends with under the turn-around option.
var spin_end_facing: int = 1
## The kite spin ended this frame.
var spin_just_ended: bool = false
## The current kite spin happened at least partly in flight.
var spin_in_flight: bool = false


func reset() -> void:
	takeoff_timer = 0
	float_timer = 0
	pump_timer = 0
	spin_timer = 0
	phase = 0
	phase_input = 0
	dive_stage = 0


func is_flying() -> bool:
	return phase != 0


func is_spinning() -> bool:
	return spin_timer > 0


func is_diving() -> bool:
	return phase >= QUAKE_PHASE


## The original's timers count down at the start of the frame (ROM `$00:C508`).
## `refill_float` is the consistent-float option with a jump button held: the
## patch writes the timer before the game's own frame code runs.
func tick_timers(refill_float := false) -> void:
	if refill_float:
		float_timer = CONSISTENT_FLOAT_FRAMES
	spin_just_ended = spin_timer == 1
	takeoff_timer = maxi(takeoff_timer - 1, 0)
	float_timer = maxi(float_timer - 1, 0)
	pump_timer = maxi(pump_timer - 1, 0)
	spin_timer = maxi(spin_timer - 1, 0)


## A jump with a full P-meter opens the take-off window, whatever the form
## (ROM `$00:D66C`: only when the timer is not already running).
func on_p_speed_jump(frames: int = TAKEOFF_FRAMES) -> void:
	if takeoff_timer == 0:
		takeoff_timer = frames


## A run button press starts a kite spin, except while ducking or spin jumping
## (ROM `$00:D062-D07B`).
func try_spin(input: PlayerInput, capybara: Capybara) -> void:
	if not input.run_pressed or capybara.is_ducking or capybara.is_spinning:
		return
	# Each press is one twirl, which turns around once: a second press during
	# a twirl turns back (the kaizo double twirl keeps the flight's way).
	if spin_timer == 0:
		spin_end_facing = -capybara.view_facing
		spin_in_flight = false
	else:
		spin_end_facing = -spin_end_facing
	spin_in_flight = spin_in_flight or is_flying()
	spin_timer = SPIN_FRAMES


## Horizontal speed while flying (ROM `$00:D6B1-D6CB`): holding forward pushes
## at 4 up to 48; holding back does not turn, and only a jump press then pushes
## backward (6, up to 8). Nothing else changes the speed in the air.
func flight_horizontal(input: PlayerInput, capybara: Capybara) -> void:
	var dir := input.direction
	if dir == 0:
		return
	var accel := FLIGHT_ACCEL_FORWARD
	var cap := capybara.physics.kite_flight_cap
	if dir != capybara.facing:
		if not (input.jump_pressed or input.spin_pressed):
			return
		accel = FLIGHT_ACCEL_BACK
		cap = FLIGHT_CAP_BACK
	var whole := PlayerPhysics.whole_speed(capybara.x_raw)
	if whole * dir >= cap:
		# At or past the cap: friction toward zero (ROM `$00:D76B`).
		var friction := capybara.physics.ground_friction
		capybara.x_raw -= signi(capybara.x_raw) * mini(absi(capybara.x_raw), friction)
	else:
		capybara.x_raw += accel * dir


## Vertical speed for the kite form in the air (ROM `$00:D7E4-D94E`). Returns
## false when the normal gravity should run instead.
func apply_gravity(input: PlayerInput, capybara: Capybara, in_air: bool) -> bool:
	if phase == 0:
		if in_air and _can_take_off(capybara) and capybara.y_speed >= 0.0 and takeoff_timer != 0:
			_enter_flight(input, capybara)
		elif not in_air:
			return false
		else:
			return _float(input, capybara)
	else:
		_update_phase(input, capybara)
	if phase == 0:
		return _float(input, capybara)
	_flight_gravity(capybara)
	return true


## Never while carrying, spin jumping or riding (ROM `$00:D7EE`): on the
## anteater a running jump only floats and falls, so no dive, no quake and no
## belly slide; thrown off by a hit while the take-off window still runs, the
## capybara takes off as soon as it falls.
## A form whose take-off time is 0 only glides.
func _can_take_off(capybara: Capybara) -> bool:
	return capybara.physics.kite_takeoff_frames > 0 and capybara.carried == null and not capybara.is_spinning and capybara.mount == null


## Entering flight (ROM `$00:D813-D822`): ends the duck and the P-jump state,
## clears the dive record, then steps the phase as if gliding.
func _enter_flight(input: PlayerInput, capybara: Capybara) -> void:
	capybara.end_duck()
	capybara.end_p_jump()
	dive_stage = 0
	_record_dive(capybara)
	_step_phase(2, input)


## ROM `$00:D824-D87E`.
func _update_phase(input: PlayerInput, capybara: Capybara) -> void:
	if phase >= 2:
		_record_dive(capybara)
	var kind := phase_input
	if kind != 4:
		kind = 3
		if capybara.y_speed >= 0.0:
			var dir := input.direction
			if dir == 0:
				if phase < 4:
					kind = 2
			else:
				kind = 1 if dir == capybara.facing else 0
				if kind != phase_input:
					_step_phase(kind, input)
					return
	if pump_timer != 0:
		phase_input = kind
		return
	_step_phase(kind, input)


func _step_phase(kind: int, input: PlayerInput) -> void:
	if not input.run_held:
		kind = 4
	if phase != PHASE_TARGET[kind]:
		phase += PHASE_STEP[kind]
		pump_timer = PUMP_FRAMES_AFTER_FAST_DIVE if dive_stage == FLIGHT_MAX_CLIMB else PUMP_FRAMES
	phase_input = kind


## Keeps the strongest climb a dive has earned (ROM `$00:D94F`).
func _record_dive(capybara: Capybara) -> void:
	var index := mini(int(maxf(capybara.y_speed, 0.0)) >> 3, DIVE_STAGE.size() - 1)
	var stage := DIVE_STAGE[index]
	if stage < dive_stage:
		dive_stage = stage


## ROM `$00:D883-D8CA`: cap the speed for the phase, then add its gravity. In
## phase 1 the pull-up only works while the dive's climb is not used up and
## the capybara moves the way it faces; otherwise it glides like phase 2.
func _flight_gravity(capybara: Capybara) -> void:
	var y := capybara.y_speed
	if y < 0.0:
		y = maxf(y, -capybara.physics.kite_climb_speed)
	else:
		y = minf(y, PHASE_MAX_FALL[phase])
	var gravity_phase := phase
	if phase == 1:
		if dive_stage == 0:
			gravity_phase = 2
		else:
			if capybara.y_speed < 0.0 and capybara.y_speed < dive_stage:
				dive_stage = 0
			var whole := PlayerPhysics.whole_speed(capybara.x_raw)
			if whole == 0 or signi(whole) != capybara.facing:
				gravity_phase = 2
	capybara.y_speed = y + PHASE_GRAVITY[gravity_phase]


## Slow fall and the take-off climb (ROM `$00:D8E7-D94C`). Returns false when
## the normal gravity should run.
func _float(input: PlayerInput, capybara: Capybara) -> bool:
	var limit := capybara.physics.kite_float_fall_speed
	if capybara.is_p_jump():
		if takeoff_timer > 1:
			limit = -capybara.physics.kite_climb_speed
		else:
			takeoff_timer += 1
	var held := input.jump_held or input.spin_held
	if float_timer == 0:
		if not held:
			return false
		float_timer = FLOAT_FRAMES
	var y := capybara.y_speed
	if y < 0.0 and (limit >= 0 or y < limit):
		return false
	if limit <= y:
		capybara.y_speed = limit
		return true
	return false


## Things the kite hits while spinning (ROM `$02:94F5`): enemies on odd frames,
## and one block point per frame.
func hit_things(capybara: Capybara, frame: int) -> void:
	var feet := capybara.global_position
	var behind := -capybara.facing
	if frame & 1:
		var near := feet.x + behind * HIT_BOX_NEAR
		var far := feet.x + behind * (HIT_BOX_NEAR + HIT_BOX_WIDTH)
		var box := Rect2(minf(near, far), feet.y - HIT_BOX_HEIGHT, HIT_BOX_WIDTH, HIT_BOX_HEIGHT)
		for node in capybara.get_tree().get_nodes_in_group(&"enemies"):
			var bug := node as PillBug
			if bug != null and bug.mode not in [PillBug.Mode.CARRIED, PillBug.Mode.DEAD] \
					and box.intersects(bug.get_contact_rect(), true) and not _spin_lands_on(capybara, bug) and bug.is_bumpable():
				bug.bump_from_below(feet.x, HIT_HOP_SPEED)
		for node in capybara.get_tree().get_nodes_in_group(&"sparks"):
			# Lily sparks and thrown nuts (extended sprites from 2 up).
			if node.has_method(&"put_out") and box.intersects(node.call(&"get_hit_rect"), true):
				node.call(&"put_out")
	var level := capybara.get_tree().get_first_node_in_group(&"level") as AsciiLevel
	if level == null:
		return
	var edge := KITE_LEFT_EDGE[0 if capybara.facing > 0 else 1]
	var point := feet + Vector2(edge + BLOCK_POINTS_X[frame & 1], BLOCK_POINT_Y)
	var cell := level.cell_at(point)
	if level.is_hittable(cell):
		level.hit_from_below(cell, capybara)


## Landing while flying (ROM `$00:EF99-EFB8`). Returns true for a quake.
func land() -> bool:
	var quake := phase >= QUAKE_PHASE
	phase = 0
	return quake


## Gameplay override (checked by Marcelo in the original): a spin jump that
## comes down on an enemy that cannot be stomped bounces off it and the kite
## does not hurt it. Read literally, the ROM's cape box is also active in spin
## jumps (lbl14A2Not0, bank $00) and checks enemies on odd frames, while the
## contact that would protect the enemy ($154C = 8 at $01:A886) runs only
## every other frame, so the kite could win half the time; it never does.
static func _spin_lands_on(capybara: Capybara, bug: PillBug) -> bool:
	return capybara.is_spinning and not bug.can_be_stomped() \
			and capybara.global_position.y - Capybara.STOMP_FEET_DEPTH <= bug.get_contact_rect().position.y


## The dive quake (ROM `$02:9475`): enemies standing on the ground inside
## `screen` are knocked over and hop away.
static func quake(capybara: Capybara, screen: Rect2) -> void:
	for node in capybara.get_tree().get_nodes_in_group(&"enemies"):
		var bug := node as PillBug
		if bug == null or bug.mode in [PillBug.Mode.CARRIED, PillBug.Mode.DEAD] or not bug.is_on_floor() or not bug.is_bumpable():
			continue
		if screen.has_area() and not screen.has_point(bug.global_position):
			continue
		bug.bump_from_below(capybara.global_position.x, HIT_HOP_SPEED)


## The kite form wears a paper kite (pipa) on its back. Flying, the kite opens
## up over the capybara; gliding down it tilts with the dive.
func draw(canvas: CanvasItem, f: float, top: float, falling: bool, frame: int) -> void:
	var paper := Color("#f2b632")
	var stripe := Color("#2f9e5b")
	var stick := Color("#6e4a2b")
	var center := Vector2(-f * 6.0, top + 6.0)
	var half := Vector2(5.0, 6.0)
	if is_flying():
		center = Vector2(-f * 2.0, top - 3.0)
		half = Vector2(9.0, 4.0 + phase * 0.5)
	elif falling:
		center.y -= 2.0  # Caught by the air while falling.
	var tip := center + Vector2(0, -half.y)
	var tail := center + Vector2(0, half.y)
	var back := center + Vector2(-f * half.x, 0)
	var front := center + Vector2(f * half.x, 0)
	canvas.draw_colored_polygon(PackedVector2Array([tip, front, tail, back]), paper)
	canvas.draw_colored_polygon(PackedVector2Array([tip, front, center]), stripe)
	canvas.draw_colored_polygon(PackedVector2Array([tail, back, center]), stripe)
	canvas.draw_line(tip, tail, stick, 1.0)
	canvas.draw_line(back, front, stick, 1.0)
	var wave := 1.5 if (frame / 6) % 2 == 0 else -1.5
	canvas.draw_line(tail, tail + Vector2(-f * 3.0, 3.0 + wave), Color("#d8382c"), 1.0)
