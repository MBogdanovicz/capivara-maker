class_name BlockTemplates
extends RefCounted
## Ready-made behaviors for a drawn block: classics from ROM hacks built from
## the same rule pieces (BlockRules), so creators can open and change them.
## A template keeps the block's look and sets its acts-like, solidity and
## rules; a template that needs level state adds the switch it uses, and the
## on/off block also makes its "off" partner (a copy of the look).

const NAMES: Array[StringName] = [
	&"growing", &"exit_pipe", &"wall_jump", &"sticky_ceiling", &"trampoline",
	&"conveyor_right", &"conveyor_left", &"on_off_switch", &"on_off_block", &"key_gate",
]
## The switch the on/off templates use (added when the level has none).
const SWITCH_NAME := "On/Off"


## Applies template `template` to drawn block `id` of `level`. Returns false
## when it cannot (unknown template, or no room for the partner block).
static func apply(level: LevelData, id: StringName, template: StringName) -> bool:
	if not level.blocks.has(id) or not template in NAMES:
		return false
	var art: Dictionary = level.blocks[id]
	art.solid_player = &"acts_like"
	art.solid_sprites = &"acts_like"
	art.acts_like = &"base:ground"
	match template:
		&"growing":
			art.acts_like = &"base:block"
			var grow := BlockRules.new_action(&"turn_into")
			grow.target = id
			grow.offset = Vector2i(0, -1)
			grow.search = 1
			art.rules = [_rule(&"below", &"start", [], [BlockRules.new_action(&"bump"), grow])]
		&"exit_pipe":
			var go_in := BlockRules.new_action(&"enter_pipe")
			art.rules = [_rule(&"top", &"every", [_button(&"held", &"down")], [go_in, BlockRules.new_action(&"end_level")])]
		&"wall_jump":
			var in_air := BlockRules.new_condition(&"on_ground")
			in_air.not = true
			var away := BlockRules.new_action(&"set_x")
			away.aim = BlockRules.AIMS.find(&"away")
			away.value = 24
			art.rules = [_rule(&"side", &"every", [in_air, _button(&"pressed", &"jump")], [BlockRules.new_action(&"jump"), away])]
		&"sticky_ceiling":
			var hold := BlockRules.new_action(&"set_y")
			hold.value = 0
			art.rules = [_rule(&"below", &"every", [_button(&"held", &"jump")], [hold])]
		&"trampoline":
			var bounce := BlockRules.new_action(&"bounce")
			bounce.value = 3
			art.rules = [_rule(&"top", &"start", [], [bounce])]
		&"conveyor_right", &"conveyor_left":
			var move := BlockRules.new_action(&"move_x")
			move.value = 16 if template == &"conveyor_right" else -16
			art.rules = [_rule(&"top", &"every", [], [move])]
		&"on_off_switch":
			art.acts_like = &"base:block"
			var flip := BlockRules.new_action(&"switch")
			flip.value = _switch(level)
			flip.mode = BlockRules.SWITCH_MODES.find(&"toggle")
			art.rules = [_rule(&"below", &"start", [], [BlockRules.new_action(&"bump"), flip])]
		&"on_off_block":
			return _on_off_pair(level, id, art)
		&"key_gate":
			var gone := BlockRules.new_action(&"turn_into")
			gone.target = BlockIds.EMPTY
			art.rules = [_rule(&"touch", &"every", [BlockRules.new_condition(&"carrying")], [gone])]
	return true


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


## The index of the on/off switch, added (on at the start) when missing.
static func _switch(level: LevelData) -> int:
	var switches: Array = level.state.switches
	for i in switches.size():
		if switches[i].name == SWITCH_NAME:
			return i
	if switches.size() >= LevelState.MAX_SWITCHES:
		return 0
	switches.append({"name": SWITCH_NAME, "on": true})
	return switches.size() - 1


## Solid while the switch is on: when it turns off the block becomes its
## passable partner (same look, the next palette), and back.
static func _on_off_pair(level: LevelData, id: StringName, art: Dictionary) -> bool:
	if level.blocks.size() >= BlockArt.MAX_BLOCKS:
		return false
	var index := _switch(level)
	var partner_id := level.next_block_id()
	var partner: Dictionary = art.duplicate(true)
	partner.name = (str(art.name) + " (off)").left(LevelFormat.MAX_NAME)
	partner.solid_player = &"none"
	partner.solid_sprites = &"none"
	partner.palette = (int(art.palette) + 1) % BlockArt.PALETTES
	var to_off := BlockRules.new_action(&"turn_into")
	to_off.target = partner_id
	var is_off := BlockRules.new_condition(&"switch_on")
	is_off.value = index
	is_off.not = true
	var off_rule := _rule(&"switch_changed", &"start", [is_off], [to_off])
	off_rule.value = index
	art.rules = [off_rule]
	var to_on := BlockRules.new_action(&"turn_into")
	to_on.target = id
	var is_on := BlockRules.new_condition(&"switch_on")
	is_on.value = index
	var on_rule := _rule(&"switch_changed", &"start", [is_on], [to_on])
	on_rule.value = index
	partner.rules = [on_rule]
	level.blocks[partner_id] = partner
	return true
