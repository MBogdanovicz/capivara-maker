class_name AnteaterEgg
extends CharacterBody2D
## Egg from an anteater block (the reference game's egg, sprite $2C, out of
## its block; ROM `$02:89D7-8A1D`, `$01:9590`, `$01:F799-F86F`):
## - It leaves the block at -48 and falls with sprite gravity (3 per frame, at
##   most 64). Here it passes through the block it came from until it is out.
## - On landing it hops (Y speed -16, never applied: it stops moving) and
##   cracks for 32 frames, then hatches: the anteater, or a 1-up (the golden
##   guava) when an anteater is already out (`$02:89E1-89FB`: $18E2).
## - Original art: a speckled egg with a dark crack.

const SIZE := Vector2(12, 14)
const LAUNCH_SPEED := 48.0
const GRAVITY := 3
const MAX_FALL_SPEED := 64
const CRACK_FRAMES := 32

var y_speed := 0.0
var _block_top := 0.0
var _crack := -1


func _ready() -> void:
	collision_layer = 0
	floor_snap_length = 2.0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = SIZE
	shape.shape = rect
	shape.position = Vector2(0, -SIZE.y / 2.0)
	add_child(shape)


## `bottom_center`: the middle of the block's bottom edge.
func launch(bottom_center: Vector2) -> void:
	global_position = bottom_center
	reset_physics_interpolation()
	_block_top = bottom_center.y - AsciiLevel.TILE_SIZE
	y_speed = -LAUNCH_SPEED
	collision_mask = 0
	z_index = -1  # Behind the block until it is out of it.


func is_cracking() -> bool:
	return _crack >= 0


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen():
		return
	if _crack >= 0:
		_crack -= 1
		queue_redraw()
		if _crack <= 0:
			_hatch()
		return
	velocity = Vector2(0, PlayerPhysics.to_pixels_per_second(y_speed))
	move_and_slide()
	y_speed = minf(y_speed + GRAVITY, MAX_FALL_SPEED)
	if collision_mask == 0 and global_position.y <= _block_top:
		collision_mask = 1
		z_index = 0
	if is_on_floor() and y_speed > 0.0:
		_crack = CRACK_FRAMES
		queue_redraw()


func _hatch() -> void:
	var parent := get_parent()
	var capybara := get_tree().get_first_node_in_group(&"player") as Capybara
	if get_tree().get_nodes_in_group(&"mounts").is_empty():
		var anteater := Anteater.new()
		parent.add_child(anteater)
		anteater.global_position = global_position
		anteater.facing = 1
		anteater.hatch(capybara)
	else:
		var item := PowerItem.new()
		item.kind = PowerItem.Kind.ONE_UP
		parent.add_child(item)
		item.global_position = global_position
	queue_free()


func _draw() -> void:
	var shell := Color("#f2efe4")
	draw_circle(Vector2(0, -7), 6.5, shell)
	draw_circle(Vector2(-2, -9), 1.2, Color("#8bb36b"))
	draw_circle(Vector2(2.5, -5), 1.0, Color("#8bb36b"))
	if _crack >= 0:
		var c := Color("#5a4a3a")
		draw_polyline(PackedVector2Array([Vector2(-6, -7), Vector2(-3, -9), Vector2(0, -6), Vector2(3, -9), Vector2(6, -7)]), c, 1.0)
