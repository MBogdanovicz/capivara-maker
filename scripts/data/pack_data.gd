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


## A copy of one level to play or share alone.
func level_alone(id: String) -> LevelData:
	if not levels.has(id):
		return null
	var errors: Array[String] = []
	return LevelFormat.from_dict(LevelFormat.to_dict(levels[id]), errors)
