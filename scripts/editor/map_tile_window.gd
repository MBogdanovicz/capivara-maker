class_name MapTileWindow
extends Window
## Draws the pack's own map tiles (PackData.map_tiles): 16x16 pixels in one
## of the 8 map palettes of 15 colors, up to 8 animation frames. Like the
## fixed blocks, the ready-made tiles are never listed here: a new look is a
## new drawn tile.

const CANVAS_SIZE := 128
const SWATCH := 11

var editor: MapEditor

var _list: ItemList
var _name: LineEdit
var _canvas: PixelCanvas
var _frame_label: Label
var _speed: SpinBox
var _palette: OptionButton
var _swatches: Array[Button] = []
var _picker: ColorPickerButton
var _fields: Array[Control] = []
## Cell index of the tile shown (-1 = none).
var _tile := -1
var _frame := 0
## Color index painted (0 = transparent).
var _color := 1


func _ready() -> void:
	title = tr(&"MAP_TILES_TITLE")
	wrap_controls = true
	transient = true
	unresizable = true
	visible = false
	close_requested.connect(hide)
	var back := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.13, 0.18)
	style.set_content_margin_all(3)
	back.add_theme_stylebox_override(&"panel", style)
	add_child(back)
	var row := HBoxContainer.new()
	back.add_child(row)
	var left := VBoxContainer.new()
	row.add_child(left)
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(88, 110)
	_list.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_list.item_selected.connect(func(index: int) -> void: _show(OverworldDraw.READY_TILES + index))
	left.add_child(_list)
	var buttons := HBoxContainer.new()
	left.add_child(buttons)
	_button(buttons, &"BLOCKS_NEW", _add)
	_fields.append(_button(buttons, &"BLOCKS_DELETE", _remove))
	_name = LineEdit.new()
	_name.max_length = LevelFormat.MAX_NAME
	_name.custom_minimum_size.x = 88
	_name.text_changed.connect(func(text: String) -> void: _change("name", text, false))
	left.add_child(_name)
	_fields.append(_name)
	var middle := VBoxContainer.new()
	row.add_child(middle)
	_canvas = PixelCanvas.new()
	_canvas.custom_minimum_size = Vector2(CANVAS_SIZE, CANVAS_SIZE)
	_canvas.pixel_pressed.connect(_on_pixel)
	middle.add_child(_canvas)
	var frames := HBoxContainer.new()
	middle.add_child(frames)
	_fields.append(_button(frames, &"◀", func() -> void: _show_frame(_frame - 1)))
	_frame_label = Label.new()
	_frame_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	frames.add_child(_frame_label)
	_fields.append(_button(frames, &"▶", func() -> void: _show_frame(_frame + 1)))
	_fields.append(_button(frames, &"+", _add_frame))
	_fields.append(_button(frames, &"−", _remove_frame))
	_speed = SpinBox.new()
	_speed.min_value = 1
	_speed.max_value = BlockArt.MAX_SPEED
	_speed.tooltip_text = &"BLOCKS_SPEED_TIP"
	_speed.value_changed.connect(func(value: float) -> void: _change("speed", int(value), true))
	frames.add_child(_speed)
	_fields.append(_speed)
	var right := VBoxContainer.new()
	row.add_child(right)
	_palette = OptionButton.new()
	_palette.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	for p in BlockArt.PALETTES:
		_palette.add_item(tr(&"MAP_PALETTE") % (p + 1))
	_palette.item_selected.connect(func(index: int) -> void: _change("palette", index, true))
	right.add_child(_palette)
	_fields.append(_palette)
	var grid := GridContainer.new()
	grid.columns = 4
	right.add_child(grid)
	for i in BlockArt.COLORS + 1:
		var swatch := Button.new()
		swatch.custom_minimum_size = Vector2(SWATCH, SWATCH)
		swatch.focus_mode = Control.FOCUS_NONE
		swatch.toggle_mode = true
		swatch.pressed.connect(func() -> void: _pick(i))
		grid.add_child(swatch)
		_swatches.append(swatch)
	_picker = ColorPickerButton.new()
	_picker.edit_alpha = false
	_picker.custom_minimum_size = Vector2(48, 12)
	_picker.tooltip_text = &"MAP_COLOR_TIP"
	_picker.color_changed.connect(_set_color)
	right.add_child(_picker)
	_fields.append(_picker)


func open(index := -1) -> void:
	popup_centered()
	_show(index if index >= OverworldDraw.READY_TILES else _first())


func _first() -> int:
	return OverworldDraw.READY_TILES if not editor.pack().map_tiles.is_empty() else -1


func _art() -> Dictionary:
	var at := _tile - OverworldDraw.READY_TILES
	var tiles := editor.pack().map_tiles
	return tiles[at] if at >= 0 and at < tiles.size() else {}


func _show(index: int) -> void:
	_tile = index
	var art := _art()
	_list.clear()
	var textures := OverworldDraw.tile_textures(editor.pack())
	for i in editor.pack().map_tiles.size():
		var tile: Dictionary = editor.pack().map_tiles[i]
		var icon := AtlasTexture.new()
		icon.atlas = textures[i]
		icon.region = Rect2(0, 0, BlockArt.SIZE, BlockArt.SIZE)
		_list.add_item(tile.name if tile.name != "" else tr(&"EDITOR_UNTITLED"), icon)
	for field in _fields:
		if field is BaseButton:
			(field as BaseButton).disabled = art.is_empty()
		elif field is LineEdit:
			(field as LineEdit).editable = not art.is_empty()
		elif field is SpinBox:
			(field as SpinBox).editable = not art.is_empty()
	_canvas.art = art
	if art.is_empty():
		_canvas.queue_redraw()
		return
	_list.select(_tile - OverworldDraw.READY_TILES)
	if _name.text != art.name:
		_name.text = art.name
	_speed.set_value_no_signal(art.speed)
	_palette.select(art.palette)
	_show_frame(_frame)
	_show_colors()


func _show_frame(frame: int) -> void:
	var art := _art()
	if art.is_empty():
		return
	_frame = clampi(frame, 0, (art.frames as Array).size() - 1)
	_frame_label.text = "%d/%d" % [_frame + 1, (art.frames as Array).size()]
	_canvas.frame = _frame
	_canvas.colors = editor.pack().map_palettes[art.palette]
	_canvas.queue_redraw()


func _show_colors() -> void:
	var colors := editor.pack().map_palettes[_art().get("palette", 0)]
	for i in _swatches.size():
		var box := StyleBoxFlat.new()
		box.bg_color = colors[i - 1] if i > 0 else Color(0.35, 0.35, 0.4)
		box.set_border_width_all(1 if i == _color else 0)
		box.border_color = Color.WHITE
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			_swatches[i].add_theme_stylebox_override(state, box)
		_swatches[i].set_pressed_no_signal(i == _color)
		_swatches[i].tooltip_text = tr(&"MAP_TRANSPARENT") if i == 0 else ""
	_picker.disabled = _color == 0 or _art().is_empty()
	if _color > 0:
		_picker.color = colors[_color - 1]


func _pick(index: int) -> void:
	_color = index
	_show_colors()


## Changes the picked color of the tile's palette (every tile using it).
func _set_color(color: Color) -> void:
	var art := _art()
	if art.is_empty() or _color == 0:
		return
	editor.pack().map_palettes[art.palette][_color - 1] = color
	_changed()
	_show_colors()


func _change(key: String, value: Variant, reshow: bool) -> void:
	var art := _art()
	if art.is_empty() or art[key] == value:
		return
	art[key] = value
	_changed()
	if reshow:
		_show(_tile)


func _on_pixel(pixel: Vector2i, erase: bool) -> void:
	var art := _art()
	if art.is_empty():
		return
	var frame: PackedByteArray = art.frames[_frame]
	frame[pixel.y * BlockArt.SIZE + pixel.x] = 0 if erase else _color
	art.frames[_frame] = frame
	_changed()
	_canvas.queue_redraw()


func _add() -> void:
	var index := editor.pack().add_map_tile(tr(&"MAP_NEW_TILE") % (editor.pack().map_tiles.size() + 1))
	if index >= 0:
		_frame = 0
		_changed()
		editor.select_tile(index)
		_show(index)


func _remove() -> void:
	if _art().is_empty():
		return
	editor.pack().remove_map_tile(_tile)
	_changed()
	editor.select_tile(0)
	_show(_first())


func _add_frame() -> void:
	var art := _art()
	if art.is_empty() or (art.frames as Array).size() >= BlockArt.MAX_FRAMES:
		return
	(art.frames as Array).insert(_frame + 1, (art.frames[_frame] as PackedByteArray).duplicate())
	_frame += 1
	_changed()
	_show(_tile)


func _remove_frame() -> void:
	var art := _art()
	if art.is_empty() or (art.frames as Array).size() <= 1:
		return
	(art.frames as Array).remove_at(_frame)
	_changed()
	_show(_tile)


func _changed() -> void:
	editor.pack().art_version += 1
	editor.art_changed()


func _button(parent: Control, text: StringName, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button
