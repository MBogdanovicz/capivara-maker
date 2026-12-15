class_name BlockRules
extends RefCounted
## Behavior rules of drawn blocks, the custom blocks ROM hacks write in
## assembly, built here from fixed pieces with no code:
## "when <trigger> <timing>, if <conditions>, do <actions>". A drawn block
## (BlockArt) keeps a list of rules; it still behaves as its acts-like block.
##
## A rule: {trigger, timing, conditions: [{kind, value: int, not: bool}],
## actions: [{action, value: int, room: String, cell: Vector2i,
## target: StringName, offset: Vector2i, search: int, aim: int,
## text: String}]}. Which action fields matter depends on the action (value
## ranges in ACTION_RANGES): teleport (room, cell), item (target = an item
## id), turn_into (target = a block id, "" = empty), set_x/add_x (aim),
## message (text). World actions (WORLD_ACTIONS) work on the cell at
## `offset` from the block, or with `search` the first free cell from there
## going up, right, down or left. enter_pipe runs the actions after it once
## the capybara is in.
##
## Triggers come from the capybara's interaction points, like the hacks'
## block code (GPS MarioAbove, MarioBelow, MarioSide, MarioBody, MarioHead),
## so they fire for solid and passable blocks alike.

## Feet on top (standing on it, or inside a passable one), the head against
## it from below, a side point against it, the body center inside it, the
## head inside it, or any of those.
const CONTACT_TRIGGERS: Array[StringName] = [&"top", &"below", &"side", &"body", &"head", &"touch"]
## Sprite contacts (GPS SpriteV / SpriteH): a sprite on top, hitting it from
## below, against a side, its center inside. The touching sprite is the one
## the sprite conditions and actions work on.
const SPRITE_TRIGGERS: Array[StringName] = [&"sprite_top", &"sprite_below", &"sprite_side", &"sprite_body"]
## Triggers with no contact, run for every copy of the block in the room: a
## switch changed, a counter changed, a timer ran out (rule value = which
## one), the room was loaded, every N frames (value = N).
const GLOBAL_TRIGGERS: Array[StringName] = [&"switch_changed", &"counter_changed", &"timer_ended", &"room_loads", &"every_n"]
const TRIGGERS: Array[StringName] = [
	&"top", &"below", &"side", &"body", &"head", &"touch",
	&"sprite_top", &"sprite_below", &"sprite_side", &"sprite_body",
	&"switch_changed", &"counter_changed", &"timer_ended", &"room_loads", &"every_n",
]
## A drawn sprite's own triggers (its rules, SpriteArt "rules"): the
## capybara lands on it (the stomp test), touches it otherwise, touches it at
## all (timed like block contacts), and its own moments: it lands, runs
## into a wall, appears. The sprite is the one the sprite conditions and
## actions work on. Global triggers run for every copy of it in the room.
const SPRITE_OWN_TRIGGERS: Array[StringName] = [&"player_top", &"player_side", &"player_touch", &"lands", &"hits_wall", &"appears"]
const PLAYER_TRIGGERS: Array[StringName] = [&"player_top", &"player_side", &"player_touch"]
## The triggers the sprites editor offers.
const SPRITE_RULE_TRIGGERS: Array[StringName] = [
	&"player_top", &"player_side", &"player_touch", &"lands", &"hits_wall", &"appears",
	&"switch_changed", &"counter_changed", &"timer_ended", &"every_n",
]
## A drawn character's or form's own triggers (their rules run on the
## capybara, the form's only while it has the form): a button pressed or let
## go (value = BUTTONS index), it jumps, lands, gets hurt, stomps an enemy.
const CHARACTER_TRIGGERS: Array[StringName] = [&"button_pressed", &"button_released", &"jumps", &"lands", &"hurt", &"stomps"]
## The triggers the characters and forms editors offer.
const CHARACTER_RULE_TRIGGERS: Array[StringName] = [
	&"button_pressed", &"button_released", &"jumps", &"lands", &"hurt", &"stomps",
	&"switch_changed", &"counter_changed", &"timer_ended", &"room_loads", &"every_n",
]
## Actions a character's rules cannot use (no block, no sprite of its own).
const NOT_CHARACTER_ACTIONS: Array[StringName] = [
	&"enter_pipe", &"spring", &"sprite_kill", &"sprite_stun", &"sprite_bounce", &"sprite_turn", &"sprite_coin",
	&"sprite_face", &"sprite_walk_speed",
]
## Actions that need a block (a sprite's rules cannot use them).
const BLOCK_ONLY_ACTIONS: Array[StringName] = [&"enter_pipe", &"spring"]
const TRIGGER_RANGES := {
	&"switch_changed": Vector2i(0, LevelState.MAX_SWITCHES - 1), &"counter_changed": Vector2i(0, LevelState.MAX_COUNTERS - 1),
	&"timer_ended": Vector2i(0, LevelState.MAX_TIMERS - 1), &"every_n": Vector2i(1, 600),
	&"button_pressed": Vector2i(0, 6), &"button_released": Vector2i(0, 6),
}
## When the contact starts, every frame while touching, when it ends.
const TIMINGS: Array[StringName] = [&"start", &"every", &"end"]
const CONDITIONS: Array[StringName] = [
	&"form", &"spinning", &"riding", &"carrying", &"on_ground", &"invulnerable", &"ducking", &"held_toward",
	&"moving_up", &"moving_down", &"facing", &"held", &"pressed",
	&"x_speed_above", &"y_speed_above", &"random", &"switch_on", &"counter_is", &"timer_running",
	&"sprite_is", &"sprite_kicked", &"sprite_carried", &"sprite_stunned", &"sprite_on_ground",
	&"capybara_near", &"on_screen",
]
## Sprite types sprite_is can name (its value is an index here).
const SPRITE_TYPES: Array[StringName] = [
	&"base:pill_bug", &"base:jabuti", &"base:jabuti_winged", &"base:quero_quero", &"base:bromeliad",
	&"base:fire_lily", &"base:macaco", &"base:gold_key", &"base:springboard",
]
## What `carrying` can ask for (its value is an index here): anything, or
## a kind of carried sprite (a shell is its jabuti, winged or not).
const CARRY_TYPES: Array[StringName] = [&"", &"base:pill_bug", &"base:jabuti", &"base:gold_key", &"base:springboard"]
## Value range of the conditions that take a value: form (Capybara.Power),
## facing (0 left, 1 right), held/pressed (BUTTONS), speeds in
## subpixels/frame (horizontal: either way; vertical: positive = falling),
## random chance in percent.
const CONDITION_RANGES := {
	&"form": Vector2i(0, 3), &"facing": Vector2i(0, 1), &"held": Vector2i(0, 6), &"pressed": Vector2i(0, 6),
	&"x_speed_above": Vector2i(0, 127), &"y_speed_above": Vector2i(-128, 127), &"random": Vector2i(1, 99),
	&"switch_on": Vector2i(0, LevelState.MAX_SWITCHES - 1), &"counter_is": Vector2i(0, LevelState.MAX_COUNTERS - 1),
	&"timer_running": Vector2i(0, LevelState.MAX_TIMERS - 1), &"sprite_is": Vector2i(0, 7),
	&"carrying": Vector2i(0, 3), &"capybara_near": Vector2i(0, 255),
}
## counter_is compares (`op`) the counter with `amount`: equal, less, more.
const COMPARES: Array[StringName] = [&"equal", &"less", &"more"]
const BUTTONS: Array[StringName] = [&"jump", &"spin", &"run", &"up", &"down", &"left", &"right"]
const ACTIONS: Array[StringName] = [
	&"teleport", &"bounce", &"push", &"jump", &"set_x", &"add_x", &"set_y", &"add_y", &"move_x", &"no_gravity", &"stop",
	&"spin", &"lock_toward", &"spring",
	&"hurt", &"kill", &"set_form", &"invulnerable", &"coins", &"lives", &"enter_pipe",
	&"item", &"turn_into", &"bump", &"shatter", &"message", &"shake", &"end_level",
	&"switch", &"counter_set", &"counter_add", &"timer_start", &"timer_stop",
	&"sprite_kill", &"sprite_stun", &"sprite_bounce", &"sprite_turn", &"sprite_coin", &"sprite_face", &"sprite_walk_speed",
	&"spawn_sprite",
]
## Actions on a cell (offset / search).
const WORLD_ACTIONS: Array[StringName] = [&"item", &"turn_into", &"bump", &"shatter", &"spawn_sprite"]
## Sprites rules may have made that are in the room at once (the original
## has 12 sprite slots in all); more spawns wait for some to go.
const MAX_SPAWNED := 16
## Value range of the actions that take a value: bounce/push strength,
## speeds in subpixels/frame (x: positive = right or as `aim` says; y:
## positive = down), form (Capybara.Power), frames, counts, pipe direction
## (PipeTravel LEFT/RIGHT/UP/DOWN), exit (0 normal, 1 secret).
const ACTION_RANGES := {
	&"bounce": Vector2i(1, 3), &"push": Vector2i(1, 3), &"set_x": Vector2i(-127, 127), &"add_x": Vector2i(-127, 127),
	&"set_y": Vector2i(-127, 127), &"add_y": Vector2i(-127, 127), &"move_x": Vector2i(-64, 64),
	&"lock_toward": Vector2i(1, 127), &"spring": Vector2i(1, 127), &"set_form": Vector2i(0, 3),
	&"invulnerable": Vector2i(1, 255), &"coins": Vector2i(1, 99), &"lives": Vector2i(-9, 9),
	&"enter_pipe": Vector2i(0, 3), &"shake": Vector2i(1, 60), &"end_level": Vector2i(0, 3),
	&"switch": Vector2i(0, LevelState.MAX_SWITCHES - 1), &"counter_set": Vector2i(0, LevelState.MAX_COUNTERS - 1),
	&"counter_add": Vector2i(0, LevelState.MAX_COUNTERS - 1), &"timer_start": Vector2i(0, LevelState.MAX_TIMERS - 1),
	&"timer_stop": Vector2i(0, LevelState.MAX_TIMERS - 1), &"sprite_bounce": Vector2i(1, 127),
	&"sprite_walk_speed": Vector2i(0, 64), &"spawn_sprite": Vector2i(-127, 127),
}
## How end_level ends the level (`mode`): everything stops (the keyhole), or
## the buttons stop and the rest keeps moving (the switch palace switch,
## $00:C915: so a jump the frame after pressing it, a "yump", still works).
const END_MODES: Array[StringName] = [&"freeze", &"keep_moving"]
const END_KEEP_MOVING := 1
## What a switch action does (`mode`): on, off, the other way.
const SWITCH_MODES: Array[StringName] = [&"on", &"off", &"toggle"]
## Events (switch/counter changes, timers) handled in one frame; the rest
## wait for the next one, so blocks that set each other off cannot hang.
const MAX_EVENTS := 64
## Sign of set_x/add_x: as written, away from the block, the way the
## capybara faces.
const AIMS: Array[StringName] = [&"fixed", &"away", &"facing"]
## Where a world action looks for a free cell: just the offset, or from it
## going up, right, down or left.
const SEARCHES: Array[StringName] = [&"none", &"up", &"right", &"down", &"left"]
const SEARCH_STEPS: Array[Vector2i] = [Vector2i.ZERO, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const MAX_OFFSET := 16
## Cells a search looks through.
const MAX_SEARCH := 32
const MAX_MESSAGE := 200
const NO_CELL := Vector2i(-9999, -9999)
const MAX_RULES := 16
const MAX_CONDITIONS := 8
const MAX_ACTIONS := 8
## Upward speed of the three bounce strengths (subpixels/frame): a stomp
## bounce, a high jump, a very high jump.
const BOUNCE_SPEEDS: Array[int] = [48, 80, 112]
## Push speeds (subpixels/frame): walking, running, faster than running.
const PUSH_SPEEDS: Array[int] = [24, 48, 72]
## Feet points either side of the center (ROM $00:E830), as for landing.
const FEET_X := 3.0
## Version 4 rules ("event" + one action) -> trigger.
const OLD_EVENTS := {&"top": &"top", &"below": &"below", &"side": &"side", &"spin_top": &"top", &"touch": &"touch"}

## The level's switches, counters and timers.
var state := LevelState.new()
## The part of the level on screen (set by the game room each frame; empty:
## everything counts as on screen).
var view := Rect2()
## Makes the sprites spawn_sprite asks for (set by the game room).
var factory: SpriteFactory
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
## Global trigger -> ids of the blocks with rules for it.
var _global: Dictionary = {}
## [trigger, value] events waiting to run.
var _events: Array = []
var _frame := 0
## "trigger x y sprite-id" keys of sprites touching last frame.
var _sprites_touching: Dictionary = {}
## The sprite whose contact runs the rules now (sprite triggers), or null.
var _sprite: PillBug = null
## Every-frame capybara rules that ran this frame ("id index").
var _ran_every: Dictionary = {}
## The direction held this frame, and the cell whose rules run now.
var _input_dir := 0
var _cell := Vector2i.ZERO
## lock_toward: frames left times the locked direction (like the wall-jump
## block's signed timer: the capybara cannot hold toward the wall it left).
var _lock := 0
## A head hit from below is running its rules (bump()).
var _bumping := false
## Drawn sprites (instance id) -> [on the floor, on a wall] last frame.
var _drawn_seen: Dictionary = {}
## "instance trigger" keys of the capybara's contacts with drawn sprites.
var _drawn_touching: Dictionary = {}
## The played drawn character ("" = the capybara) and the capybara whose
## jumps, landings, hurts and stomps run character rules.
var _character: StringName = &""
var _watched: Capybara = null


func _init(level: AsciiLevel) -> void:
	_level = level


# --- Data ---------------------------------------------------------------------

static func new_rule() -> Dictionary:
	return {"trigger": &"top", "timing": &"start", "value": 0, "conditions": [], "actions": [new_action()]}


static func new_action(action := &"bounce") -> Dictionary:
	var values: Vector2i = ACTION_RANGES.get(action, Vector2i.ONE)
	var value := 2 if action in [&"bounce", &"push"] else clampi(1, values.x, values.y)
	match action:
		&"set_x", &"add_x", &"set_y", &"add_y":
			value = 32
		&"invulnerable":
			value = 120
		&"enter_pipe":
			value = PipeTravel.DOWN
		&"move_x":
			value = 16
		&"lock_toward":
			value = 24
		&"spring":
			value = 96
		&"shake":
			value = 16
		&"sprite_bounce":
			value = 48
		&"sprite_walk_speed":
			value = 8
		&"end_level", &"spawn_sprite", &"switch", &"counter_set", &"counter_add", &"timer_start", &"timer_stop":
			value = 0
	return {
		"action": action, "value": value, "room": "", "cell": Vector2i.ZERO,
		"target": &"base:pill_bug" if action == &"spawn_sprite" else &"",
		"offset": Vector2i.ZERO, "search": 0, "aim": 0, "text": "", "mode": 0,
		"amount": 60 if action == &"timer_start" else (0 if action == &"spawn_sprite" else 1), "limit": 0,
	}


static func new_condition(kind := &"spinning") -> Dictionary:
	var values: Vector2i = CONDITION_RANGES.get(kind, Vector2i.ZERO)
	var value: int = 50 if kind == &"random" else (16 if kind == &"capybara_near" else values.x)
	return {"kind": kind, "value": value, "not": false, "op": 0, "amount": 0}


## A rule for the level file.
static func to_data(rule: Dictionary) -> Dictionary:
	var conditions: Array = []
	for c: Dictionary in rule.conditions:
		conditions.append({"kind": String(c.kind), "value": c.value, "not": c.not, "op": c.op, "amount": c.amount})
	var actions: Array = []
	for a: Dictionary in rule.actions:
		actions.append({
			"action": String(a.action), "value": a.value, "room": a.room, "x": a.cell.x, "y": a.cell.y,
			"target": String(a.target), "dx": a.offset.x, "dy": a.offset.y, "search": a.search, "aim": a.aim, "text": a.text,
			"mode": a.mode, "amount": a.amount, "limit": a.limit,
		})
	return {
		"trigger": String(rule.trigger), "timing": String(rule.timing), "value": rule.value,
		"conditions": conditions, "actions": actions,
	}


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
	var known: bool = rule.trigger in TRIGGERS or rule.trigger in SPRITE_OWN_TRIGGERS or rule.trigger in CHARACTER_TRIGGERS
	if not known or not rule.timing in TIMINGS or not conditions is Array or not actions is Array:
		return {}
	if (conditions as Array).size() > MAX_CONDITIONS or (actions as Array).size() > MAX_ACTIONS:
		return {}
	var read_conditions: Variant = _read_list(conditions, _condition_from_data)
	var read_actions: Variant = _read_list(actions, _action_from_data)
	if read_conditions == null or read_actions == null:
		return {}
	rule.conditions = read_conditions
	rule.actions = read_actions
	var values: Vector2i = TRIGGER_RANGES.get(rule.trigger, Vector2i.ZERO)
	rule.value = clampi(_number(data.get("value", 0)), values.x, values.y)
	return rule


## A drawn block's or sprite's rules from the level file, or null when they
## are damaged.
static func read_rules(data: Variant) -> Variant:
	if not data is Array or (data as Array).size() > MAX_RULES:
		return null
	var rules: Array = []
	for entry: Variant in data:
		var rule := from_data(entry)
		if rule.is_empty():
			return null
		rules.append(rule)
	return rules


## A whole number from a level file (0 when it is not a number).
static func _number(value: Variant) -> int:
	return int(value) if value is int or value is float else 0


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
	return {
		"kind": kind, "value": clampi(int(value), values.x, values.y), "not": data.get("not", false) == true,
		"op": clampi(_number(data.get("op", 0)), 0, COMPARES.size() - 1),
		"amount": clampi(_number(data.get("amount", 0)), -LevelState.COUNTER_LIMIT, LevelState.COUNTER_LIMIT),
	}


static func _action_from_data(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	var action := new_action(StringName(str(data.get("action", ""))))
	var numbers := {}
	for key: String in ["value", "x", "y", "dx", "dy", "search", "aim", "limit"]:
		var number: Variant = data.get(key, action.value if key == "value" else 0)
		if not (number is int or number is float):
			return {}
		numbers[key] = int(number)
	if not action.action in ACTIONS:
		return {}
	var values: Vector2i = ACTION_RANGES.get(action.action, Vector2i.ONE)
	action.value = clampi(numbers.value, values.x, values.y)
	action.room = str(data.get("room", "")).left(LevelFormat.MAX_NAME)
	action.cell = Vector2i(clampi(numbers.x, 0, LevelFormat.MAX_WIDTH), clampi(numbers.y, 0, LevelFormat.MAX_HEIGHT))
	action.target = StringName(str(data.get("target", "")))
	action.offset = Vector2i(clampi(numbers.dx, -MAX_OFFSET, MAX_OFFSET), clampi(numbers.dy, -MAX_OFFSET, MAX_OFFSET))
	action.search = clampi(numbers.search, 0, SEARCHES.size() - 1)
	action.aim = clampi(numbers.aim, 0, AIMS.size() - 1)
	action.limit = clampi(numbers.limit, 0, 128)
	action.text = str(data.get("text", "")).left(MAX_MESSAGE)
	action.mode = clampi(_number(data.get("mode", 0)), 0, SWITCH_MODES.size() - 1)
	var most := LevelState.MAX_TIMER_FRAMES if action.action == &"timer_start" else LevelState.COUNTER_LIMIT
	action.amount = clampi(_number(data.get("amount", action.amount)), -most, most)
	if action.action == &"item" and not action.target in BlockIds.CONTENTS:
		return {}
	if action.action == &"spawn_sprite":
		if not (action.target in SPRITE_TYPES or SpriteArt.is_custom(action.target)):
			return {}
		action.amount = clampi(action.amount, -127, 127)
	return action


# --- Running ------------------------------------------------------------------

## Takes the rules of the level's drawn blocks (AsciiLevel.use_level_art).
func load(blocks: Dictionary) -> void:
	_rules.clear()
	_touching.clear()
	_was_held.clear()
	_held.clear()
	_random.seed = 0
	_global.clear()
	_events.clear()
	_sprites_touching.clear()
	for id: StringName in blocks:
		var rules: Array = blocks[id].get("rules", [])
		if not rules.is_empty():
			_rules[id] = rules
		for rule: Dictionary in rules:
			if rule.trigger in GLOBAL_TRIGGERS and not id in _global.get_or_add(rule.trigger, []):
				_global[rule.trigger].append(id)


## Takes the rules of the level's drawn sprites (SpriteArt), after load().
func load_sprites(sprites: Dictionary) -> void:
	_drawn_seen.clear()
	_drawn_touching.clear()
	for id: StringName in sprites:
		var rules: Array = sprites[id].get("rules", [])
		if rules.is_empty():
			continue
		_rules[id] = rules
		for rule: Dictionary in rules:
			if rule.trigger in GLOBAL_TRIGGERS and not id in _global.get_or_add(rule.trigger, []):
				_global[rule.trigger].append(id)


## Takes the rules of the played character (`id`, "" = none) and of the
## level's forms (FormArt), after load_sprites().
func load_character(id: StringName, character: Dictionary, forms: Dictionary) -> void:
	_character = id
	var owners := {id: character} if id != &"" else {}
	owners.merge(forms)
	for owner: StringName in owners:
		var rules: Array = owners[owner].get("rules", [])
		if rules.is_empty():
			continue
		_rules[owner] = rules
		for rule: Dictionary in rules:
			if rule.trigger in GLOBAL_TRIGGERS and not owner in _global.get_or_add(rule.trigger, []):
				_global[rule.trigger].append(owner)
	var c := _level.get_tree().get_first_node_in_group(&"player") as Capybara if _level.is_inside_tree() else null
	if c != null:
		_watch(c)


## The character and form whose rules run now.
func _character_owners(c: Capybara) -> Array[StringName]:
	var out: Array[StringName] = []
	for owner in [_character, c.forms.current]:
		if owner != &"" and _rules.has(owner):
			out.append(owner)
	return out


## Runs the character's and current form's rules for `trigger` (`value`:
## the button of a button trigger).
func fire_character(trigger: StringName, value: int, c: Capybara) -> void:
	if not is_instance_valid(c):
		return
	for owner in _character_owners(c):
		for rule: Dictionary in (_rules[owner] as Array).duplicate():
			if rule.trigger == trigger and (not trigger in [&"button_pressed", &"button_released"] or rule.value == value):
				_run_character(rule, c)
	_run_events()


func _run_character(rule: Dictionary, c: Capybara) -> void:
	_cell = _level.cell_at(c.global_position - Vector2(0.0, 1.0))
	if _passes(rule.conditions, c):
		_run_all(rule.actions.filter(func(a: Dictionary) -> bool: return not a.action in NOT_CHARACTER_ACTIONS), _cell, c)


## Character triggers that come from the capybara's own moments.
func _watch(c: Capybara) -> void:
	if _watched == c:
		return
	_watched = c
	c.jumped.connect(func() -> void: fire_character(&"jumps", 0, c))
	c.landed.connect(func() -> void: fire_character(&"lands", 0, c))
	c.hurt.connect(func() -> void: fire_character(&"hurt", 0, c))
	c.stomped.connect(func() -> void: fire_character(&"stomps", 0, c))


## Back to the level's start state (a new try: start or after dying).
func reset_state(defs: Dictionary, flags := {}) -> void:
	state.reset(defs, flags)
	_events.clear()
	_frame = 0


## The room was built: runs the "room loads" rules.
func room_loaded() -> void:
	_events.append([&"room_loads", 0])
	_run_events()


## Once a frame (AsciiLevel, not while the world is frozen): timers count
## down, "every N frames" rules run, then the events of the frame.
func tick() -> void:
	_frame += 1
	_check_sprites()
	_check_drawn()
	for index in state.tick():
		_events.append([&"timer_ended", index])
	for id: StringName in _global.get(&"every_n", []):
		for rule: Dictionary in _rules[id]:
			if rule.trigger == &"every_n" and _frame % maxi(1, rule.value) == 0:
				_run_on_cells(id, rule)
	_run_events()


func _run_events() -> void:
	var budget := MAX_EVENTS
	while not _events.is_empty() and budget > 0:
		budget -= 1
		var event: Array = _events.pop_front()
		for id: StringName in _global.get(event[0], []):
			for rule: Dictionary in _rules[id]:
				if rule.trigger == event[0] and (event[0] == &"room_loads" or rule.value == event[1]):
					_run_on_cells(id, rule)


# --- Drawn sprites' own rules --------------------------------------------------

## Once a frame: a drawn sprite's own moments (appears, lands, hits a wall).
func _check_drawn() -> void:
	if not _level.is_inside_tree():
		return
	var c := _level.get_tree().get_first_node_in_group(&"player") as Capybara
	if c == null:
		return
	var seen := {}
	for bug in _drawn_sprites(&""):
		var key := bug.get_instance_id()
		var now := [bug.is_on_floor(), bug.is_on_wall()]
		seen[key] = now
		var was: Array = _drawn_seen.get(key, [])
		if was.is_empty():
			_fire_drawn(bug, &"appears", &"", c)
			continue
		if now[0] and not was[0]:
			_fire_drawn(bug, &"lands", &"", c)
		if now[1] and not was[1] and is_instance_valid(bug):
			_fire_drawn(bug, &"hits_wall", &"", c)
	_drawn_seen = seen


## The capybara's contacts with drawn sprites, in its turn before the usual
## contact (EnemyContact), by timing like block contacts: top when the stomp
## test passes, side otherwise, touch either way.
func check_drawn_contacts(c: Capybara) -> void:
	if _rules.is_empty():
		return
	var me := c.get_contact_rect()
	var now := {}
	var bugs := {}
	for bug in _drawn_sprites(&""):
		if bug == c.carried or bug == c.carried_too or not bug.can_touch_player():
			continue
		var rect := bug.get_contact_rect()
		if not me.intersects(rect, true):
			continue
		var key := bug.get_instance_id()
		bugs[key] = bug
		now["%d player_touch" % key] = true
		now["%d %s" % [key, "player_top" if EnemyContact.is_stomping(c, bug, rect) else "player_side"]] = true
	var before := _drawn_touching
	_drawn_touching = now
	for key: String in now:
		var parts := key.split(" ")
		var bug: PillBug = bugs[int(parts[0])]
		if is_instance_valid(bug) and bug.mode != PillBug.Mode.DEAD:
			_fire_drawn(bug, StringName(parts[1]), &"start" if not before.has(key) else &"", c)
	for key: String in before:
		var parts := key.split(" ")
		if not now.has(key) and not now.has(parts[0] + " player_touch"):
			var bug := instance_from_id(int(parts[0])) as PillBug
			if bug != null and is_instance_valid(bug):
				_fire_drawn(bug, StringName(parts[1]), &"end", c)
	_run_events()


## The drawn sprites in the room with rules (only those of `id` unless "").
func _drawn_sprites(id: StringName) -> Array[PillBug]:
	var out: Array[PillBug] = []
	for node in _level.get_tree().get_nodes_in_group(&"enemies"):
		var bug := node as PillBug
		if bug == null or bug.mode == PillBug.Mode.DEAD or bug.is_queued_for_deletion():
			continue
		var drawn: StringName = bug.get_meta(&"drawn_sprite", &"")
		if _rules.has(drawn) and (id == &"" or drawn == id):
			out.append(bug)
	return out


## Runs the rules of `bug`'s drawn sprite for `trigger` (timed for capybara
## contacts, as _fire_key does).
func _fire_drawn(bug: PillBug, trigger: StringName, timing: StringName, c: Capybara) -> void:
	for rule: Dictionary in (_rules.get(bug.get_meta(&"drawn_sprite", &""), []) as Array).duplicate():
		if rule.trigger != trigger or not is_instance_valid(bug):
			continue
		var due: bool = trigger not in PLAYER_TRIGGERS or rule.timing == timing or (rule.timing == &"every" and timing != &"end")
		if due:
			_run_drawn(bug, rule, c)


func _run_drawn(bug: PillBug, rule: Dictionary, c: Capybara) -> void:
	_sprite = bug
	_cell = _level.cell_at(bug.global_position - Vector2(0.0, 1.0))
	if _passes(rule.conditions, c):
		_run_all(rule.actions.filter(func(a: Dictionary) -> bool: return not a.action in BLOCK_ONLY_ACTIONS), _cell, c)
	_sprite = null


# --- Sprites --------------------------------------------------------------------

## Once a frame: runs the sprite-contact rules of the blocks the sprites'
## points touch, by timing, like check() does for the capybara.
func _check_sprites() -> void:
	if _rules.is_empty() or not _level.is_inside_tree():
		return
	var c := _level.get_tree().get_first_node_in_group(&"player") as Capybara
	if c == null:
		return
	var now := {}
	var sprites := {}
	for node in _level.get_tree().get_nodes_in_group(&"enemies"):
		var bug := node as PillBug
		if bug != null and bug.mode != PillBug.Mode.DEAD:
			sprites[bug.get_instance_id()] = bug
			_sprite_points(bug, now)
	var before := _sprites_touching
	_sprites_touching = now
	for key: String in now:
		_fire_sprite_key(key, &"start" if not before.has(key) else &"", sprites, c)
	for key: String in before:
		if not now.has(key):
			_fire_sprite_key(key, &"end", sprites, c)
	_sprite = null


func _sprite_points(bug: PillBug, now: Dictionary) -> void:
	var rect := bug.get_rect()
	var feet := bug.global_position
	var id := bug.get_instance_id()
	for dx: float in [-rect.size.x / 2.0 + 1.0, rect.size.x / 2.0 - 1.0]:
		var under := _level.cell_at(feet + Vector2(dx, 1.0))
		if bug.is_on_floor() and AsciiLevel.has_collision(_level.solid_tile(under, false)):
			_note_sprite(now, under, &"sprite_top", id)
		var inside := _level.cell_at(feet + Vector2(dx, -1.0))
		if not AsciiLevel.has_collision(_level.solid_tile(inside, false)):
			_note_sprite(now, inside, &"sprite_top", id)
	if bug.y_speed < 0.0:
		_note_sprite(now, _level.cell_at(Vector2(feet.x, rect.position.y - 1.0)), &"sprite_below", id)
	for side: float in [-1.0, 1.0]:
		_note_sprite(now, _level.cell_at(Vector2(feet.x + side * (rect.size.x / 2.0 + 1.0), feet.y - 4.0)), &"sprite_side", id)
	_note_sprite(now, _level.cell_at(rect.get_center()), &"sprite_body", id)


func _note_sprite(now: Dictionary, cell: Vector2i, trigger: StringName, id: int) -> void:
	if _rules.has(_level.drawn_id(cell)):
		now["%s %d %d %d" % [trigger, cell.x, cell.y, id]] = true


func _fire_sprite_key(key: String, timing: StringName, sprites: Dictionary, c: Capybara) -> void:
	var parts := key.split(" ")
	var bug: PillBug = sprites.get(int(parts[3]))
	if bug == null or not is_instance_valid(bug):
		return
	_sprite = bug
	_fire_key("%s %s %s" % [parts[0], parts[1], parts[2]], timing, c)
	_sprite = null


## Actions on the touching sprite (nothing when a capybara contact runs).
func _run_on_sprite(action: Dictionary) -> void:
	if _sprite == null or not is_instance_valid(_sprite) or _sprite.mode == PillBug.Mode.DEAD:
		return
	var away := -1 if _sprite.direction < 0 else 1
	match action.action:
		&"sprite_kill":
			_sprite.knock_out(away)
		&"sprite_stun":
			_sprite.bump_from_below(_sprite.global_position.x - away)
		&"sprite_bounce":
			_sprite.y_speed = -action.value
		&"sprite_turn":
			_sprite.direction = -_sprite.direction
			_sprite.x_speed = -_sprite.x_speed
		&"sprite_coin":
			_sprite.turn_into_coin(away)
		&"sprite_face":
			var c := _level.get_tree().get_first_node_in_group(&"player") as Node2D
			if c != null:
				_sprite.face_toward(c.global_position.x)
				if signf(_sprite.x_speed) == -_sprite.direction:
					_sprite.x_speed = -_sprite.x_speed
		&"sprite_walk_speed":
			_sprite.walk_speed = action.value
			if _sprite.is_on_floor() and _sprite.mode == PillBug.Mode.WALK:
				_sprite.x_speed = _sprite.walk_speed * _sprite.direction


## Runs `rule` (a global trigger's) for every copy of block (or drawn
## sprite) `id` in the room.
func _run_on_cells(id: StringName, rule: Dictionary) -> void:
	var c := _level.get_tree().get_first_node_in_group(&"player") as Capybara if _level.is_inside_tree() else null
	if c == null:
		return
	if String(id).begins_with(SpriteArt.PREFIX):
		for bug in _drawn_sprites(id):
			_run_drawn(bug, rule, c)
		return
	if CharacterArt.is_custom(id) or FormArt.is_custom(id):
		if id in _character_owners(c):
			_run_character(rule, c)
		return
	for cell in _level.cells_with(id):
		_cell = cell
		if _level.drawn_id(cell) == id and _passes(rule.conditions, c):
			_run_all(rule.actions, cell, c)


## The capybara's input this frame with the locked direction let go (a
## lock_toward action), facing away meanwhile. Ends on the ground. The
## wall-jump block this follows does it before the player code runs.
func _filter_input(c: Capybara, input: PlayerInput) -> PlayerInput:
	if _lock == 0 or c.is_on_floor():
		_lock = 0
		return input
	var copy := PlayerInput.new()
	for property in input.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			copy.set(property.name, input.get(property.name))
	if copy.direction == signi(_lock):
		copy.direction = 0
	c.facing = -signi(_lock)
	if not WorldClock.is_frozen():
		_lock -= signi(_lock)
	return copy


## The kind of a carried sprite as CARRY_TYPES names it.
static func carried_type(thing: PillBug) -> StringName:
	if thing is Springboard:
		return &"base:springboard"
	if thing is GoldKey:
		return &"base:gold_key"
	if thing is Jabuti:
		return &"base:jabuti"
	return thing.get_meta(&"sprite_type", &"base:pill_bug")


## Whether a button (BUTTONS) was held in the capybara's input this frame.
func is_held(button: StringName) -> bool:
	return _held.get(button, false)


func has_rules() -> bool:
	return not _rules.is_empty()


## Once a frame, before the capybara moves: runs the rules of the blocks its
## points touch, by timing (contact started, goes on, ended).
func check(c: Capybara, input: PlayerInput = null) -> void:
	if _rules.is_empty():
		return
	_read_buttons(input)
	_watch(c)
	if not _character_owners(c).is_empty():
		for i in BUTTONS.size():
			var held: bool = _held.get(BUTTONS[i], false)
			if held != _was_held.get(BUTTONS[i], false):
				fire_character(&"button_pressed" if held else &"button_released", i, c)
	var now := {}
	_touch_points(c, now)
	var ended: Array = _touching.keys().filter(func(key: String) -> bool: return not now.has(key))
	var before := _touching
	_touching = now
	_ran_every.clear()
	for key: String in now:
		_fire_key(key, &"start" if not before.has(key) else &"", c)
	for key: String in ended:
		_fire_key(key, &"end", c)
	_run_events()


## The head hit the solid block at `cell` from below while rising
## (AsciiLevel.hit_from_below): the contact starts now, in the middle of the
## move, as the original's block code runs on the hit.
func bump(cell: Vector2i, c: Capybara) -> void:
	var key := "below %d %d" % [cell.x, cell.y]
	if not _rules.has(_level.drawn_id(cell)):
		return
	var started := not _touching.has(key)
	_touching[key] = true
	# Like the original's block code, this runs after the ceiling stopped the
	# capybara (Y speed 0), so every-frame rules run again: one that keeps it
	# rising (a sticky ceiling) keeps it rising, and it counts as moving up.
	_bumping = true
	_ran_every.clear()
	_fire_key(key, &"start" if started else &"", c)
	_bumping = false
	_run_events()


## Runs the rules of `key` ("trigger x y") with timing `timing` and those that
## run every frame (`timing` "" = only those; "end" = only those ending).
func _fire_key(key: String, timing: StringName, c: Capybara) -> void:
	var parts := key.split(" ")
	var cell := Vector2i(int(parts[1]), int(parts[2]))
	var trigger := StringName(parts[0])
	var id := _level.drawn_id(cell)
	_cell = cell
	for rule: Dictionary in _rules.get(id, []).duplicate():
		if not is_instance_valid(c) or rule.trigger != trigger:
			continue
		var due: bool = rule.timing == timing or (rule.timing == &"every" and timing != &"end")
		if due and rule.timing == &"every" and trigger in CONTACT_TRIGGERS:
			# A capybara touching two copies at once (both feet) runs an
			# every-frame rule once: a conveyor does not double its push.
			var once := "%s %d" % [id, (_rules[id] as Array).find(rule)]
			due = not _ran_every.has(once)
			_ran_every[once] = true
		if due and _passes(rule.conditions, c):
			_run_all(rule.actions, cell, c)


## The cells each of the capybara's points touches, as "trigger x y" keys.
func _touch_points(c: Capybara, now: Dictionary) -> void:
	var size := c.body_size()
	var feet := c.global_position
	var body := Rect2(feet - Vector2(size.x / 2.0, size.y), size)
	# Feet standing on a block, or inside a passable one.
	for dx: float in [-FEET_X, FEET_X]:
		var under := _level.cell_at(feet + Vector2(dx, 1.0))
		var inside := _level.cell_at(feet + Vector2(dx, -1.0))
		# Standing on it: on the floor, or feet on its top (put there by a
		# push out of a block, as when a held capybara steps onto the next
		# note block).
		# A jump this frame still counts: it leaves from the block (the
		# original's block code: rising but on the ground, $00:EE85), which
		# is how a jump presses a palace switch and leaves it (yump).
		var resting := c.y_speed >= 0.0 and absf(feet.y - under.y * AsciiLevel.TILE_SIZE) < 1.0
		if (c.is_on_floor() or resting) and AsciiLevel.has_collision(_level.solid_tile(under)):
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
	_input_dir = input.direction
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
			result = c.carried != null and (value == 0 or carried_type(c.carried) == CARRY_TYPES[clampi(value, 0, CARRY_TYPES.size() - 1)])
		&"ducking":
			result = c.is_ducking
		&"held_toward":
			result = _input_dir != 0 and signf(_input_dir) == -_away(_cell, c)
		&"on_ground":
			result = c.is_on_floor()
		&"invulnerable":
			result = c.is_invulnerable()
		&"moving_up":
			result = c.y_speed < 0.0 or _bumping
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
		&"switch_on":
			result = state.switch_on(value)
		&"counter_is":
			result = _compare(state.counter(value), condition.op, condition.amount)
		&"timer_running":
			result = state.timer_running(value)
		&"sprite_is":
			result = _sprite != null and _sprite.get_meta(&"sprite_type", &"") == SPRITE_TYPES[clampi(value, 0, SPRITE_TYPES.size() - 1)]
		&"sprite_kicked":
			result = _sprite != null and _sprite.is_projectile()  # Kicked, thrown or sliding.
		&"sprite_carried":
			result = _sprite != null and _sprite.mode == PillBug.Mode.CARRIED
		&"sprite_stunned":
			result = _sprite != null and _sprite.mode == PillBug.Mode.STUNNED
		&"sprite_on_ground":
			result = _sprite != null and _sprite.is_on_floor()
		&"capybara_near":
			# Within `value` px sideways of the block or sprite, like the
			# bullet shooter's check (ShootBullet $02:B466: +-16 px).
			result = absf(c.global_position.x - _center_x()) <= value
		&"on_screen":
			var cell_rect := Rect2(Vector2(_cell) * AsciiLevel.TILE_SIZE, Vector2.ONE * AsciiLevel.TILE_SIZE)
			result = not view.has_area() or view.intersects(cell_rect)
	return result


## Runs `actions` in order for the block at `cell`; an enter_pipe action
## leaves the rest for when the capybara is in.
func _run_all(actions: Array, cell: Vector2i, c: Capybara) -> void:
	for i in actions.size():
		if not is_instance_valid(c):
			return
		var action: Dictionary = actions[i]
		if action.action == &"enter_pipe":
			if c.pipe.is_active():
				return
			var rest := actions.slice(i + 1)
			c.pipe.enter_block(c, cell, action.value)
			if not rest.is_empty():
				c.pipe.then = func() -> void: _run_all(rest, cell, c)
			return
		if action.action in WORLD_ACTIONS:
			var target := _target_cell(cell, action)
			if target != NO_CELL:
				_run_world(action, target, c)
		else:
			_run(action, cell, c)


## The cell a world action works on: at its offset, or the first free cell
## from there in its search direction (NO_CELL when there is none).
func _target_cell(cell: Vector2i, action: Dictionary) -> Vector2i:
	var at: Vector2i = cell + action.offset
	if action.search == 0:
		return at
	# `limit` cells at most (0: as far as the search goes).
	for i in mini(action.limit, MAX_SEARCH) if action.limit > 0 else MAX_SEARCH:
		if _level.is_free_cell(at):
			return at
		at += SEARCH_STEPS[action.search]
	return NO_CELL


func _run_world(action: Dictionary, cell: Vector2i, c: Capybara) -> void:
	match action.action:
		&"item":
			_level.give_item(cell, action.target, c)
		&"turn_into":
			_level.refresh_cell(cell, action.target)
		&"bump":
			_level.bump_block(cell, c)
		&"shatter":
			_level.shatter(cell)
		&"spawn_sprite":
			_spawn(action, cell)


## A sprite of type `target` with its feet at the bottom of `cell`, facing
## the capybara, moving at `value` toward it (negative: away) and `amount`
## up or down (negative: up).
func _spawn(action: Dictionary, cell: Vector2i) -> void:
	if factory == null or _level.get_tree().get_nodes_in_group(&"rule_spawned").size() >= MAX_SPAWNED:
		return
	var feet := RoomData.feet_of(cell)
	var node := factory.make({"type": action.target, "cell": cell, "extra": 0, "position": feet})
	if node == null:
		return
	node.add_to_group(&"rule_spawned")
	node.reset_physics_interpolation()
	var bug := node as PillBug
	if bug != null:
		var toward := 1 if factory.player.global_position.x >= feet.x else -1
		if action.value != 0:
			bug.direction = toward * signi(action.value)
			bug.x_speed = action.value * toward
		bug.y_speed = action.amount


func _run(action: Dictionary, cell: Vector2i, c: Capybara) -> void:
	var value: int = action.value
	match action.action:
		&"teleport":
			_level.teleport_requested.emit(action.room, RoomData.feet_of(action.cell))
		&"bounce":
			c.y_speed = -BOUNCE_SPEEDS[clampi(value, 1, 3) - 1]
		&"push":
			c.x_raw = int(_away(cell, c) * PUSH_SPEEDS[clampi(value, 1, 3) - 1] * 256)
		&"jump":
			# A real jump (the jump table by running speed), with this frame's
			# gravity already in, as for a jump from the ground.
			c.y_speed = -c.physics.jump_speed_for(PlayerPhysics.whole_speed(c.x_raw), c.is_spinning) + _gravity_now(c)
			c.leave_floor()
			c.jumped.emit()
		&"set_x":
			c.x_raw = int(_aim(action, cell, c) * value * 256)
		&"add_x":
			c.x_raw += int(_aim(action, cell, c) * value * 256)
		&"set_y":
			c.y_speed = value
		&"add_y":
			c.y_speed += value
		&"move_x":
			# Moves it without changing its speed (conveyors), stopped by walls.
			c.move_and_collide(Vector2(value / 16.0, 0.0))
		&"spin":
			c.is_spinning = true
		&"lock_toward":
			_lock = int(-_away(cell, c)) * value
			c.input_filter = _filter_input
		&"spring":
			NoteBounce.start(_level, cell, c, action)
		&"no_gravity":
			c.y_speed -= _gravity_now(c)
		&"stop":
			c.x_raw = 0
			c.y_speed = 0.0
		_:
			_run_state(action, c)


## Actions on the capybara's state and on the level.
func _run_state(action: Dictionary, c: Capybara) -> void:
	var value: int = action.value
	match action.action:
		&"hurt":
			c.touch_hazard()
		&"kill":
			c.died.emit()
		&"set_form":
			if c.power != value or c.forms.current != &"":
				c.set_power(value as Capybara.Power)
		&"invulnerable":
			c._invulnerable = maxi(c._invulnerable, value)
		&"coins":
			for i in value:
				c.add_coin()
		&"lives":
			c.lives = maxi(0, c.lives + value)
			c.coins_changed.emit(c.coins, c.lives)
		&"message":
			if action.text != "":
				_level.message_requested.emit(action.text)
		&"shake":
			c.ground_pounded.emit(value)
		&"end_level":
			_level.end_requested.emit(value, action.mode == END_KEEP_MOVING)
		&"switch":
			# A switch named in `text` (built-in blocks): a pack flag even
			# when the level defines no switch by that name.
			var index: int = value if action.text == "" else state.index_of(action.text)
			if index < 0 and action.text != "":
				state.extra_flags[action.text] = action.mode != 1
			elif state.set_switch(index, action.mode):
				_events.append([&"switch_changed", index])
		&"counter_set", &"counter_add":
			if state.set_counter(value, action.amount, action.action == &"counter_add"):
				_events.append([&"counter_changed", value])
		&"timer_start":
			state.set_timer(value, action.amount)
		&"timer_stop":
			state.set_timer(value, 0)
		_:
			_run_on_sprite(action)


## The middle of the block (or sprite) the rule runs for.
func _center_x() -> float:
	if _sprite != null and is_instance_valid(_sprite):
		return _sprite.global_position.x
	return (_cell.x + 0.5) * AsciiLevel.TILE_SIZE


## 1 when the capybara is right of the block's center, else -1.
func _away(cell: Vector2i, c: Capybara) -> float:
	return 1.0 if c.global_position.x >= (cell.x + 0.5) * AsciiLevel.TILE_SIZE else -1.0


func _aim(action: Dictionary, cell: Vector2i, c: Capybara) -> float:
	match action.aim:
		1:
			return _away(cell, c)
		2:
			return float(c.facing)
	return 1.0


## The gravity the capybara got this frame (the rules run after it, before
## the move, ROM order): none while climbing or in kite flight.
func _gravity_now(c: Capybara) -> float:
	if c.climb.active or c.kite.is_flying():
		return 0.0
	var held: bool = _held.get(&"jump", false) or _held.get(&"spin", false)
	return c.physics.gravity_held if held else c.physics.gravity_released


static func _compare(have: int, op: int, amount: int) -> bool:
	match op:
		1:
			return have < amount
		2:
			return have > amount
	return have == amount
