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
## Texts of the message blocks (message 1, message 2). Free text written by
## the creator; translation keys of the game's own messages also work.
var messages := PackedStringArray()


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
	return room
