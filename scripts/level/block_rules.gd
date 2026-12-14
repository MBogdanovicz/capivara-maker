class_name BlockRules
extends RefCounted
## Behavior rules of drawn blocks: "when <event>, do <action>", with no code
## (the custom blocks ROM hacks write in assembly). A drawn block (BlockArt)
## keeps a list of rules; it still behaves as its acts-like block too.
##
## A rule: {event, action, value: int, room: String, cell: Vector2i,
## target: StringName}. Which fields matter depends on the action:
## teleport (room, cell), bounce and push (value = strength 1..3), coins
## (value = count), item (target = an item id), turn_into (target = a block
## id, "" = empty).
##
## Events fire when a contact starts (the frame before, there was none), so a
## bounce fires on each landing and a teleport once.

## Feet on top of the block (standing or landing), the head hitting it from
## below, the body against one of its sides, a spin jump landing on it, or
## any of those (and overlapping passable blocks).
const EVENTS: Array[StringName] = [&"top", &"below", &"side", &"spin_top", &"touch"]
const ACTIONS: Array[StringName] = [
	&"teleport", &"bounce", &"push", &"hurt", &"kill", &"coins", &"item", &"turn_into",
]
const MAX_RULES := 8
const MAX_COINS := 99
## Upward speed of the three bounce strengths (subpixels/frame): a stomp
## bounce, a high jump, a very high jump.
const BOUNCE_SPEEDS: Array[int] = [48, 80, 112]
## Push speeds (subpixels/frame): walking, running, faster than running.
const PUSH_SPEEDS: Array[int] = [24, 48, 72]
## Feet points either side of the center (ROM $00:E830), as for landing.
const FEET_X := 3.0

var _level: AsciiLevel
## Drawn block id -> its rules.
var _rules: Dictionary = {}
## "event cell" keys touching last frame (edge trigger).
var _touching: Dictionary = {}


func _init(level: AsciiLevel) -> void:
	_level = level


# --- Data ---------------------------------------------------------------------

static func new_rule() -> Dictionary:
	return {"event": &"top", "action": &"bounce", "value": 2, "room": "", "cell": Vector2i.ZERO, "target": &""}


## A rule for the level file.
static func to_data(rule: Dictionary) -> Dictionary:
	return {
		"event": String(rule.event), "action": String(rule.action), "value": rule.value,
		"room": rule.room, "x": rule.cell.x, "y": rule.cell.y, "target": String(rule.target),
	}


## A rule from the level file, or {} when it is damaged.
static func from_data(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	var rule := new_rule()
	rule.event = StringName(str(data.get("event", "")))
	rule.action = StringName(str(data.get("action", "")))
	if not rule.event in EVENTS or not rule.action in ACTIONS:
		return {}
	var value: Variant = data.get("value", 1)
	var x: Variant = data.get("x", 0)
	var y: Variant = data.get("y", 0)
	if not (value is int or value is float) or not (x is int or x is float) or not (y is int or y is float):
		return {}
	rule.value = clampi(int(value), 1, MAX_COINS if rule.action == &"coins" else 3)
	rule.room = str(data.get("room", "")).left(LevelFormat.MAX_NAME)
	rule.cell = Vector2i(clampi(int(x), 0, LevelFormat.MAX_WIDTH), clampi(int(y), 0, LevelFormat.MAX_HEIGHT))
	rule.target = StringName(str(data.get("target", "")))
	if rule.action == &"item" and not rule.target in BlockIds.CONTENTS:
		return {}
	return rule


# --- Running ------------------------------------------------------------------

## Takes the rules of the level's drawn blocks (AsciiLevel.use_level_art).
func load(blocks: Dictionary) -> void:
	_rules.clear()
	_touching.clear()
	for id: StringName in blocks:
		var rules: Array = blocks[id].get("rules", [])
		if not rules.is_empty():
			_rules[id] = rules


func has_rules() -> bool:
	return not _rules.is_empty()


## Once a frame: fires the rules of the blocks the capybara started touching.
func check(c: Capybara) -> void:
	if _rules.is_empty():
		return
	var now := {}
	var size := c.body_size()
	var feet := c.global_position
	var body := Rect2(feet - Vector2(size.x / 2.0, size.y), size)
	# Like the original's block code, a point touching the block fires it,
	# solid or not: feet standing on a solid block, or inside a passable or
	# top-only one; the head hitting a top-only or passable block from below
	# (solid ones fire from AsciiLevel.hit_from_below).
	for dx: float in [-FEET_X, FEET_X]:
		var under := _level.cell_at(feet + Vector2(dx, 1.0))
		var inside := _level.cell_at(feet + Vector2(dx, -1.0))
		for cell: Vector2i in [under, inside]:
			var standing := cell == under and c.is_on_floor()
			if standing or (cell == inside and _passable_from(cell, true)):
				_note(now, cell, &"top")
				if c.is_spinning:
					_note(now, cell, &"spin_top")
	if c.y_speed < 0.0:
		var head := _level.cell_at(feet - Vector2(0, size.y - 1.0))
		if _passable_from(head, false):
			_note(now, head, &"below")
	for side: float in [-1.0, 1.0]:
		var point := Vector2(feet.x + side * (size.x / 2.0 + 1.0), feet.y - 6.0)
		_note(now, _level.cell_at(point), &"side")
	var first := _level.cell_at(body.grow(1.0).position)
	var last := _level.cell_at(body.grow(1.0).end - Vector2(0.01, 0.01))
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			_note(now, Vector2i(x, y), &"touch")
	var started: Array = now.keys().filter(func(key: String) -> bool: return not _touching.has(key))
	_touching = now
	for key: String in started:
		var parts := key.split(" ")
		fire(Vector2i(int(parts[1]), int(parts[2])), StringName(parts[0]), c)


## Runs the rules of the block at `cell` for `event` (the head hit comes from
## AsciiLevel.hit_from_below).
func fire(cell: Vector2i, event: StringName, c: Capybara) -> void:
	var id := _level.drawn_id(cell)
	for rule: Dictionary in _rules.get(id, []):
		if rule.event == event and is_instance_valid(c):
			_run(rule, cell, c)


## True when the capybara can be inside the block at `cell`: it has no
## collision, or (from below) it is solid from above only.
func _passable_from(cell: Vector2i, from_above: bool) -> bool:
	var tile := _level.tile_at(cell)
	return not AsciiLevel.has_collision(tile) or (not from_above and tile in AsciiLevel.ONE_WAY_TILES)


func _note(now: Dictionary, cell: Vector2i, event: StringName) -> void:
	if _rules.has(_level.drawn_id(cell)):
		now["%s %d %d" % [event, cell.x, cell.y]] = true


func _run(rule: Dictionary, cell: Vector2i, c: Capybara) -> void:
	var away := 1.0 if c.global_position.x >= (cell.x + 0.5) * AsciiLevel.TILE_SIZE else -1.0
	match rule.action:
		&"teleport":
			_level.teleport_requested.emit(rule.room, RoomData.feet_of(rule.cell))
		&"bounce":
			c.y_speed = -BOUNCE_SPEEDS[clampi(rule.value, 1, 3) - 1]
		&"push":
			c.x_raw = int(away * PUSH_SPEEDS[clampi(rule.value, 1, 3) - 1] * 256)
		&"hurt":
			c.touch_hazard()
		&"kill":
			c.died.emit()
		&"coins":
			for i in rule.value:
				c.add_coin()
		&"item":
			_level.give_item(cell, rule.target, c)
		&"turn_into":
			_level.refresh_cell(cell, rule.target)
