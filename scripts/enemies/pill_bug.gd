class_name PillBug
extends CharacterBody2D
## "Tatuzinho" (pill bug): the basic walking enemy.
##
## It walks slowly, turns at walls and walks off ledges. Stomping it flips it
## onto its back (STUNNED) for about 8 seconds. While stunned, touching it
## kicks it (also when landing on it: no bounce), holding Run picks it up, and
## a spin jump destroys it. A kicked ball hops forward, stops after a few
## frames on the ground and kills enemies it hits while in the air. When the
## timer runs out it simply walks again, wherever it is: woken in the air it
## can be stomped again for an extra bounce (the classic "walker jump").
##
## Behavior follows the reference game's round walker (sprite $0F), checked in
## its ROM code; art and name are original. Units are the player's:
## subpixels per frame.

enum Mode { WALK, STUNNED, CARRIED, DEAD }

const SIZE := Vector2(12, 12)
## Box used for contact with the capybara: 12x10, bottom 3 px above the feet.
## Same as the original walker's sprite clipping 0 (ROM $03:B56C-B620).
const CONTACT_RECT := Rect2(-6, -13, 12, 10)
## Stun timer set by a stomp, kick or bump (ROM $01:AA28, $01:AA0B).
const STUN_TIME := 255
## Y speed a stunned bug bounces with when it lands, indexed by its falling
## speed / 4 (ROM $01:97D5, table $01:97AF + $13 for this sprite).
const LANDING_BOUNCE: Array[int] = [0, 0, 0, 0, -2, -4, -8, -20, -20, -20, -24, -28, -32, -36, -40, -44, -48]
## Frames the capybara cannot touch it after a kick or release (ROM $01:AAA4, $01:A0A6).
const RELEASE_GRACE_FRAMES := 16

## Sprite slots handed out in turn, like the original's 12 sprite slots.
static var _next_slot: int = 0

## Walking speed (ROM $01:88EC: 8, slow walker).
@export var walk_speed: int = 8
## Sprite gravity and terminal speed (ROM $01:9030, $01:902E).
@export var gravity: int = 3
@export var max_fall_speed: int = 64
## Kick speed (ROM $01:9F6B).
@export var kick_speed: int = 46
## Upward speed when thrown up (ROM $01:A06C).
@export var throw_up_speed: int = 112
## Upward speed when the block under it is hit from below. Approximation.
@export var bump_hop_speed: int = 48

var mode: Mode = Mode.WALK
## Sprite slot; its parity picks the frames the capybara contact is checked.
var slot: int = 0
var direction: int = -1
var x_speed: float = 0.0
var y_speed: float = 0.0
## Counts down while stunned; it wakes up when it reaches 3 (see _tick_stun).
var stun_timer: int = 0

var _grace: int = 0
var _dead_frames: int = 0
var _puffed: bool = false
## Set by a kick: the next frame only restarts the stun timer (the kicked
## state lasts one frame for this sprite, ROM $01:991B -> $01:AA0B).
var _kick_hold: bool = false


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
			_tick_stun()  # The timer keeps running in the hands (ROM $01:A002).
			if mode == Mode.CARRIED:
				_knock_out_touched_enemies()
			queue_redraw()
			return  # The carrier positions it.
		Mode.DEAD:
			_process_dead()
			return
		Mode.STUNNED:
			if _kick_hold:
				_kick_hold = false
				if stun_timer > 0:
					stun_timer = STUN_TIME
				queue_redraw()
				return
			if _tick_stun():
				_process_walk()
			else:
				_process_stunned()
		Mode.WALK:
			_process_walk()
	queue_redraw()


## Normal walking (ROM $01:8AFC): the speed is only set while on the ground,
## so a bug that woke up in the air keeps its momentum until it lands.
func _process_walk() -> void:
	if is_on_floor():
		x_speed = walk_speed * direction
	_move()
	if is_on_wall() and signf(get_wall_normal().x) == -direction:
		direction = -direction


## Stunned (ROM $01:953C): on landing the X speed halves every frame and it
## bounces by its falling speed; a ceiling pushes it down at 16; a wall
## reverses it at a quarter of the speed (ROM $01:999E, $01:95E9).
func _process_stunned() -> void:
	_move()
	if is_on_floor():
		var landing_speed := maxi(int(y_speed), 0)
		x_speed = signf(x_speed) * floorf(absf(x_speed) / 2.0)
		y_speed = LANDING_BOUNCE[mini(landing_speed >> 2, LANDING_BOUNCE.size() - 1)]
	elif is_on_ceiling():
		y_speed = 16.0
	if is_on_wall():
		x_speed = floorf(floorf(-x_speed / 2.0) / 2.0)
		direction = -direction
	if not is_on_floor():
		_knock_out_touched_enemies()


## Moves one frame, then applies gravity (ROM $01:9032).
func _move() -> void:
	var move_y := y_speed
	if is_on_floor() and move_y == 0.0:
		move_y = gravity  # Keep floor contact.
	velocity = Vector2(PlayerPhysics.to_pixels_per_second(x_speed), PlayerPhysics.to_pixels_per_second(move_y))
	move_and_slide()
	y_speed = minf(y_speed + gravity, max_fall_speed)
	if mode == Mode.WALK and is_on_floor() and y_speed > 0.0:
		y_speed = 0.0
	if is_on_ceiling() and y_speed < 0.0:
		y_speed = 0.0


## Stun timer (ROM $01:80F3 and $01:965C-96D7): it drops by one every frame
## and goes back up by one on even frames, so it runs at half speed; at 3 the
## bug wakes up and walks again. Returns true on waking up.
func _tick_stun() -> bool:
	if stun_timer > 0:
		stun_timer -= 1
	if stun_timer == 3 or stun_timer == 1:
		stun_timer = 0
		mode = Mode.WALK
		collision_mask = 1
		return true
	if stun_timer != 0 and Engine.get_physics_frames() % 2 == 0:
		stun_timer += 1
	return false


## Turns to face the given x (ROM $01:AD30: facing right when it is at or to
## the right of the bug).
func face_toward(x: float) -> void:
	direction = 1 if x >= global_position.x else -1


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


## Stomped by a normal jump: flips onto its back. Its speed is kept, so it
## skids to a stop (ROM $01:AA14-AA2F).
func stomp() -> void:
	mode = Mode.STUNNED
	stun_timer = STUN_TIME


## Destroyed by a spin jump: vanishes in a puff.
func spin_kill() -> void:
	mode = Mode.DEAD
	_puffed = true
	_dead_frames = 0
	collision_mask = 0


## Hit by a thrown or carried enemy: flips over and falls off the screen at
## 16 sideways and -48 up (ROM $01:A685-A6D6).
func knock_out(x_dir: int) -> void:
	mode = Mode.DEAD
	_dead_frames = 0
	x_speed = 16.0 * x_dir
	y_speed = -48.0
	collision_mask = 0


## The block under it was hit from below: it curls up and hops.
func bump_from_below(away: int) -> void:
	if mode == Mode.CARRIED or mode == Mode.DEAD:
		return
	mode = Mode.STUNNED
	stun_timer = STUN_TIME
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


## Picked up. Its speeds are kept (only a release sets them), so a bug that
## wakes up in the hands moves on with the speed it was caught with
## (ROM $01:AA66 changes only the status).
func pick_up() -> void:
	mode = Mode.CARRIED
	collision_mask = 0


## Releases a carried bug (ROM $01:A015-A0B0). kind is &"kick", &"up" or
## &"drop". It stays stunned and keeps its timer, except that a kick restarts
## the timer. Let go on the ground it also gets a -20 hop.
func release(kind: StringName, facing: int, carrier_speed: float, carrier_on_floor: bool, carrier_x: float) -> void:
	collision_mask = 1
	_grace = RELEASE_GRACE_FRAMES
	mode = Mode.STUNNED
	y_speed = -20.0 if carrier_on_floor else 0.0
	match kind:
		&"up":
			x_speed = floorf(carrier_speed / 2.0)
			y_speed = -throw_up_speed
		&"drop":
			global_position.x = carrier_x + 13.0 * facing
			x_speed = 4.0 * facing
			y_speed = 0.0
		_:
			x_speed = kick_speed * facing
			if carrier_speed * facing > 0.0:
				x_speed += floorf(carrier_speed / 2.0)
			_kick_hold = true


## Kicked by touching it while it is stunned (ROM $01:AA8A-AAB1): it hops at
## -16 and flies away from the capybara at the kick speed.
func kick(toward: int) -> void:
	collision_mask = 1
	_grace = RELEASE_GRACE_FRAMES
	mode = Mode.STUNNED
	x_speed = kick_speed * toward
	y_speed = -16.0
	_kick_hold = true


## A stunned bug in the air, or one being carried, kills any enemy it touches
## and dies too (ROM $01:A555, $01:A685): it bounces back at 16, the other one
## flies on in its direction.
func _knock_out_touched_enemies() -> void:
	var rect := get_rect()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var other := node as PillBug
		if other == null or other == self or other.mode == Mode.DEAD:
			continue
		if rect.intersects(other.get_rect()):
			var going := -1 if x_speed < 0.0 else 1
			other.knock_out(going)
			knock_out(-going)
			return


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
		if mode == Mode.STUNNED and stun_timer < 30 and (stun_timer / 2) % 2 == 0:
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
