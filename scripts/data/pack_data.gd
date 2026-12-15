class_name PackData
extends RefCounted
## A pack: levels joined by overworld maps (main map + submaps), with flags
## shared by all its levels (a switch palace, for example). Each level is a
## whole LevelData, so it still plays alone, with the flags at their start
## values.

const MAX_LEVELS := 128
## The main map and up to 7 submaps.
const MAX_MAPS := 8
const MAX_FLAGS := 32
## The normal exit plus up to 3 secret ones.
const MAX_EXITS := 4
const MAX_MAP_TILES := 248

var name := ""
var author := ""
## Level id -> LevelData, in the creator's list order.
var levels: Dictionary = {}
var maps: Array[OverworldMap] = []
## Flag name -> its value when a new game starts (and when a level of the
## pack is played alone).
var flags: Dictionary = {}

## Pack-wide play options (later: save after any level, infinite lives).
var options: Dictionary = {}
## The maps' own 8 palettes of 15 colors, shared by every map.
var map_palettes: Array[PackedColorArray] = BlockArt.default_palettes()
## Drawn map tiles {name, palette, frames, speed, credits} (BlockArt pixels);
## a map cell holds OverworldDraw.READY_TILES + their index.
var map_tiles: Array[Dictionary] = []
## Goes up on every change to the drawn tiles or palettes (textures cache).
var art_version := 0


func _init() -> void:
	maps.append(OverworldMap.new())


## A pack holding one level (a single level becomes a pack).
static func from_level(level: LevelData) -> PackData:
	var pack := PackData.new()
	pack.name = level.name
	pack.author = level.author
	pack.add_level(level)
	return pack


## Adds a level and returns its id ("" when the pack is full).
func add_level(level: LevelData) -> String:
	if levels.size() >= MAX_LEVELS:
		return ""
	var n := 1
	while levels.has(str(n)):
		n += 1
	levels[str(n)] = level
	return str(n)


## Removes a level and every map spot that opens it.
func remove_level(id: String) -> void:
	levels.erase(id)
	for map in maps:
		map.spots = map.spots.filter(func(spot: Dictionary) -> bool: return spot.get("level", "") != id)


## Moves a level up (-1) or down (+1) in the list.
func move_level(id: String, step: int) -> void:
	var ids: Array = levels.keys()
	var from := ids.find(id)
	var to := from + step
	if from < 0 or to < 0 or to >= ids.size():
		return
	ids.remove_at(from)
	ids.insert(to, id)
	var moved := {}
	for key: String in ids:
		moved[key] = levels[key]
	levels = moved


func id_of(level: LevelData) -> String:
	for id: String in levels:
		if levels[id] == level:
			return id
	return ""


func map(id: String) -> OverworldMap:
	for each in maps:
		if each.id == id:
			return each
	return null


## A new drawn map tile (one transparent frame); its cell index.
func add_map_tile(tile_name: String) -> int:
	if map_tiles.size() >= MAX_MAP_TILES:
		return -1
	map_tiles.append({"name": tile_name, "palette": 0, "frames": [BlockArt.blank_frame()], "speed": BlockArt.DEFAULT_SPEED, "credits": []})
	art_version += 1
	return OverworldDraw.READY_TILES + map_tiles.size() - 1


## Removes a drawn tile: its cells turn to grass, later tiles move down one.
func remove_map_tile(index: int) -> void:
	var at := index - OverworldDraw.READY_TILES
	if at < 0 or at >= map_tiles.size():
		return
	map_tiles.remove_at(at)
	for map in maps:
		for i in map.cells.size():
			if map.cells[i] == index:
				map.cells[i] = 0
			elif map.cells[i] > index:
				map.cells[i] -= 1
	art_version += 1


## A copy of one level to play or share alone.
func level_alone(id: String) -> LevelData:
	if not levels.has(id):
		return null
	var errors: Array[String] = []
	return LevelFormat.from_dict(LevelFormat.to_dict(levels[id]), errors)


## The pack switches (LevelState "pack") its levels use, by name, sorted.
func flag_names() -> Array[String]:
	var names: Array[String] = []
	for level: LevelData in levels.values():
		for entry: Dictionary in level.state.get("switches", []):
			if entry.get("pack", false) and not entry.name in names:
				names.append(entry.name)
	names.sort()
	return names
