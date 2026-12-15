class_name Jabuti
extends PillBug
## "Jabuti" (Brazilian tortoise): the shelled walker.
##
## It walks slowly and walks off ledges. A stomp leaves its shell behind and
## pushes the jabuti out of it, sliding away from the capybara (a BareJabuti).
## The empty shell lies still (STUNNED, no timer) until it is kicked, picked
## up or entered again by a shell-less jabuti. A kicked shell slides at a
## constant speed, bounces off walls, hits blocks from the side and knocks out
## enemies. Hit from below while walking, the jabuti hides in its shell upside
## down and climbs out about 8 seconds later, hopping away as a BareJabuti.
##
## Behavior follows the reference game's green shelled walker (sprite $04),
## checked in its ROM code; art and name are original. Tweakers ($07:F26C+):
## $1656=10, $1662=40, $166E=0A, $167A=00, $1686=02, $190F=A0.

const BareJabutiScene := preload("res://scenes/enemies/jabuti_bare.tscn")

## Landing bounce of a stunned shell by falling speed / 4 (ROM $01:97AF, no
## offset for this sprite).
const SHELL_LANDING_BOUNCE: Array[int] = [0, 0, 0, -8, -8, -8, -8, -8, -8, -9, -10, -11, -12, -13, -14, -24, -24, -24, -24]
## A kicked shell slower than this stops (ROM $01:992D: X speed + $20 < $40).
const KICKED_MIN_SPEED := 32.0
## A kicked shell on the ground is pushed down at 16 (ROM $01:9971).
const KICKED_GROUND_Y_SPEED := 16.0
## Speed of a jabuti pushed out by a stomp (ROM $01:97AD: $C0 / $40).
const SLIDE_OUT_SPEED := 64.0
## Hop of a jabuti climbing out when its timer runs out (ROM $01:972D).
const CLIMB_OUT_HOP := 48.0
## Frames a new shell-less jabuti ignores other enemies (ROM $01:9718).
const NEW_BARE_NO_CONTACT := 16
## Hops of the winged kind (ROM GreenParaKoopa, after IsOnGround): $D0 when it was placed on an
## odd tile row ($160E = Y & $10 in InitGrnBounceKoopa), else $B0.
const WING_HOP_LOW := 48.0
const WING_HOP_HIGH := 80.0
## Kick speed of a blue shell-less jabuti (ROM $01:A6D7).
const BLUE_KICK_SPEED := 48.0

## Winged kind (the reference game's green bouncing flier, sprite $09): it
## hops along; a stomp takes its wings and it walks on ($01:A998, number $04).
var winged: bool = false
## Hops low (-48) instead of high (-80).
var low_hop: bool = false
## Held by a blue shell-less jabuti this frame: a slow sliding shell does not
## stop (ROM $1528, checked in HandleSprKicked).
var caught: bool = false

## The original's $C2 while sliding: the stun timer of whatever is inside,
## saved by the kick (ROM $01:AA9A, $01:A07D).
var _inside: int = 0
## Counts down after a shell-less jabuti got in; at 1 the shell walks again
## (ROM $1558, $01:8ACF, $01:9664-969B).
var _enter_timer: int = 0
## Set while it bounces after a landing (see _landing_bounce).
var _bounced: bool = false
## Frame of the last stomp: the original counts timers down at the start of
## a sprite's turn, before the capybara can touch it, so a timer set by a
## stomp first drops the next frame, whatever order things run in here.
var _stomp_frame: int = -1


## Stomped (ROM $01:AA01-AA2F). A walking jabuti becomes a shell with timer 2,
## so next frame the jabuti slides out of it. A kicked shell stops, and pushes
## out whatever is inside. Its X speed is kept, so it skids to a stop.
func stomp() -> void:
	if winged and mode == Mode.WALK:
		winged = false
		y_speed = 0.0
		return
	var occupied := mode == Mode.WALK or (mode == Mode.KICKED and _inside != 0)
	mode = Mode.STUNNED
	stun_timer = 2 if occupied else 0
	_inside = 0
	_stomp_frame = Engine.get_physics_frames()


## Stun timer of a shell (ROM $01:965C-972B). Returns true when the shell
## walks again (a shell-less jabuti got in).
func _tick_stun() -> bool:
	if _stomp_frame == Engine.get_physics_frames():
		return false
	if stun_timer > 0:
		stun_timer -= 1
	if _enter_timer > 0:
		_enter_timer -= 1
		if _enter_timer == 1:
			_enter_timer = 0
			mode = Mode.WALK
			upside_down = false
			collision_mask = AsciiLevel.SPRITE_MASK
			_face_player()  # ROM $01:9679.
			return true
	if stun_timer == 0:
		return false
	if stun_timer == 3 or stun_timer == 1:
		_push_out_occupant(stun_timer == 1)
		stun_timer = 0
		return false
	if Engine.get_physics_frames() % 2 == 0:
		stun_timer += 1
	return false


## The jabuti inside leaves the shell as a new shell-less jabuti; the shell
## stays, empty (ROM $01:96E1-9762). After a stomp (timer 1) it slides out
## away from the capybara; when the timer runs out (3) it hops out and walks
## away.
func _push_out_occupant(sliding: bool) -> void:
	var bare: BareJabuti = BareJabutiScene.instantiate()
	get_parent().add_child(bare)
	bare.global_position = global_position
	bare.reset_physics_interpolation()
	bare.mark_spawned_now()
	bare.block_sprite_contact(NEW_BARE_NO_CONTACT)
	var away := -1 if _player_x() >= global_position.x else 1
	bare.direction = away
	if sliding:
		bare.start_slide(SLIDE_OUT_SPEED * away)
	else:
		bare.y_speed = -CLIMB_OUT_HOP
		bare.x_speed = bare.walk_speed * away


## A shell is always a plain jabuti's: a winged one knocked into its shell
## (bumped from below, $02:9497) becomes sprite $04 (SpriteToSpawn, `$1686`
## bit 6), so whoever gets back in walks without wings.
func _lose_wings() -> void:
	if winged:
		winged = false
		low_hop = false


## Kicked by touching it (ROM $01:AA94-AAB1): it slides away from the
## capybara at the kick speed, keeping whatever is inside.
func kick(toward: int) -> void:
	collision_mask = AsciiLevel.SPRITE_MASK
	_grace = RELEASE_GRACE_FRAMES
	x_speed = kick_speed * toward
	_start_kick()


func _start_kick() -> void:
	mode = Mode.KICKED
	_inside = stun_timer
	_enter_timer = 0  # A jabuti getting in is lost (ROM $01:9A2A-9A3D).


## A shell is never thrown upward when let go (only the round walker hops).
func _release_hop(_carrier_on_floor: bool) -> float:
	return 0.0


## Sliding shell (ROM $01:9913-998F): constant speed; it stops when slower
## than 32. On the ground it is pushed down at 16; a wall reverses it and the
## block there is hit.
func _process_stunned() -> void:
	_lose_wings()
	super._process_stunned()
	if is_on_floor() and y_speed == 0.0:
		_bounced = false


func _process_kicked() -> void:
	_lose_wings()
	var held := caught
	caught = false
	if not held and x_speed > -KICKED_MIN_SPEED and x_speed < KICKED_MIN_SPEED:
		stomp()  # Same as $01:AA0B: stunned, occupant pushed out.
		_process_stunned()
		return
	if x_speed != 0.0:  # UpdateDirection keeps it at speed 0 (a caught shell).
		direction = 1 if x_speed > 0.0 else -1
	_move()
	if is_on_floor():
		y_speed = KICKED_GROUND_Y_SPEED
	if is_on_wall():
		_hit_block_at(global_position + Vector2(direction * (SIZE.x / 2.0 + 2.0), -SIZE.y / 2.0))
		x_speed = -x_speed
		direction = -direction


## The winged kind keeps its direction when it hurts the capybara ($1686 = 52;
## the walking jabuti has 02 and turns).
func _faces_on_touch() -> bool:
	return not winged


## Sets up the winged kind from a level sprite placed on `tile_y`.
func make_winged(tile_y: int) -> void:
	winged = true
	low_hop = tile_y & 1 == 1


## Kicked by a blue shell-less jabuti (ROM $01:8977-89B2): slides at 48 its
## way, keeping whatever is inside; no enemy contact for 8 frames.
func kick_by_walker(toward: int) -> void:
	x_speed = BLUE_KICK_SPEED * toward
	_start_kick()
	block_sprite_contact(8)


## Walking, or hopping for the winged kind (ROM GreenParaKoopa, up to $01:8CB7): X speed 8 its
## way (0 against a wall), gravity 3 then -1 each frame, so 2; on landing it
## hops again; a wall turns it.
func _process_walk() -> void:
	if not winged:
		super._process_walk()
		return
	x_speed = walk_speed * direction
	if is_on_wall() and signf(get_wall_normal().x) == -direction:
		x_speed = 0.0
	_move()
	y_speed -= 1.0
	if is_on_floor():
		y_speed = -(WING_HOP_LOW if low_hop else WING_HOP_HIGH)
	if is_on_wall() and signf(get_wall_normal().x) == -direction:
		direction = -direction


## Approximation: the original keeps the sub-pixel part of the position when
## a sprite lands, which ends the chain of small -8 hops after one or two;
## here a landing slower than 16 right after a bounce simply stops it.
func _landing_bounce() -> Array[int]:
	var table := SHELL_LANDING_BOUNCE
	if _bounced:
		table = table.duplicate()
		for i in 4:
			table[i] = 0
	_bounced = true
	return table


## Sprites below $0D only lose speed at a wall: they do not turn or hit the
## block (ROM $01:95E0-95F0).
func _stunned_hits_wall() -> void:
	x_speed = floorf(floorf(x_speed / 2.0) / 2.0)


func _occupant_timer() -> int:
	if mode == Mode.KICKED:
		return _inside
	return stun_timer | _enter_timer


func _dies_with_what_it_hits() -> bool:
	return false


func is_enterable_shell() -> bool:
	return mode == Mode.STUNNED and stun_timer == 0 and is_on_floor()


## Kept in the anteater's mouth as an empty shell ($1686 = 02; 42 / 52 winged).
func tongue_kind() -> StringName:
	return &"mouth"


func is_entering() -> bool:
	return _enter_timer > 0


## True while a jabuti is inside (it will come out, or walk again).
func is_occupied() -> bool:
	return _occupant_timer() != 0


## A shell-less jabuti landed in this shell (ROM $01:8AC9-8AD6).
func take_in() -> void:
	_enter_timer = 16


func _face_player() -> void:
	face_toward(_player_x())


func _player_x() -> float:
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	return player.global_position.x if player != null else global_position.x


## Placeholder art: an original tortoise inspired by the red-footed jabuti:
## dark domed shell with golden scute centers, dark head and legs with
## orange-red scales.
func _draw() -> void:
	if _puffed:
		draw_circle(Vector2(0, -SIZE.y / 2.0), 3.0 + _dead_frames * 0.4, Color(1, 1, 1, 0.7))
		return
	var skin := Color("#3d3833")
	var scales := Color("#e0572a")
	var shake := 0.0
	if mode != Mode.WALK:
		if is_occupied() and stun_timer > 0 and stun_timer < 64:
			shake = 1.0 if (Engine.get_physics_frames() / 2) % 2 == 0 else -1.0
			# Feet peeking out of the shell before it climbs out.
			draw_rect(Rect2(Vector2(-5 + shake, -2), Vector2(2, 2)), scales)
			draw_rect(Rect2(Vector2(3 + shake, -2), Vector2(2, 2)), scales)
		_draw_shell(Vector2(shake, 0), upside_down or mode == Mode.DEAD, mode == Mode.KICKED)
		return
	var step := 1.0 if (Engine.get_physics_frames() / 8) % 2 == 0 else 0.0
	var f := float(direction)
	# Legs, head and tail.
	draw_rect(Rect2(Vector2(-5 + step, -3), Vector2(3, 3)), skin)
	draw_rect(Rect2(Vector2(2 - step, -3), Vector2(3, 3)), skin)
	draw_rect(Rect2(Vector2(-4 + step, -1), Vector2(1, 1)), scales)
	draw_rect(Rect2(Vector2(3 - step, -1), Vector2(1, 1)), scales)
	draw_rect(Rect2(Vector2(-f * 8.0 - 0.5, -4), Vector2(1, 1)), skin)
	_draw_shell(Vector2(0, -2), false, false)
	if winged:
		# Two small leaf-green wings on the shell, flapping.
		var flap := -3.0 if (Engine.get_physics_frames() / 4) % 2 == 0 else 0.0
		var wing := Color("#e8f4d4")
		draw_colored_polygon(PackedVector2Array([Vector2(-f * 2.0, -9), Vector2(-f * 9.0, -14 + flap), Vector2(-f * 7.0, -7)]), wing)
	var head_x := f * 8.0 - 2.5
	draw_rect(Rect2(Vector2(head_x, -10), Vector2(5, 5)), skin)
	draw_rect(Rect2(Vector2(head_x + (3.0 if f > 0.0 else 1.0), -9), Vector2(1, 1)), Color.WHITE)
	draw_rect(Rect2(Vector2(head_x + 1.5, -7), Vector2(2, 1)), scales)


func _draw_shell(offset: Vector2, flipped: bool, spinning: bool) -> void:
	var shell := Color("#2b2119")
	var rim := Color("#5a4632")
	var gold := Color("#e3b23c")
	var base_y := offset.y - 1.0
	var points := PackedVector2Array()
	for i in 9:
		var a := PI * i / 8.0
		var y := -sin(a) * 9.0
		if flipped:
			y = -y - 9.0
		points.append(Vector2(offset.x + cos(a) * 7.0, base_y + y))
	draw_colored_polygon(points, shell)
	draw_rect(Rect2(Vector2(offset.x - 7, base_y - (8.0 if flipped else 1.0)), Vector2(14, 1)), rim)
	# Three golden scute centers; they roll while the shell slides.
	var roll := 0.0
	if spinning:
		roll = float((Engine.get_physics_frames() / 2) % 3) * 2.0 - 2.0
	for x in [-4.0, 0.0, 4.0]:
		var sx := offset.x + wrapf(x + roll, -5.0, 6.0)
		draw_rect(Rect2(Vector2(sx - 1.0, base_y - 5.0), Vector2(2, 2)), gold)
