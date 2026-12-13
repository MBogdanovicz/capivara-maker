class_name RoomData
extends RefCounted
## One room of a level (a sublevel in the original's terms): its blocks,
## sprites, entrances and the exits its pipes lead to. Plain data: AsciiLevel
## builds the playable room from it and LevelFormat reads and writes it.

const TILE := 16

var id := ""
## Size in 16 px cells.
var width := 0
var height := 0
## Level time in seconds (0 = no limit). Only the start room's time is used.
var time := 0
## Block ids used in this room; index 0 is always empty space. `layer1`
## stores indices into it, row by row.
var palette: Array[StringName] = [BlockIds.EMPTY]
var layer1 := PackedInt32Array()
## Properties of placed blocks: cell -> {content, text, flip, number} (see
## BlockIds). Only cells that have some.
var props: Dictionary = {}
## Objects: blocks drawn from a few values, kept as objects so they stay
## editable. A pipe: {type: &"base:pipe", cell, dir, length}; see pipe_cells().
var objects: Array[Dictionary] = []
## Each sprite: {type: StringName, cell: Vector2i, extra: int}.
var sprites: Array[Dictionary] = []
## Feet position (pixels) where the capybara enters, and how: 0 normal,
## 1-4 out of a pipe (left, right, up, down).
var entrance := Vector2.ZERO
var entrance_type := 0
## Feet position after the checkpoint; ZERO = under the midway tape.
var midway := Vector2.ZERO
## Screen (256 px wide) -> {room: String, position: Vector2 (ZERO = that
## room's own entrance), type: int}. Pipes on that screen lead there.
var exits: Dictionary = {}


func resize(new_width: int, new_height: int) -> void:
	width = new_width
	height = new_height
	layer1 = PackedInt32Array()
	layer1.resize(width * height)
	layer1.fill(0)


func block_at(cell: Vector2i) -> StringName:
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return BlockIds.EMPTY
	return palette[layer1[cell.y * width + cell.x]]


func set_block(cell: Vector2i, block: StringName) -> void:
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return
	var index := palette.find(block)
	if index < 0:
		index = palette.size()
		palette.append(block)
	layer1[cell.y * width + cell.x] = index


## A property of the block at `cell`, or `fallback`.
func prop(cell: Vector2i, key: String, fallback: Variant = null) -> Variant:
	return props.get(cell, {}).get(key, fallback)


## Sets the properties of `cell` ({} removes them).
func set_props(cell: Vector2i, values: Dictionary) -> void:
	if values.is_empty():
		props.erase(cell)
	else:
		props[cell] = values.duplicate()


## The lowest hidden 1-up point number not placed yet, or 0 when all are.
func next_hidden_number() -> int:
	var used := {}
	for cell: Vector2i in props:
		if block_at(cell) == &"base:hidden_point":
			used[props[cell].get("number", 0)] = true
	for n in range(1, BlockIds.HIDDEN_POINTS + 1):
		if not used.has(n):
			return n
	return 0


## Turns older block ids into current blocks with properties (BlockIds.LEGACY).
## `messages` are the texts version 1 files kept per level (message 1 and 2).
func normalize(messages := PackedStringArray()) -> void:
	for i in palette.size():
		var block := palette[i]
		if not BlockIds.LEGACY.has(block):
			continue
		var current: StringName = BlockIds.LEGACY[block][0]
		var values: Dictionary = BlockIds.LEGACY[block][1]
		if values.has("message"):
			var n: int = values.message
			values = {"text": messages[n - 1] if n <= messages.size() else ""}
		for at in layer1.size():
			if layer1[at] == i:
				var cell := Vector2i(at % width, at / width)
				if not values.is_empty():
					props[cell] = values.duplicate()
		palette[i] = current
	_merge_palette()


## Folds palette entries that became the same block into one.
func _merge_palette() -> void:
	var first := {}
	var remap := PackedInt32Array()
	var merged: Array[StringName] = []
	for block in palette:
		if not first.has(block):
			first[block] = merged.size()
			merged.append(block)
		remap.append(first[block])
	if merged.size() == palette.size():
		return
	for at in layer1.size():
		layer1[at] = remap[layer1[at]]
	palette = merged


## The cells a pipe covers and the block each gets: two cells wide, `length`
## long, its mouth (enterable end) at `cell` facing `dir`: 0 up, 1 right,
## 2 down, 3 left. The pipe runs from the mouth away from where it faces.
static func pipe_cells(cell: Vector2i, dir: int, length: int) -> Dictionary:
	var cells := {}
	var vertical := dir % 2 == 0
	var along: Vector2i = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT][dir]
	var across := Vector2i.RIGHT if vertical else Vector2i.DOWN
	for i in maxi(length, 1):
		for j in 2:
			var at: Vector2i = cell + along * i + across * j
			if i == 0:
				cells[at] = &"base:pipe_door_v" if vertical else &"base:pipe_door_h"
			else:
				cells[at] = &"base:pipe"
	return cells


## Every cell an object covers -> its block.
static func object_cells(object: Dictionary) -> Dictionary:
	if object.type == &"base:pipe":
		return pipe_cells(object.cell, object.dir, object.length)
	return {}


## Index of the object covering `cell`, or -1.
func object_at(cell: Vector2i) -> int:
	for i in range(objects.size() - 1, -1, -1):
		if object_cells(objects[i]).has(cell):
			return i
	return -1


func add_sprite(type: StringName, cell: Vector2i, extra := 0) -> void:
	sprites.append({"type": type, "cell": cell, "extra": extra})


## Feet position of something placed in `cell`: the bottom center of the cell.
static func feet_of(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * TILE + TILE / 2.0, (cell.y + 1) * TILE)


## Builds a room from a text map (legend in BlockIds; tests and the reference
## level tool use text maps). Rows may differ in length.
static func from_ascii(rows: PackedStringArray) -> RoomData:
	var room := RoomData.new()
	var width := 0
	for row in rows:
		width = maxi(width, row.length())
	room.resize(width, rows.size())
	for y in rows.size():
		var row := rows[y]
		for x in row.length():
			var cell := Vector2i(x, y)
			var c := row[x]
			if BlockIds.LEGEND.has(c):
				room.set_block(cell, BlockIds.LEGEND[c])
				if c == "D":
					room.set_block(cell + Vector2i.DOWN, &"base:big_coin_bottom")
			elif c == "S":
				room.entrance = feet_of(cell)
			elif BlockIds.MARKERS.has(c):
				room.add_sprite(BlockIds.MARKERS[c], cell)
	room.normalize()
	return room
