class_name BlockTemplates
extends RefCounted
## Ready-made behaviors for a drawn block: classics from ROM hacks built from
## the same rule pieces (BlockRules), so creators can open and change them.
## A template keeps the block's look and sets its acts-like, solidity and
## rules. A template that needs level state adds the switch or timer it
## uses, and one that needs a second block (the on/off block's passable
## copy, the growing block's grown part) makes it from the same look.

const NAMES: Array[StringName] = [
	&"growing", &"exit_pipe", &"wall_jump", &"sticky_ceiling", &"note_block", &"trampoline",
	&"conveyor_right", &"conveyor_left", &"on_off_switch", &"on_off_block", &"key_gate",
	&"palace_switch", &"palace_block",
]
## The switch the on/off templates use (added when the level has none).
const SWITCH_NAME := "On/Off"
## The pack switch (pack flag) the palace templates use; it starts off. Levels
## share a pack flag by its name.
const PALACE_NAME := "Palace"
## Growing block: how many blocks it grows at most, and how long (frames)
## the grown part stays after the last hit.
const GROW_LIMIT := 4
const GROW_FRAMES := 300
## Wall jump (GreenHammerBro's walljump block, used as a reference only):
## Y speed $B0 (spin $B6), X speed $20 away, 24 frames without holding
## toward the wall.
const WALL_JUMP_Y := -80
const WALL_SPIN_Y := -74
const WALL_JUMP_X := 32
const WALL_LOCK := 24
## Sticky ceiling (the sticky ceiling block, reference only): rising into it
## with jump held keeps Y speed $A4, so leaving it by the side throws the
## capybara up; a rising stunned or kicked sprite keeps $E0.
const STICKY_Y := -92
const STICKY_SPRITE_Y := 32
## Note block ($02:90DE): launch $A0. Springboard ($01:E623): $B0, $80 while
## jump or spin is held.
const NOTE_LAUNCH := 96
const BOARD_LAUNCH := 80
const BOARD_HIGH := 128


## A drawn block's model (the blocks editor's one menu): a base block it
## acts like, or a template. The built-in base blocks are their templates.
static func models() -> Array[StringName]:
	var all: Array[StringName] = BlockArt.ACTS_LIKE.duplicate()
	for template in NAMES:
		if not BlockPresets.id_of(template) in all:
			all.append(StringName("template:" + String(template)))
	return all


## Gives drawn block `id` model `model` (models()): a base block's behavior
## (no rules) or a template's (its rules, to edit). The block remembers it.
static func apply_model(level: LevelData, id: StringName, model: StringName) -> bool:
	if not level.blocks.has(id) or not model in models():
		return false
	var template := BlockPresets.of(model) if BlockPresets.is_builtin(model) else StringName(String(model).trim_prefix("template:"))
	if template in NAMES and not apply(level, id, template):
		return false
	var art: Dictionary = level.blocks[id]
	if not template in NAMES:
		art.acts_like = model
		art.rules = []
	art.model = model
	return true


## Applies template `template` to drawn block `id` of `level`. Returns false
## when it cannot (unknown template, or no room for the second block).
static func apply(level: LevelData, id: StringName, template: StringName) -> bool:
	if not level.blocks.has(id) or not template in NAMES:
		return false
	var art: Dictionary = level.blocks[id]
	art.solid_player = &"acts_like"
	art.solid_sprites = &"acts_like"
	art.acts_like = &"base:ground"
	match template:
		&"growing":
			return _growing(level, art)
		&"exit_pipe":
			var go_in := BlockRules.new_action(&"enter_pipe")
			art.rules = [_rule(&"top", &"every", [_button(&"held", &"down")], [go_in, BlockRules.new_action(&"end_level")])]
		&"wall_jump":
			art.rules = []
			for button: StringName in [&"jump", &"spin"]:
				art.rules.append(_wall_jump(button, true))
				art.rules.append(_wall_jump(button, false))
		&"sticky_ceiling":
			art.rules = _sticky()
		&"note_block", &"trampoline":
			var spring := BlockRules.new_action(&"spring")
			spring.value = NOTE_LAUNCH if template == &"note_block" else BOARD_LAUNCH
			spring.mode = NoteBounce.NOTE if template == &"note_block" else NoteBounce.BOARD
			spring.limit = 0 if template == &"note_block" else BOARD_HIGH
			art.rules = [_rule(&"top", &"start", [], [spring])]
			if template == &"note_block":  # Hit from below it bumps like any block.
				art.rules.append(_rule(&"below", &"start", [], [BlockRules.new_action(&"bump")]))
		&"conveyor_right", &"conveyor_left":
			var move := BlockRules.new_action(&"move_x")
			move.value = 16 if template == &"conveyor_right" else -16
			art.rules = [_rule(&"top", &"every", [], [move])]
		&"on_off_switch", &"on_off_block":
			return _on_off_pair(level, id, art, template == &"on_off_switch", _state(level, "switches", SWITCH_NAME))
		&"palace_block":
			return _on_off_pair(level, id, art, false, _state(level, "switches", PALACE_NAME, true))
		&"palace_switch":
			# Stepped on, it turns into its pressed copy, turns the pack flag
			# on and ends the level (the original's switch palace switch).
			art.acts_like = &"base:block"
			var pressed := _partner(level, art, "(pressed)")
			if pressed == &"":
				return false
			art.rules = [palace_press(_state(level, "switches", PALACE_NAME, true), {Vector2i.ZERO: pressed})]
		&"key_gate":
			var gone := BlockRules.new_action(&"turn_into")
			gone.target = BlockIds.EMPTY
			art.rules = [_rule(&"touch", &"every", [BlockRules.new_condition(&"carrying")], [gone])]
	return true


## Pressing a palace switch from above: cells at offsets turn into blocks
## ({offset: id}), pack switch `flag` turns on (-1: the switch named
## PALACE_NAME, a pack flag even when the level defines none), the ground
## shakes ($20 frames, FlatPalaceSwitch in bank $00) and the level ends with the buttons cut
## but everything moving (yump).
static func palace_press(flag: int, turns: Dictionary) -> Dictionary:
	var actions := []
	for offset: Vector2i in turns:
		var turn := BlockRules.new_action(&"turn_into")
		turn.target = turns[offset]
		turn.offset = offset
		actions.append(turn)
	var press := _action(&"switch", maxi(flag, 0))
	press.mode = BlockRules.SWITCH_MODES.find(&"on")
	if flag < 0:
		press.text = PALACE_NAME
	actions.append(press)
	actions.append(_action(&"shake", 32))
	var end := BlockRules.new_action(&"end_level")
	end.mode = BlockRules.END_KEEP_MOVING
	actions.append(end)
	return _rule(&"top", &"start", [], actions)


static func _rule(trigger: StringName, timing: StringName, conditions: Array, actions: Array) -> Dictionary:
	var rule := BlockRules.new_rule()
	rule.trigger = trigger
	rule.timing = timing
	rule.conditions = conditions
	rule.actions = actions
	return rule


static func _button(kind: StringName, button: StringName) -> Dictionary:
	var condition := BlockRules.new_condition(kind)
	condition.value = BlockRules.BUTTONS.find(button)
	return condition


static func _not(kind: StringName) -> Dictionary:
	var condition := BlockRules.new_condition(kind)
	condition.not = true
	return condition


static func _action(kind: StringName, value: int) -> Dictionary:
	var action := BlockRules.new_action(kind)
	action.value = value
	return action


## Touching it in the air (not riding or carrying), `button` just pressed:
## up, away from the wall, and no holding toward it for a while. Unlike the
## reference block it needs no direction held, works ducking, and keeps the
## kind of jump (a spin stays a spin whichever button; Marcelo).
static func _wall_jump(button: StringName, spinning: bool) -> Dictionary:
	var spin := BlockRules.new_condition(&"spinning")
	spin.not = not spinning
	var conditions := [_not(&"on_ground"), _not(&"riding"), _not(&"carrying"), spin, _button(&"pressed", button)]
	var away := _action(&"set_x", WALL_JUMP_X)
	away.aim = BlockRules.AIMS.find(&"away")
	var up := _action(&"set_y", WALL_SPIN_Y if spinning else WALL_JUMP_Y)
	return _rule(&"side", &"every", conditions, [up, away, _action(&"lock_toward", WALL_LOCK)])


static func _sticky() -> Array:
	var rising := BlockRules.new_condition(&"moving_up")
	var holding := _rule(&"below", &"every", [rising, _button(&"held", &"jump")], [_action(&"set_y", STICKY_Y)])
	var let_go := _button(&"held", &"jump")
	let_go.not = true
	var dropping := _rule(&"below", &"every", [rising.duplicate(), let_go], [_action(&"set_y", 0)])
	var rules := [holding, dropping]
	for kind: StringName in [&"sprite_kicked", &"sprite_stunned"]:
		rules.append(_rule(&"sprite_below", &"every", [BlockRules.new_condition(kind)], [_action(&"sprite_bounce", STICKY_SPRITE_Y)]))
	return rules


## The index of a switch or timer named `entry_name`, added when missing (a
## switch starts on; a pack switch starts off).
static func _state(level: LevelData, kind: String, entry_name: String, pack := false) -> int:
	var entries: Array = level.state[kind]
	for i in entries.size():
		if entries[i].name == entry_name:
			return i
	var most := LevelState.MAX_SWITCHES if kind == "switches" else LevelState.MAX_TIMERS
	if entries.size() >= most:
		return 0
	var entry := LevelState.new_entry(kind, entry_name)
	if kind == "switches":
		entry.on = not pack
		if pack:
			entry.pack = true
	entries.append(entry)
	return entries.size() - 1


## A second block with the same look named "<name> <suffix>" (with no
## rules yet), reused when the block's rules already turn it into one (the
## template ran before); &"" when the level has no room for it. Clears the
## block's rules.
static func _partner(level: LevelData, art: Dictionary, suffix: String) -> StringName:
	var partner_name := (str(art.name) + " " + suffix).left(LevelFormat.MAX_NAME)
	var id := &""
	for rule: Dictionary in art.get("rules", []):
		for action: Dictionary in rule.actions:
			if action.action == &"turn_into" and level.blocks.has(action.target) and level.blocks[action.target].name == partner_name:
				id = action.target
	art.rules = []
	if id == &"":
		if level.blocks.size() >= BlockArt.MAX_BLOCKS:
			return &""
		id = level.next_block_id()
	level.blocks[id] = _copy(art, partner_name)
	return id


static func _copy(art: Dictionary, copy_name: String) -> Dictionary:
	var copy: Dictionary = art.duplicate(true)
	copy.name = copy_name
	copy.erase("model")
	return copy


## Hit from below, it grows a block up to the first free cell, at most
## GROW_LIMIT above it; hitting it with all grown keeps them. GROW_FRAMES
## after the last hit the grown part goes away (all copies of this block
## share the timer).
static func _growing(level: LevelData, art: Dictionary) -> bool:
	art.acts_like = &"base:block"
	var grown := _partner(level, art, "(grown)")
	if grown == &"":
		return false
	var timer := _state(level, "timers", ("Grow " + str(art.name)).left(LevelState.MAX_NAME))
	var grow := BlockRules.new_action(&"turn_into")
	grow.target = grown
	grow.offset = Vector2i(0, -1)
	grow.search = BlockRules.SEARCHES.find(&"up")
	grow.limit = GROW_LIMIT
	var keep := _action(&"timer_start", timer)
	keep.amount = GROW_FRAMES
	art.rules = [_rule(&"below", &"start", [], [BlockRules.new_action(&"bump"), grow, keep])]
	var shrink := BlockRules.new_action(&"turn_into")
	shrink.target = BlockIds.EMPTY
	var gone := _rule(&"timer_ended", &"start", [], [shrink])
	gone.value = timer
	var part: Dictionary = level.blocks[grown]
	part.acts_like = &"base:ground"
	part.rules = [gone]
	return true


## The on/off block (solid while the switch is on, its passable copy in the
## next palette while off) or switch (hit from below, it flips the switch;
## its copy in the next palette shows the off state). Both copies follow
## the switch when it changes and when the room loads, so every copy in the
## level matches its state from the start.
static func _on_off_pair(level: LevelData, id: StringName, art: Dictionary, switch: bool, index: int) -> bool:
	if switch:
		art.acts_like = &"base:block"
	var partner_id := _partner(level, art, "(off)")
	if partner_id == &"":
		return false
	var partner: Dictionary = level.blocks[partner_id]
	partner.palette = (int(art.palette) + 1) % BlockArt.PALETTES
	if not switch:
		partner.solid_player = &"none"
		partner.solid_sprites = &"none"
	art.rules = _follow(index, false, partner_id)
	partner.rules = _follow(index, true, id)
	if switch:
		for rules: Array in [art.rules, partner.rules]:
			var flip := _action(&"switch", index)
			flip.mode = BlockRules.SWITCH_MODES.find(&"toggle")
			rules.push_front(_rule(&"below", &"start", [], [BlockRules.new_action(&"bump"), flip]))
	return true


## Turns into `target` when switch `index` is `on`, checked when the switch
## changes and when the room loads.
static func _follow(index: int, on: bool, target: StringName) -> Array:
	var rules := []
	for trigger: StringName in [&"switch_changed", &"room_loads"]:
		var state := BlockRules.new_condition(&"switch_on")
		state.value = index
		state.not = not on
		var turn := BlockRules.new_action(&"turn_into")
		turn.target = target
		var rule := _rule(trigger, &"start", [state], [turn])
		rule.value = index if trigger == &"switch_changed" else 0
		rules.append(rule)
	return rules
