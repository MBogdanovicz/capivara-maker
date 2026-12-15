class_name SpritePropsWindow
extends PopupPanel
## A drawn sprite's properties (SpriteTweaks), like the original editor's
## Tweaker: every field shows the value the sprite plays with, which is its
## Model's until changed. OK stores only the values that differ from the
## Model, so a sprite follows its Model for the rest.

const CONTROL_WIDTH := 64

## Called with the properties to store (only those that differ from the Model).
var on_apply: Callable

var _model: StringName = &""
var _grid: GridContainer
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
	_grid = GridContainer.new()
	_grid.columns = 2
	column.add_child(_grid)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	var reset := Button.new()
	reset.text = &"SPRITES_PROPS_RESET"
	reset.tooltip_text = &"SPRITES_PROPS_RESET_TIP"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(func() -> void: _show({}))
	buttons.add_child(reset)
	var ok := Button.new()
	ok.text = &"EDITOR_OK"
	ok.focus_mode = Control.FOCUS_NONE
	ok.pressed.connect(_apply)
	buttons.add_child(ok)


## Shows the properties of a sprite with Model `model` and stored `props`.
func open(model: StringName, props: Dictionary) -> void:
	_model = model
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_fields.clear()
	for name: StringName in SpriteTweaks.used(model):
		var spec: Array = SpriteTweaks.PROPS[name]
		var key := "SPRITES_PROP_" + String(name).to_upper()
		var label := Label.new()
		label.text = key
		label.tooltip_text = key + "_TIP"
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		_grid.add_child(label)
		var field: Control
		if spec[0] == "bool":
			field = CheckBox.new()
		else:
			var spin := SpinBox.new()
			spin.min_value = spec[1]
			spin.max_value = spec[2]
			field = spin
		field.custom_minimum_size = Vector2(CONTROL_WIDTH, 0)
		field.tooltip_text = key + "_TIP"
		_grid.add_child(field)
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
		var value: Variant = (field as CheckBox).button_pressed if field is CheckBox else int((field as SpinBox).value)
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
		else:
			(field as SpinBox).set_value_no_signal(value)


func _apply() -> void:
	hide()
	on_apply.call(props())
