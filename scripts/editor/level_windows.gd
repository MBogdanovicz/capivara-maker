class_name LevelWindows
extends Node
## The editor's level windows: level settings (name, time), the shown room's
## size and the gameplay rules (GameRules). Built in code like the panel.

const MIN_HEIGHT := 14
const SCREEN_CELLS := RoomData.SCREEN / RoomData.TILE

var editor: LevelEditor

var _header: PopupPanel
var _name: LineEdit
var _time: SpinBox
var _room_window: PopupPanel
var _room_title: Label
var _width: SpinBox
var _height: SpinBox
var _rules: PopupPanel
var _rule_boxes: Dictionary = {}


func _ready() -> void:
	_build_header()
	_build_room_window()
	_build_rules()


func show_header() -> void:
	_name.text = editor.level.name
	_time.value = editor.level.time
	_header.popup_centered()


func show_room_size() -> void:
	var room := editor.room
	_room_title.text = tr(&"EDITOR_ROOM_SIZE_TITLE") % room.id
	_width.value = ceili(float(room.width) / SCREEN_CELLS)
	_height.value = room.height
	_room_window.popup_centered()


func show_rules() -> void:
	for key: String in _rule_boxes:
		(_rule_boxes[key] as CheckBox).set_pressed_no_signal(GameRules.value(editor.level.options, key))
	_rules.popup_centered()


func _apply_header() -> void:
	_header.hide()
	editor.set_header(_name.text.strip_edges().left(LevelFormat.MAX_NAME), int(_time.value))


## The width only changes when its screens changed, so rooms that are not
## whole screens wide keep their width.
func _apply_room_size() -> void:
	_room_window.hide()
	var room := editor.room
	var width := room.width
	if int(_width.value) != ceili(float(room.width) / SCREEN_CELLS):
		width = int(_width.value) * SCREEN_CELLS
	var height := int(_height.value)
	if width * height > LevelFormat.MAX_CELLS:
		height = LevelFormat.MAX_CELLS / width
	editor.set_room_size(width, height)


func _build_header() -> void:
	_header = PopupPanel.new()
	add_child(_header)
	var column := VBoxContainer.new()
	_header.add_child(column)
	var title := Label.new()
	title.text = &"EDITOR_HEADER_TITLE"
	column.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 2
	column.add_child(grid)
	_name = LineEdit.new()
	_name.custom_minimum_size = Vector2(140, 0)
	_name.max_length = LevelFormat.MAX_NAME
	_row(grid, &"EDITOR_LEVEL_NAME", _name)
	_time = _spin(grid, &"EDITOR_TIME", 0, LevelFormat.MAX_TIME)
	_time.tooltip_text = &"EDITOR_TIME_TIP"
	var ok := Button.new()
	ok.text = &"EDITOR_OK"
	ok.pressed.connect(_apply_header)
	column.add_child(ok)


func _build_room_window() -> void:
	_room_window = PopupPanel.new()
	add_child(_room_window)
	var column := VBoxContainer.new()
	_room_window.add_child(column)
	_room_title = Label.new()
	_room_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	column.add_child(_room_title)
	var grid := GridContainer.new()
	grid.columns = 2
	column.add_child(grid)
	_width = _spin(grid, &"EDITOR_WIDTH", 1, LevelFormat.MAX_WIDTH / SCREEN_CELLS)
	_width.tooltip_text = &"EDITOR_WIDTH_TIP"
	_height = _spin(grid, &"EDITOR_HEIGHT", MIN_HEIGHT, LevelFormat.MAX_HEIGHT)
	_height.tooltip_text = &"EDITOR_HEIGHT_TIP"
	var ok := Button.new()
	ok.text = &"EDITOR_OK"
	ok.pressed.connect(_apply_room_size)
	column.add_child(ok)


func _build_rules() -> void:
	_rules = PopupPanel.new()
	add_child(_rules)
	var column := VBoxContainer.new()
	_rules.add_child(column)
	var title := Label.new()
	title.text = &"EDITOR_RULES_TITLE"
	column.add_child(title)
	for key: String in GameRules.OPTIONS:
		var box := CheckBox.new()
		box.text = GameRules.OPTIONS[key][0]
		box.tooltip_text = GameRules.OPTIONS[key][1]
		box.toggled.connect(func(on: bool) -> void: editor.set_option(key, on))
		column.add_child(box)
		_rule_boxes[key] = box
	var hint := Label.new()
	hint.text = &"EDITOR_RULES_HINT"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint.custom_minimum_size = Vector2(200, 0)
	column.add_child(hint)


func _spin(grid: GridContainer, label: StringName, low: int, high: int) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	_row(grid, label, spin)
	return spin


static func _row(grid: GridContainer, label: StringName, field: Control) -> void:
	var text := Label.new()
	text.text = label
	grid.add_child(text)
	grid.add_child(field)
