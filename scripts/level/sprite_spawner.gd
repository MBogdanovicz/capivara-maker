class_name SpriteSpawner
extends Node2D
## Brings a level's sprites in and out of play as the camera moves, like the
## original (ROM LoadSprFromLevel $02:A7FC, SubOffscreen0 $01:AC31):
## - every other frame, the sprites placed in the 16 px column just outside
##   the screen edge the camera last moved toward appear (48 px past the left
##   edge, 32 px past the right edge);
## - a sprite whose 16 px cell gets more than 64 px past the left edge or
##   48 px past the right edge disappears. A living one (status 8 and up:
##   walking, stunned, kicked) can appear again later; a defeated one (status
##   below 8: falling dead, squashed) is gone for good
##   (OffScrEraseSprite $01:AC80, SpriteLoadStatus $1938);
## - a sprite that turns into another (a kite carrier into the blue walker)
##   hands its entry on, so the original loads again;
## - sprites the level did not place (shell-less jabutis, dropped items) are
##   erased the same way and never come back (SpriteLoadIndex $161A = $FF);
## - a sprite held in the mount's mouth (status 7) and the key ($167A bit 2)
##   are never erased.
## The screen is wider than the original's 256 px; the margins are measured
## from this screen's edges.
##
## `factory` turns an entry into a node (or null for sprites the game does not
## have yet): func(entry: Dictionary) -> Node2D, where the entry has the
## placed sprite's `type`, `cell` and `extra` plus its feet `position`.

const LOAD_LEFT := 0x30
const LOAD_RIGHT := 0x20
const ERASE_LEFT := 0x40
const ERASE_RIGHT := 0x30
## The original measures from the left of the sprite's 16 px cell; positions
## here are the cell's bottom center.
const CELL_HALF := 8.0

var factory: Callable

## Each entry: {type, cell, extra, position, tile_x, state, node}; state 0 waiting,
## 1 in play, 2 gone for good.
var _entries: Array[Dictionary] = []
var _last_left := NAN
## Last scroll direction (ROM $55): 1 right, -1 left.
var _dir := 1


## `sprites` are a room's placed sprites ({type, cell, extra}, RoomData).
func setup(sprites: Array[Dictionary]) -> void:
	clear()
	for sprite in sprites:
		var cell: Vector2i = sprite.cell
		_entries.append({
			"type": sprite.type,
			"cell": cell,
			"extra": sprite.extra,
			"props": sprite.get("props", {}),
			"position": RoomData.feet_of(cell),
			"tile_x": cell.x,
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
		# Held in a mouth (status 7): its own code, which erases it, does not run.
		if node.process_mode == Node.PROCESS_MODE_DISABLED:
			continue
		if _is_off_screen(node, view):
			node.queue_free()
			entry.node = null
			entry.state = 2 if _is_defeated(node) else 0
	if not _entries.is_empty():
		_erase_strays(view)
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


func _is_off_screen(node: Node2D, view: Rect2) -> bool:
	if node is GoldKey:
		return false  # The key runs off screen too ($167A bit 2, sprite $80).
	var x := node.global_position.x - CELL_HALF
	return x < view.position.x - ERASE_LEFT or x > view.end.x + ERASE_RIGHT


## Status below 8 in the original (dying, squashed): never loaded again.
func _is_defeated(node: Node) -> bool:
	var bug := node as PillBug
	return bug != null and bug.mode == PillBug.Mode.DEAD


## Erases enemies the level did not place once they leave the screen.
func _erase_strays(view: Rect2) -> void:
	var tracked := {}
	for entry in _entries:
		if entry.node != null:
			tracked[entry.node] = true
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var bug := node as PillBug
		if bug == null or tracked.has(bug) or bug.is_queued_for_deletion() or bug.mode == PillBug.Mode.CARRIED:
			continue
		if bug.process_mode != Node.PROCESS_MODE_DISABLED and _is_off_screen(bug, view):
			bug.queue_free()


func _spawn(entry: Dictionary) -> void:
	if not factory.is_valid():
		return
	var node: Node2D = factory.call(entry)
	if node == null:
		entry.state = 2  # Not in the game yet.
		return
	# With physics interpolation on, a new node would be drawn for one frame
	# somewhere between the level origin and its spot.
	node.reset_physics_interpolation()
	entry.node = node
	entry.state = 1
	if node is PillBug:
		(node as PillBug).replaced.connect(_on_replaced.bind(entry))


## The sprite became another one in its slot: track that one instead.
func _on_replaced(by: PillBug, entry: Dictionary) -> void:
	entry.node = by
	by.replaced.connect(_on_replaced.bind(entry))
