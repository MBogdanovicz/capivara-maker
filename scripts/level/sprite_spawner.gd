class_name SpriteSpawner
extends Node2D
## Brings a level's sprites in and out of play as the camera moves, like the
## original (ROM LoadSprFromLevel $02:A7FC, SubOffscreen0 $01:AC31):
## - every other frame, the sprites placed in the 16 px column just outside
##   the screen edge the camera last moved toward appear (48 px past the left
##   edge, 32 px past the right edge);
## - a sprite that gets more than 64 px past the left edge or 48 px past the
##   right edge disappears and can appear again later; a defeated one is gone
##   for good.
## The screen is wider than the original's 256 px; the margins are measured
## from this screen's edges.
##
## `factory` turns an entry into a node (or null for sprites the game does not
## have yet): func(number: int, feet: Vector2, tile_x: int) -> Node2D.

const LOAD_LEFT := 0x30
const LOAD_RIGHT := 0x20
const ERASE_LEFT := 0x40
const ERASE_RIGHT := 0x30

var factory: Callable

## Each entry: {number, position, tile_x, state, node}; state 0 waiting,
## 1 in play, 2 gone for good.
var _entries: Array[Dictionary] = []
var _last_left := NAN
## Last scroll direction (ROM $55): 1 right, -1 left.
var _dir := 1


func setup(sprites: Array[Dictionary]) -> void:
	clear()
	for sprite in sprites:
		var feet: Vector2 = sprite.position
		_entries.append({
			"number": sprite.number,
			"position": feet,
			"tile_x": int(feet.x / AsciiLevel.TILE_SIZE),
			"state": 0,
			"node": null,
		})


## Stops tracking `node` (carried away through a pipe): it is not freed with
## the room and its spot does not spawn it again.
func forget(node: Node) -> void:
	for entry in _entries:
		if entry.node == node:
			entry.node = null
			entry.state = 2


func clear() -> void:
	for entry in _entries:
		if entry.node != null and is_instance_valid(entry.node):
			entry.node.queue_free()
	_entries.clear()
	_last_left = NAN


## Places every waiting sprite already on screen (the level start).
func load_screen(view: Rect2) -> void:
	_last_left = view.position.x
	for entry in _entries:
		var x: float = entry.position.x
		if entry.state == 0 and x >= view.position.x and x < view.end.x + LOAD_RIGHT:
			_spawn(entry)


## One frame: `view` is the visible part of the level.
func tick(view: Rect2) -> void:
	if WorldClock.is_frozen():
		return
	for entry in _entries:
		if entry.state != 1:
			continue
		# Check before the typed assignment: a freed node there is an error.
		if not is_instance_valid(entry.node) or (entry.node as Node).is_queued_for_deletion():
			entry.state = 2  # Defeated (or replaced by what it became).
			continue
		var node: Node2D = entry.node
		var x := node.global_position.x
		if x < view.position.x - ERASE_LEFT or x > view.end.x + ERASE_RIGHT:
			node.queue_free()
			entry.node = null
			entry.state = 0
	var moved := 0.0 if is_nan(_last_left) else view.position.x - _last_left
	_last_left = view.position.x
	if moved != 0.0:
		_dir = 1 if moved > 0.0 else -1
	if Engine.get_physics_frames() % 2 == 1:
		return
	var edge := view.end.x + LOAD_RIGHT if _dir > 0 else view.position.x - LOAD_LEFT
	if edge < 0.0:
		return
	var column := int(edge / AsciiLevel.TILE_SIZE)
	for entry in _entries:
		if entry.state == 0 and entry.tile_x == column:
			_spawn(entry)


func _spawn(entry: Dictionary) -> void:
	if not factory.is_valid():
		return
	var node: Node2D = factory.call(entry.number, entry.position, entry.tile_x)
	if node == null:
		entry.state = 2  # Not in the game yet.
		return
	entry.node = node
	entry.state = 1
