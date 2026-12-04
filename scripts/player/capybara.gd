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
## Touched an enemy the wrong way. The level decides what happens (respawn for now).
signal hurt

enum State { IDLE, WALK, RUN, SPRINT, SKID, JUMP, FALL, SPIN }
enum SpeedMode { WALK, RUN, SPRINT }

const BODY_SIZE := Vector2(12, 14)
## Box used against enemies, sitting at the feet. Same as the original's small
## character clipping (ROM $03:B664): 12x12.
const CONTACT_SIZE := Vector2(12, 12)
## Frames an enemy ignores the capybara after any contact (ROM $01:A886).
const CONTACT_COOLDOWN_FRAMES := 8
const INVULNERABLE_FRAMES := 60

@export var physics: PlayerPhysics = PlayerPhysics.new()

## When set, movement reads this instead of polling Input (used by tests,
## replays and future touch controls).
var scripted_input: PlayerInput = null

## Horizontal speed in raw units (PlayerPhysics.SPEED_ONE = 1 subpixel/frame),
## positive = right. Like the original's speed:sub-speed pair, only the whole
## part (x_speed) moves the capybara; the fraction only accumulates.
var x_raw: int = 0
## Whole horizontal speed in subpixels/frame (the original's $7B).
var x_speed: float:
	get:
		return float(PlayerPhysics.whole_speed(x_raw))
	set(value):
		x_raw = roundi(value * PlayerPhysics.SPEED_ONE)
## Vertical speed in subpixels/frame (positive = down).
var y_speed: float = 0.0
var p_meter: int = 0
var facing: int = 1
var state: State = State.IDLE
var speed_mode: SpeedMode = SpeedMode.WALK
## True from a spin jump until landing.
var is_spinning: bool = false
## The object being carried (held with the run button), if any.
var carried: PillBug = null

var _frame: int = 0
var _coyote_timer: int = 0
var _jump_buffer_timer: int = 0
var _was_on_floor: bool = false
var _buffered_spin: bool = false
var _frame_start_y: float = 0.0
var _invulnerable: int = 0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 4.0
	floor_max_angle = deg_to_rad(50.0)
	queue_redraw()


func _physics_process(_delta: float) -> void:
	var input := scripted_input if scripted_input != null else PlayerInput.from_actions()
	step(input)


## Advances the simulation by exactly one frame. Order follows the original:
## horizontal speed, jump, then move by the current speeds, then gravity.
func step(input: PlayerInput) -> void:
	_frame += 1
	_frame_start_y = global_position.y
	var on_floor := is_on_floor()

	_update_timers(input, on_floor)
	_update_horizontal(input, on_floor)
	_update_p_meter(input, on_floor)
	_try_jump()

	var move_y := y_speed
	if on_floor and move_y == 0.0:
		# Push into the floor so contact is kept; the floor blocks the motion.
		move_y = physics.gravity_released
	velocity = Vector2(
		PlayerPhysics.to_pixels_per_second(x_speed),
		PlayerPhysics.to_pixels_per_second(move_y)
	)
	_try_corner_correction()
	move_and_slide()
	_apply_gravity(input)
	_resolve_collisions()
	_update_carry(input)
	_check_enemy_contacts(input)
	if _invulnerable > 0:
		_invulnerable -= 1
	_update_state(input)
	queue_redraw()


func is_p_speed() -> bool:
	return p_meter >= physics.p_meter_max


## Clears all motion state, e.g. after a respawn.
func reset_state() -> void:
	x_raw = 0
	y_speed = 0.0
	p_meter = 0
	is_spinning = false
	if carried != null and is_instance_valid(carried):
		carried.release(&"drop", facing, 0.0)
	carried = null
	_invulnerable = INVULNERABLE_FRAMES
	reset_physics_interpolation()


func _update_timers(input: PlayerInput, on_floor: bool) -> void:
	if on_floor:
		_coyote_timer = physics.coyote_frames
	elif _coyote_timer > 0:
		_coyote_timer -= 1

	if input.jump_pressed or input.spin_pressed:
		_jump_buffer_timer = physics.jump_buffer_frames
		_buffered_spin = input.spin_pressed and not input.jump_pressed
	elif _jump_buffer_timer > 0:
		_jump_buffer_timer -= 1


## The cap follows the run button on the ground and in the air alike: releasing
## run mid-jump while holding a direction brakes down to walking speed, like the
## original.
func _current_cap(input: PlayerInput) -> int:
	if input.run_held and is_p_speed():
		speed_mode = SpeedMode.SPRINT
	elif input.run_held:
		speed_mode = SpeedMode.RUN
	else:
		speed_mode = SpeedMode.WALK

	match speed_mode:
		SpeedMode.SPRINT:
			return physics.sprint_cap
		SpeedMode.RUN:
			return physics.run_cap
		_:
			return physics.walk_cap


func _update_horizontal(input: PlayerInput, on_floor: bool) -> void:
	var cap := _current_cap(input) * PlayerPhysics.SPEED_ONE
	var dir := input.direction

	if dir == 0:
		var friction := physics.ground_friction if on_floor else physics.air_friction
		x_raw -= signi(x_raw) * mini(absi(x_raw), friction)
		return

	# The capybara always turns to face the held direction, on the ground and in
	# the air; momentum is handled separately below.
	facing = dir
	if x_raw != 0 and signi(x_raw) != dir:
		# Skid on the ground or turn around in the air: the original uses the
		# same turn table in both cases, stronger with the run button held.
		x_raw += dir * (physics.turn_decel_run if input.run_held else physics.turn_decel_walk)
		return

	var speed := absi(x_raw)
	if speed >= cap:
		# At or above the cap the original applies friction instead of
		# acceleration, which makes the speed hover around the cap
		# (47, 48, 47, 49, 48 at P-speed).
		speed = maxi(speed - physics.ground_friction, 0)
	else:
		speed += physics.ground_accel if on_floor else physics.air_accel
	x_raw = speed * dir


func _update_p_meter(input: PlayerInput, on_floor: bool) -> void:
	if not on_floor:
		return  # The meter is frozen while airborne.
	var was_full := is_p_speed()
	var whole := PlayerPhysics.whole_speed(x_raw)
	var running_flat_out := input.run_held and input.direction != 0 \
		and signi(whole) == input.direction \
		and absi(whole) >= physics.p_meter_speed_threshold
	if running_flat_out:
		p_meter = mini(p_meter + physics.p_meter_gain, physics.p_meter_max)
	else:
		p_meter = maxi(p_meter - physics.p_meter_drain, 0)
	if was_full != is_p_speed():
		p_speed_changed.emit(is_p_speed())


func _try_jump() -> void:
	if _jump_buffer_timer <= 0 or _coyote_timer <= 0:
		return
	var whole := PlayerPhysics.whole_speed(x_raw)
	if physics.consistent_p_speed_jump and is_p_speed() \
			and absi(whole) >= physics.sprint_cap - 1:
		whole = physics.sprint_cap
	# Like the original, a spin jump is not possible while carrying something.
	is_spinning = _buffered_spin and carried == null
	y_speed = -physics.jump_speed_for(whole, is_spinning)
	_jump_buffer_timer = 0
	_coyote_timer = 0
	jumped.emit()
	# A buffered jump fires even if the button is already released; the dual
	# gravity then turns it into a short hop, which is the expected behavior.


## Dual gravity: weaker while a jump button is held, rising or falling.
func _apply_gravity(input: PlayerInput) -> void:
	var held := input.jump_held or input.spin_held
	var gravity := physics.gravity_held if held else physics.gravity_released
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
	if is_on_wall() and x_raw != 0:
		var normal := get_wall_normal()
		if signf(normal.x) == -signi(x_raw):
			x_raw = 0
	if on_floor:
		is_spinning = false
	if on_floor and not _was_on_floor:
		landed.emit()
	_was_on_floor = on_floor


func _update_state(input: PlayerInput) -> void:
	if not is_on_floor():
		if is_spinning:
			state = State.SPIN
		else:
			state = State.JUMP if y_speed < 0.0 else State.FALL
	elif input.direction != 0 and x_raw != 0 and signi(x_raw) != input.direction:
		state = State.SKID
	elif x_raw == 0:
		state = State.IDLE
	elif is_p_speed() and input.run_held:
		state = State.SPRINT
	elif absf(x_speed) > physics.walk_cap:
		state = State.RUN
	else:
		state = State.WALK


## Holds the carried object in front, and throws it when run is released:
## up + release throws it upward, down + release drops it, otherwise it is kicked.
func _update_carry(input: PlayerInput) -> void:
	if carried == null:
		return
	if not is_instance_valid(carried) or carried.mode != PillBug.Mode.CARRIED:
		carried = null
		return
	if input.run_held:
		carried.global_position = global_position + Vector2(facing * 9.0, -2.0)
		carried.reset_physics_interpolation()
		return
	var kind := &"kick"
	if input.up_held:
		kind = &"up"
	elif input.down_held:
		kind = &"drop"
	carried.global_position = global_position + Vector2(facing * 9.0, -2.0)
	carried.release(kind, facing, x_speed)
	carried = null


func _pick_up(bug: PillBug) -> void:
	carried = bug
	bug.pick_up()
	bug.global_position = global_position + Vector2(facing * 9.0, -2.0)


func _bounce(input: PlayerInput) -> void:
	var held := input.jump_held or input.spin_held
	y_speed = -(physics.stomp_bounce_held if held else physics.stomp_bounce)


## Contact box in global coordinates (origin is at the feet).
func get_contact_rect() -> Rect2:
	return Rect2(global_position - Vector2(CONTACT_SIZE.x / 2.0, CONTACT_SIZE.y), CONTACT_SIZE)


## Stomp rule of the original (ROM $01:A897-A8C9): the capybara must not be
## moving up, its contact box must have started the frame with its top at or
## above the top of the enemy's box, and the two must not both stand on the
## ground. The check uses the position from the start of the frame, so a fast
## fall that sinks deep into the enemy still counts as a stomp.
func _is_stomping(bug: PillBug, enemy_rect: Rect2) -> bool:
	if y_speed < 0.0:
		return false
	if is_on_floor() and bug.is_on_floor():
		return false
	var start_top := _frame_start_y - CONTACT_SIZE.y
	return start_top <= enemy_rect.position.y


## Resolves touching enemies: stomp, spin kill, pick up, regrab, kick or hurt.
func _check_enemy_contacts(input: PlayerInput) -> void:
	var me := get_contact_rect()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var bug := node as PillBug
		if bug == null or bug == carried or not bug.can_touch_player():
			continue
		var rect := bug.get_contact_rect()
		# Touching edges already count, like the original's overlap test.
		if not me.intersects(rect, true):
			continue
		var stomping := _is_stomping(bug, rect)
		bug.block_player_contact(CONTACT_COOLDOWN_FRAMES)
		var can_grab := input.run_held and carried == null and not is_spinning
		if stomping and is_spinning:
			bug.spin_kill()
			y_speed = -physics.spin_kill_bounce
			continue
		match bug.mode:
			PillBug.Mode.WALK:
				if stomping:
					bug.stomp()
					_bounce(input)
				else:
					_get_hurt()
					return
			PillBug.Mode.STUNNED:
				if stomping:
					bug.stomp()
					_bounce(input)
				elif can_grab:
					_pick_up(bug)
				else:
					var toward := int(signf(bug.global_position.x - global_position.x))
					bug.kick(toward if toward != 0 else facing)
			PillBug.Mode.KICKED:
				if can_grab:
					_pick_up(bug)  # Regrab.
				elif stomping:
					bug.stomp()
					_bounce(input)
				else:
					_get_hurt()
					return


func _get_hurt() -> void:
	if _invulnerable > 0:
		return
	_invulnerable = INVULNERABLE_FRAMES
	hurt.emit()


## Placeholder art: an original, blocky capybara drawn with primitives.
func _draw() -> void:
	var body_color := Color("#9a6a3f")
	var dark := Color("#6e4a2b")
	if is_p_speed():
		body_color = Color("#c98a4b")
	var f := float(facing)
	if is_spinning:
		f = 1.0 if (_frame / 3) % 2 == 0 else -1.0
	if _invulnerable > 0 and (_invulnerable / 3) % 2 == 0:
		body_color.a = 0.4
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
