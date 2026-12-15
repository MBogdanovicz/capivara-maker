class_name CharacterPhysicsWindow
extends PopupPanel
## A drawn character's physics (CharacterArt.PHYSICS): every field shows the
## value the character plays with, which is the capybara's (the original's)
## until changed. A ready-made set (CharacterArt.PRESETS) fills them at once.
## Only the values that differ from the capybara's are stored, each change
## at once (one undo step each); Close only hides the window. The basic
## values come first, then the abilities (on/off) and the new moves (with
## ready-made ones, added to the rest); "Advanced" shows the other values,
## the jump tables included.

const CONTROL_WIDTH := 52
## The values scroll inside this height, so the window fits the screen.
const LIST_HEIGHT := 140
## Ready-made new moves have menu ids from here (physics sets: 1..).
const MOVE_ID := 100

## Called with the values to store (only those that differ from the capybara's).
var on_apply: Callable

var _presets: OptionButton
## Value name -> SpinBox, CheckBox (abilities), or Array of SpinBox for a jump table.
var _fields := {}
var _base := PlayerPhysics.new()


func _ready() -> void:
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.13, 0.13, 0.18)
	back.set_border_width_all(1)
	back.border_color = Color(0.4, 0.4, 0.5)
	back.set_content_margin_all(3)
	add_theme_stylebox_override(&"panel", back)
	var column := VBoxContainer.new()
	add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	var title := Label.new()
	title.text = &"CHARACTER_PHYSICS_TITLE"
	title.tooltip_text = &"CHARACTER_PHYSICS_HINT"
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	top.add_child(title)
	_presets = OptionButton.new()
	_presets.tooltip_text = &"CHARACTER_PRESET_TIP"
	_presets.focus_mode = Control.FOCUS_NONE
	_presets.add_item(&"CHARACTER_PRESET")
	for preset: StringName in CharacterArt.PRESETS:
		_presets.add_item("CHARACTER_PRESET_" + String(preset).to_upper(), _presets.item_count)
	_presets.add_separator()
	for i in CharacterArt.MOVE_PRESETS.size():
		_presets.add_item("CHARACTER_MOVE_PRESET_" + String(CharacterArt.MOVE_PRESETS.keys()[i]).to_upper(), MOVE_ID + i)
	_presets.item_selected.connect(func(index: int) -> void: _use_preset(_presets.get_item_id(index)))
	top.add_child(_presets)
	# One tab per kind of value, so every section shows without scrolling far.
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(0, LIST_HEIGHT)
	column.add_child(tabs)
	var basic := _grid(_tab(tabs, "CHARACTER_TAB_BASIC"), 4)
	for name in CharacterArt.BASIC:
		_add_number(basic, name)
	var abilities := _tab(tabs, "CHARACTER_TAB_ABILITIES")
	var checks := _grid(abilities, 2)
	for name in CharacterArt.ABILITIES:
		var check := CheckBox.new()
		check.text = "CHARACTER_PHYSICS_" + String(name).to_upper()
		check.tooltip_text = check.text + "_TIP"
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(func(_on: bool) -> void: _apply())
		checks.add_child(check)
		_fields[name] = check
	var moves := _grid(abilities, 4)
	for name in CharacterArt.MOVES:
		_add_number(moves, name)
	var flight := _tab(tabs, "CHARACTER_TAB_FLIGHT")
	flight.add_child(_label("CHARACTER_FLIGHT"))
	var flight_grid := _grid(flight, 4)
	for name in CharacterArt.FLIGHT:
		_add_number(flight_grid, name)
	var more := _tab(tabs, "CHARACTER_TAB_ADVANCED")
	var grid := _grid(more, 4)
	for name: StringName in CharacterArt.PHYSICS:
		if not name in CharacterArt.BASIC + CharacterArt.TABLES + CharacterArt.MOVES + CharacterArt.FLIGHT:
			_add_number(grid, name)
	for name in CharacterArt.TABLES:
		_add_table(more, name)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	var reset := Button.new()
	reset.text = &"CHARACTER_PHYSICS_RESET"
	reset.tooltip_text = &"CHARACTER_PHYSICS_RESET_TIP"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(func() -> void:
		_show({})
		_apply())
	buttons.add_child(reset)
	var close := Button.new()
	close.text = &"BLOCKS_CLOSE"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	buttons.add_child(close)


## Shows the stored values `props` of a character.
func open(props: Dictionary) -> void:
	_show(props)
	_presets.select(0)
	reset_size()
	popup_centered()


## The fields' values that differ from the capybara's.
func values() -> Dictionary:
	var out := {}
	for name: StringName in _fields:
		var value: Variant = _value_of(name)
		if value != _base_value(name):
			out[name] = value
	return out


func _add_number(grid: GridContainer, name: StringName) -> void:
	var span: Array = CharacterArt.PHYSICS[name]
	var key := "CHARACTER_PHYSICS_" + String(name).to_upper()
	grid.add_child(_label(key))
	var spin := _spin(span, key)
	grid.add_child(spin)
	_fields[name] = spin


func _add_table(parent: VBoxContainer, name: StringName) -> void:
	var span: Array = CharacterArt.PHYSICS[name]
	var key := "CHARACTER_PHYSICS_" + String(name).to_upper()
	parent.add_child(_label(key))
	var row := GridContainer.new()
	row.columns = CharacterArt.TABLE_SIZE / 2
	parent.add_child(row)
	var spins: Array[SpinBox] = []
	for i in CharacterArt.TABLE_SIZE:
		var spin := _spin(span, key)
		row.add_child(spin)
		spins.append(spin)
	_fields[name] = spins


## A tab of `tabs` named `key`: a scrolling column of fields.
func _tab(tabs: TabContainer, key: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = key
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	tabs.set_tab_title(tabs.get_tab_count() - 1, key)
	var fields := VBoxContainer.new()
	scroll.add_child(fields)
	return fields


func _grid(parent: VBoxContainer, columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	parent.add_child(grid)
	return grid


func _label(key: String) -> Label:
	var label := Label.new()
	label.text = key
	label.tooltip_text = key + "_TIP"
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	return label


func _spin(span: Array, key: String) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = span[0]
	spin.max_value = span[1]
	spin.custom_minimum_size = Vector2(CONTROL_WIDTH, 0)
	spin.tooltip_text = key + "_TIP"
	spin.value_changed.connect(func(_value: float) -> void: _apply())
	return spin


func _base_value(name: StringName) -> Variant:
	var value: Variant = _base.get(name)
	return Array(value) if name in CharacterArt.TABLES else value


func _value_of(name: StringName) -> Variant:
	if name in CharacterArt.TABLES:
		return (_fields[name] as Array).map(func(spin: SpinBox) -> int: return int(spin.value))
	if _fields[name] is CheckBox:
		return (_fields[name] as CheckBox).button_pressed
	return int((_fields[name] as SpinBox).value)


func _show(props: Dictionary) -> void:
	for name: StringName in _fields:
		var value: Variant = props.get(name, _base_value(name))
		if name in CharacterArt.TABLES:
			var spins: Array = _fields[name]
			for i in spins.size():
				(spins[i] as SpinBox).set_value_no_signal(value[i])
		elif _fields[name] is CheckBox:
			(_fields[name] as CheckBox).set_pressed_no_signal(value)
		else:
			(_fields[name] as SpinBox).set_value_no_signal(value)


## A ready-made set (menu id): physics sets are the capybara's values with
## the set's changes; ready-made moves are added to the values shown.
func _use_preset(id: int) -> void:
	if id <= 0:
		return
	if id >= MOVE_ID:
		var now := values()
		now.merge(CharacterArt.MOVE_PRESETS.values()[id - MOVE_ID], true)
		_show(now)
	else:
		_show(CharacterArt.PRESETS.values()[id - 1])
	_apply()
	_presets.select(0)


func _apply() -> void:
	on_apply.call(values())
