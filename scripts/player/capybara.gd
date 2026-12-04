class_name Capybara
extends CharacterBody2D
## The player character.
##
## Movement is simulated in the reference platformer's units (subpixels per
## frame, see PlayerPhysics) once per physics tick, then converted to Godot's
## pixels per second for move_and_slide(). The physics tick rate is locked to
## 60 Hz in project settings so one tick equals one reference frame.

signal jumped
signal landed
signal p_speed_changed(active: bool)

enum State { IDLE, WALK, RUN, SPRINT, SKID, JUMP, FALL }
enum SpeedMode { WALK, RUN, SPRINT }

const BODY_SIZE := Vector2(12, 14)

@export var physics: PlayerPhysics = PlayerPhysics.new()

## When set, movement reads this instead of polling Input (used by tests,
## replays and future touch controls).
var scripted_input: PlayerInput = null

## Horizontal speed in subpixels/frame (positive = right).
var x_speed: float = 0.0
## Vertical speed in subpixels/frame (positive = down).
var y_speed: float = 0.0
var p_meter: int = 0
var facing: int = 1
var state: State = State.IDLE
var speed_mode: SpeedMode = SpeedMode.WALK

var _frame: int = 0
var _coyote_timer: int = 0
var _jump_buffer_timer: int = 0
var _was_on_floor: bool = false


func _ready() -> void:
	floor_snap_length = 4.0
	floor_max_angle = deg_to_rad(50.0)
	queue_redraw()


func _physics_process(_delta: float) -> void:
	var input := scripted_input if scripted_input != null else PlayerInput.from_actions()
	step(input)


## Advances the simulation by exactly one frame.
func step(input: PlayerInput) -> void:
	_frame += 1
	var on_floor := is_on_floor()

	_update_timers(input, on_floor)
	_update_horizontal(input, on_floor)
	_update_p_meter(input, on_floor)
	_try_jump()
	_apply_gravity(input)

	velocity = Vector2(
		PlayerPhysics.to_pixels_per_second(x_speed),
		PlayerPhysics.to_pixels_per_second(y_speed)
	)
	_try_corner_correction()
	move_and_slide()
	_resolve_collisions()
	_update_state(input)
	queue_redraw()


func is_p_speed() -> bool:
	return p_meter >= physics.p_meter_max


func _update_timers(input: PlayerInput, on_floor: bool) -> void:
	if on_floor:
		_coyote_timer = physics.coyote_frames
	elif _coyote_timer > 0:
		_coyote_timer -= 1

	if input.jump_pressed:
		_jump_buffer_timer = physics.jump_buffer_frames
	elif _jump_buffer_timer > 0:
		_jump_buffer_timer -= 1


func _current_top_speed(input: PlayerInput, on_floor: bool) -> float:
	if input.run_held and is_p_speed():
		speed_mode = SpeedMode.SPRINT
	elif input.run_held:
		speed_mode = SpeedMode.RUN
	elif on_floor:
		speed_mode = SpeedMode.WALK
	# In the air without the run button the capybara keeps its previous mode
	# downgraded to at most RUN, so releasing run mid-jump does not brake hard.
	elif speed_mode == SpeedMode.SPRINT:
		speed_mode = SpeedMode.RUN

	var table: PackedFloat32Array
	match speed_mode:
		SpeedMode.SPRINT:
			table = physics.sprint_speeds
		SpeedMode.RUN:
			table = physics.run_speeds
		_:
			table = physics.walk_speeds
	return table[_frame % table.size()]


func _update_horizontal(input: PlayerInput, on_floor: bool) -> void:
	var top_speed := _current_top_speed(input, on_floor)
	var dir := input.direction

	if dir == 0:
		var friction := physics.ground_friction if on_floor else physics.air_friction
		x_speed = move_toward(x_speed, 0.0, friction)
		return

	# The capybara always turns to face the held direction, on the ground and in
	# the air; momentum is handled separately below.
	facing = dir
	var moving_against := x_speed != 0.0 and signf(x_speed) != dir

	if moving_against:
		var decel := physics.skid_decel if on_floor else physics.air_accel
		x_speed += dir * decel
		return

	var speed := absf(x_speed)
	var accel := physics.ground_accel if on_floor else physics.air_accel
	if absf(speed - top_speed) <= physics.oscillation_snap:
		speed = top_speed
	elif speed < top_speed:
		speed = minf(speed + accel, top_speed)
	elif on_floor:
		# Faster than allowed (e.g. lost P-speed): bleed speed off gradually.
		speed = maxf(speed - physics.ground_friction, top_speed)
	x_speed = speed * dir


func _update_p_meter(input: PlayerInput, on_floor: bool) -> void:
	if not on_floor:
		return  # The meter is frozen while airborne.
	var was_full := is_p_speed()
	var running_flat_out := input.run_held and input.direction != 0 \
		and signf(x_speed) == input.direction \
		and absf(x_speed) >= physics.p_meter_speed_threshold
	if running_flat_out:
		p_meter = mini(p_meter + physics.p_meter_gain, physics.p_meter_max)
	else:
		p_meter = maxi(p_meter - physics.p_meter_drain, 0)
	if was_full != is_p_speed():
		p_speed_changed.emit(is_p_speed())


func _try_jump() -> void:
	if _jump_buffer_timer <= 0 or _coyote_timer <= 0:
		return
	y_speed = -physics.jump_speed_for(x_speed)
	_jump_buffer_timer = 0
	_coyote_timer = 0
	jumped.emit()
	# A buffered jump fires even if the button is already released; the dual
	# gravity then turns it into a short hop, which is the expected behavior.


func _apply_gravity(input: PlayerInput) -> void:
	var rising_with_jump_held := input.jump_held and y_speed < 0.0
	var gravity := physics.gravity_held if rising_with_jump_held else physics.gravity_released
	y_speed = minf(y_speed + gravity, physics.max_fall_speed)


## Nudges the capybara sideways when only the edge of its head would hit a
## ceiling, so near-misses do not kill the jump ("corner boost").
func _try_corner_correction() -> void:
	if y_speed >= 0.0 or physics.corner_correction_px <= 0:
		return
	var motion := Vector2(0.0, PlayerPhysics.to_pixels_per_second(y_speed) / PlayerPhysics.FRAMES_PER_SECOND)
	var collision := KinematicCollision2D.new()
	if not test_move(global_transform, motion, collision):
		return
	if collision.get_normal().y < 0.5:
		return  # Not a ceiling.
	for offset in range(1, physics.corner_correction_px + 1):
		for side in [1, -1]:
			var shift := Vector2(offset * side, 0.0)
			if test_move(global_transform, shift):
				continue
			if not test_move(global_transform.translated(shift), motion):
				global_position += shift
				return


func _resolve_collisions() -> void:
	var on_floor := is_on_floor()
	if on_floor and y_speed > 0.0:
		y_speed = 0.0
	if is_on_ceiling() and y_speed < 0.0:
		y_speed = 0.0
	if is_on_wall() and x_speed != 0.0:
		var normal := get_wall_normal()
		if signf(normal.x) == -signf(x_speed):
			x_speed = 0.0
	if on_floor and not _was_on_floor:
		landed.emit()
	_was_on_floor = on_floor


func _update_state(input: PlayerInput) -> void:
	if not is_on_floor():
		state = State.JUMP if y_speed < 0.0 else State.FALL
	elif input.direction != 0 and x_speed != 0.0 and signf(x_speed) != input.direction:
		state = State.SKID
	elif x_speed == 0.0:
		state = State.IDLE
	elif is_p_speed() and input.run_held:
		state = State.SPRINT
	elif absf(x_speed) > physics.walk_speeds[0] + physics.oscillation_snap:
		state = State.RUN
	else:
		state = State.WALK


## Placeholder art: an original, blocky capybara drawn with primitives.
func _draw() -> void:
	var body_color := Color("#9a6a3f")
	var dark := Color("#6e4a2b")
	if is_p_speed():
		body_color = Color("#c98a4b")
	var f := float(facing)
	var origin := Vector2(-BODY_SIZE.x / 2.0, -BODY_SIZE.y)
	# Body.
	draw_rect(Rect2(origin + Vector2(0, 3), Vector2(BODY_SIZE.x, BODY_SIZE.y - 5)), body_color)
	# Head, snout, ear and eye on the facing side.
	draw_rect(Rect2(Vector2(f * 3.0 - 3.0, -BODY_SIZE.y - 1), Vector2(6, 7)), body_color)
	draw_rect(Rect2(Vector2(f * 6.0 - 1.5, -BODY_SIZE.y + 2), Vector2(3, 3)), dark)
	draw_rect(Rect2(Vector2(f * 1.0 - 1.0, -BODY_SIZE.y - 2), Vector2(2, 2)), dark)
	draw_rect(Rect2(Vector2(f * 4.0 - 0.5, -BODY_SIZE.y + 1), Vector2(1, 1)), Color.BLACK)
	# Legs.
	var walking := state in [State.WALK, State.RUN, State.SPRINT]
	var lift := 1.0 if walking and (_frame / 4) % 2 == 0 else 0.0
	draw_rect(Rect2(Vector2(-5, -2 - lift), Vector2(3, 2)), dark)
	draw_rect(Rect2(Vector2(2, -2 - (1.0 - lift if walking else 0.0)), Vector2(3, 2)), dark)
