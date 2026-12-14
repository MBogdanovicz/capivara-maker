class_name ReferenceLevel
extends RefCounted
## Test-only: reads a level file written by tools/rom/dump_level.py (see
## dev/README.md). The files are derived from the reference ROM, so they live in
## the git-ignored dev/levels/ folder and never ship.

const DEFAULT_PATH := "res://dev/levels/015.txt"
const PATH_FORMAT := "res://dev/levels/%03X.txt"

## Map rows for AsciiLevel.
var rows := PackedStringArray()
## Level time in seconds (0 = no limit).
var time := 0
## Feet positions of the main entrance and of the midway entrance.
var entrance := Vector2.ZERO
var midway := Vector2.ZERO
## How the capybara enters: 0 normal, 1-4 out of a pipe (left, right, up, down).
var entrance_type := 0
## Screen (256 px wide) -> {level: int, position: Vector2 (feet, ZERO = the
## level's own entrance), type: int}. Pipes on that screen lead there.
var exits: Dictionary = {}
## Sprites as {number, position (feet: bottom center of the cell), extra}.
var sprites: Array[Dictionary] = []


static func path_for(level: int) -> String:
	return PATH_FORMAT % level


static func exists(path: String = DEFAULT_PATH) -> bool:
	return FileAccess.file_exists(path)


static func load_file(path: String = DEFAULT_PATH) -> ReferenceLevel:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var level := ReferenceLevel.new()
	var in_map := false
	while not file.eof_reached():
		var line := file.get_line()
		if in_map:
			if not line.is_empty():
				level.rows.append(line)
			continue
		var parts := line.split(" ", false)
		if parts.is_empty() or line.begins_with("#"):
			continue
		match parts[0]:
			"time":
				level.time = parts[1].to_int()
			"entrance":
				level.entrance = Vector2(parts[1].to_float(), parts[2].to_float())
				if parts.size() > 3:
					level.entrance_type = parts[3].to_int()
			"exit":
				var target := {"level": parts[2].hex_to_int(), "position": Vector2.ZERO, "type": 0}
				if parts.size() > 5:
					target.position = Vector2(parts[3].to_float(), parts[4].to_float())
					target.type = parts[5].to_int()
				level.exits[parts[1].to_int()] = target
			"midway":
				level.midway = Vector2(parts[1].to_float(), parts[2].to_float())
			"sprite":
				var cell := Vector2(parts[2].to_float(), parts[3].to_float())
				level.sprites.append({
					"number": parts[1].hex_to_int(),
					"position": (cell + Vector2(0.5, 1.0)) * AsciiLevel.TILE_SIZE,
					"extra": parts[4].to_int(),
				})
			"map":
				in_map = true
	return level


## The original's sprite numbers -> [type, extra] (sprites the game has).
const SPRITE_TYPES := {
	0x71: [&"base:quero_quero", 0],
	0x72: [&"base:quero_quero", 0],
	0x73: [&"base:quero_quero", 1],
	0x09: [&"base:jabuti_winged", 0],
	0x4F: [&"base:bromeliad", 0],
	0x99: [&"base:fire_lily", 0],
	0x98: [&"base:macaco", 0],
	0x77: [&"base:kite", 0],
	0x80: [&"base:gold_key", 0],
	0x0E: [&"base:keyhole", 0],
	0xC7: [&"base:hidden_guava", 0],
	0x7B: [&"base:goal_tape", 0],
}
## The reference level's two messages (original text, localized).
const MESSAGES: Array[String] = ["MESSAGE_HINT_SECRET", "MESSAGE_HINT_KITE"]


## The reference level and the rooms its pipes lead to, in the game's level
## format. Null when the main file is missing.
static func load_level(path: String = DEFAULT_PATH) -> LevelData:
	var main := load_file(path)
	if main == null:
		return null
	var level := LevelData.new()
	level.name = "Reference level"
	var pending: Array[String] = [path]
	var files := {path: main}
	while not pending.is_empty():
		var file_path: String = pending.pop_front()
		var source: ReferenceLevel = files[file_path]
		var room := source.to_room(file_path.get_file().get_basename())
		level.add_room(room)
		if file_path == path:
			level.time = source.time
		for screen: int in source.exits:
			var target_path := path_for(source.exits[screen].level)
			if not files.has(target_path) and exists(target_path):
				files[target_path] = load_file(target_path)
				pending.append(target_path)
			if not files.has(target_path):
				room.exits.erase(screen)
	return level


## This file as a room with id `room_id`.
func to_room(room_id: String) -> RoomData:
	var room := RoomData.from_ascii(rows)
	room.id = room_id
	room.entrance = entrance
	room.entrance_type = entrance_type
	room.midway = midway
	for screen: int in exits:
		var target: Dictionary = exits[screen]
		room.exits[screen] = {"room": "%03X" % target.level, "position": target.position, "type": target.type}
	for sprite in sprites:
		var cell := Vector2i(sprite.position / AsciiLevel.TILE_SIZE - Vector2(0.5, 1.0))
		if sprite.number == 0xB9:
			# A message box sprite that acts as a block; x picks the message ($03:8D80).
			room.set_block(cell, &"base:message")
			room.set_props(cell, {"text": MESSAGES[cell.x & 1]})
		elif SPRITE_TYPES.has(sprite.number):
			room.add_sprite(SPRITE_TYPES[sprite.number][0], cell, SPRITE_TYPES[sprite.number][1])
		else:
			print("Reference level: sprite %02X is not in the game yet" % sprite.number)
	return room
