class_name LilySpark
extends Node2D
## A spark spat by the fire lily (the reference game's extended sprite $0C,
## ROM VolcanoLotusFire, ending at $02:9BD9). It ignores blocks; every 4th frame its Y speed grows
## by 1 up to 24; once it falls it zigzags at 8, switching every 8 frames.
## Touching it hurts the capybara (box 1 x 1 at 3, 3 of the 8 px tile:
## ROM $02:A519 tables for $0C).

const MAX_FALL := 24.0
const ZIGZAG := 8.0
const HIT_RECT := Rect2(3, 3, 1, 1)

var x_speed: float = 0.0
var y_speed: float = 0.0
var _index: int = 0


## `top_left` is the 8 px tile's corner; `index` shifts the zigzag phase like
## the original's slot number.
func setup(top_left: Vector2, sx: float, sy: float, index: int) -> void:
	position = top_left
	x_speed = sx
	y_speed = sy
	_index = index


func _ready() -> void:
	add_to_group(&"sparks")


## The kite's spin puts it out (ROM $02:9631-9652: the cape hits extended
## sprites from 2 up).
func put_out() -> void:
	queue_free()


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen():
		return
	_hit_player()
	position += Vector2(x_speed, y_speed) / PlayerPhysics.SUBPIXELS_PER_PIXEL
	var frame := Engine.get_physics_frames()
	if frame & 3 == 0 and y_speed < MAX_FALL:
		y_speed += 1.0
	if y_speed >= 0.0:
		x_speed = ZIGZAG if (_index * 8 + frame) & 8 else -ZIGZAG
	_leave_screen()
	queue_redraw()


func get_hit_rect() -> Rect2:
	return Rect2(global_position + HIT_RECT.position, HIT_RECT.size)


func _hit_player() -> void:
	var rect := Rect2(global_position + HIT_RECT.position, HIT_RECT.size)
	for node in get_tree().get_nodes_in_group(&"player"):
		var capybara := node as Capybara
		if capybara != null and rect.intersects(capybara.get_contact_rect(), true):
			capybara.touch_hazard()


## Gone once it leaves the screen sideways or below (ROM $02:9BDA).
func _leave_screen() -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		if position.y > 4096.0:
			queue_free()
		return
	var size := get_viewport_rect().size / camera.zoom
	var screen := Rect2(camera.get_screen_center_position() - size / 2.0, size)
	var p := global_position
	if p.x < screen.position.x - 8.0 or p.x > screen.end.x or p.y > screen.end.y:
		queue_free()


## Placeholder art: a small glowing seed.
func _draw() -> void:
	var glow := 0.5 if (Engine.get_physics_frames() / 2) % 2 == 0 else 0.0
	draw_circle(Vector2(4, 4), 3.0, Color("#ff7a1a"))
	draw_circle(Vector2(4, 4), 1.5 + glow, Color("#ffe07a"))
