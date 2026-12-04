class_name CoinPop
extends Node2D
## The coin that jumps out of a surprise block (already counted when it appears).
## Motion from the ROM ($02:8AA5, $02:99F8): starts at -48 subpx/frame, gains 3
## per frame and disappears once it falls at 32.

const START_SPEED := -48
const GRAVITY := 3
const VANISH_SPEED := 32

var y_speed: int = START_SPEED
var _frame: int = 0


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen():
		return
	_frame += 1
	position.y += y_speed / PlayerPhysics.SUBPIXELS_PER_PIXEL
	y_speed += GRAVITY
	if y_speed >= VANISH_SPEED:
		queue_free()
	queue_redraw()


func _draw() -> void:
	# Spinning coin: the width shrinks and grows.
	var width: float = [6.0, 4.0, 2.0, 4.0][(_frame / 3) % 4]
	draw_rect(Rect2(Vector2(-width / 2.0, -6), Vector2(width, 12)), Color("#f4c542"))
