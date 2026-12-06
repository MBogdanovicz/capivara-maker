class_name PillBug
extends CharacterBody2D
## "Tatuzinho" (pill bug): the basic walking enemy.
##
## It walks slowly, turns at walls and walks off ledges. Stomping it makes it
## curl into a ball (STUNNED) that the capybara can carry, kick, throw upward
## and catch again (regrab). A kicked ball slides, bounces off walls and knocks
## out other enemies. A spin jump destroys it outright.
##
## Behavior is modeled on the reference platformer's basic walker; art and name
## are original. Units are the same as the player's: subpixels per frame.

enum Mode { WALK, STUNNED, CARRIED, KICKED, DEAD }

const SIZE := Vector2(12, 12)
## Box used for contact with the capybara: 12x10, bottom 3 px above the feet.
## Same as the original walker's sprite clipping 0 (ROM $03:B56C-B620).
const CONTACT_RECT := Rect2(-6, -13, 12, 10)

## Sprite slots handed out in turn, like the original's 12 sprite slots.
static var _next_slot: int = 0

## Walking speed. Community-documented reference value, to verify.
@export var walk_speed: int = 8
## Gravity and terminal speed for sprites. Community-documented, to verify.
@export var gravity: int = 3
@export var max_fall_speed: int = 64
## How long it stays curled up before walking again. Placeholder.
@export var stun_frames: int = 360
## Horizontal speed of a kicked ball. Community-documented, to verify.
@export var kick_speed: int = 46
## Upward speed when thrown up. Community-documented, to verify.
@export var throw_up_speed: int = 112
## Frames after a kick or throw during which the player cannot touch it, so it
## is not caught again instantly.
@export var release_grace_frames: int = 12
## Upward speed when the block under it is hit from below. Approximation.
@export var bump_hop_speed: int = 48

var mode: Mode = Mode.WALK
## Sprite slot; its parity picks the frames the capybara contact is checked.
var slot: int = 0
var direction: int = -1
var x_speed: float = 0.0
var y_speed: float = 0.0
var stun_timer: int = 0

var _grace: int = 0
var _dead_frames: int = 0
var _puffed: bool = false


func _ready() -> void:
	add_to_group(&"enemies")
	slot = _next_slot
	_next_slot = (_next_slot + 1) % 12
	collision_layer = 4
	collision_mask = 1
	floor_snap_length = 2.0


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen():
		return
	if _grace > 0:
		_grace -= 1
	match mode:
		Mode.CARRIED:
			queue_redraw()
			return  # The carrier positions it.
		Mode.DEAD:
			_process_dead()
			return
		Mode.WALK:
			x_speed = walk_speed * direction
		Mode.STUNNED:
			if is_on_floor():
				x_speed = move_toward(x_speed, 0.0, 1.0)
			stun_timer -= 1
			if stun_timer <= 0:
				mode = Mode.WALK

	var on_floor := is_on_floor()
	var move_y := y_speed
	if on_floor and move_y == 0.0:
		move_y = gravity  # Keep floor contact.
	velocity = Vector2(PlayerPhysics.to_pixels_per_second(x_speed), PlayerPhysics.to_pixels_per_second(move_y))
	move_and_slide()
	y_speed = minf(y_speed + gravity, max_fall_speed)
	if is_on_floor() and y_speed > 0.0:
		y_speed = 0.0
	if is_on_ceiling() and y_speed < 0.0:
		y_speed = 0.0
	if is_on_wall():
		var normal_x := signf(get_wall_normal().x)
		if mode == Mode.WALK and normal_x == -direction:
			direction = -direction
		elif mode == Mode.KICKED and normal_x == -signf(x_speed):
			x_speed = -x_speed
	if mode == Mode.KICKED:
		_knock_out_touched_enemies()
	queue_redraw()


## Collision box in global coordinates (origin is at the feet).
func get_rect() -> Rect2:
	return Rect2(global_position - Vector2(SIZE.x / 2.0, SIZE.y), SIZE)


## Contact box against the capybara, in global coordinates.
func get_contact_rect() -> Rect2:
	return Rect2(global_position + CONTACT_RECT.position, CONTACT_RECT.size)


## Ignores the capybara for the given number of frames.
func block_player_contact(frames: int) -> void:
	_grace = maxi(_grace, frames)


func can_touch_player() -> bool:
	return mode != Mode.DEAD and _grace == 0


## Like the original, the player contact of a sprite is only checked every
## other frame, alternating by slot (ROM `$01:A7EB`: (slot xor frame) & 1; the
## every-frame tweaker bit, `$167A` bit 5, is clear for the walkers).
func player_contact_due() -> bool:
	return (slot ^ Engine.get_physics_frames()) & 1 == 0


## Stomped by a normal jump: curl up (or stay curled up).
func stomp() -> void:
	mode = Mode.STUNNED
	stun_timer = stun_frames
	x_speed = 0.0
	y_speed = 0.0


## Destroyed by a spin jump: vanishes in a puff.
func spin_kill() -> void:
	mode = Mode.DEAD
	_puffed = true
	_dead_frames = 0
	collision_mask = 0


## Hit by a kicked object: flips over and falls off the screen.
func knock_out(from_direction: int) -> void:
	mode = Mode.DEAD
	_dead_frames = 0
	x_speed = 8.0 * from_direction
	y_speed = -32.0
	collision_mask = 0


## The block under it was hit from below: it curls up and hops.
func bump_from_below(away: int) -> void:
	if mode == Mode.CARRIED or mode == Mode.DEAD:
		return
	mode = Mode.STUNNED
	stun_timer = stun_frames
	x_speed = 4.0 * away
	y_speed = -bump_hop_speed


## Hit by an ember: it turns into a coin that hops away (ROM $02:A124-A140).
func turn_into_coin(direction_hint: int) -> void:
	if mode == Mode.DEAD:
		return
	mode = Mode.DEAD
	var coin: PowerItem = PowerItem.new()
	coin.kind = PowerItem.Kind.COIN
	coin.position = position
	get_parent().add_child(coin)
	coin.pop_out(direction_hint)
	queue_free()


func pick_up() -> void:
	mode = Mode.CARRIED
	x_speed = 0.0
	y_speed = 0.0
	collision_mask = 0


## Releases a carried ball. kind is &"kick", &"up" or &"drop".
func release(kind: StringName, facing: int, carrier_speed: float) -> void:
	collision_mask = 1
	_grace = release_grace_frames
	match kind:
		&"up":
			mode = Mode.KICKED
			x_speed = carrier_speed / 2.0
			y_speed = -throw_up_speed
		&"drop":
			mode = Mode.STUNNED
			x_speed = 0.0
			y_speed = 0.0
		_:
			mode = Mode.KICKED
			x_speed = kick_speed * facing
			y_speed = 0.0


## Kicked by touching it while it is curled up and not carrying it.
func kick(toward: int) -> void:
	collision_mask = 1
	_grace = release_grace_frames
	mode = Mode.KICKED
	x_speed = kick_speed * toward
	y_speed = 0.0


func _knock_out_touched_enemies() -> void:
	var rect := get_rect()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var other := node as PillBug
		if other == null or other == self or other.mode in [Mode.DEAD, Mode.CARRIED]:
			continue
		if rect.intersects(other.get_rect()):
			other.knock_out(int(signf(x_speed)) if x_speed != 0.0 else direction)


func _process_dead() -> void:
	_dead_frames += 1
	if _puffed:
		visible = (_dead_frames / 2) % 2 == 0
		if _dead_frames > 20:
			queue_free()
		return
	global_position += Vector2(x_speed, y_speed) / PlayerPhysics.SUBPIXELS_PER_PIXEL
	y_speed = minf(y_speed + gravity, max_fall_speed)
	if _dead_frames > 180:
		queue_free()
	queue_redraw()


## Placeholder art: an original segmented bug, drawn with primitives.
func _draw() -> void:
	var shell := Color("#5b6b7a")
	var band := Color("#3f4b57")
	var legs := Color("#2a2f36")
	if _puffed:
		draw_circle(Vector2(0, -SIZE.y / 2.0), 3.0 + _dead_frames * 0.4, Color(1, 1, 1, 0.7))
		return
	if mode != Mode.WALK:
		# Curled into a ball; blink shortly before uncurling.
		if mode == Mode.STUNNED and stun_timer < 60 and (stun_timer / 4) % 2 == 0:
			shell = shell.lightened(0.3)
		draw_circle(Vector2(0, -6), 6.0, shell)
		draw_arc(Vector2(0, -6), 4.0, 0.0, TAU, 12, band, 1.0)
		return
	var base_y := -SIZE.y / 2.0
	# Body made of three bands, head on the walking side.
	draw_rect(Rect2(Vector2(-6, base_y - 4), Vector2(12, 8)), shell)
	draw_rect(Rect2(Vector2(-2, base_y - 4), Vector2(1, 8)), band)
	draw_rect(Rect2(Vector2(2, base_y - 4), Vector2(1, 8)), band)
	draw_rect(Rect2(Vector2(direction * 6.0 - 1.5, base_y - 1), Vector2(3, 4)), band)
	draw_rect(Rect2(Vector2(direction * 7.0 - 0.5, base_y - 1), Vector2(1, 1)), Color.WHITE)
	# Little legs.
	var step := 1.0 if (Engine.get_physics_frames() / 6) % 2 == 0 else 0.0
	for x in [-4.0, 0.0, 4.0]:
		draw_rect(Rect2(Vector2(x + step - 0.5, -2), Vector2(1, 2)), legs)
