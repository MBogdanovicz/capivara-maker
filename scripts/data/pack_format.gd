class_name PackFormat
extends RefCounted
## Reads and writes packs (PackData) as JSON. Every level is stored whole, in
## the level format (LevelFormat), so it can be taken out and played alone.
##
## {"format": "capivara-pack", "version": 1, "name", "author", "options",
##  "flags": {name: start value},
##  "levels": [{"id", "level": <level format>}],
##  "maps": [{"id", "name", "width", "height", "cells": runs, "paths": runs, "music",
##            "spots": [{"x", "y", "model", "level"?, "target"?}]}]}

const FORMAT := "capivara-pack"
## 2: maps have "paths".
const VERSION := 2
const MAX_ID := 16
const MAX_SPOTS := 1024
## Tile indexes per map cell (tile art comes with the map editor).
const MAX_TILES := 4096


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
			"spots": map.spots.duplicate(true),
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
	if not _read_tiles(map, d, where, errors):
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


## Tiles and paths, false when damaged.
static func _read_tiles(map: OverworldMap, d: Dictionary, where: String, errors: Array[String]) -> bool:
	var count := map.width * map.height
	var cells: Variant = LevelFormat.decode_runs(d.get("cells"), count, MAX_TILES)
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
	elif model == &"star" or model == &"pipe":
		spot.target = _id(d.get("target", ""))
	return spot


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
