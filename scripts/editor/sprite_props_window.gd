class_name SpritePropsWindow
extends PopupPanel
## A drawn sprite's properties (SpriteTweaks), like the original editor's
## Tweaker: every field shows the value the sprite plays with, which is its
## Model's until changed. OK stores only the values that differ from the
## Model, so a sprite follows its Model for the rest. Every change is stored
## at once (one undo step each); Close only hides the window.

const CONTROL_WIDTH := 64

## Called with the properties to store (only those that differ from the Model).
var on_apply: Callable
## The level's drawn forms (FormArt), for a "form" property.
var forms := {}

var _model: StringName = &""
## Yes/no properties (check boxes, two per row).
var _checks: GridContainer
## Number properties (label and spin box, two per row).
var _numbers: GridContainer
## Property name -> CheckBox or SpinBox.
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
	var title := Label.new()
	title.text = &"SPRITES_PROPS_TITLE"
	title.tooltip_text = &"SPRITES_PROPS_HINT"
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(title)
	_checks = GridContainer.new()
	_checks.columns = 2
	column.add_child(_checks)
	_numbers = GridContainer.new()
	_numbers.columns = 4
	column.add_child(_numbers)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	var reset := Button.new()
	reset.text = &"SPRITES_PROPS_RESET"
	reset.tooltip_text = &"SPRITES_PROPS_RESET_TIP"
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


## Shows the properties of a sprite with Model `model` and stored `props`.
func open(model: StringName, props: Dictionary) -> void:
	_model = model
	for grid: GridContainer in [_checks, _numbers]:
		for child in grid.get_children():
			grid.remove_child(child)
			child.queue_free()
	_fields.clear()
	for name: StringName in SpriteTweaks.used(model):
		var spec: Array = SpriteTweaks.PROPS[name]
		var key := "SPRITES_PROP_" + String(name).to_upper()
		var field: Control
		if spec[0] == "bool":
			var check := CheckBox.new()
			check.text = key
			check.toggled.connect(func(_on: bool) -> void: _apply())
			_checks.add_child(check)
			field = check
		elif spec[0] == "enum" or spec[0] == "form":
			var label := Label.new()
			label.text = key
			label.tooltip_text = key + "_TIP"
			label.mouse_filter = Control.MOUSE_FILTER_PASS
			_numbers.add_child(label)
			var menu := OptionButton.new()
			if spec[0] == "form":
				# The level's forms by name ("" = none chosen yet).
				var ids: Array = [&""] + forms.keys()
				menu.set_meta(&"ids", ids)
				menu.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
				for id: StringName in ids:
					menu.add_item(forms[id].name if forms.has(id) else tr(&"SPRITES_PROP_FORM_NONE"))
			else:
				for choice: StringName in spec[1]:
					menu.add_item(key + "_" + String(choice).to_upper())
			menu.item_selected.connect(func(_index: int) -> void: _apply())
			_numbers.add_child(menu)
			field = menu
		else:
			var label := Label.new()
			label.text = key
			label.tooltip_text = key + "_TIP"
			label.mouse_filter = Control.MOUSE_FILTER_PASS
			_numbers.add_child(label)
			var spin := SpinBox.new()
			spin.min_value = spec[1]
			spin.max_value = spec[2]
			spin.custom_minimum_size = Vector2(CONTROL_WIDTH, 0)
			spin.value_changed.connect(func(_value: float) -> void: _apply())
			_numbers.add_child(spin)
			field = spin
		field.tooltip_text = key + "_TIP"
		_fields[name] = field
	_show(props)
	reset_size()
	popup_centered()


## The fields' values that differ from the Model's.
func props() -> Dictionary:
	var model_values := SpriteTweaks.defaults(_model)
	var out := {}
	for name: StringName in _fields:
		var field: Control = _fields[name]
		var value: Variant = _value_of(field)
		if value != model_values.get(name):
			out[name] = value
	return out


func _show(props_now: Dictionary) -> void:
	var model_values := SpriteTweaks.defaults(_model)
	for name: StringName in _fields:
		var value: Variant = props_now.get(name, model_values.get(name))
		var field: Control = _fields[name]
		if field is CheckBox:
			(field as CheckBox).set_pressed_no_signal(value)
		elif field.has_meta(&"ids"):
			(field as OptionButton).select(maxi(0, (field.get_meta(&"ids") as Array).find(value)))
		elif field is OptionButton:
			(field as OptionButton).select(value)
		else:
			(field as SpinBox).set_value_no_signal(value)


static func _value_of(field: Control) -> Variant:
	if field is CheckBox:
		return (field as CheckBox).button_pressed
	if field.has_meta(&"ids"):
		return field.get_meta(&"ids")[maxi(0, (field as OptionButton).selected)]
	if field is OptionButton:
		return (field as OptionButton).selected
	return int((field as SpinBox).value)


func _apply() -> void:
	on_apply.call(props())
