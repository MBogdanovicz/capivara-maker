class_name Macaco
extends PillBug
## "Macaco-prego" (capuchin monkey), provisional name: a big enemy that takes
## three stomps. It starts as a pitcher: it stands still, throws nuts in
## bursts and jumps (throwing in the air) when the capybara is high above it.
## The first stomp leaves it dizzy for a moment; after that it charges: it
## looks around, rushes at the capybara when it sees it in front, jumps at
## walls and breaks spinner blocks while rushing.
##
## Behavior of the reference game's pitching enemy (sprite $98, shared main
## ChucksMain $02:C1F5), checked in its ROM code; art and name are original.
## Tweakers ($07:F26C+): $1656=00, $1662=0D (box 16 x 16, 4 px above the
## tile), $166E=0B, $167A=F9 (own player contact, checked every frame),
## $1686=11 (no turn on touch), $190F=48 (takes 5 embers).

enum State { LOOK, CHARGE, WAIT, HURT, PITCH }

## Contact box against the capybara: sprite clipping $0D (ROM $03:B56C+):
## x 0..15, from 4 px above the tile top, 16 tall.
const BIG_CONTACT_RECT := Rect2(-8, -20, 15, 16)
## Sprite gravity of these enemies: +3 per frame up to 64 (ROM $02:C303).
const MAX_FALL := 64.0
## Jump at a wall while on the ground (ROM $02:C2EA).
const WALL_JUMP := -64.0
## Pushed down after hitting a ceiling (ROM $02:C262).
const CEILING_DROP := 16.0
## Pitcher hop when the capybara is high above (ROM $02:C3D8-C3E4).
const PITCH_JUMP := -56.0
const PITCH_JUMP_TIMER := 0x3E
## Burst lengths by the pitcher's pattern (ROM $02:C3B3): x position & $30.
const PITCH_TIMERS: Array[int] = [0x7F, 0xBF, 0xFF, 0xDF]
## A throw needs this many frames since the last one (ROM $02:C433).
const THROW_GAP := 8
## Stomps that kill it, and embers (ROM $02:C7E5, $02:A33C).
const STOMPS_TO_KILL := 3
const EMBERS_TO_KILL := 5
## Ember kill speeds (ROM $02:A345, FireKillSpeedX).
const EMBER_KILL_Y := -48.0
const EMBER_KILL_X := 16.0
## Frames the capybara cannot touch it after a stomp (ROM $1564 = 5).
const STOMP_COOLDOWN := 5
## The capybara is pushed away at this speed by a stomp (ROM $02:C79B).
const STOMP_PUSH := 32
## Dizzy step lengths after a stomp (ROM $02:C743), the first one 3.
const HURT_STEPS: Array[int] = [0x0C, 0x10, 0x10, 0x04, 0x08, 0x10, 0x18]
const HURT_FIRST := 3
## Charge speeds, slow and fast (ROM $02:C69F).
const CHARGE_SLOW := 16.0
const CHARGE_FAST := 24.0

var state: State = State.PITCH
## Times stomped or hit by an ember: the original counts both in $1528.
var hits: int = 0
## $187B: the pitch pattern while pitching, "saw the capybara" (fast) while
## charging.
var pattern: int = 0
## Nuts thrown so far (for tests and debugging).
var thrown: int = 0
## Main timer ($1540), throw gap ($1558), dizzy step ($1570).
var timer: int = 0
var _throw_gap: int = 0
var _hurt_step: int = 0
## Pitcher jump in progress ($1534).
var _pitch_jumping: bool = false
## Frame of the last stomp: the original runs the contact after its timers
## ticked, so a timer set by it must not tick in the same frame.
var _stomp_frame: int = -1


func _ready() -> void:
	super._ready()
	gravity = 3
	max_fall_speed = int(MAX_FALL)
	# Body for the ground and wall checks (object clipping 0, like the walkers).
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = SIZE
	shape.shape = rect
	shape.position = Vector2(0, -SIZE.y / 2.0)
	add_child(shape)


## Pitch pattern from the level x like the original (ROM $01:8510): x & $30.
func setup_pitcher(tile_x: int) -> void:
	pattern = tile_x & 3
	state = State.PITCH


## Inedible: the anteater's tongue only bonks on it ($1686 = 11).
func tongue_kind() -> StringName:
	return &"bonk"


func has_own_player_contact() -> bool:
	return true


func player_contact_due() -> bool:
	return true  # $167A bit 5: every frame.


func faces_on_touch() -> bool:
	return false


func get_contact_rect() -> Rect2:
	return Rect2(global_position + BIG_CONTACT_RECT.position, BIG_CONTACT_RECT.size)


func is_charging() -> bool:
	return state in [State.LOOK, State.CHARGE, State.WAIT]


## Its own contact routine (ROM $02:C79D-C819): any touch with the feet (at
## the start of the frame) more than 4 px above its feet is a stomp, rising
## or not, spin jump or not. Three stomps kill it; the first one of a set
## makes it dizzy and pushes the capybara away at 32. Stomps while dizzy only
## bounce. Any other touch hurts.
func touch_capybara(capybara: Capybara, input: PlayerInput) -> void:
	# $D3 - sprite y < -20, with $D3 = feet - 32 and sprite y = feet - 16.
	if capybara.frame_start_feet_y() - global_position.y >= -4.0:
		capybara.touch_hazard()
		return
	block_player_contact(STOMP_COOLDOWN)
	capybara.bounce_off_enemy(input)
	if state == State.HURT:
		return
	hits += 1
	if hits >= STOMPS_TO_KILL:
		_die(0.0, 0.0)
		return
	state = State.HURT
	timer = HURT_FIRST
	_stomp_frame = Engine.get_physics_frames()
	_hurt_step = 0
	var away := 1 if capybara.global_position.x >= global_position.x else -1
	capybara.x_raw = away * STOMP_PUSH * 256


## An ember hit: the fifth (counting stomps) kills it (ROM $02:A333-A352).
func turn_into_coin(_direction_hint: int) -> void:
	hits += 1
	if hits >= EMBERS_TO_KILL:
		var player := get_tree().get_first_node_in_group(&"player") as Node2D
		var away := -1
		if player != null and player.global_position.x < global_position.x:
			away = 1
		_die(EMBER_KILL_X * away, EMBER_KILL_Y)


## The kite, a quake or a bumped block kill it at once (ROM $02:9404-94BD:
## status 2, as it cannot be stunned).
func bump_from_below(player_x: float, hop: float = BUMP_HOP_SPEED) -> void:
	if mode == Mode.DEAD:
		return
	_die(BUMP_SIDE_SPEED * (-1 if player_x >= global_position.x else 1), -hop)


func _die(sx: float, sy: float) -> void:
	mode = Mode.DEAD
	_dead_frames = 0
	x_speed = sx
	y_speed = sy
	collision_mask = 0


func _process_mode() -> void:
	if mode == Mode.DEAD:
		_process_dead()
		return
	# The original counts its timers down before the sprite runs.
	if timer > 0 and _stomp_frame != Engine.get_physics_frames():
		timer -= 1
	if _throw_gap > 0:
		_throw_gap -= 1
	_move_body()
	match state:
		State.PITCH:
			_process_pitch()
		State.HURT:
			_process_hurt()
		State.LOOK:
			_process_look()
		State.WAIT:
			if timer == 0:
				state = State.CHARGE
				timer = 0x40
		State.CHARGE:
			_process_charge()


## Movement of ChucksMain (ROM $02:C25B-C32B): a ceiling sends it down at 16;
## a wall stops it, and on the ground it jumps (or, rushing, breaks spinner
## blocks: the one touched and the one above); standing on the ground zeroes
## its speed before its state sets it again; then gravity.
func _move_body() -> void:
	# Moving up, it is never on the ground (so a jump is not cancelled).
	var on_floor := is_on_floor() and y_speed >= 0.0
	var move_x := x_speed
	var move_y := 0.0 if on_floor else y_speed
	var jumped := false
	if x_speed != 0.0 and test_move(global_transform, Vector2(signf(x_speed), 0)):
		if on_floor and not (pattern != 0 and _break_blocks(signf(x_speed))):
			move_x = 0.0
			y_speed = WALL_JUMP
			move_y = WALL_JUMP * 2.0  # Its y moves twice in that frame.
			jumped = true
		elif not on_floor:
			move_x = 0.0
	if on_floor and not jumped:
		x_speed = 0.0
		y_speed = 0.0
		move_y = gravity  # Keep floor contact.
	velocity = Vector2(PlayerPhysics.to_pixels_per_second(move_x), PlayerPhysics.to_pixels_per_second(move_y))
	move_and_slide()
	if is_on_ceiling() and y_speed < 0.0:
		y_speed = CEILING_DROP
	y_speed += gravity
	if y_speed > MAX_FALL:
		y_speed = MAX_FALL


## Breaks the spinner block it runs into and the one above (ROM $02:C29A-C2E2).
func _break_blocks(dir: float) -> bool:
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
	if level == null:
		return false
	var cell := level.cell_at(global_position + Vector2(dir * (SIZE.x / 2.0 + 1.0), -SIZE.y / 2.0))
	if not level.break_block(cell):
		return false
	level.break_block(cell + Vector2i.UP)
	return true


## Pitching (ROM $02:C3CB-C45E).
func _process_pitch() -> void:
	if _pitch_jumping:
		if timer == 0:
			_pitch_jumping = false
			return
		if timer >= 0x20 and timer < 0x30:
			y_speed = 0.0  # Hangs in the air for 16 frames.
		if timer == 0x26:
			_throw()
		return
	var player := _player()
	# $D3 - sprite y < -48: the capybara's feet more than 32 px above its feet.
	if player != null and player.frame_start_feet_y() - global_position.y < -32.0:
		y_speed = PITCH_JUMP
		timer = PITCH_JUMP_TIMER
		_pitch_jumping = true
	var frame := Engine.get_physics_frames()
	if frame & 7 == 0 and timer != 0:
		timer += 1  # The burst timer runs at 7/8 speed.
	if frame & 0x3F == 0 and player != null:
		face_toward(player.global_position.x)
	if timer == 0:
		timer = PITCH_TIMERS[pattern & 3]
	if timer < 0x40:
		return  # Resting between bursts.
	if timer & 0x1F == 6 and _throw_gap == 0 and _throw():
		_throw_gap = THROW_GAP


func is_winding_up() -> bool:
	return state == State.PITCH and (timer >= 0x40 or _pitch_jumping)


## Throws a nut ahead (ROM $02:C466-C4B4): none while off screen vertically.
func _throw() -> bool:
	var screen := _screen_rect()
	if screen.size != Vector2.ZERO \
			and (global_position.y - 16.0 < screen.position.y - 16.0 or global_position.y - 16.0 > screen.end.y):
		return false
	var nut := ThrownNut.new()
	var ahead := 8.0 if direction > 0 else -16.0
	nut.setup(global_position + Vector2(ahead, -16.0), ThrownNut.SPEED * direction)
	get_parent().add_child(nut)
	nut.reset_physics_interpolation()
	nut.advance()
	thrown += 1
	return true


## Dizzy after a stomp (ROM $02:C74A-C793), then it charges, fast.
func _process_hurt() -> void:
	if timer != 0:
		return
	_hurt_step += 1
	if _hurt_step < HURT_STEPS.size():
		timer = HURT_STEPS[_hurt_step]
		return
	state = State.WAIT
	timer = 0x30
	pattern += 1
	_pitch_jumping = false
	var player := _player()
	if player != null:
		face_toward(player.global_position.x)


## Looking around (ROM $02:C63B-C69D): every 16 frames, if the capybara's feet
## are between 24 px above and 56 px below its feet, it faces it and gets
## ready to rush; when the timer ends it turns around and walks the other way.
func _process_look() -> void:
	pattern = 0
	var player := _player()
	if timer & 0x0F == 0 and player != null:
		var dy := player.frame_start_feet_y() - global_position.y
		if dy >= -24.0 and dy < 56.0:
			face_toward(player.global_position.x)
			pattern = 1
			_start_wait()
			return
	if timer == 0:
		direction = -direction
		_start_wait()


func _start_wait() -> void:
	state = State.WAIT
	timer = 0x18


## Rushing (ROM $02:C6A7-C724): seeing the capybara ahead (feet within 32 px
## above to 64 px below) keeps it rushing fast; when the timer ends it looks
## around again for 64 to 127 frames.
func _process_charge() -> void:
	var player := _player()
	if player != null:
		var dy := player.frame_start_feet_y() - global_position.y
		var ahead := (1 if player.global_position.x >= global_position.x else -1) == direction
		if dy >= -32.0 and dy < 64.0 and ahead:
			timer = 0x20
			pattern = 0x20
	if timer == 0:
		state = State.LOOK
		timer = (randi() & 0x3F) | 0x40
	if is_on_floor():
		x_speed = (CHARGE_FAST if pattern != 0 else CHARGE_SLOW) * direction


func _player() -> Capybara:
	return get_tree().get_first_node_in_group(&"player") as Capybara


func _screen_rect() -> Rect2:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return Rect2()
	var size := get_viewport_rect().size / camera.zoom
	return Rect2(camera.get_screen_center_position() - size / 2.0, size)


## Placeholder art: a brown capuchin monkey two tiles tall with a cream face;
## one arm raised while it throws, leaning forward while it rushes, eyes
## spinning while dizzy.
func _draw() -> void:
	var d := float(direction)
	var fur := Color("#7a4a26")
	var face := Color("#f0d6a8")
	var dead := mode == Mode.DEAD
	if dead:
		draw_set_transform(Vector2(0, -12), PI, Vector2.ONE)
	var lean := 3.0 * d if state == State.CHARGE else 0.0
	# Legs and body.
	draw_rect(Rect2(-6, -6, 4, 6), fur.darkened(0.2))
	draw_rect(Rect2(2, -6, 4, 6), fur.darkened(0.2))
	draw_rect(Rect2(-7 + lean * 0.5, -18, 14, 13), fur)
	draw_rect(Rect2(-4 + lean * 0.5, -15, 8, 8), face.darkened(0.1))
	# Head with the dark cap of the capuchin.
	var head := Vector2(lean, -24)
	draw_circle(head, 7.0, fur)
	draw_rect(Rect2(head.x - 6, head.y - 7, 12, 4), Color("#2b1a10"))
	draw_circle(head + Vector2(2.0 * d, 1), 4.5, face)
	if state == State.HURT:
		var t := float(Engine.get_physics_frames() % 16) / 16.0 * TAU
		for i in 2:
			var c := head + Vector2((i * 4 - 2) + 2.0 * d, 0)
			draw_circle(c + Vector2(cos(t), sin(t)) * 1.2, 0.9, Color.BLACK)
	else:
		draw_circle(head + Vector2(3.0 * d, 0), 1.0, Color.BLACK)
		draw_circle(head + Vector2(0.5 * d, 0), 1.0, Color.BLACK)
	# Tail.
	draw_line(Vector2(-7 * d, -8), Vector2(-12 * d, -14), fur, 2.0)
	# Throwing arm.
	var hand := Vector2(8 * d, -12)
	if is_winding_up():
		hand = Vector2(-4 * d, -30) if (timer & 0x1F) > 8 else Vector2(10 * d, -20)
		draw_circle(hand, 2.5, Color("#5b3a1e"))
	draw_line(Vector2(4 * d, -16), hand, fur.darkened(0.1), 3.0)
	if dead:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
