class_name RoomData
extends RefCounted
## One room of a level (a sublevel in the original's terms): its blocks,
## sprites, entrances and the exits its pipes lead to. Plain data: AsciiLevel
## builds the playable room from it and LevelFormat reads and writes it.

const TILE := 16
## A screen is 256 px wide: pipes on one screen share its exit.
const SCREEN := 256
## A step in each direction (0 up, 1 right, 2 down, 3 left).
const STEPS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var id := ""
## Size in 16 px cells.
var width := 0
var height := 0
## Block ids used in this room; index 0 is always empty space. `layer1`
## stores indices into it, row by row.
var palette: Array[StringName] = [BlockIds.EMPTY]
var layer1 := PackedInt32Array()
## Properties of placed blocks: cell -> {content, text, flip, number} (see
## BlockIds). Only cells that have some.
var props: Dictionary = {}
## Objects: blocks drawn from a few values, kept as objects so they stay
## editable. A pipe: {type: &"base:pipe", cell, dir, length}; see pipe_cells().
## A pipe may also have an id (unique in the level), an exit ({room, pipe: id},
## the pipe it leads to) and a label (letter shown on the pipes that lead to
## it); see LevelData.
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
				cells[at] = [&"base:pipe_door_v", &"base:pipe_door_right", &"base:pipe_door_down", &"base:pipe_door_h"][dir]
			else:
				cells[at] = &"base:pipe"
	return cells


## Where the capybara comes out of a pipe whose mouth is at `cell` facing
## `dir` (as in pipe_cells): {position: feet, type: entrance type}. The feet
## start inside the pipe so the exit walk (PipeTravel.start_exit) ends just
## outside the mouth: up = 30 px, sideways = 14 px.
static func pipe_exit(cell: Vector2i, dir: int) -> Dictionary:
	var seam := float((cell.x + 1) * TILE)
	match dir:
		0:
			return {"position": Vector2(seam, (cell.y + 2) * TILE), "type": 3}
		2:
			return {"position": Vector2(seam, (cell.y + 1) * TILE), "type": 4}
		1:
			return {"position": Vector2((cell.x + 1) * TILE - 7.0, (cell.y + 2) * TILE), "type": 2}
	return {"position": Vector2(cell.x * TILE + 7.0, (cell.y + 2) * TILE), "type": 1}


## The screen (256 px) whose exit a pipe uses: the one the capybara stands on
## when it goes in (centered on a vertical mouth, beside a sideways one).
static func pipe_screen(object: Dictionary) -> int:
	var cell: Vector2i = object.cell
	var x := float((cell.x + 1) * TILE) - 1.0
	if object.dir == 1:
		x = cell.x * TILE - 7.0
	elif object.dir == 3:
		x = (cell.x + 1) * TILE + 7.0
	return maxi(int(x / SCREEN), 0)


## The screen `cell` is on.
static func screen_of(cell: Vector2i) -> int:
	return cell.x * TILE / SCREEN


## A copy of this room with a new size. The bottom rows stay at the bottom
## (taller rooms grow upward), so everything moves down by the height change;
## what no longer fits is dropped.
func resized(new_width: int, new_height: int) -> RoomData:
	var copy := RoomData.new()
	copy.id = id
	copy.palette = palette.duplicate()
	copy.width = new_width
	copy.height = new_height
	copy.layer1.resize(new_width * new_height)
	var shift := Vector2i(0, new_height - height)
	for y in height:
		for x in mini(width, new_width):
			var to := Vector2i(x, y) + shift
			if to.y >= 0 and to.y < new_height:
				copy.layer1[to.y * new_width + to.x] = layer1[y * width + x]
	for cell: Vector2i in props:
		if copy.contains(cell + shift):
			copy.props[cell + shift] = props[cell].duplicate()
	for object in objects:
		var moved := object.duplicate()
		moved.cell = object.cell + shift
		if object_cells(moved).keys().all(copy.contains):
			copy.objects.append(moved)
	for sprite in sprites:
		if copy.contains(sprite.cell + shift):
			copy.add_sprite(sprite.type, sprite.cell + shift, sprite.extra, sprite.get("props", {}))
	var offset := Vector2(shift * TILE)
	copy.entrance = copy.clamp_point(entrance + offset)
	copy.entrance_type = entrance_type
	copy.midway = Vector2.ZERO if midway == Vector2.ZERO else copy.clamp_point(midway + offset)
	for screen: int in exits:
		if screen * SCREEN < new_width * TILE:
			copy.exits[screen] = exits[screen].duplicate()
	copy._merge_palette()
	return copy


func contains(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


## `point` (pixels) kept inside the room.
func clamp_point(point: Vector2) -> Vector2:
	return point.clamp(Vector2(TILE / 2.0, TILE), Vector2(width * TILE - TILE / 2.0, height * TILE))


## A pipe's bends: after its straight part (pipe_cells, at least 2 long) it
## goes on in `bends` [[dir, length], ...] (dir: 0 up, 1 right, 2 down,
## 3 left), sweeping a 2 x 2 square one cell per step, so turns stay 2 wide.
static func bent_pipe_cells(cell: Vector2i, dir: int, length: int, bends: Array) -> Dictionary:
	var cells := pipe_cells(cell, dir, length)
	if bends.is_empty() or length < 2:
		return cells
	var along: Vector2i = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT][dir]
	var across := Vector2i.RIGHT if dir % 2 == 0 else Vector2i.DOWN
	# Top-left of the last two slices of the straight part.
	var corner := cell + along * (length - 1)
	corner = Vector2i(mini(corner.x, (corner - along).x), mini(corner.y, (corner - along).y))
	corner = Vector2i(mini(corner.x, corner.x + across.x), mini(corner.y, corner.y + across.y))
	for bend: Array in bends:
		var step: Vector2i = STEPS[bend[0]]
		for i in bend[1]:
			corner += step
			for square: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
				if not cells.has(corner + square):
					cells[corner + square] = &"base:pipe"
	return cells


## Goal posts and checkpoint (the original's object $15): two posts `height`
## cells tall standing on `cell` (the left post's bottom), one cell apart.
## The goal tape moves in the middle column (a sprite, see GoalTape); the
## checkpoint's tape is a tile there, one cell above the bottom.
static func post_cells(object: Dictionary) -> Dictionary:
	var cells := {}
	var bottom: Vector2i = object.cell
	for i in object.length:
		cells[bottom + Vector2i(0, -i)] = &"base:post"
		cells[bottom + Vector2i(2, -i)] = &"base:post"
	if object.type == &"base:checkpoint" and object.length >= 2:
		cells[bottom + Vector2i(1, -1)] = &"base:midway"
	return cells


## A box object (BlockIds.AREAS), `width` x `length` cells from `cell` (its
## top-left): terrain = a ground top over solid soil; hill = the reference
## level's ledge, a one-way top over its sides and a fill drawn in front
## (passable); platform = a row of one-way platforms (one cell tall).
static func area_cells(object: Dictionary) -> Dictionary:
	var cells := {}
	var width: int = object.get("width", 1)
	var height: int = 1 if object.type == &"base:platform" else object.length
	for y in height:
		for x in width:
			var block: Variant = &"base:one_way"
			if object.type == &"base:terrain":
				block = &"base:ground" if y == 0 else &"base:soil"
			elif object.type == &"base:hill":
				block = &"base:ledge" if y == 0 else &"base:dirt_front"
				if y > 0 and x == 0:
					block = &"base:hill_side"
				elif y > 0 and x == width - 1:
					block = [&"base:hill_side", {"flip": true}]
			cells[object.cell + Vector2i(x, y)] = block
	return cells


## Every cell an object covers -> its block (or [block, properties]).
static func object_cells(object: Dictionary) -> Dictionary:
	if object.type == &"base:pipe":
		return bent_pipe_cells(object.cell, object.dir, object.length, object.get("bends", []))
	if object.type in [&"base:goal", &"base:checkpoint"]:
		return post_cells(object)
	if object.type in BlockIds.AREAS:
		return area_cells(object)
	if object.type == &"base:palace_switch":  # 2x2 from `cell` (top-left).
		var at: Vector2i = object.cell
		return {
			at: &"base:palace_tl", at + Vector2i.RIGHT: &"base:palace_tr",
			at + Vector2i.DOWN: &"base:palace_bl", at + Vector2i.ONE: &"base:palace_br",
		}
	return {}


## The object with id `id`, or {}.
func object_with_id(id: int) -> Dictionary:
	for object in objects:
		if object.get("id", 0) == id:
			return object
	return {}


## Index of the object covering `cell`, or -1.
func object_at(cell: Vector2i) -> int:
	for i in range(objects.size() - 1, -1, -1):
		if object_cells(objects[i]).has(cell):
			return i
	return -1


## `props` holds a sprite's own properties (MovingPlatform), only when it has some.
func add_sprite(type: StringName, cell: Vector2i, extra := 0, props := {}) -> void:
	var sprite := {"type": type, "cell": cell, "extra": extra}
	if not props.is_empty():
		sprite.props = props
	sprites.append(sprite)


## The index of the sprite placed in `cell`, or -1.
func sprite_index_at(cell: Vector2i) -> int:
	for i in sprites.size():
		if sprites[i].cell == cell:
			return i
	return -1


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
