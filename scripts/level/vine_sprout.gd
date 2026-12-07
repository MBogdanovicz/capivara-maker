class_name VineSprout
extends Node2D
## The tip of a vine growing out of a hit block (the reference game's sprite
## $79, ROM GrowingVine `$01:C183`): it rises 1 px per frame and leaves a vine
## tile in each cell it fills (whenever its y is a multiple of 16). For its
## first 30 frames it passes through its own block; after that a solid tile
## above it, or the top of the level, stops it.

const RISE_SPEED := 16.0
## Its timer starts at $3E (ROM $02:8A11); blocks stop it once it is below $20.
const START_TIMER := 0x3E
const CHECK_BELOW := 0x20

var _timer := START_TIMER


## Starts at the block's cell (its position is the cell's top-left corner).
func start(cell: Vector2i) -> void:
	position = Vector2(cell) * AsciiLevel.TILE_SIZE


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen():
		return
	if _timer > 0:
		_timer -= 1
	position.y -= RISE_SPEED / PlayerPhysics.SUBPIXELS_PER_PIXEL
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
	if level == null:
		return
	var tip := global_position + Vector2(AsciiLevel.TILE_SIZE / 2.0, 0)
	if _timer < CHECK_BELOW and (level.is_solid(tip) or tip.y < 0.0):
		queue_free()
		return
	if int(global_position.y) % AsciiLevel.TILE_SIZE == 0:
		level.grow_vine(level.cell_at(tip))
	queue_redraw()


## Placeholder art: a curled green shoot.
func _draw() -> void:
	draw_line(Vector2(8, 16), Vector2(8, 4), Color("#3f8f3a"), 2.0)
	draw_circle(Vector2(9, 4), 3.0, Color("#6fbf4a"))
