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
## Touched an enemy the wrong way (shrinks, or dies when already small).
signal hurt
## Hit while small. The level decides what happens (respawn for now).
signal died
signal power_changed(power: Power)
signal coins_changed(coins: int, lives: int)
## Landed from a kite dive: the ground shakes (ROM $02:9475, 0x30 frames).
signal ground_pounded(frames: int)

enum State { IDLE, WALK, RUN, SPRINT, SKID, JUMP, FALL, SPIN, DUCK, FLY }
enum SpeedMode { WALK, RUN, SPRINT }
## Forms of the capybara. The original keeps them in $19 (0 small, 1 big,
## 2 the flying power, 3 the projectile power).
enum Power { SMALL, BIG, PEPPER, KITE }

## Collision body of the small form. Its head is 14 px above the feet (the
## original's small head point is 16 px up, ROM $00:E89C).
const BODY_SIZE := Vector2(12, 14)
## Collision body of the big forms: the original's big head point is 24 px
## above the feet (ROM $00:E8B4).
const BIG_BODY_SIZE := Vector2(12, 24)
## The original touches the ground with two foot points 3 px left and right of
## the center, and walls with side points that start 6 px above the feet
## (ROM $00:E832/$00:E89E: feet at x+5 and x+11, y+32; sides at y+26). So the
## lowest 6 px of the body are only 6 px wide.
const FEET_SIZE := Vector2(6, 6)
## A block whose top is less than this far above the feet does not stop the
## capybara: the feet land on it (ROM $00:EE11: a foot point less than 8 px
## into a block snaps up; the side point 6 px up must be clear).
const STEP_UP_MAX := 6.0
## Box used against enemies and items, sitting at the feet. Same as the
## original's character clipping (ROM $03:B664 with $03:B65C/B660): 12x12 when
## small, 12x26 when big.
const CONTACT_SIZE := Vector2(12, 12)
const BIG_CONTACT_SIZE := Vector2(12, 26)
## Frames an enemy ignores the capybara after any contact (ROM $01:A886).
const CONTACT_COOLDOWN_FRAMES := 8
## How far below an enemy box's top the feet may start a frame and still stomp
## it (ROM $01:A897: player Y <= box top - 20, feet = player Y + 32).
const STOMP_FEET_DEPTH := 12.0
## Invulnerability after a respawn (prototype only).
const INVULNERABLE_FRAMES := 60
## Invulnerability after shrinking from a hit (ROM $00:D140, 0x7F).
const HURT_INVULNERABLE_FRAMES := 127
## Frames the world stays frozen while the capybara grows or shrinks (ROM
## $01:C565 and $00:F602, 0x2F) or takes the pepper (ROM $01:C5EC, 0x20).
const GROW_FRAMES := 47
const SHRINK_FRAMES := 47
const PEPPER_FRAMES := 32
## Taking the kite: smoke puff and a 24-frame pose while the world waits (ROM
## `$01:C5B5`, `$1496` = 0x18).
const KITE_FRAMES := 24
## Frames the spitting pose is shown (ROM $00:FEBA, 0x0A).
const SHOOT_POSE_FRAMES := 10
const START_LIVES := 5
const BIG_COINS_FOR_LIFE := 5
const COINS_PER_LIFE := 100
## Spin-jump ember counter start values by facing (ROM `$00:D5F0`).
const SPIN_SHOT_START_LEFT := 0x1C
const SPIN_SHOT_START_RIGHT := 0x0C
## Upward speed after breaking a spinner block with a spin jump (ROM $02:876F).
const SPIN_BREAK_BOUNCE := 48.0
## Turning around while carrying shows a front-facing pose for 8 frames, and no
## new turn is possible meanwhile (ROM `$00:D6DB-D6E7`, timer `$1499`).
const FACE_SCREEN_FRAMES := 8
## Carried object X offsets from the capybara's center (ROM `$01:9F5B`, picked
## at `$01:A0B1`): normally 11 in front; during the front pose 4 on the old
## side for frames 8-5 of the timer, then 4 on the new side for frames 4-1;
## centered while the turning (skid) pose is set.
const CARRY_OFFSET_X := 11.0
const CARRY_FACE_SCREEN_OFFSET_X := 4.0
const CARRY_FACE_SCREEN_SWITCH := 5
## Horizontal offsets of the two feet points used against blocks below.
const FEET_POINTS: Array[float] = [-3.0, 3.0]
## Standing up under a ceiling: a big capybara whose head point (24 px above
## the feet) is inside a block while on the ground is pushed 1 px left per
## frame and loses its speed (ROM `$00:ED17-ED24`: head point at least 8 px into
## the block sets "blocked top and right", and `$00:EA0D` moves the player 1 px
## away from the blocked side). A ceiling only at the side pushes the other way.
const STAND_UP_PUSH_PX := 1.0

const EmberScript := preload("res://scripts/player/ember.gd")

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
## Facing for the camera: it does not follow the flips of a spin, only the
## facing a spin ends with (the original's camera does not shake either).
var view_facing: int = 1
var state: State = State.IDLE
var speed_mode: SpeedMode = SpeedMode.WALK
## True from a spin jump until landing.
var is_spinning: bool = false
## Ducking (ROM `$73`): set on the ground while down is held and kept through
## the air until the next landing. A big capybara uses the small body then.
var is_ducking: bool = false
## The object being carried (held with the run button), if any.
var carried: PillBug = null
var power: Power = Power.SMALL
var coins: int = 0
var lives: int = START_LIVES
## Big coins taken in this level (ROM $1420); the room clears it on a restart.
var big_coins: int = 0
## Flight, slow fall and spin of the kite form.
var kite := KiteCape.new()

var _frame: int = 0
## Enemies bounced off since the last landing (ROM $1697). While it is above
## zero a stomp also counts when moving up.
var _bounce_chain: int = 0
var _coyote_timer: int = 0
var _jump_buffer_timer: int = 0
var _was_on_floor: bool = false
var _buffered_spin: bool = false
## The current jump started with a full P-meter (ROM `$72` = 0x0C).
var _p_jump: bool = false
## Spin-jump ember counter (ROM `$13E2`).
var _spin_shot_counter: int = 0
## Position at the start of the frame, before the move (ROM `$D1`/`$D3`):
## a carried object follows this one, so it trails the move by a frame.
var _frame_start_pos: Vector2 = Vector2.ZERO
var _frame_start_y: float:
	get:
		return _frame_start_pos.y
## Front-facing turn pose timer (ROM `$1499`).
var _face_screen_timer: int = 0
## Turning pose: a direction is held against the speed (ROM `$13DD`, set at
## `$00:D6FF` on the ground and in the air, cleared every frame at `$00:CD39`).
var _turning_pose: bool = false
var _invulnerable: int = 0
## Frames left of a form change (the world is frozen meanwhile) and its kind:
## &"grow", &"pepper", &"kite" or &"shrink".
var _transform_timer: int = 0
var _transform_kind: StringName = &""
var _shoot_pose: int = 0
## Vertical speed used for the last move, before gravity and collisions.
var _move_y_speed: float = 0.0
## Set after breaking the block under the feet, so the next frame does not
## count as standing on it.
var _ignore_floor: bool = false

var _feet: CollisionShape2D
## Sliding pose after landing from a flight (ROM `$13ED` bit 7): no ducking
## until a direction is held or a jump starts.
var _landing_slide: bool = false
## The collision body is the big one. It lags behind the form while the
## capybara cannot stand up under a ceiling.
var _body_big: bool = false
## Standing up is blocked by a ceiling (ROM `$77` bit 3 from the head point):
## no jump, pushed sideways every frame.
var _stuck_in_ceiling: bool = false

@onready var _shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	add_to_group(&"player")
	collision_layer = 2
	collision_mask = 1
	# No snapping: gravity pushes into the floor every frame, like the original,
	# and a snap would pull the feet down a ledge they just walked off.
	floor_snap_length = 0.0
	floor_max_angle = deg_to_rad(50.0)
	# Each capybara resizes its own body.
	_shape.shape = _shape.shape.duplicate()
	_feet = CollisionShape2D.new()
	var feet_shape := RectangleShape2D.new()
	feet_shape.size = FEET_SIZE
	_feet.shape = feet_shape
	_feet.position = Vector2(0, -FEET_SIZE.y / 2.0)
	add_child(_feet)
	_apply_body_size()
	queue_redraw()


func _exit_tree() -> void:
	if _transform_timer > 0:
		WorldClock.freeze_frames = 0


func _physics_process(_delta: float) -> void:
	var input := scripted_input if scripted_input != null else PlayerInput.from_actions()
	step(input)


## Advances the simulation by exactly one frame. Order follows the original:
## horizontal speed, jump, gravity, sprite contacts, then move and collide.
func step(input: PlayerInput) -> void:
	_frame += 1
	if _transform_timer > 0:
		_update_transform()
		return
	_frame_start_pos = global_position
	# Timers tick before the player routine (ROM $00:C508).
	if _face_screen_timer > 0:
		_face_screen_timer -= 1
	_turning_pose = false
	kite.tick_timers(physics.kite_consistent_float and (input.jump_held or input.spin_held))
	var on_floor := is_on_floor() and not _ignore_floor
	_ignore_floor = false

	_update_timers(input, on_floor)
	_update_ducking(input, on_floor)
	# ROM `$00:D5F2` order: the jump (from the speed before this frame's
	# acceleration), then the P-meter, then the acceleration, whose cap already
	# sees this frame's meter. From the jump frame on, the air rules apply.
	var grounded := on_floor and not _try_jump(on_floor)
	_update_p_meter(input, grounded)
	_update_horizontal(input, grounded)
	# Gravity is added before the move, also on the ground, where it pushes the
	# feet into the floor (ROM: $00:D7E4 runs after the jump code, and the move
	# at $00:DC2D uses the result on the next frame).
	_apply_gravity(input, on_floor)
	# Sprites see the speeds after gravity, and a stomp bounce set here is the
	# speed of the very next move, like the original's sprite pass.
	_check_enemy_contacts(input)

	velocity = Vector2(
		PlayerPhysics.to_pixels_per_second(x_speed),
		PlayerPhysics.to_pixels_per_second(y_speed)
	)
	_try_corner_correction()
	_try_step_up()
	_leave_ledge(on_floor)
	_land_inside_ledge()
	_move_y_speed = y_speed
	move_and_slide()
	_resolve_collisions()
	_collect_coin_tiles()
	if is_on_floor():
		_bounce_chain = 0  # Landing ends the chain (ROM $00:EF95).
	if power == Power.KITE:
		kite.try_spin(input, self)
	_update_spin_facing()
	if power == Power.KITE and (is_spinning or kite.is_spinning()):
		kite.hit_things(self, _frame)
	if not (is_spinning or kite.is_spinning()):
		view_facing = facing
	elif input.direction != 0 and not kite.is_flying():
		view_facing = input.direction
	_update_carry(input)
	_try_shoot(input)
	if _invulnerable > 0:
		_invulnerable -= 1
	if _shoot_pose > 0:
		_shoot_pose -= 1
	_update_state(input)
	queue_redraw()


func is_p_speed() -> bool:
	return p_meter >= physics.p_meter_max


## Clears all motion state and the power, e.g. after a respawn.
func reset_state() -> void:
	x_raw = 0
	y_speed = 0.0
	p_meter = 0
	_p_jump = false
	is_spinning = false
	is_ducking = false
	_stuck_in_ceiling = false
	_landing_slide = false
	kite.reset()
	if carried != null and is_instance_valid(carried):
		carried.release(&"drop", facing, 0.0, is_on_floor(), global_position.x)
	carried = null
	_invulnerable = INVULNERABLE_FRAMES
	_transform_timer = 0
	WorldClock.freeze_frames = 0
	set_power(Power.SMALL)
	for ember in _my_embers():
		ember.queue_free()
	reset_physics_interpolation()


## Changes the form right away (no animation), resizing the body.
func set_power(value: Power) -> void:
	if power == value:
		return
	power = value
	_apply_body_size()
	power_changed.emit(power)


func is_big() -> bool:
	return power != Power.SMALL


## True while the form-change animation plays (the world is frozen).
func is_transforming() -> bool:
	return _transform_timer > 0


func is_invulnerable() -> bool:
	return _invulnerable > 0


## Size of the collision body: the small one while ducking or while a ceiling
## keeps a big capybara from standing up.
func body_size() -> Vector2:
	return BIG_BODY_SIZE if _body_big else BODY_SIZE


## Box against enemies and items: small when small or ducking (ROM `$03:B674`).
func contact_size() -> Vector2:
	return BIG_CONTACT_SIZE if is_big() and not is_ducking else CONTACT_SIZE


func is_stuck_in_ceiling() -> bool:
	return _stuck_in_ceiling


## Adds a coin; every 100 coins give an extra life, like the original.
func add_coin() -> void:
	coins += 1
	if coins >= COINS_PER_LIFE:
		coins -= COINS_PER_LIFE
		lives += 1
	coins_changed.emit(coins, lives)


## A big coin counts as one coin; the fifth and every later one in a level
## also gives an extra life (ROM $00:F33F: score step 9 + count, capped at $0D =
## 1-up, at $00:F377). Score is not kept yet.
func add_big_coin() -> void:
	big_coins += 1
	if big_coins >= BIG_COINS_FOR_LIFE:
		lives += 1
	add_coin()


## The midway tape makes a small capybara big at once, with no grow animation
## (ROM $00:F2E0-F2E8).
func reach_midway() -> void:
	if power == Power.SMALL:
		set_power(Power.BIG)


## Items can only be collected outside of a form change.
func can_collect() -> bool:
	return _transform_timer == 0


## Touching an item. The guava makes a small capybara big (and does nothing
## for the big forms, which would store it in the original's reserve box);
## the pepper gives the pepper form from any form.
func collect_item(kind: PowerItem.Kind) -> void:
	match kind:
		PowerItem.Kind.GUAVA:
			if power == Power.SMALL:
				_start_transform(&"grow", GROW_FRAMES)
		PowerItem.Kind.PEPPER:
			if power != Power.PEPPER:
				set_power(Power.PEPPER)
				_start_transform(&"pepper", PEPPER_FRAMES)
		PowerItem.Kind.KITE:
			# From any other form, straight to the kite (ROM $01:C598).
			if power != Power.KITE:
				set_power(Power.KITE)
				_start_transform(&"kite", KITE_FRAMES)
		PowerItem.Kind.COIN:
			add_coin()


func _start_transform(kind: StringName, frames: int) -> void:
	_transform_kind = kind
	_transform_timer = frames
	WorldClock.freeze_frames = frames
	queue_redraw()


## One frame of the form-change animation: nothing moves until it ends.
func _update_transform() -> void:
	_transform_timer -= 1
	WorldClock.freeze_frames = _transform_timer
	if _transform_timer == 0:
		match _transform_kind:
			&"grow":
				set_power(Power.BIG)
			&"shrink":
				_invulnerable = HURT_INVULNERABLE_FRAMES
		_transform_kind = &""
	queue_redraw()


## Resizes the body for the form and ducking. Shrinking is immediate; growing
## waits until the big body fits (see _push_out_of_ceiling).
func _apply_body_size() -> void:
	if _shape == null:
		return
	var want_big := is_big() and not is_ducking
	if want_big and not _body_big and _stand_up_push() != 0:
		return
	_body_big = want_big
	_resize_shape()


func _resize_shape() -> void:
	var size := body_size()
	# Full width above the feet; the narrow feet box is a separate shape.
	var upper := Vector2(size.x, size.y - FEET_SIZE.y)
	(_shape.shape as RectangleShape2D).size = upper
	_shape.position = Vector2(0, -FEET_SIZE.y - upper.y / 2.0)


## The original sets the duck flag on the ground only (ROM `$00:D5FA`: cleared,
## then set while down is held), so it lasts through a jump until landing.
func _update_ducking(input: PlayerInput, on_floor: bool) -> void:
	if not on_floor:
		return
	var duck := input.down_held and not _landing_slide
	if duck == is_ducking:
		return
	is_ducking = duck
	_apply_body_size()


## Ends a duck, e.g. when a flight starts (ROM $00:D813).
func end_duck() -> void:
	if is_ducking:
		is_ducking = false
		_apply_body_size()


## The jump started with a full P-meter (ROM `$72` = 0x0C).
func is_p_jump() -> bool:
	return _p_jump


func end_p_jump() -> void:
	_p_jump = false


func _update_timers(input: PlayerInput, on_floor: bool) -> void:
	if on_floor:
		_coyote_timer = physics.coyote_frames
	elif _coyote_timer > 0:
		_coyote_timer -= 1

	# A press always counts on its own frame; jump_buffer_frames extends it.
	if input.jump_pressed or input.spin_pressed:
		_jump_buffer_timer = maxi(physics.jump_buffer_frames, 1)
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
	if input.direction != 0:
		_landing_slide = false  # ROM $00:D6B1.
	if kite.is_flying():
		kite.flight_horizontal(input, self)
		return
	var cap := _current_cap(input) * PlayerPhysics.SPEED_ONE
	var dir := _effective_direction(input, on_floor)

	if dir == 0:
		var friction := physics.ground_friction if on_floor else physics.air_friction
		x_raw -= signi(x_raw) * mini(absi(x_raw), friction)
		return

	# The capybara turns to face the held direction, on the ground and in the
	# air; momentum is handled separately below. Carrying something, a turn
	# starts the front pose, and no turn is possible until it ends.
	if dir != facing:
		if carried == null:
			facing = dir
		elif _face_screen_timer == 0:
			_face_screen_timer = FACE_SCREEN_FRAMES
			facing = dir
	if x_raw != 0 and signi(x_raw) != dir:
		# The turning pose needs a nonzero whole speed byte (ROM $00:D6F4).
		_turning_pose = (x_raw >> 8) != 0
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


## Ducking on the ground ignores left and right: the capybara slides to a stop
## with the no-direction friction and does not turn (ROM `$00:D61E` jumps to
## `$00:D764`). In the air the direction works as usual.
func _effective_direction(input: PlayerInput, on_floor: bool) -> int:
	if is_ducking and on_floor:
		return 0
	return input.direction


func _update_p_meter(input: PlayerInput, on_floor: bool) -> void:
	# ROM `$00:D713-D737` and `$00:D968`: the meter gains 2 while run and a
	# direction are held and the whole speed is at least 35, whichever way the
	# capybara is moving (so it stays full through a skid). In the air it only
	# gains during a jump that started with a full meter (`$72` = 0x0C, set at
	# `$00:D66A`); otherwise it drains 1 per frame, also in the air.
	if on_floor:
		_p_jump = false
	var was_full := is_p_speed()
	var whole := PlayerPhysics.whole_speed(x_raw)
	var running_flat_out := input.run_held and _effective_direction(input, on_floor) != 0 \
		and absi(whole) >= physics.p_meter_speed_threshold \
		and (on_floor or _p_jump)
	if running_flat_out:
		p_meter = mini(p_meter + physics.p_meter_gain, physics.p_meter_max)
	else:
		p_meter = maxi(p_meter - physics.p_meter_drain, 0)
	if was_full != is_p_speed():
		p_speed_changed.emit(is_p_speed())


## Returns true when the capybara jumps this frame.
func _try_jump(on_floor: bool) -> bool:
	# The original jumps only on a new press while standing (ROM $00:D5F2:
	# $72 = 0 and bit 7 of $16/$18, the buttons pressed this frame).
	if _jump_buffer_timer <= 0 or not (on_floor or _coyote_timer > 0):
		return false
	# A ceiling on the head blocks the jump (ROM $00:D614, $77 bit 3).
	if _stuck_in_ceiling:
		return false
	var whole := PlayerPhysics.whole_speed(x_raw)
	if physics.consistent_p_speed_jump and is_p_speed() \
			and absi(whole) >= physics.sprint_cap - 1:
		whole = physics.sprint_cap
	# Like the original, a spin jump is not possible while carrying something.
	is_spinning = _buffered_spin and carried == null
	_p_jump = is_p_speed()
	if _p_jump:
		kite.on_p_speed_jump()
	_landing_slide = false
	if is_spinning:
		_spin_shot_counter = SPIN_SHOT_START_RIGHT if facing > 0 else SPIN_SHOT_START_LEFT
		# Spinning ends the duck (ROM $00:CF1E).
		if is_ducking:
			is_ducking = false
			_apply_body_size()
	y_speed = -physics.jump_speed_for(whole, is_spinning)
	_jump_buffer_timer = 0
	_coyote_timer = 0
	jumped.emit()
	# A buffered jump fires even if the button is already released; the dual
	# gravity then turns it into a short hop, which is the expected behavior.
	return true


## Dual gravity: weaker while a jump button is held, rising or falling. Like
## the original (ROM `$00:D930-D94C`), a fall speed is capped at 64 before the
## gravity is added, so the fastest fall is 70 (67 holding jump).
func _apply_gravity(input: PlayerInput, on_floor: bool) -> void:
	if power == Power.KITE and kite.apply_gravity(input, self, not on_floor or y_speed < 0.0):
		return
	var held := input.jump_held or input.spin_held
	var gravity := physics.gravity_held if held else physics.gravity_released
	if y_speed >= 0.0:
		y_speed = minf(y_speed, physics.max_fall_speed)
	y_speed += gravity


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


## Moving sideways into a block whose top is less than 6 px above the feet,
## not moving up: the feet land on top of it instead of being stopped, like
## the original's foot points. This is how a running jump over a one-tile gap
## makes it across while the capybara has sunk only a few pixels.
func _try_step_up() -> void:
	if _move_dir_x() == 0 or y_speed < 0.0:
		return
	var motion := Vector2(velocity.x / PlayerPhysics.FRAMES_PER_SECOND, 0.0)
	var collision := KinematicCollision2D.new()
	if not test_move(global_transform, motion, collision):
		return
	if absf(collision.get_normal().x) < 0.5:
		return
	var tile := float(AsciiLevel.TILE_SIZE)
	# The block the feet are in: its top is the row boundary just above them.
	var top := floorf((global_position.y - 0.01) / tile) * tile
	var rise := global_position.y - top
	# The original checks the feet after the move, so this frame's fall counts.
	var sink := rise + maxf(velocity.y, 0.0) / PlayerPhysics.FRAMES_PER_SECOND
	if rise <= 0.0 or sink >= STEP_UP_MAX:
		return
	# Test a little higher than the top: touching it counts as a hit.
	var clear := Vector2(0.0, -rise - 2.0 * safe_margin)
	if test_move(global_transform, clear) or test_move(global_transform.translated(clear), motion):
		return
	global_position += clear
	# Landing on it stops the fall (ROM $00:EE3A), so this frame only moves
	# sideways: a downward part would catch the block's corner.
	y_speed = 0.0
	velocity.y = 0.0


## Only the feet stand on things (ROM $00:E89C). When the wider body box
## catches a ledge corner while the feet hang over a hole, the original's side
## points push the player off the ledge instead: do that and keep falling.
func _rests_on_body_edge() -> bool:
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
	if level == null:
		return false
	var probe_y := global_position.y + 0.5
	var half_feet := FEET_SIZE.x / 2.0 - 0.01
	for dx in [-half_feet, half_feet]:
		if AsciiLevel.has_collision(level.tile_at(level.cell_at(Vector2(global_position.x + dx, probe_y)))):
			return false
	var half_body := body_size().x / 2.0
	var ledge_y := global_position.y - FEET_SIZE.y + 0.5
	var tile := float(AsciiLevel.TILE_SIZE)
	for side in [-1.0, 1.0]:
		var corner := Vector2(global_position.x + side * (half_body + 0.5), ledge_y)
		if not AsciiLevel.has_collision(level.tile_at(level.cell_at(corner))):
			continue
		# Move the body edge off the ledge's side face.
		var face := floorf(corner.x / tile) * tile + (tile if side < 0.0 else 0.0)
		# Clear it by more than the collision safe margin, or the box rests on it.
		global_position.x = face - side * (half_body + 2.0 * safe_margin)
		return true
	return false


## Walking off a ledge: when the feet will be over air after this frame's
## sideways move, take the move in two parts so the fall starts this frame, as
## in the original, which checks the feet after moving. A single sliding move
## would catch the ledge corner and drop this frame's fall.
func _leave_ledge(on_floor: bool) -> void:
	if not on_floor or velocity.y <= 0.0 or velocity.x == 0.0:
		return
	var side := Vector2(velocity.x / PlayerPhysics.FRAMES_PER_SECOND, 0.0)
	var down := Vector2(0.0, velocity.y / PlayerPhysics.FRAMES_PER_SECOND)
	if test_move(global_transform, side) or test_move(global_transform.translated(side), down):
		return
	global_position += side
	velocity.x = 0.0


func _move_dir_x() -> int:
	return signi(x_raw)


## A foot less than 8 px inside a stand-on-top tile while not moving up lands
## on its top (ROM $00:EE11); one-way shapes alone let a low jump's feet sink.
func _land_inside_ledge() -> void:
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
	if y_speed >= 0.0 and level != null:
		global_position.y = level.ledge_landing_y(global_position)


func _resolve_collisions() -> void:
	var on_floor := is_on_floor()
	if on_floor and _rests_on_body_edge():
		on_floor = false
		_ignore_floor = true
	if on_floor and _move_y_speed > 0.0 and _try_spin_break():
		# Broke through: a small hop up, still spinning, and no landing this
		# frame (ROM $02:876F sets Y speed 0xD0, $00:EE74 skips the landing).
		y_speed = -SPIN_BREAK_BOUNCE
		_ignore_floor = true
		_was_on_floor = false
		return
	if on_floor and y_speed > 0.0:
		y_speed = 0.0
	if is_on_ceiling() and _move_y_speed < 0.0:
		_bonk_blocks()
	if is_on_ceiling() and y_speed < 0.0:
		y_speed = 0.0
	if is_on_wall() and x_raw != 0:
		var normal := get_wall_normal()
		if signf(normal.x) == -signi(x_raw):
			x_raw = 0
	if on_floor:
		is_spinning = false
		if kite.is_flying():
			_land_from_flight()
	_push_out_of_ceiling(on_floor)
	if on_floor and not _was_on_floor:
		landed.emit()
	_was_on_floor = on_floor


## Landing while flying (ROM `$00:EF99`): from a dive (phase 5 or 6) the ground
## shakes and knocks over the enemies standing on screen; otherwise the
## capybara lands in its sliding pose.
func _land_from_flight() -> void:
	if kite.land():
		KiteCape.quake(self, _screen_rect())
		ground_pounded.emit(KiteCape.QUAKE_FRAMES)
	elif power == Power.KITE:
		_landing_slide = true


## The visible part of the level, or an empty rect when there is no camera.
func _screen_rect() -> Rect2:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return Rect2()
	var size := get_viewport_rect().size / camera.zoom
	return Rect2(camera.get_screen_center_position() - size / 2.0, size)


## A big capybara that is not ducking but still has the small body (it stood
## up or grew under a ceiling) takes the big body as soon as it fits. Until
## then, on the ground, it is pushed 1 px per frame and its speed is cleared,
## like the original's head point (ROM `$00:ED17`, `$00:EA0D`).
func _push_out_of_ceiling(on_floor: bool) -> void:
	_stuck_in_ceiling = false
	if _body_big or not is_big() or is_ducking:
		return
	var side := _stand_up_push()
	if side == 0:
		_body_big = true
		_resize_shape()
		return
	if not on_floor:
		return
	_stuck_in_ceiling = true
	x_raw = 0
	var shift := Vector2(side * STAND_UP_PUSH_PX, 0.0)
	if not test_move(global_transform, shift):
		global_position += shift


## Which way standing up pushes the capybara: 0 when the big body fits; -1
## (left) when the head point, above the middle, is in a block; otherwise away
## from the side where the big body would overlap a block.
func _stand_up_push() -> int:
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel if is_inside_tree() else null
	if level == null:
		return 0
	var feet := global_position
	var half := BIG_BODY_SIZE.x / 2.0 - 0.1
	var top := feet.y - BIG_BODY_SIZE.y + 0.5
	var low := feet.y - BODY_SIZE.y - 0.5
	if _solid_at(level, Vector2(feet.x, top)) or _solid_at(level, Vector2(feet.x, low)):
		return -1
	for y in [top, low]:
		if _solid_at(level, Vector2(feet.x - half, y)):
			return 1
		if _solid_at(level, Vector2(feet.x + half, y)):
			return -1
	return 0


func _solid_at(level: AsciiLevel, point: Vector2) -> bool:
	var tile := level.tile_at(level.cell_at(point))
	return AsciiLevel.has_collision(tile) and tile not in AsciiLevel.ONE_WAY_TILES


## The head hit a ceiling while rising: tell the level which block was hit. Like
## the original, the block above the middle of the head counts; the edge only
## counts when nothing is above the middle.
func _bonk_blocks() -> void:
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if collision.get_normal().y < 0.5:
			continue
		var level := collision.get_collider() as AsciiLevel
		if level == null:
			continue
		var head_y := collision.get_position().y - 1.0
		var cell := level.cell_at(Vector2(global_position.x, head_y))
		if not AsciiLevel.has_collision(level.tile_at(cell)):
			cell = level.cell_at(Vector2(collision.get_position().x, head_y))
		level.hit_from_below(cell, self)
		return


## A big capybara spin jumping onto spinner blocks breaks them (ROM $00:EE5C:
## block 0x1E, big, spinning) and keeps falling through.
func _try_spin_break() -> bool:
	if not is_spinning or not is_big():
		return false
	var level := _floor_level()
	if level == null:
		return false
	var broke := false
	for dx in FEET_POINTS:
		var cell := level.cell_at(global_position + Vector2(dx, 1.0))
		if level.break_block(cell):
			broke = true
	return broke


func _floor_level() -> AsciiLevel:
	for i in get_slide_collision_count():
		var level := get_slide_collision(i).get_collider() as AsciiLevel
		if level != null:
			return level
	return null


func _collect_coin_tiles() -> void:
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
	if level == null:
		return
	var size := body_size()
	var rect := Rect2(global_position - Vector2(size.x / 2.0, size.y), size)
	for i in level.collect_coins(rect):
		add_coin()
	for i in level.collect_specials(rect):
		add_big_coin()


## The pepper form spits an ember when run is pressed, at most two at a time.
## While spin jumping it also spits one on its own every 16 frames, alternating
## sides (ROM `$00:D081-D0AA`): the counter starts at 0x0C facing right or 0x1C
## facing left (`$00:D5F0`), so the first ember goes forward 4 frames into the
## spin; whenever its low nibble wraps, bit 4 picks the side (set = right).
func _try_shoot(input: PlayerInput) -> void:
	# No embers while ducking (ROM $00:D085).
	if power != Power.PEPPER or carried != null or is_ducking:
		return
	var direction := facing
	if not input.run_pressed:
		if not is_spinning:
			return
		_spin_shot_counter += 1
		if _spin_shot_counter & 0x0F != 0:
			return
		direction = 1 if _spin_shot_counter & 0x10 else -1
	var embers := _my_embers()
	if embers.size() >= Ember.MAX_ACTIVE:
		return
	var used_slots: Array[int] = []
	for ember in embers:
		used_slots.append(ember.slot)
	var ember: Ember = EmberScript.new()
	ember.direction = direction
	ember.slot = 0 if not used_slots.has(0) else 1
	ember.shooter = self
	ember.position = global_position + Vector2(direction * 4.0, -20.0)
	get_parent().add_child(ember)
	ember.advance()  # Extended sprites run after the player in the same frame.
	_shoot_pose = SHOOT_POSE_FRAMES


## While spinning the original rewrites the facing every frame from the frame
## counter: left for 4 frames, right for 4 (ROM `$00:CF1C-CF39`, table
## `$00:CEA1` indexed by the frame counter AND 6). So a carried object swings
## around, and the capybara lands facing whichever side the spin was on.
func _update_spin_facing() -> void:
	if is_spinning or kite.is_spinning():
		facing = 1 if _frame & 4 else -1
	elif kite.spin_just_ended and physics.kite_turn_always_reverses \
			and (kite.spin_in_flight or kite.is_flying()):
		# Turn-around option: each twirl in flight turns around once (two
		# quick twirls keep the way); the original leaves the final facing to
		# the frame counter.
		facing = kite.spin_end_facing


func _my_embers() -> Array[Ember]:
	var result: Array[Ember] = []
	if not is_inside_tree():
		return result
	for node in get_tree().get_nodes_in_group(&"embers"):
		var ember := node as Ember
		if ember != null and ember.shooter == self and not ember.is_queued_for_deletion():
			result.append(ember)
	return result


func _update_state(input: PlayerInput) -> void:
	if is_ducking and not is_spinning:
		state = State.DUCK
	elif kite.is_flying():
		state = State.FLY
	elif not is_on_floor():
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
		carried.global_position = _carry_position()
		carried.reset_physics_interpolation()
		# Drawn in front of the capybara while centered (ROM $01:9F83).
		carried.z_index = 1 if _turning_pose or _face_screen_timer > 0 else 0
		return
	var kind := &"kick"
	if input.up_held:
		kind = &"up"
	elif input.down_held:
		kind = &"drop"
	# A kick or an upward throw leaves the object where it was last held
	# (ROM $01:A00D skips the carry position on the release frame); a drop
	# places it from the frame-start position (ROM $01:A047).
	carried.z_index = 0
	carried.release(kind, facing, x_speed, is_on_floor(), _frame_start_pos.x)
	carried = null


## Feet of a carried object: 1 px above the capybara's feet when small or
## ducking, 3 px when big (ROM $01:A107-A11D: sprite Y = player Y + $0F / $0D). It follows
## the frame-start position (ROM $01:A0DA reads $D1/$D3).
func _carry_position() -> Vector2:
	# Held like the small form while ducking (ROM $01:A10B).
	var lift := -3.0 if is_big() and not is_ducking else -1.0
	return _frame_start_pos + Vector2(_carry_offset_x(), lift)


func _carry_offset_x() -> float:
	if _turning_pose:
		return 0.0
	if _face_screen_timer > 0:
		var old_side := _face_screen_timer >= CARRY_FACE_SCREEN_SWITCH
		return CARRY_FACE_SCREEN_OFFSET_X * facing * (-1.0 if old_side else 1.0)
	return CARRY_OFFSET_X * facing


func _pick_up(bug: PillBug) -> void:
	carried = bug
	bug.pick_up()
	bug.global_position = _carry_position()


func _bounce(input: PlayerInput) -> void:
	var held := input.jump_held or input.spin_held
	y_speed = -(physics.stomp_bounce_held if held else physics.stomp_bounce)


## Contact box in global coordinates (origin is at the feet).
func get_contact_rect() -> Rect2:
	var size := contact_size()
	return Rect2(global_position - Vector2(size.x / 2.0, size.y), size)


## Stomp rule of the original (ROM $01:A897-A8C9): the capybara must not be
## moving up, unless it already bounced off an enemy since it last landed;
## its feet must have started the frame at most 12 px below the top of the
## enemy's box, and the two must not both stand on the ground. The
## check uses the position from the start of the frame, so a fast fall that
## sinks deep into the enemy still counts as a stomp.
func _is_stomping(bug: PillBug, enemy_rect: Rect2) -> bool:
	if y_speed < 0.0 and _bounce_chain == 0:
		return false
	if is_on_floor() and bug.is_on_floor():
		return false
	# The original compares its position ($D3, 32 px above the feet in every
	# form) with the enemy box top - 20, so the feet may be at most 12 px below
	# the enemy's top, small or big ($01:A897, $00:A2FB).
	return _frame_start_y - STOMP_FEET_DEPTH <= enemy_rect.position.y


## Resolves touching enemies like the original's default contact routine
## (ROM $01:A7E4-AAB1).
func _check_enemy_contacts(input: PlayerInput) -> void:
	var me := get_contact_rect()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var bug := node as PillBug
		if bug == null or bug == carried or not bug.can_touch_player() \
				or not bug.player_contact_due():
			continue
		var rect := bug.get_contact_rect()
		# Touching edges already count, like the original's overlap test.
		if not me.intersects(rect, true):
			continue
		if bug.kicks_away_on_touch():
			# A shell-less jabuti sliding or dazed is kicked away by any touch
			# (ROM $01:8931, $01:B12A).
			(bug as BareJabuti).kick_away(global_position.x)
			continue
		bug.block_player_contact(CONTACT_COOLDOWN_FRAMES)
		match bug.mode:
			PillBug.Mode.WALK, PillBug.Mode.KICKED:
				# A walker, or a sliding shell: a stomp stops the shell
				# (ROM $01:AA01-AA0B).
				if _is_stomping(bug, rect):
					if is_spinning:
						_spin_kill(bug)
					else:
						bug.stomp()
						_bounce(input)
						_bounce_chain += 1
				elif _invulnerable == 0 and _transform_timer == 0:
					# It turns to face the capybara as it hits (ROM $01:A903).
					bug.face_toward(global_position.x)
					_get_hurt()
					return
			PillBug.Mode.STUNNED:
				# A stunned bug is never stomped: landing on it kicks it, and
				# only a falling spin jump destroys it (ROM $01:AA42). A rising
				# spin jump can grab it: the spin goes on (the flag stays set).
				if is_spinning and y_speed >= 0.0:
					_spin_kill(bug)
				elif input.run_held and carried == null:
					_pick_up(bug)
				else:
					bug.kick(-1 if global_position.x >= bug.global_position.x else 1)


## Spin jump on an enemy (ROM $01:A91C-A93C): it vanishes, small bounce.
func _spin_kill(bug: PillBug) -> void:
	bug.spin_kill()
	y_speed = -physics.spin_kill_bounce
	_bounce_chain += 1


## Hit by an enemy (ROM $00:F5B7): any big form goes straight back to small
## with a frozen shrink animation, then 127 frames of invulnerability; a small
## capybara dies.
func _get_hurt() -> void:
	if _invulnerable > 0 or _transform_timer > 0:
		return
	if power == Power.KITE and kite.is_flying():
		# Hit while flying: the flight breaks into a spin, the kite stays
		# (ROM $00:F5C9-F5D7).
		kite.phase = 0
		is_spinning = true
		_invulnerable = KiteCape.FLIGHT_HIT_FRAMES
		return
	hurt.emit()
	if power == Power.SMALL:
		_invulnerable = INVULNERABLE_FRAMES
		died.emit()
		return
	set_power(Power.SMALL)
	_start_transform(&"shrink", SHRINK_FRAMES)


## Placeholder art: an original, blocky capybara drawn with primitives. The big
## forms are taller; the pepper form wears a red scarf.
func _draw() -> void:
	var body_color := Color("#9a6a3f")
	var dark := Color("#6e4a2b")
	if is_p_speed():
		body_color = Color("#c98a4b")
	var f := float(facing)
	if _face_screen_timer > 0 and carried != null:
		f = 0.0  # Front pose: head centered.
	if _invulnerable > 0 and (_invulnerable / 3) % 2 == 0:
		body_color.a = 0.4
	var size := BIG_BODY_SIZE if is_big() else BODY_SIZE
	var ducking := is_ducking and not is_spinning
	if ducking:
		# Crouched: lower and a little wider. The small form only changes its
		# look; its body stays the same (like the original).
		size = Vector2(14, 13 if is_big() else 10)
	var pepper := power == Power.PEPPER
	var has_kite := power == Power.KITE
	if _transform_timer > 0:
		# Flicker between the old and the new look while the world is frozen.
		var alternate := (_transform_timer / 4) % 2 == 0
		match _transform_kind:
			&"grow":
				size = BIG_BODY_SIZE if alternate else BODY_SIZE
			&"shrink":
				size = BIG_BODY_SIZE if alternate else BODY_SIZE
			&"pepper":
				pepper = alternate
			&"kite":
				has_kite = alternate
	var top := -size.y
	if has_kite:
		_draw_kite(f if f != 0.0 else 1.0, top)
	# Body.
	var body_bottom := 0.0 if ducking else -2.0
	draw_rect(Rect2(Vector2(-size.x / 2.0, top + 3), Vector2(size.x, body_bottom - top - 3)), body_color)
	if pepper:
		draw_rect(Rect2(Vector2(-size.x / 2.0, top + 5), Vector2(size.x, 2)), Color("#d8382c"))
		draw_rect(Rect2(Vector2(-f * 5.0 - 1.0, top + 6), Vector2(2, 4)), Color("#d8382c"))
	# Head, snout, ear and eye on the facing side.
	draw_rect(Rect2(Vector2(f * 3.0 - 3.0, top - 1), Vector2(6, 7)), body_color)
	draw_rect(Rect2(Vector2(f * 6.0 - 1.5, top + 2), Vector2(3, 3)), dark)
	if _shoot_pose > 0:
		draw_rect(Rect2(Vector2(f * 7.5 - 1.0, top + 4), Vector2(2, 1)), Color("#ff7a1a"))
	draw_rect(Rect2(Vector2(f * 1.0 - 1.0, top - 2), Vector2(2, 2)), dark)
	draw_rect(Rect2(Vector2(f * 4.0 - 0.5, top + 1), Vector2(1, 1)), Color.BLACK)
	if ducking:
		return  # Legs tucked under the body.
	if kite.is_flying():
		return  # Legs stretched back under the kite.
	# Legs.
	var walking := state in [State.WALK, State.RUN, State.SPRINT]
	var lift := 1.0 if walking and (_frame / 4) % 2 == 0 else 0.0
	draw_rect(Rect2(Vector2(-5, -2 - lift), Vector2(3, 2)), dark)
	draw_rect(Rect2(Vector2(2, -2 - (1.0 - lift if walking else 0.0)), Vector2(3, 2)), dark)


## The kite form wears a paper kite (pipa) on its back. Flying, the kite opens
## up over the capybara; gliding down it tilts with the dive.
func _draw_kite(f: float, top: float) -> void:
	var paper := Color("#f2b632")
	var stripe := Color("#2f9e5b")
	var stick := Color("#6e4a2b")
	var center := Vector2(-f * 6.0, top + 6.0)
	var half := Vector2(5.0, 6.0)
	if kite.is_flying():
		center = Vector2(-f * 2.0, top - 3.0)
		half = Vector2(9.0, 4.0 + kite.phase * 0.5)
	elif not is_on_floor() and y_speed > 0.0:
		center.y -= 2.0  # Caught by the air while falling.
	var tip := center + Vector2(0, -half.y)
	var tail := center + Vector2(0, half.y)
	var back := center + Vector2(-f * half.x, 0)
	var front := center + Vector2(f * half.x, 0)
	draw_colored_polygon(PackedVector2Array([tip, front, tail, back]), paper)
	draw_colored_polygon(PackedVector2Array([tip, front, center]), stripe)
	draw_colored_polygon(PackedVector2Array([tail, back, center]), stripe)
	draw_line(tip, tail, stick, 1.0)
	draw_line(back, front, stick, 1.0)
	var wave := 1.5 if (_frame / 6) % 2 == 0 else -1.5
	draw_line(tail, tail + Vector2(-f * 3.0, 3.0 + wave), Color("#d8382c"), 1.0)
