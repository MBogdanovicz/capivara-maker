class_name EditSelection
extends RefCounted
## Copies part of a room for the editor's select tool. A clip holds
## everything in a rectangle of cells, relative to its top-left corner:
## {size: Vector2i, blocks: [[offset, id, props]], objects: [...],
## sprites: [...]}. An object touching the rectangle comes whole.


static func is_empty(clip: Dictionary) -> bool:
	return clip.is_empty() or (clip.blocks.is_empty() and clip.objects.is_empty() and clip.sprites.is_empty())


static func capture(room: RoomData, rect: Rect2i) -> Dictionary:
	var blocks: Array = []
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			var block := room.block_at(cell)
			if block != BlockIds.EMPTY:
				blocks.append([cell - rect.position, block, room.props.get(cell, {}).duplicate()])
	var objects: Array = []
	for object in room.objects:
		if touches(object, rect):
			var moved: Dictionary = object.duplicate()
			moved.cell = object.cell - rect.position
			objects.append(moved)
	var sprites: Array = []
	for sprite in room.sprites:
		if rect.has_point(sprite.cell):
			var moved: Dictionary = sprite.duplicate()
			moved.cell = sprite.cell - rect.position
			sprites.append(moved)
	return {"size": rect.size, "blocks": blocks, "objects": objects, "sprites": sprites}


## True when any cell of `object` is in `rect`.
static func touches(object: Dictionary, rect: Rect2i) -> bool:
	for cell: Vector2i in RoomData.object_cells(object):
		if rect.has_point(cell):
			return true
	return false


## The room's objects without those touching `rect`.
static func objects_outside(room: RoomData, rect: Rect2i) -> Array:
	var kept: Array = []
	for object in room.objects:
		if not touches(object, rect):
			kept.append(object.duplicate())
	return kept


## The room's sprites without those in `rect`.
static func sprites_outside(room: RoomData, rect: Rect2i) -> Array:
	var kept: Array = []
	for sprite in room.sprites:
		if not rect.has_point(sprite.cell):
			kept.append(sprite.duplicate())
	return kept


## The room's objects plus the clip's placed at `at`, leaving out those that
## would stick out of the room.
static func objects_with(room: RoomData, clip: Dictionary, at: Vector2i) -> Array:
	var objects: Array = room.objects.duplicate(true)
	for object: Dictionary in clip.objects:
		var placed := object.duplicate()
		placed.cell = object.cell + at
		var inside := true
		for cell: Vector2i in RoomData.object_cells(placed):
			inside = inside and cell.x >= 0 and cell.y >= 0 and cell.x < room.width and cell.y < room.height
		if inside:
			objects.append(placed)
	return objects


## The room's sprites with the clip's placed at `at` (replacing any on the
## same cells).
static func sprites_with(room: RoomData, clip: Dictionary, at: Vector2i) -> Array:
	var placed := {}
	for sprite: Dictionary in clip.sprites:
		var cell: Vector2i = sprite.cell + at
		if cell.x >= 0 and cell.y >= 0 and cell.x < room.width and cell.y < room.height:
			var copy := sprite.duplicate()
			copy.cell = cell
			placed[cell] = copy
	var sprites: Array = []
	for sprite in room.sprites:
		if not placed.has(sprite.cell):
			sprites.append(sprite.duplicate())
	sprites.append_array(placed.values())
	return sprites
