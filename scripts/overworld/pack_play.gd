class_name PackPlay
extends RefCounted
## A pack being played: where the capybara stands on the overworld, the
## exits found in each level and what the capybara carries from level to
## level (lives, coins, form, reserve item), like the original's overworld.
## Static so it survives the change between the map and level scenes.
## PackSave keeps it on disk.

## What the map does about saving after a level (save_offer).
enum SaveOffer { NONE, ASK, AUTO }

const OVERWORLD_SCENE := "res://scenes/overworld.tscn"
const EXIT_NORMAL := 0
## Exits 1..3 are secret (goals, keyholes and the "end level" rule pick one).
const EXIT_SECRET := 1
## Pack options (PackData.options): save after every level instead of only
## after castles and palaces; lives never run out.
const OPTION_SAVE_ALWAYS := "save_always"
const OPTION_INFINITE_LIVES := "infinite_lives"
## Spots whose level, once beaten, offers to save (the original: castles,
## fortresses, ghost houses and switch palaces). A level that changed a pack
## flag offers it too, whatever its spot.
const SAVE_MODELS: Array[String] = ["castle", "palace"]

static var pack: PackData = null
## The editor scene that started it ("" = none): the editor key goes back.
static var editor_scene := ""
static var map_id := "main"
static var cell := Vector2i.ZERO
## The only way out of a level spot not cleared yet: back where the
## capybara came from (Vector2i.ZERO = any).
static var back_dir := Vector2i.ZERO
## The level being played ("" while on the map).
static var level_id := ""
## Level id -> the exits found there (Array of ints).
static var found: Dictionary = {}
static var lives := Capybara.START_LIVES
static var coins := 0
static var power := Capybara.Power.SMALL
static var reserve := ReserveBox.EMPTY
## The level whose midway point was reached (kept after dying there).
static var midway_level := ""
## True once after the last life is lost, for the map to show it.
static var game_over := false
## Cells the last exit found reveals, for the map to show one by one.
static var reveal_queue: Array[Vector2i] = []
## Pack flags (pack switches of the levels, by name): on or off. Kept when a
## level is beaten; they start as PackData.flags says (else as each level
## sets them).
static var flags: Dictionary = {}
## What the map does about saving once the last level's reveal is shown.
static var save_offer := SaveOffer.NONE
## True when the pack was just started and has a save: the map offers to
## continue it.
static var ask_continue := false
static var _auto_map: OverworldMap = null


static func start(new_pack: PackData, editor := "") -> void:
	pack = new_pack
	editor_scene = editor
	map_id = new_pack.maps[0].id
	level_id = ""
	found = {}
	lives = Capybara.START_LIVES
	coins = 0
	power = Capybara.Power.SMALL
	reserve = ReserveBox.EMPTY
	midway_level = ""
	game_over = false
	reveal_queue.clear()
	flags = new_pack.flags.duplicate()
	save_offer = SaveOffer.NONE
	ask_continue = PackSave.exists(new_pack)
	back_dir = Vector2i.ZERO
	_auto_map = null
	var map := current_map()
	cell = Vector2i(map.spots[0].x, map.spots[0].y) if not map.spots.is_empty() else Vector2i.ZERO
	for spot in map.spots:
		if spot.model == "start":
			cell = Vector2i(spot.x, spot.y)
			break


static func stop() -> void:
	pack = null
	level_id = ""
	_auto_map = null


## The map on screen. A main map without spots shows a simple ready-made
## layout of the pack's levels (OverworldMap.auto_layout), not stored.
static func current_map() -> OverworldMap:
	var map := pack.map(map_id)
	if map == pack.maps[0] and map.spots.is_empty():
		if _auto_map == null:
			_auto_map = OverworldMap.auto_layout(pack.levels.keys())
		return _auto_map
	return map


## True while a level of the pack is being played.
static func playing() -> bool:
	return pack != null and pack.levels.has(level_id)


static func level() -> LevelData:
	return pack.levels.get(level_id) if playing() else null


## Takes the capybara through a star or pipe to map `target`: onto the
## star or pipe there that leads back, else its start or first spot.
static func travel(target: String) -> bool:
	if pack == null or pack.map(target) == null or target == map_id:
		return false
	var from := map_id
	map_id = target
	_auto_map = null
	var map := current_map()
	back_dir = Vector2i.ZERO
	cell = Vector2i.ZERO
	var fallback: Dictionary = map.spots[0] if not map.spots.is_empty() else {}
	for spot in map.spots:
		if spot.get("target", "") == from:
			fallback = spot
			break
		if spot.model == "start":
			fallback = spot
	if not fallback.is_empty():
		cell = Vector2i(fallback.x, fallback.y)
	return true


static func enter(id: String) -> void:
	level_id = id


## The level ended through `exit` (EXIT_NORMAL or a secret one), with its
## pack switches as `level_flags` (they are kept).
static func finish(exit: int, level_flags := {}) -> void:
	# A flag counts as changed only when its value does (an unknown one is off):
	# a level just carrying its pack switches as they were asks nothing.
	var flag_changed := false
	for flag: String in level_flags:
		flag_changed = flag_changed or level_flags[flag] != flags.get(flag, false)
	flags.merge(level_flags, true)
	var before := current_map().revealed_cells(exit_found)
	var exits: Array = found.get(level_id, [])
	if not exit in exits:
		exits.append(exit)
		exits.sort()
	found[level_id] = exits
	for cell in current_map().revealed_cells(exit_found):
		if not cell in before:
			reveal_queue.append(cell)
	if midway_level == level_id:
		midway_level = ""
	back_dir = Vector2i.ZERO
	level_id = ""
	if option(OPTION_SAVE_ALWAYS):
		save_offer = SaveOffer.AUTO
	elif current_map().spot_at(cell).get("model", "") in SAVE_MODELS or flag_changed:
		save_offer = SaveOffer.ASK  # Also when a level changed a pack flag (pressed a palace switch).


## The capybara lost a life in the level: back to the map, small. The last
## life lost is a game over: the game starts again from the last save (or
## from the beginning without one), with the starting lives.
static func died() -> void:
	lose_life()
	power = Capybara.Power.SMALL
	level_id = ""
	if lives <= 0:
		start(pack, editor_scene)
		PackSave.load_into()
		ask_continue = false
		game_over = true
		# Back to the save with the starting lives, small, no coins.
		lives = Capybara.START_LIVES
		coins = 0
		power = Capybara.Power.SMALL
		reserve = ReserveBox.EMPTY


## One life less, unless the pack's lives are infinite.
static func lose_life() -> void:
	if not option(OPTION_INFINITE_LIVES):
		lives -= 1


## True when losing a life now ends the game.
static func last_life() -> bool:
	return lives <= 1 and not option(OPTION_INFINITE_LIVES)


static func option(key: String) -> bool:
	return pack != null and pack.options.get(key, false) == true


static func exit_found(id: String, exit: int) -> bool:
	return exit in (found.get(id, []) as Array)


## Cells of the map on screen still hidden (not revealed yet, or waiting in
## the reveal queue).
static func hidden_cells() -> Dictionary:
	var map := current_map()
	var hidden := map.hidden_cells()
	for cell in map.revealed_cells(exit_found):
		hidden.erase(cell)
	for cell in reveal_queue:
		hidden[cell] = true
	return hidden


static func cleared(id: String) -> bool:
	return not (found.get(id, []) as Array).is_empty()


static func exits_found(id: String) -> int:
	return (found.get(id, []) as Array).size()


## How many exits a level has (exits_of).
static func exits_total(level: LevelData) -> int:
	return exits_of(level).size()


## The exits a level can end through, sorted: always the normal one, plus
## each goal's, keyhole's and "end level" rule's.
static func exits_of(level: LevelData) -> Array[int]:
	var exits: Array[int] = [EXIT_NORMAL]
	if level == null:
		return []
	var add := func(exit: int) -> void:
		if exit >= 0 and exit < PackData.MAX_EXITS and not exit in exits:
			exits.append(exit)
	for room: RoomData in level.rooms.values():
		for sprite in room.sprites:
			if sprite.type == &"base:keyhole":
				add.call(1 + clampi(sprite.get("extra", 0), 0, PackData.MAX_EXITS - 2))
			elif sprite.type == &"base:goal_tape":
				add.call(sprite.get("extra", 0))
		for object in room.objects:
			if object.type == &"base:goal":
				add.call(object.get("exit", EXIT_NORMAL))
	for group: Dictionary in [level.blocks, level.sprites, level.characters, level.forms]:
		for art: Variant in group.values():
			if art is Dictionary:
				_rule_exits(art.get("rules", []), add)
	exits.sort()
	return exits


static func _rule_exits(rules: Variant, add: Callable) -> void:
	if not rules is Array:
		return
	for rule: Variant in rules:
		if rule is Dictionary:
			for action: Variant in rule.get("actions", []):
				if action is Dictionary and action.get("action") == &"end_level":
					add.call(int(action.get("value", 0)))


## Gives the capybara what it carries into the level.
static func give_to(c: Capybara) -> void:
	c.lives = lives
	c.coins = coins
	c.reserve.item = reserve
	if power != Capybara.Power.SMALL:
		c.set_power(power)


## Keeps what the capybara carries out of the level.
static func take_from(c: Capybara) -> void:
	lives = c.lives
	coins = c.coins
	reserve = c.reserve.item
	power = c.power
