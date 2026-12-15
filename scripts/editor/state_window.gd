class_name StateWindow
extends PopupPanel
## The level state (LevelState): its switches (with their start, on or off,
## and whether they are pack flags),
## counters (with their start value) and timers, each with a name the rule
## cards show. Only the last one of a list can be removed, so the rules that
## point at the others keep their meaning. Each change is one undo step.

var editor: LevelEditor

var _rows: VBoxContainer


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
	title.text = &"STATE_TITLE"
	column.add_child(title)
	var hint := Label.new()
	hint.text = &"STATE_HINT"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint.custom_minimum_size = Vector2(240, 0)
	hint.modulate = Color(1, 1, 1, 0.7)
	column.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 120)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	var close := Button.new()
	close.text = &"BLOCKS_CLOSE"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	column.add_child(close)
	editor.changed.connect(func() -> void:
		if visible:
			_fill())


func open() -> void:
	_fill()
	popup_centered()


func _fill() -> void:
	for child in _rows.get_children():
		child.queue_free()
	for kind in LevelState.KINDS:
		var heading := Label.new()
		heading.text = "STATE_" + kind.to_upper()
		_rows.add_child(heading)
		var entries: Array = editor.level.state[kind]
		for i in entries.size():
			_rows.add_child(_row(kind, i, i == entries.size() - 1))
		var add := Button.new()
		add.text = "STATE_ADD_" + kind.to_upper()
		add.focus_mode = Control.FOCUS_NONE
		add.disabled = entries.size() >= LevelState.limit_of(kind)
		add.pressed.connect(func() -> void: _add(kind))
		_rows.add_child(add)


func _row(kind: String, index: int, last: bool) -> HBoxContainer:
	var entry: Dictionary = editor.level.state[kind][index]
	var row := HBoxContainer.new()
	var number := Label.new()
	number.text = "#%d" % (index + 1)
	number.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row.add_child(number)
	var title := LineEdit.new()
	title.max_length = LevelState.MAX_NAME
	title.text = entry.name
	title.custom_minimum_size = Vector2(100, 0)
	title.text_submitted.connect(func(_text: String) -> void: title.release_focus())
	title.focus_exited.connect(func() -> void: _set_entry(kind, index, "name", title.text.strip_edges()))
	row.add_child(title)
	if kind == "switches":
		var on := CheckBox.new()
		on.text = &"STATE_STARTS_ON"
		on.focus_mode = Control.FOCUS_NONE
		on.button_pressed = entry.on
		on.toggled.connect(func(value: bool) -> void: _set_entry(kind, index, "on", value))
		row.add_child(on)
		var pack := CheckBox.new()
		pack.text = &"STATE_PACK"
		pack.tooltip_text = &"STATE_PACK_TIP"
		pack.focus_mode = Control.FOCUS_NONE
		pack.button_pressed = entry.get("pack", false)
		pack.toggled.connect(func(value: bool) -> void: _set_entry(kind, index, "pack", value))
		row.add_child(pack)
	elif kind == "counters":
		var start := SpinBox.new()
		start.min_value = -LevelState.COUNTER_LIMIT
		start.max_value = LevelState.COUNTER_LIMIT
		start.value = entry.value
		start.tooltip_text = &"STATE_START_TIP"
		start.value_changed.connect(func(value: float) -> void: _set_entry(kind, index, "value", int(value)))
		row.add_child(start)
	if last:
		var remove := Button.new()
		remove.text = "✕"
		remove.focus_mode = Control.FOCUS_NONE
		remove.tooltip_text = &"STATE_REMOVE_TIP"
		remove.pressed.connect(func() -> void: editor.edit_level(func() -> void: editor.level.state[kind].pop_back()))
		row.add_child(remove)
	return row


func _add(kind: String) -> void:
	var entries: Array = editor.level.state[kind]
	var entry_name := tr("STATE_DEFAULT_" + kind.to_upper()) % (entries.size() + 1)
	editor.edit_level(func() -> void: editor.level.state[kind].append(LevelState.new_entry(kind, entry_name)))


func _set_entry(kind: String, index: int, key: String, value: Variant) -> void:
	var entries: Array = editor.level.state[kind]
	if index < entries.size() and entries[index].get(key, false) != value:
		editor.edit_level(func() -> void:
			if key == "pack" and not value:
				editor.level.state[kind][index].erase(key)
			else:
				editor.level.state[kind][index][key] = value)
