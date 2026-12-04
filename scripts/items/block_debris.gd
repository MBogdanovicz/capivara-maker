class_name BlockDebris
extends Node2D
## Four pieces flying out of a broken spinner block. Purely visual.

const GRAVITY := 3
const LIFETIME := 90
## Initial speeds of the pieces in subpx/frame (approximation of the original's
## shatter pieces, $02:8663).
const SPEEDS: Array[Vector2] = [Vector2(-16, -48), Vector2(16, -48), Vector2(-16, -32), Vector2(16, -32)]
const OFFSETS: Array[Vector2] = [Vector2(-4, -4), Vector2(4, -4), Vector2(-4, 4), Vector2(4, 4)]

var _pieces: Array[Vector2] = []
var _speeds: Array[Vector2] = []
var _frame: int = 0


func _ready() -> void:
	_pieces = OFFSETS.duplicate()
	_speeds = SPEEDS.duplicate()


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen():
		return
	_frame += 1
	for i in _pieces.size():
		_pieces[i] += _speeds[i] / PlayerPhysics.SUBPIXELS_PER_PIXEL
		_speeds[i].y = minf(_speeds[i].y + GRAVITY, 64.0)
	if _frame > LIFETIME:
		queue_free()
	queue_redraw()


func _draw() -> void:
	for piece in _pieces:
		draw_rect(Rect2(piece - Vector2(3, 3), Vector2(6, 6)), Color("#d9a441"))
		draw_rect(Rect2(piece - Vector2(3, 3), Vector2(6, 6)), Color("#9c6f22"), false, 1.0)
