class_name PowerItem
extends CharacterBody2D
## Items the capybara collects by touching them: the guava (grow item), the
## pepper (power item) and loose coins.
##
## Behavior follows the reference game's power-up and moving-coin sprites
## (ROM bank 01, `$01:C30F-C4AC`); names and art are original:
##   - Out of a block the item rises 4 subpx/frame for 62 frames (`$02:8A11`,
##     `$01:C3A4`) and can be collected after the first 8 (`$01:C48D`).
##   - The guava walks at 16 subpx/frame (8 doubled, `$01:8DBB` and `$01:C3DF`),
##     turns at walls and falls off ledges. The pepper does not move sideways.
##   - A loose coin (an enemy hit by an ember) hops at -48 and drifts at 8,
##     bouncing back up at half its fall speed (`$02:A136`, `$01:C450`).
##   - The 1-up (the golden guava) walks like the guava and gives a life.
##   - Hidden items pop up at -64 (ROM `$03:C33A`), walking the way the
##     capybara moves.
##   - Sprite gravity is 3 per frame up to 64 (`$01:9030`, `$01:902E`).
##   - The kite (the flying power, ROM sprite routine `$01:C6ED`) shoots out of
##     its block at -48, slowing by 1 per frame for 44 frames (`$02:8A11`),
##     then swings left and right as it drifts down, through walls.

enum Kind { GUAVA, PEPPER, COIN, KITE, ONE_UP, FORM }
## How a form item (Kind.FORM, a drawn sprite with Model "form item") moves:
## like the guava (walks), the pepper (stays) or the kite (rises, then swings
## down).
enum Moves { WALK, STILL, RISE }

const SIZE := Vector2(12, 12)
## Box used for contact with the capybara (approximation: one tile).
const CONTACT_RECT := Rect2(-8, -16, 16, 16)
const EMERGE_FRAMES := 62
const EMERGE_SPEED := 4
## The item can be collected once its rise timer drops below 0x36.
const COLLECTIBLE_BELOW := 54
const GRAVITY := 3
const MAX_FALL_SPEED := 64
const GUAVA_SPEED := 16
const COIN_SPEED := 8
const COIN_HOP := 48
## Hop when a block is hit under the item (ROM $02:94A2: Y speed 0xC0), after
## which the same quake cannot touch it for 8 frames ($154C at $02:9406).
const BLOCK_HOP := 64
const BLOCK_HOP_COOLDOWN := 8
## Removed once it falls this far below where it appeared (out of the level).
const FALL_OUT_DISTANCE := 1024.0
## Kite launch out of a block (ROM `$02:8A15-8A1D`: Y speed 0xD0, `$154C` =
## 0x2C) and its collect delay (`$1540` = 0x3E, collectible below 0x36).
const KITE_LAUNCH_SPEED := -48.0
const KITE_LAUNCH_FRAMES := 0x2C
const KITE_COLLECT_DELAY := 8
const RESERVE_FALL_SPEED := 16.0
## Pop-up hop of a hidden item, and the frames it cannot be collected: 32 for
## the invisible guava, 16 for the hidden 1-up ($154C, ROM $03:C320, $03:C301).
const POP_UP_SPEED := -64.0
const HIDDEN_GUAVA_DELAY := 0x20
const ONE_UP_DELAY := 0x10
## Kite swing (ROM `$01:C6E6-C6EA`): the X speed changes by 2 per frame
## toward +-32, then swings back; the Y speed depends on the swing half.
const KITE_SWING_ACCEL: Array[float] = [2.0, -2.0]
const KITE_SWING_END: Array[float] = [32.0, -32.0]
const KITE_SWING_FALL: Array[float] = [16.0, -4.0, 14.0]

@export var kind: Kind = Kind.GUAVA
## Kind.FORM: the drawn form (FormArt id) it gives, and how it moves.
var form_id: StringName = &""
var moves: Moves = Moves.WALK

var direction: int = 1
var x_speed: float = 0.0
var y_speed: float = 0.0

var _emerge_timer: int = 0
var _emerge_top: float = 0.0
var _start_y: float = 0.0
var _frame: int = 0
var _bump_cooldown: int = 0
## Kite: frames left of a straight rise (ROM `$154C`), swing half (`$1528`).
var _rise_timer: int = 0
## A kite placed in the level rests while it touches a block ($C2 set).
var _resting := false
var _swing: int = 0
var _collect_delay: int = 0
## Dropped from the reserve box (ROM `$1534`).
var _from_reserve: bool = false


func _ready() -> void:
	add_to_group(&"items")
	collision_layer = 0
	collision_mask = AsciiLevel.SPRITE_MASK if _emerge_timer == 0 and moves_as() != Kind.KITE else 0
	floor_snap_length = 2.0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = SIZE
	shape.shape = rect
	shape.position = Vector2(0, -SIZE.y / 2.0)
	add_child(shape)
	_start_y = global_position.y


## Starts rising out of a block. `bottom_center` is the middle of the block's
## bottom edge. Like the original, the item always starts moving right: the
## sprite init clears the direction (ROM `$07:F733`), the power-up init at
## `$01:858B` never sets it, and `$01:8DBB` turns direction 0 into +8.
func emerge(bottom_center: Vector2) -> void:
	global_position = bottom_center
	_start_y = bottom_center.y
	_emerge_top = bottom_center.y - AsciiLevel.TILE_SIZE
	_emerge_timer = EMERGE_FRAMES
	collision_mask = 0
	z_index = -1  # Behind the block while it rises.
	direction = 1
	reset_physics_interpolation()


## Shoots a kite out of a block. `bottom_center` is the middle of the block's
## bottom edge: the kite starts over the block.
func launch_kite(bottom_center: Vector2) -> void:
	global_position = bottom_center
	_start_y = bottom_center.y
	_rise_timer = KITE_LAUNCH_FRAMES
	_collect_delay = KITE_COLLECT_DELAY
	y_speed = KITE_LAUNCH_SPEED
	x_speed = 0.0
	collision_mask = 0
	reset_physics_interpolation()


## A kite knocked loose from a flying enemy (ROM $02:EAF2: Y speed `speed`,
## rise timer $154C = `rise_frames`). $154C also blocks the pickup while it
## runs ($01:C4BA), so the kite can only be caught once it starts swinging.
func pop_kite(at: Vector2, speed: float, rise_frames: int) -> void:
	global_position = at
	_start_y = at.y
	_rise_timer = rise_frames
	_collect_delay = rise_frames
	y_speed = speed
	x_speed = 0.0
	collision_mask = 0
	reset_physics_interpolation()


## A kite placed in the level (ROM InitPowerUp sets $C2; Feather `$01:C6ED`
## then only checks blocks and stays put while one touches it; with nothing
## around it, it clears $C2 and swings from there). Collectable at once.
func rest_kite(at: Vector2) -> void:
	pop_kite(at, 0.0, 0)
	_resting = true


## Falls out of the reserve box. Guava and pepper fall straight down at 1 px
## per frame through everything, flickering (ROM `$01:C383`: Y speed $10, no
## gravity or block contact, not drawn when frame & $0C is 0); the kite swings
## down as usual (its routine at `$01:C6ED` never reads `$1534`).
func drop_from_reserve(at: Vector2) -> void:
	global_position = at
	_start_y = at.y
	_from_reserve = true
	_rise_timer = 0
	x_speed = 0.0
	y_speed = RESERVE_FALL_SPEED
	collision_mask = 0
	reset_physics_interpolation()


## Pops up out of nowhere (ROM PopupMushroom `$03:C32A`): a hop at -64,
## walking toward `dir`; not collectable for `delay` frames.
func pop_up(at: Vector2, dir: int, delay: int) -> void:
	global_position = at
	_start_y = at.y
	direction = dir
	y_speed = POP_UP_SPEED
	_collect_delay = delay
	reset_physics_interpolation()


## A loose coin hopping out of a defeated enemy.
func pop_out(dir: int) -> void:
	direction = dir if dir != 0 else 1
	x_speed = COIN_SPEED * direction
	y_speed = -COIN_HOP


## The kind whose movement it has (a form item moves like one of them).
func moves_as() -> Kind:
	if kind != Kind.FORM:
		return kind
	return [Kind.GUAVA, Kind.PEPPER, Kind.KITE][moves]


func is_emerging() -> bool:
	return _emerge_timer > 0


func can_be_collected() -> bool:
	return _emerge_timer < COLLECTIBLE_BELOW and _collect_delay == 0


## A block hit or broken under the item throws it up and away from the
## capybara (ROM $02:94A2-94BE: X speed -8 when the capybara is at or right of
## it, +8 otherwise, and the direction turns the same way). The guava keeps
## walking at its speed in the new direction; the pepper still does not move
## sideways (its X speed is cleared every frame at $01:C3CD).
func bump_from_block(hitter_x: float) -> void:
	if _bump_cooldown > 0 or is_emerging():
		return
	# A kite still shooting up ignores it (ROM $02:93C5 checks `$154C`).
	if moves_as() == Kind.KITE and _rise_timer > 0:
		return
	_bump_cooldown = BLOCK_HOP_COOLDOWN
	direction = -1 if hitter_x >= global_position.x else 1
	y_speed = -BLOCK_HOP
	if moves_as() == Kind.KITE:
		# Rises again for 8 frames, drifting away (ROM $02:9404-94BD).
		_rise_timer = BLOCK_HOP_COOLDOWN
		x_speed = COIN_SPEED * direction
	if kind == Kind.COIN:
		x_speed = COIN_SPEED * direction


## Body box in global coordinates (origin is at the bottom center).
func get_body_rect() -> Rect2:
	return Rect2(global_position + Vector2(-SIZE.x / 2.0, -SIZE.y), SIZE)


## Contact box in global coordinates (origin is at the bottom).
func get_contact_rect() -> Rect2:
	return Rect2(global_position + CONTACT_RECT.position, CONTACT_RECT.size)


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen():
		return
	_frame += 1
	if _bump_cooldown > 0:
		_bump_cooldown -= 1
	if _collect_delay > 0:
		_collect_delay -= 1
	if moves_as() == Kind.KITE:
		_move_kite()
	elif _from_reserve:
		global_position.y += RESERVE_FALL_SPEED / PlayerPhysics.SUBPIXELS_PER_PIXEL
		if global_position.y > _start_y + FALL_OUT_DISTANCE:
			queue_free()
	elif _emerge_timer > 0:
		_emerge_timer -= 1
		global_position.y -= EMERGE_SPEED / PlayerPhysics.SUBPIXELS_PER_PIXEL
		if _emerge_timer == 0:
			global_position.y = _emerge_top
			z_index = 0
			collision_mask = AsciiLevel.SPRITE_MASK
	else:
		_move()
	_check_collect()
	queue_redraw()


func _move() -> void:
	match moves_as():
		Kind.GUAVA, Kind.ONE_UP:
			x_speed = GUAVA_SPEED * direction
		Kind.PEPPER:
			x_speed = 0.0
	var move_y := y_speed
	if is_on_floor() and move_y == 0.0:
		move_y = GRAVITY  # Keep floor contact.
	velocity = Vector2(PlayerPhysics.to_pixels_per_second(x_speed), PlayerPhysics.to_pixels_per_second(move_y))
	var falling := y_speed
	move_and_slide()
	y_speed = minf(y_speed + GRAVITY, MAX_FALL_SPEED)
	if is_on_floor() and y_speed > 0.0:
		y_speed = 0.0
		if kind == Kind.COIN:
			# Bounce back up at half the fall speed while that is more than 4.
			var bounce := -((int(falling) + 1) >> 1)
			if bounce < -4:
				y_speed = bounce
	if is_on_ceiling() and y_speed < 0.0:
		y_speed = 0.0
	if is_on_wall() and signf(get_wall_normal().x) == -direction:
		direction = -direction
		if kind == Kind.COIN:
			x_speed = COIN_SPEED * direction
	if global_position.y > _start_y + FALL_OUT_DISTANCE:
		queue_free()


## Kite movement (ROM `$01:C6ED-C73E`): no gravity and no collision with
## blocks. While the rise timer runs it moves up, slowing by 1 per frame;
## then it swings, falling 16 or 14 per frame on the way back to the middle
## and rising 4 per frame on the way out.
func _move_kite() -> void:
	if _resting:
		var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
		if level != null and level.is_block(global_position + Vector2(0, 1)):
			return
		_resting = false
	if _rise_timer > 0:
		_rise_timer -= 1
		global_position.y += y_speed / PlayerPhysics.SUBPIXELS_PER_PIXEL
		y_speed += 1.0
	else:
		var half := _swing & 1
		x_speed += KITE_SWING_ACCEL[half]
		if x_speed == KITE_SWING_END[half]:
			_swing += 1
		y_speed = KITE_SWING_FALL[half + (1 if x_speed < 0.0 else 0)]
		global_position += Vector2(x_speed, y_speed) / PlayerPhysics.SUBPIXELS_PER_PIXEL
	if x_speed != 0.0:
		direction = 1 if x_speed > 0.0 else -1
	if global_position.y > _start_y + FALL_OUT_DISTANCE:
		queue_free()


func _check_collect() -> void:
	if not can_be_collected():
		return
	var rect := get_contact_rect()
	for node in get_tree().get_nodes_in_group(&"player"):
		var capybara := node as Capybara
		if capybara != null and capybara.can_collect() and rect.intersects(capybara.get_contact_rect(), true):
			capybara.collect_item(kind, form_id)
			queue_free()
			return


## Placeholder art drawn with primitives (original designs).
func _draw() -> void:
	if _from_reserve and moves_as() != Kind.KITE and (_frame & 0x0C) == 0:
		return  # Flickers while falling from the reserve box.
	match kind:
		Kind.ONE_UP:
			# A golden guava with a white slice.
			draw_circle(Vector2(0, -7), 6.5, Color("#e3b83a"))
			draw_circle(Vector2(1.5, -6), 3.5, Color("#fff4d6"))
			draw_rect(Rect2(Vector2(-0.5, -15), Vector2(1, 2)), Color("#5a3d1e"))
		Kind.GUAVA:
			# A round guava: green skin with a pink slice showing.
			draw_circle(Vector2(0, -7), 6.5, Color("#7fb046"))
			draw_circle(Vector2(1.5, -6), 3.5, Color("#f27a8a"))
			draw_rect(Rect2(Vector2(-0.5, -15), Vector2(1, 2)), Color("#5a3d1e"))
			draw_rect(Rect2(Vector2(0.5, -15), Vector2(3, 1.5)), Color("#4f8a2a"))
		Kind.PEPPER:
			# A red chili pepper with a green cap.
			draw_rect(Rect2(Vector2(-3, -12), Vector2(6, 9)), Color("#d8382c"))
			draw_rect(Rect2(Vector2(-2, -3), Vector2(4, 2)), Color("#d8382c"))
			draw_rect(Rect2(Vector2(-1, -1), Vector2(2, 1)), Color("#d8382c"))
			draw_rect(Rect2(Vector2(-3, -14), Vector2(6, 2)), Color("#3f8f3a"))
			draw_rect(Rect2(Vector2(-0.5, -16), Vector2(1, 2)), Color("#3f8f3a"))
			draw_rect(Rect2(Vector2(-2, -11), Vector2(1, 5)), Color(1, 1, 1, 0.5))
		Kind.KITE:
			# A paper kite (pipa): a diamond with crossed sticks and a tail.
			var tip := Vector2(0, -15)
			var points := PackedVector2Array([tip, Vector2(6, -9), Vector2(0, -2), Vector2(-6, -9)])
			draw_colored_polygon(points, Color("#f2b632"))
			draw_colored_polygon(PackedVector2Array([tip, Vector2(6, -9), Vector2(0, -9)]), Color("#2f9e5b"))
			draw_colored_polygon(PackedVector2Array([Vector2(0, -2), Vector2(-6, -9), Vector2(0, -9)]), Color("#2f9e5b"))
			draw_line(tip, Vector2(0, -2), Color("#6e4a2b"), 1.0)
			draw_line(Vector2(-6, -9), Vector2(6, -9), Color("#6e4a2b"), 1.0)
			var sway := -float(direction) * 2.0
			draw_line(Vector2(0, -2), Vector2(sway, 1), Color("#d8382c"), 1.0)
			draw_line(Vector2(sway, 1), Vector2(0, 4), Color("#d8382c"), 1.0)
		Kind.COIN:
			var width: float = [6.0, 4.0, 2.0, 4.0][(_frame / 3) % 4]
			draw_rect(Rect2(Vector2(-width / 2.0, -13), Vector2(width, 12)), Color("#f4c542"))
