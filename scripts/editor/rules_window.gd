class_name RulesWindow
extends PopupPanel
## The rules of one drawn block (BlockRules), one card per rule that reads
## like a sentence: "When <trigger> <timing>", then "if <condition>" lines,
## then "→ <action>" lines, each with a + to add and a ✕ to remove. Changes
## go out through `changed` as a whole new list (one undo step each).

## The rules after a change.
signal changed(rules: Array)
## The teleport spot of action `action` of rule `index` should be picked on
## the map.
signal pick_requested(index: int, action: int)

const CARD_COLOR := Color(0.18, 0.18, 0.25)
## Fixed menu widths (long names end in "…", the full one is in the list),
## so the window fits a 384 px wide screen.
const KIND_WIDTH := 100.0
const MENU_WIDTH := 76.0
## Capybara.Power, in order.
const FORMS: Array[StringName] = [&"small", &"big", &"pepper", &"kite"]
## PipeTravel LEFT, RIGHT, UP, DOWN.
const PIPE_DIRS: Array[StringName] = [&"left", &"right", &"up", &"down"]

var editor: LevelEditor
## A drawn sprite's rules (its own triggers, no block-only actions) instead
## of a block's.
var for_sprite := false
## A character's or form's rules (character triggers, run on the capybara).
var for_character := false

var _rules: Array = []
var _rows: VBoxContainer
var _add: Button
var _state_window: StateWindow
var _title: Label
var _hint: Label


func _ready() -> void:
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.13, 0.13, 0.18)
	back.set_border_width_all(1)
	back.border_color = Color(0.4, 0.4, 0.5)
	back.set_content_margin_all(3)
	add_theme_stylebox_override(&"panel", back)
	var column := VBoxContainer.new()
	add_child(column)
	_title = Label.new()
	column.add_child(_title)
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	_hint.custom_minimum_size = Vector2(260, 0)
	_hint.modulate = Color(1, 1, 1, 0.7)
	column.add_child(_hint)
	# Many rules do not fit the screen: they scroll.
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 140)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	_add = _button(buttons, &"RULES_ADD", func() -> void:
		var rule := BlockRules.new_rule()
		if for_sprite:
			rule.trigger = &"player_top"
		elif for_character:
			rule.trigger = &"button_pressed"
		_rules.append(rule)
		_send())
	_button(buttons, &"STATE_OPEN", func() -> void: _state_window.open()).tooltip_text = &"STATE_OPEN_TIP"
	_button(buttons, &"BLOCKS_CLOSE", hide)
	_state_window = StateWindow.new()
	_state_window.editor = editor
	add_child(_state_window)


## Shows `rules` (a copy is edited).
func open(rules: Array) -> void:
	_title.text = &"RULES_TITLE_SPRITE" if for_sprite else (&"RULES_TITLE_CHARACTER" if for_character else &"RULES_TITLE")
	_hint.text = &"RULES_HINT_SPRITE" if for_sprite else (&"RULES_HINT_CHARACTER" if for_character else &"RULES_HINT")
	show_rules(rules)
	max_size = Vector2i(get_tree().root.get_visible_rect().size)  # Never wider than the screen (not the window it opens from).
	popup_centered()


## Shows `rules` again (after an undo, or a picked spot) without moving.
func show_rules(rules: Array) -> void:
	_rules = rules.duplicate(true)
	for child in _rows.get_children():
		child.queue_free()
	for index in _rules.size():
		_rows.add_child(_card(index))
	_add.disabled = _rules.size() >= BlockRules.MAX_RULES
	size = Vector2i.ZERO  # Shrinks to fit when cards go away.


## Sets the teleport spot of action `action` of rule `index`.
func set_spot(index: int, action: int, room_id: String, cell: Vector2i) -> void:
	if index < _rules.size() and action < _rules[index].actions.size():
		_rules[index].actions[action].room = room_id
		_rules[index].actions[action].cell = cell
		_send()


func _send() -> void:
	changed.emit(_rules.duplicate(true))


## One rule as a card: the trigger line, the condition lines, the action
## lines, short enough lines for a phone's screen.
func _card(index: int) -> PanelContainer:
	var rule: Dictionary = _rules[index]
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = CARD_COLOR
	style.set_content_margin_all(2)
	card.add_theme_stylebox_override(&"panel", style)
	var lines := VBoxContainer.new()
	card.add_child(lines)
	var top := _line(lines, &"RULES_WHEN")
	var triggers := _triggers()
	var trigger := _options(top, _labels("RULES_TRIGGER_", triggers), KIND_WIDTH)
	trigger.select(triggers.find(rule.trigger))
	trigger.tooltip_text = tr(&"RULES_TRIGGER_TIP")  # Options are not auto-translated.
	trigger.item_selected.connect(func(i: int) -> void:
		_edit(func() -> void:
			rule.trigger = triggers[i]
			rule.value = 60 if rule.trigger == &"every_n" else 0))
	var set_value := func(v: int) -> void: _edit(func() -> void: rule.value = v)
	match rule.trigger:
		&"switch_changed":
			_choice(top, _state_names("switches"), rule.value, set_value)
		&"counter_changed":
			_choice(top, _state_names("counters"), rule.value, set_value)
		&"timer_ended":
			_choice(top, _state_names("timers"), rule.value, set_value)
		&"every_n":
			_number(top, BlockRules.TRIGGER_RANGES[&"every_n"], rule.value, &"RULES_FRAMES_TIP", set_value)
		&"button_pressed", &"button_released":
			_choice(top, _labels("RULES_BUTTON_", BlockRules.BUTTONS), rule.value, set_value)
		&"room_loads", &"lands", &"hits_wall", &"appears", &"jumps", &"hurt", &"stomps":
			pass
		_:
			var timing := _options(top, _labels("RULES_TIMING_", BlockRules.TIMINGS))
			timing.select(BlockRules.TIMINGS.find(rule.timing))
			timing.item_selected.connect(func(i: int) -> void: _edit(func() -> void: rule.timing = BlockRules.TIMINGS[i]))
	if index > 0:
		_button(top, &"▲", func() -> void:
			_rules.insert(index - 1, _rules.pop_at(index))
			_send()).tooltip_text = &"RULES_MOVE_UP"
	_button(top, &"✕", func() -> void:
		_rules.remove_at(index)
		_send()).tooltip_text = &"RULES_DELETE"
	for c in rule.conditions.size():
		_condition_line(lines, rule, c)
	for a in rule.actions.size():
		_action_line(lines, index, a)
	var more := HBoxContainer.new()
	lines.add_child(more)
	_button(more, &"RULES_ADD_CONDITION", func() -> void:
		_edit(func() -> void: rule.conditions.append(BlockRules.new_condition()))).disabled = \
			rule.conditions.size() >= BlockRules.MAX_CONDITIONS
	_button(more, &"RULES_ADD_ACTION", func() -> void:
		_edit(func() -> void: rule.actions.append(BlockRules.new_action()))).disabled = \
			rule.actions.size() >= BlockRules.MAX_ACTIONS
	return card


func _condition_line(lines: VBoxContainer, rule: Dictionary, c: int) -> void:
	var condition: Dictionary = rule.conditions[c]
	var row := _line(lines, &"RULES_IF")
	var negate := CheckBox.new()
	negate.text = &"RULES_NOT"
	negate.tooltip_text = &"RULES_NOT_TIP"
	negate.focus_mode = Control.FOCUS_NONE
	negate.button_pressed = condition.not
	negate.toggled.connect(func(on: bool) -> void: _edit(func() -> void: condition.not = on))
	row.add_child(negate)
	var kind := _options(row, _labels("RULES_COND_", BlockRules.CONDITIONS), KIND_WIDTH)
	kind.select(BlockRules.CONDITIONS.find(condition.kind))
	kind.item_selected.connect(func(i: int) -> void:
		_edit(func() -> void:
			var fresh := BlockRules.new_condition(BlockRules.CONDITIONS[i])
			fresh.not = condition.not
			rule.conditions[c] = fresh))
	var set_value := func(v: int) -> void: _edit(func() -> void: condition.value = v)
	match condition.kind:
		&"form":
			_choice(row, _labels("RULES_FORM_", FORMS), condition.value, set_value)
		&"facing":
			_choice(row, _labels("RULES_FACING_", [&"left", &"right"]), condition.value, set_value)
		&"held", &"pressed":
			_choice(row, _labels("RULES_BUTTON_", BlockRules.BUTTONS), condition.value, set_value)
		&"switch_on":
			_choice(row, _state_names("switches"), condition.value, set_value)
		&"timer_running":
			_choice(row, _state_names("timers"), condition.value, set_value)
		&"counter_is":
			_choice(row, _state_names("counters"), condition.value, set_value)
		&"carrying":
			_choice(row, BlockRules.CARRY_TYPES.map(func(type: StringName) -> String:
				return tr(&"RULES_CARRY_ANY") if type == &"" else tr(EditorOverlay.sprite_name_key(type))), condition.value, set_value)
		&"sprite_is":
			_choice(row, BlockRules.SPRITE_TYPES.map(func(type: StringName) -> String: return tr(EditorOverlay.sprite_name_key(type))),
				condition.value, set_value)
		&"x_speed_above", &"y_speed_above", &"random", &"capybara_near":
			var values: Vector2i = BlockRules.CONDITION_RANGES[condition.kind]
			var tip := &"" if condition.kind == &"random" else (&"RULES_NEAR_TIP" if condition.kind == &"capybara_near" else &"RULES_SPEED_TIP")
			_number(row, values, condition.value, tip, set_value)
	_button(row, &"✕", func() -> void: _edit(func() -> void: rule.conditions.remove_at(c))).tooltip_text = &"RULES_DELETE_LINE"
	if condition.kind == &"counter_is":
		var compare := _line(lines, &"", "      ")
		_choice(compare, _labels("RULES_COMPARE_", BlockRules.COMPARES), condition.op,
			func(i: int) -> void: _edit(func() -> void: condition.op = i))
		var span := Vector2i(-LevelState.COUNTER_LIMIT, LevelState.COUNTER_LIMIT)
		_number(compare, span, condition.amount, &"", func(v: int) -> void: _edit(func() -> void: condition.amount = v))


func _action_line(lines: VBoxContainer, index: int, a: int) -> void:
	var rule: Dictionary = _rules[index]
	var action: Dictionary = rule.actions[a]
	var row := _line(lines, &"")
	var actions := _actions()
	var kind := _options(row, _labels("RULES_ACTION_", actions), KIND_WIDTH)
	kind.select(actions.find(action.action))
	kind.item_selected.connect(func(i: int) -> void: _edit(func() -> void: rule.actions[a] = _fresh_action(actions[i])))
	var set_value := func(v: int) -> void: _edit(func() -> void: action.value = v)
	match action.action:
		&"teleport":
			var text := tr(&"RULES_PICK") if action.room == "" else tr(&"RULES_SPOT") % [action.room, action.cell.x, action.cell.y]
			var pick := _button(row, &"", func() -> void: pick_requested.emit(index, a))
			pick.text = text
			pick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			pick.tooltip_text = tr(&"RULES_PICK_TIP")
		&"item":
			_choice(row, BlockIds.CONTENTS.map(func(c: StringName) -> String: return tr(EditorOverlay.item_name_key(c))),
				maxi(0, BlockIds.CONTENTS.find(action.target)),
				func(i: int) -> void: _edit(func() -> void: action.target = BlockIds.CONTENTS[i]))
		&"turn_into":
			var ids := _turn_into_ids()
			var labels: Array = ids.map(func(id: StringName) -> String:
				return tr(&"RULES_NOTHING") if id == &"" else EditorOverlay.block_label(editor.level, id).get_slice(" (", 0))
			_choice(row, labels, maxi(0, ids.find(action.target)), func(i: int) -> void: _edit(func() -> void: action.target = ids[i]))
		&"set_form":
			_choice(row, _labels("RULES_FORM_", FORMS), action.value, set_value)
		&"enter_pipe":
			_choice(row, _labels("RULES_PIPE_", PIPE_DIRS), action.value, set_value)
		&"end_level":
			_choice(row, _labels("RULES_EXIT_", [&"normal", &"secret", &"secret_2", &"secret_3"]), action.value, set_value)
			_choice(row, _labels("RULES_END_", BlockRules.END_MODES), action.mode,
				func(i: int) -> void: _edit(func() -> void: action.mode = i))
		&"switch":
			_choice(row, _state_names("switches"), action.value, set_value)
			_choice(row, _labels("RULES_SWITCH_", BlockRules.SWITCH_MODES), action.mode,
				func(i: int) -> void: _edit(func() -> void: action.mode = i))
		&"counter_set", &"counter_add":
			_choice(row, _state_names("counters"), action.value, set_value)
			var span := Vector2i(-LevelState.COUNTER_LIMIT, LevelState.COUNTER_LIMIT)
			_number(row, span, action.amount, &"", func(v: int) -> void: _edit(func() -> void: action.amount = v))
		&"timer_start":
			_choice(row, _state_names("timers"), action.value, set_value)
			_number(row, Vector2i(1, LevelState.MAX_TIMER_FRAMES), action.amount, &"RULES_FRAMES_TIP",
				func(v: int) -> void: _edit(func() -> void: action.amount = v))
		&"timer_stop":
			_choice(row, _state_names("timers"), action.value, set_value)
		&"spring":
			_choice(row, _labels("RULES_SPRING_", [&"note", &"board"]), action.mode,
				func(i: int) -> void: _edit(func() -> void: action.mode = i))
			_number(row, BlockRules.ACTION_RANGES[&"spring"], action.value, &"RULES_SPRING_TIP", set_value)
			_number(row, Vector2i(0, 128), action.limit, &"RULES_SPRING_HIGH_TIP", func(v: int) -> void: _edit(func() -> void: action.limit = v))
		&"spawn_sprite":
			var types := _spawn_types()
			var labels: Array = types.map(func(type: StringName) -> String:
				return editor.level.sprites[type].name if SpriteArt.is_custom(type) else tr(EditorOverlay.sprite_name_key(type)))
			_choice(row, labels, maxi(0, types.find(action.target)), func(i: int) -> void: _edit(func() -> void: action.target = types[i]))
			_number(row, BlockRules.ACTION_RANGES[&"spawn_sprite"], action.value, &"RULES_SPAWN_X_TIP", set_value)
			_number(row, Vector2i(-127, 127), action.amount, &"RULES_SPAWN_Y_TIP", func(v: int) -> void: _edit(func() -> void: action.amount = v))
		&"message":
			var text := LineEdit.new()
			text.max_length = BlockRules.MAX_MESSAGE
			text.text = action.text
			text.placeholder_text = &"RULES_MESSAGE_TEXT"
			text.custom_minimum_size = Vector2(KIND_WIDTH, 0)
			text.focus_exited.connect(func() -> void: _edit(func() -> void: action.text = text.text))
			text.text_submitted.connect(func(_t: String) -> void: text.release_focus())
			row.add_child(text)
		_:
			if BlockRules.ACTION_RANGES.has(action.action):
				_number(row, BlockRules.ACTION_RANGES[action.action], action.value, _value_tip(action.action), set_value)
	if action.action in [&"set_x", &"add_x"]:
		_choice(row, _labels("RULES_AIM_", BlockRules.AIMS), action.aim, func(i: int) -> void: _edit(func() -> void: action.aim = i))
	if rule.actions.size() > 1:
		_button(row, &"✕", func() -> void: _edit(func() -> void: rule.actions.remove_at(a))).tooltip_text = &"RULES_DELETE_LINE"
	if action.action in BlockRules.WORLD_ACTIONS:
		_where_line(lines, action)


## Where a world action works: an offset from the block (x right, y down)
## and an optional search for the first free cell.
func _where_line(lines: VBoxContainer, action: Dictionary) -> void:
	var row := _line(lines, &"RULES_AT")
	var span := Vector2i(-BlockRules.MAX_OFFSET, BlockRules.MAX_OFFSET)
	_number(row, span, action.offset.x, &"RULES_OFFSET_X_TIP", func(v: int) -> void: _edit(func() -> void: action.offset = Vector2i(v, action.offset.y)))
	_number(row, span, action.offset.y, &"RULES_OFFSET_Y_TIP", func(v: int) -> void: _edit(func() -> void: action.offset = Vector2i(action.offset.x, v)))
	_choice(row, _labels("RULES_SEARCH_", BlockRules.SEARCHES), action.search,
		func(i: int) -> void: _edit(func() -> void: action.search = i)).tooltip_text = tr(&"RULES_SEARCH_TIP")
	if action.search != 0:
		_number(row, Vector2i(0, BlockRules.MAX_SEARCH), action.limit, &"RULES_LIMIT_TIP", func(v: int) -> void: _edit(func() -> void: action.limit = v))


## What spawn_sprite can make: the fixed sprites, then the level's drawn ones.
func _spawn_types() -> Array[StringName]:
	var types: Array[StringName] = BlockRules.SPRITE_TYPES.duplicate()
	if editor != null and editor.level != null:
		types.append_array(editor.level.sprites.keys())
	return types


func _triggers() -> Array[StringName]:
	if for_character:
		return BlockRules.CHARACTER_RULE_TRIGGERS
	return BlockRules.SPRITE_RULE_TRIGGERS if for_sprite else BlockRules.TRIGGERS


func _actions() -> Array[StringName]:
	if not for_sprite and not for_character:
		return BlockRules.ACTIONS
	var left_out := BlockRules.NOT_CHARACTER_ACTIONS if for_character else BlockRules.BLOCK_ONLY_ACTIONS
	var out: Array[StringName] = []
	out.assign(BlockRules.ACTIONS.filter(func(action: StringName) -> bool: return not action in left_out))
	return out


static func _value_tip(kind: StringName) -> StringName:
	match kind:
		&"bounce", &"push":
			return &"RULES_STRENGTH_TIP"
		&"coins":
			return &"RULES_COUNT_TIP"
		&"lives":
			return &"RULES_LIVES_TIP"
		&"invulnerable", &"shake", &"lock_toward":
			return &"RULES_FRAMES_TIP"
		&"sprite_walk_speed":
			return &"SPRITES_PROP_WALK_SPEED_TIP"
	return &"RULES_SPEED_TIP"


## A new action starts from sensible values (an item needs one).
static func _fresh_action(kind: StringName) -> Dictionary:
	var action := BlockRules.new_action(kind)
	if kind == &"item":
		action.target = &"base:guava"
	return action


## Blocks a rule can turn its block into: nothing, the game's blocks (no
## object parts) and the level's drawn blocks.
func _turn_into_ids() -> Array[StringName]:
	var ids: Array[StringName] = [&""]
	for block in BlockIds.BLOCKS:
		if not block in BlockIds.OBJECT_PARTS:
			ids.append(block)
	for id: StringName in editor.level.blocks:
		ids.append(id)
	return ids


## The level's switches, counters or timers by name ("#n" when unnamed), or
## a hint when it has none yet.
func _state_names(kind: String) -> Array:
	var entries: Array = editor.level.state.get(kind, [])
	if entries.is_empty():
		return [tr(&"RULES_STATE_NONE")]
	var names: Array = []
	for i in entries.size():
		names.append(entries[i].name if entries[i].name != "" else "#%d" % (i + 1))
	return names


## Applies `change` to the edited copy and sends the new list.
func _edit(change: Callable) -> void:
	change.call()
	_send()


## A line of a card, starting with `word` ("When", "if") or else `mark`
## (an arrow for actions).
func _line(lines: VBoxContainer, word: StringName, mark := "   →") -> HBoxContainer:
	var row := HBoxContainer.new()
	lines.add_child(row)
	var label := Label.new()
	if word == &"":
		label.text = mark
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	else:
		label.text = word
	row.add_child(label)
	return row


func _labels(prefix: String, ids: Array) -> Array:
	return ids.map(func(id: StringName) -> String: return tr(prefix + String(id).to_upper()))


func _choice(row: HBoxContainer, labels: Array, selected: int, on_pick: Callable) -> OptionButton:
	var options := _options(row, labels)
	options.select(clampi(selected, 0, labels.size() - 1))
	options.item_selected.connect(on_pick)
	return options


func _number(row: HBoxContainer, values: Vector2i, value: int, tip: StringName, on_change: Callable) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = values.x
	spin.max_value = values.y
	spin.value = value
	spin.tooltip_text = tip
	spin.value_changed.connect(func(v: float) -> void: on_change.call(int(v)))
	row.add_child(spin)
	return spin


func _options(row: HBoxContainer, labels: Array, width := MENU_WIDTH) -> OptionButton:
	var options := OptionButton.new()
	options.fit_to_longest_item = false
	options.clip_text = true
	options.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	options.custom_minimum_size = Vector2(width, 0)
	options.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	options.focus_mode = Control.FOCUS_NONE
	for label: String in labels:
		options.add_item(label)
	row.add_child(options)
	return options


func _button(parent: Control, text: StringName, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button
