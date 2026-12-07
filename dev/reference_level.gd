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
