class_name BlockRules
extends RefCounted
## Behavior rules of drawn blocks, the custom blocks ROM hacks write in
## assembly, built here from fixed pieces with no code:
## "when <trigger> <timing>, if <conditions>, do <actions>". A drawn block
## (BlockArt) keeps a list of rules; it still behaves as its acts-like block.
##
## A rule: {trigger, timing, conditions: [{kind, value: int, not: bool}],
## actions: [{action, value: int, room: String, cell: Vector2i,
## target: StringName}]}. Which action fields matter depends on the action:
## teleport (room, cell), bounce and push (value = strength 1..3), coins
## (value = count), item (target = an item id), turn_into (target = a block
## id, "" = empty).
##
## Triggers come from the capybara's interaction points, like the hacks'
## block code (GPS MarioAbove, MarioBelow, MarioSide, MarioBody, MarioHead),
## so they fire for solid and passable blocks alike.

## Feet on top (standing on it, or inside a passable one), the head against
## it from below, a side point against it, the body center inside it, the
## head inside it, or any of those.
const TRIGGERS: Array[StringName] = [&"top", &"below", &"side", &"body", &"head", &"touch"]
## When the contact starts, every frame while touching, when it ends.
const TIMINGS: Array[StringName] = [&"start", &"every", &"end"]
const CONDITIONS: Array[StringName] = [
	&"form", &"spinning", &"riding", &"carrying", &"on_ground", &"invulnerable",
	&"moving_up", &"moving_down", &"facing", &"held", &"pressed",
	&"x_speed_above", &"y_speed_above", &"random",
]
## Value range of the conditions that take a value: form (Capybara.Power),
## facing (0 left, 1 right), held/pressed (BUTTONS), speeds in
## subpixels/frame (horizontal: either way; vertical: positive = falling),
## random chance in percent.
const CONDITION_RANGES := {
	&"form": Vector2i(0, 3), &"facing": Vector2i(0, 1), &"held": Vector2i(0, 6), &"pressed": Vector2i(0, 6),
	&"x_speed_above": Vector2i(0, 127), &"y_speed_above": Vector2i(-128, 127), &"random": Vector2i(1, 99),
}
const BUTTONS: Array[StringName] = [&"jump", &"spin", &"run", &"up", &"down", &"left", &"right"]
const ACTIONS: Array[StringName] = [
	&"teleport", &"bounce", &"push", &"hurt", &"kill", &"coins", &"item", &"turn_into",
]
const MAX_RULES := 16
const MAX_CONDITIONS := 8
const MAX_ACTIONS := 8
const MAX_COINS := 99
## Upward speed of the three bounce strengths (subpixels/frame): a stomp
## bounce, a high jump, a very high jump.
const BOUNCE_SPEEDS: Array[int] = [48, 80, 112]
## Push speeds (subpixels/frame): walking, running, faster than running.
const PUSH_SPEEDS: Array[int] = [24, 48, 72]
## Feet points either side of the center (ROM $00:E830), as for landing.
const FEET_X := 3.0
## Version 4 rules ("event" + one action) -> trigger.
const OLD_EVENTS := {&"top": &"top", &"below": &"below", &"side": &"side", &"spin_top": &"top", &"touch": &"touch"}

var _level: AsciiLevel
## Drawn block id -> its rules.
var _rules: Dictionary = {}
## "trigger x y" keys touching last frame.
var _touching: Dictionary = {}
## Button -> held last frame (for "pressed").
var _was_held: Dictionary = {}
var _held: Dictionary = {}
## Same random numbers on every play of the level.
var _random := RandomNumberGenerator.new()


func _init(level: AsciiLevel) -> void:
	_level = level


# --- Data ---------------------------------------------------------------------

static func new_rule() -> Dictionary:
	return {"trigger": &"top", "timing": &"start", "conditions": [], "actions": [new_action()]}


static func new_action(action := &"bounce") -> Dictionary:
	return {"action": action, "value": 2 if action in [&"bounce", &"push"] else 1, "room": "", "cell": Vector2i.ZERO, "target": &""}


static func new_condition(kind := &"spinning") -> Dictionary:
	var values: Vector2i = CONDITION_RANGES.get(kind, Vector2i.ZERO)
	return {"kind": kind, "value": 50 if kind == &"random" else values.x, "not": false}


## A rule for the level file.
static func to_data(rule: Dictionary) -> Dictionary:
	var conditions: Array = []
	for c: Dictionary in rule.conditions:
		conditions.append({"kind": String(c.kind), "value": c.value, "not": c.not})
	var actions: Array = []
	for a: Dictionary in rule.actions:
		actions.append({
			"action": String(a.action), "value": a.value, "room": a.room,
			"x": a.cell.x, "y": a.cell.y, "target": String(a.target),
		})
	return {"trigger": String(rule.trigger), "timing": String(rule.timing), "conditions": conditions, "actions": actions}


## A rule from the level file (older one-action rules are converted), or {}
## when it is damaged.
static func from_data(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	if data.has("event"):
		return _from_old(data)
	var rule := new_rule()
	rule.trigger = StringName(str(data.get("trigger", "")))
	rule.timing = StringName(str(data.get("timing", "")))
	var conditions: Variant = data.get("conditions", [])
	var actions: Variant = data.get("actions", [])
	if not rule.trigger in TRIGGERS or not rule.timing in TIMINGS or not conditions is Array or not actions is Array:
		return {}
	if (conditions as Array).size() > MAX_CONDITIONS or (actions as Array).size() > MAX_ACTIONS:
		return {}
	var read_conditions: Variant = _read_list(conditions, _condition_from_data)
	var read_actions: Variant = _read_list(actions, _action_from_data)
	if read_conditions == null or read_actions == null:
		return {}
	rule.conditions = read_conditions
	rule.actions = read_actions
	return rule


## Each entry read by `reader` (a dictionary, {} when damaged), or null when
## any is damaged.
static func _read_list(entries: Array, reader: Callable) -> Variant:
	var out: Array = []
	for entry: Variant in entries:
		var item: Dictionary = reader.call(entry)
		if item.is_empty():
			return null
		out.append(item)
	return out


## A version 4 rule: one event and one action.
static func _from_old(data: Dictionary) -> Dictionary:
	var event := StringName(str(data.get("event", "")))
	var action := _action_from_data(data)
	if not OLD_EVENTS.has(event) or action.is_empty():
		return {}
	var rule := new_rule()
	rule.trigger = OLD_EVENTS[event]
	rule.actions = [action]
	if event == &"spin_top":
		rule.conditions = [new_condition(&"spinning")]
	return rule


static func _condition_from_data(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	var kind := StringName(str(data.get("kind", "")))
	var value: Variant = data.get("value", 0)
	if not kind in CONDITIONS or not (value is int or value is float):
		return {}
	var values: Vector2i = CONDITION_RANGES.get(kind, Vector2i.ZERO)
	return {"kind": kind, "value": clampi(int(value), values.x, values.y), "not": data.get("not", false) == true}


static func _action_from_data(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	var action := new_action(StringName(str(data.get("action", ""))))
	if not action.action in ACTIONS:
		return {}
	var value: Variant = data.get("value", 1)
	var x: Variant = data.get("x", 0)
	var y: Variant = data.get("y", 0)
	if not (value is int or value is float) or not (x is int or x is float) or not (y is int or y is float):
		return {}
	action.value = clampi(int(value), 1, MAX_COINS if action.action == &"coins" else 3)
	action.room = str(data.get("room", "")).left(LevelFormat.MAX_NAME)
	action.cell = Vector2i(clampi(int(x), 0, LevelFormat.MAX_WIDTH), clampi(int(y), 0, LevelFormat.MAX_HEIGHT))
	action.target = StringName(str(data.get("target", "")))
	if action.action == &"item" and not action.target in BlockIds.CONTENTS:
		return {}
	return action


# --- Running ------------------------------------------------------------------

## Takes the rules of the level's drawn blocks (AsciiLevel.use_level_art).
func load(blocks: Dictionary) -> void:
	_rules.clear()
	_touching.clear()
	_was_held.clear()
	_held.clear()
	_random.seed = 0
	for id: StringName in blocks:
		var rules: Array = blocks[id].get("rules", [])
		if not rules.is_empty():
			_rules[id] = rules


func has_rules() -> bool:
	return not _rules.is_empty()


## Once a frame, before the capybara moves: runs the rules of the blocks its
## points touch, by timing (contact started, goes on, ended).
func check(c: Capybara, input: PlayerInput = null) -> void:
	if _rules.is_empty():
		return
	_read_buttons(input)
	var now := {}
	_touch_points(c, now)
	var ended: Array = _touching.keys().filter(func(key: String) -> bool: return not now.has(key))
	var before := _touching
	_touching = now
	for key: String in now:
		_fire_key(key, &"start" if not before.has(key) else &"", c)
	for key: String in ended:
		_fire_key(key, &"end", c)


## The head hit the solid block at `cell` from below while rising
## (AsciiLevel.hit_from_below): the contact starts now, in the middle of the
## move, as the original's block code runs on the hit.
func bump(cell: Vector2i, c: Capybara) -> void:
	var key := "below %d %d" % [cell.x, cell.y]
	if not _rules.has(_level.drawn_id(cell)) or _touching.has(key):
		return
	_touching[key] = true
	_fire_key(key, &"start", c)


## Runs the rules of `key` ("trigger x y") with timing `timing` and those that
## run every frame (`timing` "" = only those; "end" = only those ending).
func _fire_key(key: String, timing: StringName, c: Capybara) -> void:
	var parts := key.split(" ")
	var cell := Vector2i(int(parts[1]), int(parts[2]))
	var trigger := StringName(parts[0])
	var id := _level.drawn_id(cell)
	for rule: Dictionary in _rules.get(id, []).duplicate():
		if not is_instance_valid(c) or rule.trigger != trigger:
			continue
		var due: bool = rule.timing == timing or (rule.timing == &"every" and timing != &"end")
		if due and _passes(rule.conditions, c):
			for action: Dictionary in rule.actions:
				_run(action, cell, c)


## The cells each of the capybara's points touches, as "trigger x y" keys.
func _touch_points(c: Capybara, now: Dictionary) -> void:
	var size := c.body_size()
	var feet := c.global_position
	var body := Rect2(feet - Vector2(size.x / 2.0, size.y), size)
	# Feet standing on a block, or inside a passable one.
	for dx: float in [-FEET_X, FEET_X]:
		var under := _level.cell_at(feet + Vector2(dx, 1.0))
		var inside := _level.cell_at(feet + Vector2(dx, -1.0))
		if c.is_on_floor() and AsciiLevel.has_collision(_level.solid_tile(under)):
			_note(now, under, &"top")
		if _passable_from(inside, true):
			_note(now, inside, &"top")
	# The head against a solid block above, or rising into one it can pass
	# from below (solid blocks also start this from hit_from_below()).
	var above := _level.cell_at(feet - Vector2(0, size.y + 1.0))
	if not _passable_from(above, false):
		_note(now, above, &"below")
	var head := _level.cell_at(feet - Vector2(0, size.y - 1.0))
	if c.y_speed < 0.0 and _passable_from(head, false):
		_note(now, head, &"below")
	_note(now, head, &"head")
	_note(now, _level.cell_at(feet - Vector2(0, size.y / 2.0)), &"body")
	for side: float in [-1.0, 1.0]:
		var point := Vector2(feet.x + side * (size.x / 2.0 + 1.0), feet.y - 6.0)
		_note(now, _level.cell_at(point), &"side")
	var first := _level.cell_at(body.grow(1.0).position)
	var last := _level.cell_at(body.grow(1.0).end - Vector2(0.01, 0.01))
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			_note(now, Vector2i(x, y), &"touch")


## True when the capybara can be inside the block at `cell`: it has no
## collision for it, or (from below) it is solid from above only.
func _passable_from(cell: Vector2i, from_above: bool) -> bool:
	var tile := _level.solid_tile(cell)
	return not AsciiLevel.has_collision(tile) or (not from_above and tile in AsciiLevel.ONE_WAY_TILES)


func _note(now: Dictionary, cell: Vector2i, trigger: StringName) -> void:
	if _rules.has(_level.drawn_id(cell)):
		now["%s %d %d" % [trigger, cell.x, cell.y]] = true


func _read_buttons(input: PlayerInput) -> void:
	if input == null:
		return
	_was_held = _held
	_held = {
		&"jump": input.jump_held or input.jump_pressed, &"spin": input.spin_held or input.spin_pressed,
		&"run": input.run_held or input.run_pressed, &"up": input.up_held, &"down": input.down_held,
		&"left": input.direction < 0, &"right": input.direction > 0,
	}


func _passes(conditions: Array, c: Capybara) -> bool:
	for condition: Dictionary in conditions:
		if _holds(condition, c) == condition.not:
			return false
	return true


func _holds(condition: Dictionary, c: Capybara) -> bool:
	var value: int = condition.value
	var result := false
	match condition.kind:
		&"form":
			result = c.power == value
		&"spinning":
			result = c.is_spinning
		&"riding":
			result = c.mount != null
		&"carrying":
			result = c.carried != null
		&"on_ground":
			result = c.is_on_floor()
		&"invulnerable":
			result = c.is_invulnerable()
		&"moving_up":
			result = c.y_speed < 0.0
		&"moving_down":
			result = c.y_speed > 0.0
		&"facing":
			result = c.facing == (1 if value == 1 else -1)
		&"held":
			result = _held.get(BUTTONS[value], false)
		&"pressed":
			result = _held.get(BUTTONS[value], false) and not _was_held.get(BUTTONS[value], false)
		&"x_speed_above":
			result = absf(c.x_speed) > value
		&"y_speed_above":
			result = c.y_speed > value
		&"random":
			result = _random.randi_range(1, 100) <= value
	return result


func _run(action: Dictionary, cell: Vector2i, c: Capybara) -> void:
	var away := 1.0 if c.global_position.x >= (cell.x + 0.5) * AsciiLevel.TILE_SIZE else -1.0
	match action.action:
		&"teleport":
			_level.teleport_requested.emit(action.room, RoomData.feet_of(action.cell))
		&"bounce":
			c.y_speed = -BOUNCE_SPEEDS[clampi(action.value, 1, 3) - 1]
		&"push":
			c.x_raw = int(away * PUSH_SPEEDS[clampi(action.value, 1, 3) - 1] * 256)
		&"hurt":
			c.touch_hazard()
		&"kill":
			c.died.emit()
		&"coins":
			for i in action.value:
				c.add_coin()
		&"item":
			_level.give_item(cell, action.target, c)
		&"turn_into":
			_level.refresh_cell(cell, action.target)
