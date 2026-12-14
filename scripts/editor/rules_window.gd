class_name RulesWindow
extends PopupPanel
## The rules of one drawn block (BlockRules): one row per rule, "when <event>"
## then "<action>" and what the action needs. Changes go out through
## `changed` as a whole new list (one undo step each).

## The rules after a change.
signal changed(rules: Array)
## The teleport spot of rule `index` should be picked on the map.
signal pick_requested(index: int)

var editor: LevelEditor

var _rules: Array = []
var _rows: VBoxContainer
var _add: Button


func _ready() -> void:
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.13, 0.13, 0.18)
	back.set_border_width_all(1)
	back.border_color = Color(0.4, 0.4, 0.5)
	back.set_content_margin_all(3)
	add_theme_stylebox_override(&"panel", back)
	var column := VBoxContainer.new()
	add_child(column)
	var title := Label.new()
	title.text = &"RULES_TITLE"
	column.add_child(title)
	var hint := Label.new()
	hint.text = &"RULES_HINT"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint.custom_minimum_size = Vector2(240, 0)
	hint.modulate = Color(1, 1, 1, 0.7)
	column.add_child(hint)
	# Eight rules do not fit the screen: they scroll.
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 120)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	_add = _button(buttons, &"RULES_ADD", func() -> void:
		_rules.append(BlockRules.new_rule())
		_send())
	_button(buttons, &"BLOCKS_CLOSE", hide)


## Shows `rules` (a copy is edited).
func open(rules: Array) -> void:
	show_rules(rules)
	popup_centered()


## Shows `rules` again (after an undo, or a picked spot) without moving.
func show_rules(rules: Array) -> void:
	_rules = rules.duplicate(true)
	for child in _rows.get_children():
		child.queue_free()
	for index in _rules.size():
		_rows.add_child(_row(index))
	_add.disabled = _rules.size() >= BlockRules.MAX_RULES
	size = Vector2i.ZERO  # Shrinks to fit when rows go away.


## Sets the teleport spot of rule `index`.
func set_spot(index: int, room_id: String, cell: Vector2i) -> void:
	if index < _rules.size():
		_rules[index].room = room_id
		_rules[index].cell = cell
		_send()


func _send() -> void:
	changed.emit(_rules.duplicate(true))


## One rule as two lines: the event (and delete), then the action and what it
## needs, so the window fits a phone's screen.
func _row(index: int) -> VBoxContainer:
	var rule: Dictionary = _rules[index]
	var lines := VBoxContainer.new()
	var top := HBoxContainer.new()
	lines.add_child(top)
	var row := HBoxContainer.new()
	lines.add_child(row)
	var arrow := Label.new()
	arrow.text = "   →"
	arrow.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row.add_child(arrow)
	var event := _options(top, BlockRules.EVENTS.map(func(e: StringName) -> String: return tr("RULES_EVENT_" + String(e).to_upper())))
	event.select(BlockRules.EVENTS.find(rule.event))
	event.item_selected.connect(func(i: int) -> void: _set_field(index, "event", BlockRules.EVENTS[i]))
	var action := _options(row, BlockRules.ACTIONS.map(func(a: StringName) -> String: return tr("RULES_ACTION_" + String(a).to_upper())))
	action.select(BlockRules.ACTIONS.find(rule.action))
	action.item_selected.connect(func(i: int) -> void: _set_action(index, BlockRules.ACTIONS[i]))
	match rule.action:
		&"teleport":
			var text := tr(&"RULES_PICK") if rule.room == "" else tr(&"RULES_SPOT") % [rule.room, rule.cell.x, rule.cell.y]
			var pick := _button(row, &"", func() -> void: pick_requested.emit(index))
			pick.text = text
			pick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			pick.tooltip_text = &"RULES_PICK_TIP"
		&"bounce", &"push", &"coins":
			var spin := SpinBox.new()
			spin.min_value = 1
			spin.max_value = BlockRules.MAX_COINS if rule.action == &"coins" else 3
			spin.value = rule.value
			spin.tooltip_text = &"RULES_COUNT_TIP" if rule.action == &"coins" else &"RULES_STRENGTH_TIP"
			spin.value_changed.connect(func(value: float) -> void: _set_field(index, "value", int(value)))
			row.add_child(spin)
		&"item":
			var items := _options(row, BlockIds.CONTENTS.map(func(c: StringName) -> String: return tr(EditorOverlay.item_name_key(c))))
			items.select(maxi(0, BlockIds.CONTENTS.find(rule.target)))
			items.item_selected.connect(func(i: int) -> void: _set_field(index, "target", BlockIds.CONTENTS[i]))
		&"turn_into":
			var ids := _turn_into_ids()
			var labels: Array = ids.map(func(id: StringName) -> String:
				return tr(&"RULES_NOTHING") if id == &"" else EditorOverlay.block_label(editor.level, id).get_slice(" (", 0))
			var blocks := _options(row, labels)
			blocks.select(maxi(0, ids.find(rule.target)))
			blocks.item_selected.connect(func(i: int) -> void: _set_field(index, "target", ids[i]))
	var remove := _button(top, &"✕", func() -> void:
		_rules.remove_at(index)
		_send())
	remove.tooltip_text = &"RULES_DELETE"
	return lines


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


func _set_field(index: int, key: String, value: Variant) -> void:
	_rules[index][key] = value
	_send()


## A new action starts from sensible values (an item needs one).
func _set_action(index: int, action: StringName) -> void:
	_rules[index].action = action
	_rules[index].value = clampi(_rules[index].value, 1, 3)
	_rules[index].target = &"base:guava" if action == &"item" else &""
	_send()


func _options(row: HBoxContainer, labels: Array) -> OptionButton:
	var options := OptionButton.new()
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
