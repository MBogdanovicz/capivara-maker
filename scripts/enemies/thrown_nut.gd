class_name ThrownNut
extends Node2D
## A nut thrown by the macaco (the reference game's extended sprite $0D,
## ROM Baseball $02:A254): it flies straight at 24 per frame, ignoring blocks
## and gravity, and hurts the capybara (box 1 x 1 at 3, 3 of its 8 px tile,
## ROM $02:A519 tables for $0D). The kite's spin knocks it away (ROM
## $02:9631). It is gone once it leaves the screen the way it flies, or
## leaves it vertically (ROM $02:A26A-A2BF).

const SPEED := 24.0
const HIT_RECT := Rect2(3, 3, 1, 1)

var x_speed: float = 0.0


## `top_left` is the 8 px tile's corner.
func setup(top_left: Vector2, speed: float) -> void:
	position = top_left
	x_speed = speed


func _ready() -> void:
	add_to_group(&"sparks")


## Hit by the kite's spin.
func put_out() -> void:
	queue_free()


func get_hit_rect() -> Rect2:
	return Rect2(global_position + HIT_RECT.position, HIT_RECT.size)


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen():
		return
	advance()


## One frame of flight. The thrower calls it once at the throw: the original
## runs extended sprites after the sprites, so the nut moves in that frame.
func advance() -> void:
	position.x += x_speed / PlayerPhysics.SUBPIXELS_PER_PIXEL
	_hit_player()
	_leave_screen()
	queue_redraw()


func _hit_player() -> void:
	var rect := get_hit_rect()
	for node in get_tree().get_nodes_in_group(&"player"):
		var capybara := node as Capybara
		if capybara != null and rect.intersects(capybara.get_contact_rect(), true):
			capybara.touch_hazard()


func _leave_screen() -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		if absf(position.x) > 8192.0:
			queue_free()
		return
	var size := get_viewport_rect().size / camera.zoom
	var screen := Rect2(camera.get_screen_center_position() - size / 2.0, size)
	var p := global_position
	var gone_ahead := (p.x > screen.end.x and x_speed > 0.0) or (p.x < screen.position.x - 8.0 and x_speed < 0.0)
	if gone_ahead or p.y < screen.position.y - 8.0 or p.y > screen.end.y:
		queue_free()


## Placeholder art: a round brown nut with a lighter cap, spinning.
func _draw() -> void:
	var t := float(Engine.get_physics_frames() % 16) / 16.0 * TAU
	draw_circle(Vector2(4, 4), 3.5, Color("#6b4423"))
	draw_circle(Vector2(4, 4) + Vector2(cos(t), sin(t)) * 1.8, 1.4, Color("#c8a26a"))
