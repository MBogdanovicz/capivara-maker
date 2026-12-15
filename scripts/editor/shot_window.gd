class_name ShotWindow
extends PopupPanel
## A drawn form's shot (FormArt "shot"): on or off, the drawn sprite it shows
## and its values (FormArt.SHOT), starting from the ember's. Ready-made shots
## fill the fields. Every change is stored at once; Close only hides it.

const CONTROL_WIDTH := 52

## Called with the shot to store (empty: no shot of its own).
var on_apply: Callable
## The level's drawn sprites, for the art menu.
var sprites := {}

var _on: CheckBox
var _presets: OptionButton
var _sprite: OptionButton
var _sprite_ids: Array[StringName] = []
var _checks: GridContainer
var _numbers: GridContainer
## Value name -> CheckBox, SpinBox or OptionButton.
var _fields := {}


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
	_on = CheckBox.new()
	_on.text = &"SHOT_ON"
	_on.tooltip_text = &"SHOT_ON_TIP"
	_on.focus_mode = Control.FOCUS_NONE
	_on.toggled.connect(func(_on_now: bool) -> void: _apply())
	top.add_child(_on)
	_presets = OptionButton.new()
	_presets.tooltip_text = &"SHOT_PRESET_TIP"
	_presets.focus_mode = Control.FOCUS_NONE
	_presets.add_item(&"SHOT_PRESET")
	for preset: StringName in FormArt.SHOT_PRESETS:
		_presets.add_item("SHOT_PRESET_" + String(preset).to_upper())
	_presets.item_selected.connect(func(index: int) -> void:
		if index > 0:
			_use_preset(FormArt.SHOT_PRESETS.keys()[index - 1])
		_presets.select(0))
	top.add_child(_presets)
	var art := HBoxContainer.new()
	column.add_child(art)
	art.add_child(_label("SHOT_SPRITE"))
	_sprite = OptionButton.new()
	_sprite.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_sprite.focus_mode = Control.FOCUS_NONE
	_sprite.tooltip_text = tr(&"SHOT_SPRITE_TIP")
	_sprite.custom_minimum_size.x = 96
	_sprite.fit_to_longest_item = false
	_sprite.clip_text = true
	_sprite.item_selected.connect(func(_index: int) -> void: _apply())
	art.add_child(_sprite)
	_numbers = GridContainer.new()
	_numbers.columns = 4
	column.add_child(_numbers)
	_checks = GridContainer.new()
	_checks.columns = 2
	column.add_child(_checks)
	for name: StringName in FormArt.SHOT:
		var spec: Array = FormArt.SHOT[name]
		var key := "SHOT_" + String(name).to_upper()
		if spec[0] == "bool":
			var check := CheckBox.new()
			check.text = key
			check.tooltip_text = key + "_TIP"
			check.focus_mode = Control.FOCUS_NONE
			check.toggled.connect(func(_now: bool) -> void: _apply())
			_checks.add_child(check)
			_fields[name] = check
		elif spec[0] == "enum":
			_numbers.add_child(_label(key))
			var menu := OptionButton.new()
			menu.tooltip_text = key + "_TIP"
			menu.focus_mode = Control.FOCUS_NONE
			for choice: StringName in spec[1]:
				menu.add_item(key + "_" + String(choice).to_upper())
			menu.item_selected.connect(func(_index: int) -> void: _apply())
			_numbers.add_child(menu)
			_fields[name] = menu
		else:
			_numbers.add_child(_label(key))
			var spin := SpinBox.new()
			spin.min_value = spec[1]
			spin.max_value = spec[2]
			spin.custom_minimum_size = Vector2(CONTROL_WIDTH, 0)
			spin.tooltip_text = key + "_TIP"
			spin.value_changed.connect(func(_value: float) -> void: _apply())
			_numbers.add_child(spin)
			_fields[name] = spin
	var close := Button.new()
	close.text = &"BLOCKS_CLOSE"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	column.add_child(close)


## Shows a form's stored shot.
func open(shot: Dictionary) -> void:
	_sprite_ids.assign([&""] + sprites.keys())
	_sprite.clear()
	for id in _sprite_ids:
		_sprite.add_item(sprites[id].name if sprites.has(id) else tr(&"SHOT_SPRITE_EMBER"))
	_show(shot)
	_presets.select(0)
	reset_size()
	popup_centered()


## The shot as stored: empty when off, else the art and the values that
## differ from the ember's.
func shot() -> Dictionary:
	if not _on.button_pressed:
		return {}
	var out := {"sprite": _sprite_ids[maxi(0, _sprite.selected)]}
	for name: StringName in _fields:
		var field: Control = _fields[name]
		var value: Variant
		if field is CheckBox:
			value = (field as CheckBox).button_pressed
		elif field is OptionButton:
			value = (field as OptionButton).selected
		else:
			value = int((field as SpinBox).value)
		if value != Ember.DEFAULT_SHOT[name]:
			out[name] = value
	return out


func _show(shot_now: Dictionary) -> void:
	_on.set_pressed_no_signal(not shot_now.is_empty())
	_sprite.select(maxi(0, _sprite_ids.find(shot_now.get("sprite", &""))))
	for name: StringName in _fields:
		var value: Variant = FormArt.shot_value(shot_now, name)
		var field: Control = _fields[name]
		if field is CheckBox:
			(field as CheckBox).set_pressed_no_signal(value)
		elif field is OptionButton:
			(field as OptionButton).select(value)
		else:
			(field as SpinBox).set_value_no_signal(value)


func _use_preset(preset: StringName) -> void:
	var values: Dictionary = (FormArt.SHOT_PRESETS[preset] as Dictionary).duplicate()
	values.sprite = _sprite_ids[maxi(0, _sprite.selected)]
	_show(values)
	_on.set_pressed_no_signal(true)
	_apply()


func _apply() -> void:
	on_apply.call(shot())


func _label(key: String) -> Label:
	var label := Label.new()
	label.text = key
	label.tooltip_text = key + "_TIP"
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	return label
