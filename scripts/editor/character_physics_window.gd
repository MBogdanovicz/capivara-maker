class_name CharacterPhysicsWindow
extends PopupPanel
## A drawn character's physics (CharacterArt.PHYSICS): every field shows the
## value the character plays with, which is the capybara's (the original's)
## until changed. A ready-made set (CharacterArt.PRESETS) fills them at once.
## Only the values that differ from the capybara's are stored, each change
## at once (one undo step each); Close only hides the window. The basic
## values come first; "Advanced" shows the rest, the jump tables included.

const CONTROL_WIDTH := 52
## The values scroll inside this height, so the window fits the screen.
const LIST_HEIGHT := 140

## Called with the values to store (only those that differ from the capybara's).
var on_apply: Callable

var _presets: OptionButton
var _advanced: CheckButton
var _more: VBoxContainer
## Value name -> SpinBox, or Array of SpinBox for a jump table.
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
		_presets.add_item("CHARACTER_PRESET_" + String(preset).to_upper())
	_presets.item_selected.connect(_use_preset)
	top.add_child(_presets)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, LIST_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var fields := VBoxContainer.new()
	scroll.add_child(fields)
	var basic := GridContainer.new()
	basic.columns = 4
	fields.add_child(basic)
	for name in CharacterArt.BASIC:
		_add_number(basic, name)
	_advanced = CheckButton.new()
	_advanced.text = &"CHARACTER_ADVANCED"
	_advanced.focus_mode = Control.FOCUS_NONE
	_advanced.toggled.connect(func(on: bool) -> void: _more.visible = on)
	fields.add_child(_advanced)
	_more = VBoxContainer.new()
	_more.hide()
	fields.add_child(_more)
	var grid := GridContainer.new()
	grid.columns = 4
	_more.add_child(grid)
	for name: StringName in CharacterArt.PHYSICS:
		if not name in CharacterArt.BASIC and not name in CharacterArt.TABLES:
			_add_number(grid, name)
	for name in CharacterArt.TABLES:
		_add_table(_more, name)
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
	return int((_fields[name] as SpinBox).value)


func _show(props: Dictionary) -> void:
	for name: StringName in _fields:
		var value: Variant = props.get(name, _base_value(name))
		if name in CharacterArt.TABLES:
			var spins: Array = _fields[name]
			for i in spins.size():
				(spins[i] as SpinBox).set_value_no_signal(value[i])
		else:
			(_fields[name] as SpinBox).set_value_no_signal(value)


## A ready-made set: the capybara's values with the preset's changes.
func _use_preset(index: int) -> void:
	if index == 0:
		return
	_show(CharacterArt.PRESETS.values()[index - 1])
	_apply()
	_presets.select(0)


func _apply() -> void:
	on_apply.call(values())
