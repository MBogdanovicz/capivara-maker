class_name PackPlay
extends RefCounted
## A pack being played: where the capybara stands on the overworld, the
## exits found in each level and what the capybara carries from level to
## level (lives, coins, form, reserve item), like the original's overworld.
## Static so it survives the change between the map and level scenes.
## Saving it to disk comes in a later step.

const OVERWORLD_SCENE := "res://scenes/overworld.tscn"
const EXIT_NORMAL := 0
## Exits 1..3 are secret. Until levels can pick one, the keyhole and the
## "end level (secret)" rule action use the first.
const EXIT_SECRET := 1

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


## The level ended through `exit` (EXIT_NORMAL or a secret one).
static func finish(exit: int) -> void:
	var exits: Array = found.get(level_id, [])
	if not exit in exits:
		exits.append(exit)
		exits.sort()
	found[level_id] = exits
	if midway_level == level_id:
		midway_level = ""
	back_dir = Vector2i.ZERO
	level_id = ""


## The capybara lost a life in the level: back to the map, small. The last
## life lost is a game over: lives start again (the save comes later).
static func died() -> void:
	lives -= 1
	power = Capybara.Power.SMALL
	level_id = ""
	if lives <= 0:
		game_over = true
		lives = Capybara.START_LIVES
		coins = 0
		midway_level = ""


static func cleared(id: String) -> bool:
	return not (found.get(id, []) as Array).is_empty()


static func exits_found(id: String) -> int:
	return (found.get(id, []) as Array).size()


## How many exits a level has: the normal one plus a secret one when it has
## a keyhole or a rule that ends it through the secret exit.
static func exits_total(level: LevelData) -> int:
	if level == null:
		return 0
	for room: RoomData in level.rooms.values():
		for sprite in room.sprites:
			if sprite.type == &"base:keyhole":
				return 2
	for group: Dictionary in [level.blocks, level.sprites, level.characters, level.forms]:
		for art: Variant in group.values():
			if art is Dictionary and _ends_secret(art.get("rules", [])):
				return 2
	return 1


static func _ends_secret(rules: Variant) -> bool:
	if not rules is Array:
		return false
	for rule: Variant in rules:
		if rule is Dictionary:
			for action: Variant in rule.get("actions", []):
				if action is Dictionary and action.get("action") == &"end_level" and action.get("value", 0) == 1:
					return true
	return false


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
