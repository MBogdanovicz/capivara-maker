class_name PlatformWindow
extends PopupPanel
## The properties of a moving platform (MovingPlatform): a ready-made set
## (the original's falling platform and others) or the creator's own width,
## start, direction, speeds and delay. OK applies them as one undo step; new
## platforms get them too.

const CONTROL_WIDTH := 64

var editor: LevelEditor

var _cell := Vector2i.ZERO
var _preset: OptionButton
var _width: SpinBox
var _start: OptionButton
var _dir: OptionButton
var _speed: SpinBox
var _accel: SpinBox
var _max_speed: SpinBox
var _delay: SpinBox
var _solid_below: CheckBox
var _home: CheckBox
var _dip: SpinBox
var _rearm: CheckBox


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
	title.text = &"PLATFORM_TITLE"
	column.add_child(title)
	title.tooltip_text = &"PLATFORM_HINT"
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	_preset = OptionButton.new()
	_preset.add_item(&"PLATFORM_PRESET_CUSTOM")
	for preset: StringName in MovingPlatform.PRESETS:
		_preset.add_item("PLATFORM_PRESET_" + String(preset).to_upper())
	_preset.item_selected.connect(_use_preset)
	_preset.tooltip_text = &"PLATFORM_PRESET_TIP"
	column.add_child(_preset)
	var grid := GridContainer.new()
	grid.columns = 4
	column.add_child(grid)
	_width = _spin(1, MovingPlatform.MAX_WIDTH)
	_add(grid, &"PLATFORM_WIDTH", _width)
	_delay = _spin(0, MovingPlatform.MAX_DELAY)
	_add(grid, &"PLATFORM_DELAY", _delay)
	_start = _options("PLATFORM_START_", MovingPlatform.STARTS)
	_add(grid, &"PLATFORM_START", _start)
	_dir = _options("PLATFORM_DIR_", MovingPlatform.DIRS)
	_add(grid, &"PLATFORM_DIR", _dir)
	_speed = _spin(-MovingPlatform.MAX_SPEED, MovingPlatform.MAX_SPEED)
	_add(grid, &"PLATFORM_SPEED", _speed)
	_accel = _spin(-MovingPlatform.MAX_ACCEL, MovingPlatform.MAX_ACCEL)
	_add(grid, &"PLATFORM_ACCEL", _accel)
	_max_speed = _spin(0, MovingPlatform.MAX_SPEED)
	_add(grid, &"PLATFORM_MAX_SPEED", _max_speed)
	_solid_below = CheckBox.new()
	_solid_below.text = &"PLATFORM_SOLID_BELOW"
	_solid_below.tooltip_text = &"PLATFORM_SOLID_BELOW_TIP"
	_solid_below.toggled.connect(func(_on: bool) -> void: _edited())
	grid.add_child(_solid_below)
	_home = CheckBox.new()
	_home.text = &"PLATFORM_HOME"
	_home.tooltip_text = &"PLATFORM_HOME_TIP"
	_home.toggled.connect(func(_on: bool) -> void: _edited())
	column.add_child(_home)
	var more := GridContainer.new()
	more.columns = 4
	column.add_child(more)
	_dip = _spin(0, MovingPlatform.MAX_DIP)
	_add(more, &"PLATFORM_DIP", _dip)
	_rearm = CheckBox.new()
	_rearm.text = &"PLATFORM_REARM"
	_rearm.tooltip_text = &"PLATFORM_REARM_TIP"
	_rearm.toggled.connect(func(_on: bool) -> void: _edited())
	more.add_child(_rearm)
	var ok := Button.new()
	ok.text = &"EDITOR_OK"
	ok.focus_mode = Control.FOCUS_NONE
	ok.pressed.connect(_apply)
	column.add_child(ok)


## Shows the properties of the platform at `cell`.
func open(cell: Vector2i) -> void:
	_cell = cell
	var index := editor.room.sprite_index_at(cell)
	var props := MovingPlatform.clean_props(editor.room.sprites[index].get("props") if index >= 0 else editor.platform_props)
	_show(props)
	reset_size()
	popup_centered()


func props() -> Dictionary:
	return {
		"width": int(_width.value),
		"start": MovingPlatform.STARTS[_start.selected],
		"dir": MovingPlatform.DIRS[_dir.selected],
		"speed": int(_speed.value),
		"accel": int(_accel.value),
		"max_speed": int(_max_speed.value),
		"delay": int(_delay.value),
		"solid_below": _solid_below.button_pressed,
		"home": _home.button_pressed,
		"dip": int(_dip.value),
		"rearm": _rearm.button_pressed,
	}


func _show(props_now: Dictionary) -> void:
	_width.set_value_no_signal(props_now.width)
	_start.select(MovingPlatform.STARTS.find(props_now.start))
	_dir.select(MovingPlatform.DIRS.find(props_now.dir))
	_speed.set_value_no_signal(props_now.speed)
	_accel.set_value_no_signal(props_now.accel)
	_max_speed.set_value_no_signal(props_now.max_speed)
	_delay.set_value_no_signal(props_now.delay)
	_solid_below.set_pressed_no_signal(props_now.solid_below)
	_home.set_pressed_no_signal(props_now.home)
	_dip.set_value_no_signal(props_now.dip)
	_rearm.set_pressed_no_signal(props_now.rearm)
	_preset.select(MovingPlatform.PRESETS.values().find(props_now) + 1)


func _use_preset(index: int) -> void:
	if index > 0:
		_show(MovingPlatform.PRESETS.values()[index - 1])


## A changed field makes the set the creator's own (unless it still matches one).
func _edited() -> void:
	_preset.select(MovingPlatform.PRESETS.values().find(props()) + 1)


func _apply() -> void:
	hide()
	editor.set_platform(_cell, props())


func _add(grid: GridContainer, label_key: StringName, control: Control) -> void:
	var label := Label.new()
	label.text = label_key
	label.tooltip_text = label_key + "_TIP"
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	grid.add_child(label)
	control.custom_minimum_size = Vector2(CONTROL_WIDTH + (20 if control is OptionButton else 0), 0)
	grid.add_child(control)


func _spin(low: int, high: int) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.value_changed.connect(func(_value: float) -> void: _edited())
	return spin


func _options(prefix: String, names: Array[StringName]) -> OptionButton:
	var menu := OptionButton.new()
	menu.fit_to_longest_item = false
	menu.clip_text = true
	menu.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for item in names:
		menu.add_item(prefix + String(item).to_upper())
	menu.item_selected.connect(func(_index: int) -> void: _edited())
	return menu
