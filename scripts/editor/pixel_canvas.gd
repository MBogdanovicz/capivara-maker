class_name PixelCanvas
extends Control
## One frame of a drawn block (BlockArt) or of a drawn sprite's state
## (SpriteArt, with `colors`, `width`, `height` and `box` set), zoomed in, for
## the blocks and sprites editors: the left button (or a finger) uses the
## tool, the right button paints transparent. With `preview` it only shows
## the art, animated.

## A pixel was pressed or dragged over with the left (or right) button.
signal pixel_pressed(pixel: Vector2i, erase: bool)
## The press that started with pixel_pressed() ended.
signal stroke_ended

const GRID := Color(1, 1, 1, 0.12)
const BACK_LIGHT := Color(0.42, 0.42, 0.48)
const BACK_DARK := Color(0.32, 0.32, 0.38)
## Outline of the hitbox the acts-like block gives.
const HITBOX := Color(1.0, 0.85, 0.2, 0.9)

var art: Dictionary = {}
var palettes: Array[PackedColorArray] = []
## A sprite's own colors (then `palettes` is not used).
var colors := PackedColorArray()
var width := BlockArt.SIZE
var height := BlockArt.SIZE
## A sprite's contact box, outlined.
var box := Rect2i()
var frame := 0
## Show the animation instead of `frame`, with no input.
var preview := false

var _pressed := false
var _erase := false
var _last := Vector2i(-1, -1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE if preview else Control.MOUSE_FILTER_STOP


func _process(_delta: float) -> void:
	if preview and is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var scale_px := _scale()
	# A checkerboard shows what is transparent.
	for y in ceili(height / 2.0):
		for x in ceili(width / 2.0):
			var back := BACK_LIGHT if (x + y) % 2 == 0 else BACK_DARK
			var cell := Rect2(Vector2(x, y) * scale_px * 2.0, Vector2.ONE * scale_px * 2.0)
			draw_rect(cell.intersection(Rect2(Vector2.ZERO, Vector2(width, height) * scale_px)), back)
	if art.is_empty() or (palettes.is_empty() and colors.is_empty()):
		return
	var frames: Array = art.frames
	var shown := frame
	if preview:
		shown = (Engine.get_physics_frames() / maxi(1, art.speed)) % frames.size()
	var pixels: PackedByteArray = frames[clampi(shown, 0, frames.size() - 1)]
	var shown_colors := colors if not colors.is_empty() else palettes[clampi(art.palette, 0, BlockArt.PALETTES - 1)]
	for i in pixels.size():
		if pixels[i] > 0:
			draw_rect(Rect2(Vector2(i % width, i / width) * scale_px, Vector2.ONE * scale_px), shown_colors[pixels[i] - 1])
	if preview:
		return
	for i in range(1, width):
		draw_line(Vector2(i * scale_px, 0), Vector2(i * scale_px, height * scale_px), GRID)
	for i in range(1, height):
		draw_line(Vector2(0, i * scale_px), Vector2(width * scale_px, i * scale_px), GRID)
	if not colors.is_empty():
		if box.has_area():
			draw_rect(Rect2(Vector2(box.position) * scale_px, Vector2(box.size) * scale_px), HITBOX, false, 2.0)
		return
	_draw_hitbox(BlockArt.SIZE * scale_px)


## The collision the capybara meets (its solidity, else what the block acts
## like, AsciiLevel's tiles): the whole cell, its top only, a ramp, or nothing.
func _draw_hitbox(side: float) -> void:
	var tile: Vector2i = AsciiLevel.SOLID_LOOKS.get(art.get("solid_player", &"acts_like"), AsciiLevel.look_of(art.acts_like))
	if tile == AsciiLevel.TRIANGLE_R:
		draw_line(Vector2(0, side), Vector2(side, 0), HITBOX, 2.0)
	elif tile in AsciiLevel.ONE_WAY_TILES:
		draw_line(Vector2(0, 1), Vector2(side, 1), HITBOX, 2.0)
	elif AsciiLevel.has_collision(tile):
		draw_rect(Rect2(Vector2.ONE, Vector2.ONE * (side - 2.0)), HITBOX, false, 2.0)


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if button.pressed and not _pressed:
			_pressed = true
			_erase = button.button_index == MOUSE_BUTTON_RIGHT
			_last = Vector2i(-1, -1)
			_press(button.position)
		elif not button.pressed and _pressed:
			_pressed = false
			stroke_ended.emit()
		accept_event()
	var motion := event as InputEventMouseMotion
	if motion != null and _pressed:
		_press(motion.position)
		accept_event()


func _scale() -> float:
	return minf(size.x / width, size.y / height)


func _press(point: Vector2) -> void:
	var pixel := Vector2i((point / _scale()).floor())
	if pixel == _last or pixel.x < 0 or pixel.y < 0 or pixel.x >= width or pixel.y >= height:
		return
	_last = pixel
	pixel_pressed.emit(pixel, _erase)
