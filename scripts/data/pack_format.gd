class_name PackFormat
extends RefCounted
## Reads and writes packs (PackData) as JSON. Every level is stored whole, in
## the level format (LevelFormat), so it can be taken out and played alone.
##
## {"format": "capivara-pack", "version": 1, "name", "author", "options",
##  "flags": {name: start value},
##  "levels": [{"id", "level": <level format>}],
##  "maps": [{"id", "name", "width", "height", "cells": runs, "paths": runs, "music",
##            "spots": [{"x", "y", "model", "level"?, "target"?, "reveals"?,
##                       "flag"? (palace: the pack flag it shows)}]}]}

const FORMAT := "capivara-pack"
## 2: maps have "paths". 3: "map_palettes", drawn "map_tiles" and what each
## level spot's exits reveal ("reveals").
const VERSION := 3
const MAX_ID := 16
const MAX_SPOTS := 1024


static func save_file(pack: PackData, path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(to_json(pack))
	return OK


static func load_file(path: String, errors: Array[String]) -> PackData:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("cannot open %s" % path)
		return null
	return from_json(file.get_as_text(), errors)


static func to_json(pack: PackData) -> String:
	return JSON.stringify(to_dict(pack), "\t", false)


static func from_json(text: String, errors: Array[String]) -> PackData:
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("not valid JSON (line %d): %s" % [json.get_error_line(), json.get_error_message()])
		return null
	return from_dict(json.data, errors)


static func to_dict(pack: PackData) -> Dictionary:
	var levels: Array = []
	for id: String in pack.levels:
		levels.append({"id": id, "level": LevelFormat.to_dict(pack.levels[id])})
	var maps: Array = []
	for map in pack.maps:
		maps.append({
			"id": map.id,
			"name": map.name,
			"width": map.width,
			"height": map.height,
			"cells": LevelFormat.encode_runs(map.cells),
			"paths": LevelFormat.encode_runs(PackedInt32Array(Array(map.paths))),
			"music": map.music,
			"spots": map.spots.map(_spot_to_dict),
		})
	return {
		"format": FORMAT,
		"version": VERSION,
		"name": pack.name,
		"author": pack.author,
		"options": pack.options.duplicate(),
		"flags": pack.flags.duplicate(),
		"levels": levels,
		"maps": maps,
		"map_palettes": _palettes_to_list(pack.map_palettes),
		"map_tiles": pack.map_tiles.map(func(tile: Dictionary) -> Dictionary: return {
			"name": tile.name, "palette": tile.palette, "speed": tile.speed, "credits": tile.get("credits", []),
			"frames": (tile.frames as Array).map(BlockArt.frame_to_hex),
		}),
	}


static func from_dict(data: Variant, errors: Array[String]) -> PackData:
	var start := errors.size()
	if not data is Dictionary or (data as Dictionary).get("format") != FORMAT:
		errors.append("the file is not a pack")
		return null
	var d: Dictionary = data
	var version := _int(d.get("version"), -1)
	if version < 1 or version > VERSION:
		errors.append("pack format version %d is not supported (newest: %d)" % [version, VERSION])
		return null
	var pack := PackData.new()
	pack.maps.clear()
	pack.name = _text(d.get("name", ""), LevelFormat.MAX_NAME, "name", errors)
	pack.author = _text(d.get("author", ""), LevelFormat.MAX_NAME, "author", errors)
	_read_options(pack, d.get("options", {}), errors)
	_read_flags(pack, d.get("flags", {}), errors)
	_read_levels(pack, d.get("levels"), errors)
	if d.has("map_palettes"):
		_read_palettes(pack, d.map_palettes, errors)
	if d.has("map_tiles"):
		_read_tiles_art(pack, d.map_tiles, errors)
	_read_maps(pack, d.get("maps"), errors)
	return pack if errors.size() == start else null


static func _read_options(pack: PackData, data: Variant, errors: Array[String]) -> void:
	if not data is Dictionary:
		errors.append("options are not an object")
		return
	for key: Variant in data:
		if key is String and (key as String).length() <= LevelFormat.MAX_NAME and data[key] is bool:
			pack.options[key] = data[key]
		else:
			errors.append("option '%s' is not valid" % str(key))


static func _read_flags(pack: PackData, data: Variant, errors: Array[String]) -> void:
	if not data is Dictionary or (data as Dictionary).size() > PackData.MAX_FLAGS:
		errors.append("a pack has up to %d flags" % PackData.MAX_FLAGS)
		return
	for key: Variant in data:
		if key is String and not (key as String).is_empty() and (key as String).length() <= LevelFormat.MAX_NAME and data[key] is bool:
			pack.flags[key] = data[key]
		else:
			errors.append("flag '%s' is not valid" % str(key))


static func _read_levels(pack: PackData, data: Variant, errors: Array[String]) -> void:
	if not data is Array or (data as Array).size() > PackData.MAX_LEVELS:
		errors.append("a pack has up to %d levels" % PackData.MAX_LEVELS)
		return
	for entry: Variant in data:
		if not entry is Dictionary:
			errors.append("a level entry is not an object")
			continue
		var id := _id(entry.get("id"))
		if id == "" or pack.levels.has(id):
			errors.append("level id '%s' is missing or appears twice" % str(entry.get("id")))
			continue
		var level_errors: Array[String] = []
		var level := LevelFormat.from_dict(entry.get("level"), level_errors)
		for error in level_errors:
			errors.append("level '%s': %s" % [id, error])
		if level != null:
			pack.levels[id] = level


static func _read_maps(pack: PackData, data: Variant, errors: Array[String]) -> void:
	if not data is Array or (data as Array).is_empty() or (data as Array).size() > PackData.MAX_MAPS:
		errors.append("a pack has 1 to %d maps" % PackData.MAX_MAPS)
		return
	for entry: Variant in data:
		var map := _read_map(entry, pack, errors)
		if map == null:
			continue
		if pack.map(map.id) != null:
			errors.append("map '%s' appears twice" % map.id)
			continue
		pack.maps.append(map)
	for map in pack.maps:
		for spot in map.spots:
			if spot.get("target", "") != "" and pack.map(spot.target) == null:
				errors.append("map '%s': a %s leads to the missing map '%s'" % [map.id, spot.model, spot.target])


static func _read_map(data: Variant, pack: PackData, errors: Array[String]) -> OverworldMap:
	if not data is Dictionary:
		errors.append("a map is not an object")
		return null
	var d: Dictionary = data
	var map := OverworldMap.new()
	map.id = _id(d.get("id"))
	if map.id == "":
		errors.append("a map has no valid id")
		return null
	var where := "map '%s'" % map.id
	map.name = _text(d.get("name", ""), LevelFormat.MAX_NAME, where + " name", errors)
	map.music = _text(d.get("music", ""), LevelFormat.MAX_NAME, where + " music", errors)
	var width := _int(d.get("width"), -1)
	var height := _int(d.get("height"), -1)
	if width < OverworldMap.MIN_SIZE or width > OverworldMap.MAX_SIZE or height < OverworldMap.MIN_SIZE or height > OverworldMap.MAX_SIZE:
		errors.append("%s: size %dx%d is not allowed" % [where, width, height])
		return null
	map.resize(width, height)
	if not _read_tiles(map, d, where, errors, pack.map_tiles.size()):
		return null
	var spots: Variant = d.get("spots", [])
	if not spots is Array or (spots as Array).size() > MAX_SPOTS:
		errors.append("%s: up to %d spots" % [where, MAX_SPOTS])
		return map
	for entry: Variant in spots:
		var spot := _read_spot(entry, map, pack, where, errors)
		if not spot.is_empty():
			map.spots.append(spot)
	return map


static func _spot_to_dict(spot: Dictionary) -> Dictionary:
	var out := spot.duplicate(true)
	if spot.has("reveals"):
		var reveals := {}
		for exit: int in spot.reveals:
			reveals[str(exit)] = (spot.reveals[exit] as Array).map(func(c: Vector2i) -> Array: return [c.x, c.y])
		out.reveals = reveals
	return out


## Exit -> revealed cells, or null when damaged.
static func _read_reveals(data: Variant, map: OverworldMap) -> Variant:
	if not data is Dictionary:
		return null
	var reveals := {}
	for key: Variant in data:
		var exit := _int(int(key) if key is String and (key as String).is_valid_int() else -1, -1)
		var cells: Variant = data[key]
		if exit < 0 or exit >= PackData.MAX_EXITS or not cells is Array or (cells as Array).size() > MAX_SPOTS:
			return null
		var list: Array[Vector2i] = []
		for pair: Variant in cells:
			if not pair is Array or (pair as Array).size() != 2:
				return null
			var cell := Vector2i(_int(pair[0], -1), _int(pair[1], -1))
			if not map.has_cell(cell):
				return null
			list.append(cell)
		reveals[exit] = list
	return reveals


## Tiles and paths, false when damaged.
static func _read_tiles(map: OverworldMap, d: Dictionary, where: String, errors: Array[String], map_tile_count: int) -> bool:
	var count := map.width * map.height
	var cells: Variant = LevelFormat.decode_runs(d.get("cells"), count, OverworldDraw.READY_TILES + map_tile_count)
	var paths: Variant = LevelFormat.decode_runs(d.paths, count, 2) if d.has("paths") else map.paths
	if cells == null or paths == null:
		errors.append("%s: the tiles or paths are damaged" % where)
		return false
	map.cells = cells
	map.paths = PackedByteArray(Array(paths))
	return true


static func _read_spot(data: Variant, map: OverworldMap, pack: PackData, where: String, errors: Array[String]) -> Dictionary:
	if not data is Dictionary:
		errors.append("%s: a spot is not an object" % where)
		return {}
	var d: Dictionary = data
	var cell := Vector2i(_int(d.get("x"), -1), _int(d.get("y"), -1))
	var model := StringName(str(d.get("model", "")))
	if not map.has_cell(cell) or not model in OverworldMap.MODELS or not map.spot_at(cell).is_empty():
		errors.append("%s: spot at %d,%d is not valid" % [where, cell.x, cell.y])
		return {}
	var spot := {"x": cell.x, "y": cell.y, "model": String(model)}
	if model in OverworldMap.LEVEL_MODELS:
		var level := _id(d.get("level"))
		if not pack.levels.has(level):
			errors.append("%s: spot at %d,%d opens the missing level '%s'" % [where, cell.x, cell.y, str(d.get("level"))])
			return {}
		spot.level = level
		if d.has("reveals"):
			var reveals: Variant = _read_reveals(d.reveals, map)
			if reveals == null:
				errors.append("%s: what the spot at %d,%d reveals is damaged" % [where, cell.x, cell.y])
				return {}
			spot.reveals = reveals
		if model == &"palace" and d.get("flag", "") is String and d.get("flag", "") != "":
			spot.flag = (d.flag as String).left(LevelState.MAX_NAME)
	elif model == &"star" or model == &"pipe":
		spot.target = _id(d.get("target", ""))
	return spot


static func _palettes_to_list(palettes: Array[PackedColorArray]) -> Array:
	return palettes.map(func(colors: PackedColorArray) -> Array:
		return Array(colors).map(func(color: Color) -> String: return "#" + color.to_html(false)))


static func _read_palettes(pack: PackData, data: Variant, errors: Array[String]) -> void:
	if not data is Array or (data as Array).size() != BlockArt.PALETTES:
		errors.append("the map colors are damaged")
		return
	for p in BlockArt.PALETTES:
		var row: Variant = data[p]
		var colors := PackedColorArray()
		for hex: Variant in row if row is Array else []:
			if hex is String and Color.html_is_valid(hex):
				colors.append(Color.html(hex))
		if colors.size() != BlockArt.COLORS:
			errors.append("the map colors are damaged")
			return
		pack.map_palettes[p] = colors


static func _read_tiles_art(pack: PackData, data: Variant, errors: Array[String]) -> void:
	if not data is Array or (data as Array).size() > PackData.MAX_MAP_TILES:
		errors.append("a pack has up to %d drawn map tiles" % PackData.MAX_MAP_TILES)
		return
	for entry: Variant in data:
		var tile: Variant = _read_tile_art(entry)
		if tile == null:
			errors.append("a drawn map tile is damaged")
			return
		pack.map_tiles.append(tile)


static func _read_tile_art(entry: Variant) -> Variant:
	if not entry is Dictionary:
		return null
	var frames: Variant = entry.get("frames")
	var palette := _int(entry.get("palette"), -1)
	var name: Variant = entry.get("name", "")
	if not frames is Array or (frames as Array).is_empty() or (frames as Array).size() > BlockArt.MAX_FRAMES:
		return null
	if palette < 0 or palette >= BlockArt.PALETTES or not name is String or (name as String).length() > LevelFormat.MAX_NAME:
		return null
	var pixels: Array[PackedByteArray] = []
	for text: Variant in frames:
		var frame := BlockArt.frame_from_hex(str(text))
		if frame.is_empty():
			return null
		pixels.append(frame)
	var speed := clampi(_int(entry.get("speed"), BlockArt.DEFAULT_SPEED), 1, BlockArt.MAX_SPEED)
	return {"name": name, "palette": palette, "frames": pixels, "speed": speed, "credits": LevelFormat.read_credits(entry.get("credits", []))}


## An id: up to MAX_ID letters, digits, "_" or "-" ("" when not valid).
static func _id(value: Variant) -> String:
	if not value is String or (value as String).is_empty() or (value as String).length() > MAX_ID:
		return ""
	for c: String in value:
		if not (c.is_valid_identifier() or c.is_valid_int() or c == "-"):
			return ""
	return value


static func _int(value: Variant, fallback: int) -> int:
	if value is int:
		return value
	if value is float and is_finite(value) and value == floorf(value) and absf(value) < 1e9:
		return int(value)
	return fallback


static func _text(value: Variant, limit: int, what: String, errors: Array[String]) -> String:
	if not value is String or (value as String).length() > limit:
		errors.append("%s is not valid text" % what)
		return ""
	return value
