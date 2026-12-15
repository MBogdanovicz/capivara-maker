class_name PackSave
extends RefCounted
## The player's save of a pack (one per pack, in user://saves), outside the
## pack file: where the capybara stands, the exits found, the pack flags and
## what it carries (lives, coins, form, reserve item; the original saved none
## of these, Marcelo's call). A game over still starts with the starting
## lives (PackPlay.died).
##
## {"format": "capivara-save", "version": 1, "map": "main", "cell": [x, y],
##  "found": {"1": [0, 1]}, "flags": {"Palace": true}, "lives": 5,
##  "coins": 0, "power": 0, "reserve": -1}

const FORMAT := "capivara-save"
const VERSION := 1
const SAVES_DIR := "user://saves"
const MAX_LIVES := 99
## Highest reserve item kind kept (PowerItem.Kind values are small).
const MAX_ITEM := 63


static func path_for(pack: PackData) -> String:
	var pack_name := EditorSession.clean_name(pack.name)
	return "%s/%s.json" % [SAVES_DIR, pack_name if pack_name != "" else "untitled"]


static func exists(pack: PackData) -> bool:
	return pack != null and FileAccess.file_exists(path_for(pack))


## Saves PackPlay's progress for its pack.
static func save() -> Error:
	if PackPlay.pack == null:
		return ERR_DOES_NOT_EXIST
	DirAccess.make_dir_recursive_absolute(SAVES_DIR)
	var file := FileAccess.open(path_for(PackPlay.pack), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(encode(), "\t"))
	return OK


static func encode() -> Dictionary:
	return {
		"format": FORMAT, "version": VERSION, "map": PackPlay.map_id,
		"cell": [PackPlay.cell.x, PackPlay.cell.y],
		"found": PackPlay.found.duplicate(true), "flags": PackPlay.flags.duplicate(),
		"lives": PackPlay.lives, "coins": PackPlay.coins, "power": PackPlay.power, "reserve": PackPlay.reserve,
	}


## Loads the pack's save into PackPlay (already started on that pack). False
## when there is none or it does not fit the pack (then nothing changes).
static func load_into() -> bool:
	if not exists(PackPlay.pack):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path_for(PackPlay.pack)))
	return apply(data)


static func apply(data: Variant) -> bool:
	if not data is Dictionary or data.get("format") != FORMAT or not data.get("version") is float:
		return false
	var map_id: Variant = data.get("map")
	var cell: Variant = data.get("cell")
	if not map_id is String or PackPlay.pack.map(map_id) == null:
		return false
	if not cell is Array or cell.size() != 2 or not cell[0] is float or not cell[1] is float:
		return false
	var found: Variant = _read_found(data.get("found"))
	var flags: Variant = data.get("flags")
	if found == null or not flags is Dictionary:
		return false
	PackPlay.map_id = map_id
	PackPlay.cell = Vector2i(int(cell[0]), int(cell[1]))
	PackPlay.found = found
	for flag: Variant in flags:
		if flag is String and flags[flag] is bool:
			PackPlay.flags[flag] = flags[flag]
	PackPlay.lives = _number(data, "lives", 1, MAX_LIVES, Capybara.START_LIVES)
	PackPlay.coins = _number(data, "coins", 0, 99, 0)
	PackPlay.power = _number(data, "power", 0, Capybara.Power.size() - 1, Capybara.Power.SMALL) as Capybara.Power
	PackPlay.reserve = _number(data, "reserve", ReserveBox.EMPTY, MAX_ITEM, ReserveBox.EMPTY)
	PackPlay.back_dir = Vector2i.ZERO
	PackPlay.reveal_queue.clear()
	return true


## data[key] as a whole number from low to high, else `fallback`.
static func _number(data: Dictionary, key: String, low: int, high: int, fallback: int) -> int:
	var value: Variant = data.get(key)
	return int(value) if value is float and value >= low and value <= high else fallback


## Level id -> sorted exits; null when the data is not valid. Levels the pack
## no longer has are dropped.
static func _read_found(data: Variant) -> Variant:
	if not data is Dictionary:
		return null
	var found := {}
	for id: Variant in data:
		var exits: Variant = data[id]
		if not id is String or not exits is Array:
			return null
		if not PackPlay.pack.levels.has(id):
			continue
		var list: Array = []
		for exit: Variant in exits:
			if exit is float and int(exit) >= 0 and int(exit) < PackData.MAX_EXITS and not int(exit) in list:
				list.append(int(exit))
		list.sort()
		found[id] = list
	return found
