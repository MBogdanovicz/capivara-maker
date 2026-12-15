class_name JumpingBromeliad
extends PillBug
## A biting bromeliad that lives in a pipe: it jumps out when the capybara
## is not right next to the pipe, spins its leaves and floats back in.
##
## Behavior of the reference game's jumping plant (sprite $4F, main $02:E0CD),
## checked in its ROM code; art and name are original. Tweakers ($07:F26C+):
## $1656=8C (cannot be stomped, object clipping $0C), $1662=00, $166E=08
## (embers and the kite hurt it), $167A=00, $1686=00, $190F=00.

## Jump speed out of the pipe (ROM $02:E151).
const JUMP_SPEED := -64.0
## Rising: +2 per frame until -16 (ROM $02:E159-E174).
const RISE_ACCEL := 2.0
const RISE_END := -16.0
## Floating down: +1 every 4th frame up to 8 (ROM $02:E17F-E18F).
const FLOAT_MAX := 8.0
## Wait in the pipe after landing (ROM $02:E19E) and the float timer.
const REST_FRAMES := 0x40
const FLOAT_FRAMES := 0x50
## It stays in the pipe while the capybara is within 27 px (ROM $02:E146).
const NEAR_X := 0x1B
## The landing point is its top (object clipping $0C has every point at Y 0,
## ROM $01:9104): it lands in the top 5 px of a solid tile ($01:93B0).
const LAND_DEPTH := 5

## 0 waits in the pipe, 1 jumps, 2 floats down (ROM $C2).
var phase: int = 0
var _timer: int = 0
var _spin: int = 0


func _ready() -> void:
	super._ready()
	collision_mask = 0  # Moves through blocks; lands by its own check.
	floor_snap_length = 0.0
	z_index = -1  # Behind the pipe (sprite priority $10).


## Placed by the level: centered between the two pipe tiles and 1 px up
## (ROM InitPiranha, bank $01). `feet` is the bottom of the sprite's tile.
func place(feet: Vector2) -> void:
	global_position = feet + Vector2(AsciiLevel.TILE_SIZE / 2.0, -1.0)
	reset_physics_interpolation()


func _can_be_stomped() -> bool:
	return false


func turns_on_contact() -> bool:
	return false


## Knocked off by the kite or a quake like by a shell. Not within 8 frames
## of touching the capybara ($154C, skipped by the cape at $02:93C0): so a
## spin jump bounces off it without the kite hurting it.
func bump_from_below(player_x: float, _hop: float = BUMP_HOP_SPEED) -> void:
	if _grace > 0:
		return
	knock_out(-1 if player_x >= global_position.x else 1)


func _process_mode() -> void:
	if mode == Mode.DEAD:
		_process_dead()
		return
	if _timer > 0:
		_timer -= 1
	global_position.y += y_speed / PlayerPhysics.SUBPIXELS_PER_PIXEL
	match phase:
		0:
			y_speed = 0.0
			if _timer == 0 and not _player_near():
				y_speed = JUMP_SPEED
				phase = 1
		1:
			y_speed += RISE_ACCEL
			if y_speed >= RISE_END:
				_timer = FLOAT_FRAMES
				phase = 2
		2:
			_spin += 1
			if Engine.get_physics_frames() & 3 == 0 and y_speed < FLOAT_MAX:
				y_speed += 1.0
			if _lands():
				phase = 0
				_timer = REST_FRAMES


## The original compares only the low byte of the X distance.
func _player_near() -> bool:
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if player == null:
		return true
	var dx := int(floorf(player.global_position.x - global_position.x)) & 0xFF
	return (dx + NEAR_X) & 0xFF < NEAR_X * 2 + 1


func _lands() -> bool:
	if y_speed < 0.0:
		return false
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
	if level == null:
		return false
	var top := global_position.y - AsciiLevel.TILE_SIZE
	var cell := level.cell_at(Vector2(global_position.x, top))
	if not AsciiLevel.has_collision(level.solid_tile(cell, false)):
		return false
	var tile_top := cell.y * AsciiLevel.TILE_SIZE
	if top - tile_top >= LAND_DEPTH:
		return false
	global_position.y = tile_top + AsciiLevel.TILE_SIZE
	return true


## Placeholder art: a spiky red bromeliad head on a green stalk; it bites
## while out and spins its leaves while floating down.
func _draw() -> void:
	if _puffed:
		draw_circle(Vector2(0, -8), 3.0 + _dead_frames * 0.4, Color(1, 1, 1, 0.7))
		return
	var stalk := Color("#2f7d3a")
	draw_rect(Rect2(Vector2(-1, -6), Vector2(2, 12)), stalk)
	var leaf := Color("#5fb04a")
	var swing := 5.0 if phase != 2 or (_spin / 4) % 2 == 0 else 2.0
	draw_colored_polygon(PackedVector2Array([Vector2(0, -2), Vector2(-swing - 2.0, -5), Vector2(-swing, 0)]), leaf)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -2), Vector2(swing + 2.0, -5), Vector2(swing, 0)]), leaf)
	var bite := 2.0 if (Engine.get_physics_frames() / 8) % 2 == 0 else 0.0
	var red := Color("#d8382c")
	draw_colored_polygon(PackedVector2Array([Vector2(-6, -8), Vector2(-3, -15), Vector2(0, -10 - bite),
		Vector2(3, -15), Vector2(6, -8), Vector2(0, -4)]), red)
	draw_rect(Rect2(Vector2(-3, -10), Vector2(6, 1 + bite)), Color("#3a0d0d"))
