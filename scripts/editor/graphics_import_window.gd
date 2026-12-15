class_name GraphicsImportWindow
extends Window
## Brings pixel art made for the original's level editors (SNES graphics)
## into a drawing: open a GFX/ExGFX ".bin" sheet and, if wanted, a ".pal" palette
## (SnesGraphics), or a ".zip" holding them (its .bin and .pal files are
## listed; a credits or readme text fills the credits), pick the palette row, drag over whole 8 x 8 tiles of the
## sheet and paste them into the shown frame at a spot, mirrored or not,
## optionally taking the row's 15 colors as the drawing's colors. Pasting
## erases the frame first, unless "Keep drawing" is on (to put a pose
## together from pieces). The window stays open after pasting (a window,
## not a popup that closes when focus moves) until Close. The original author must be
## credited: Paste only works with the credits filled in, and they are kept
## with the drawing (its "credits").

const SHEET_VIEW := Vector2(140, 136)
const SPIN_WIDTH := 52
## Longest credit line kept.
const MAX_CREDIT := 120
## Zip entries read at most (bytes each).
const MAX_ENTRY := 1 << 20

## Called with (pixels: PackedByteArray, size: Vector2i, offset: Vector2i,
## colors: PackedColorArray, empty to keep the drawing's colors, credit: String,
## keep: bool, true to lay the tiles over what is drawn instead of erasing it).
var on_paste: Callable
## The largest drawing it pastes into (pixels).
var drawing_size := Vector2i(32, 32)

var _tiles: Array[PackedByteArray] = []
var _palette := SnesGraphics.gray_palette()
## Selected tiles (in tiles).
var _cells := Rect2i(0, 0, 2, 2)
var _drag_from := Vector2i(-1, -1)
var _sheet: TextureRect
var _status: Label
var _row: SpinBox
var _x: SpinBox
var _y: SpinBox
var _flip: CheckBox
var _colors: CheckBox
var _keep: CheckBox
var _dialog: FileDialog
var _credit: LineEdit
var _paste: Button
## An opened zip: its .bin and .pal entries (name -> bytes).
var _zip_bins := {}
var _zip_pals := {}
var _bin_menu: OptionButton
var _pal_menu: OptionButton


func _ready() -> void:
	title = tr(&"LM_IMPORT_TITLE")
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
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = SHEET_VIEW
	row.add_child(scroll)
	_sheet = TextureRect.new()
	_sheet.stretch_mode = TextureRect.STRETCH_KEEP
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.gui_input.connect(_on_sheet_input)
	_sheet.draw.connect(_draw_selection)
	scroll.add_child(_sheet)
	var side := VBoxContainer.new()
	row.add_child(side)
	_dialog = FileDialog.new()
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.filters = ["*.zip, *.bin, *.pal"]
	_dialog.use_native_dialog = true
	_dialog.file_selected.connect(open_file)
	add_child(_dialog)
	_button(side, &"LM_IMPORT_OPEN", _dialog.popup_centered_ratio.bind(0.9)).tooltip_text = tr(&"LM_IMPORT_OPEN_TIP") + "\n\n" + tr(&"LM_IMPORT_HINT")
	var entries := HBoxContainer.new()
	side.add_child(entries)
	_bin_menu = _entry_menu(entries, func(index: int) -> void: load_sheet(_zip_bins.values()[index]))
	_pal_menu = _entry_menu(entries, func(index: int) -> void: load_palette(_zip_pals.values()[index]))
	_status = Label.new()
	_status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	side.add_child(_status)
	var grid := GridContainer.new()
	grid.columns = 4
	side.add_child(grid)
	_row = _spin(grid, &"LM_IMPORT_ROW", 0, SnesGraphics.ROW_COLORS - 1)
	_row.value = 8  # The player's and most sprites' first palette row.
	_row.value_changed.connect(func(_value: float) -> void: _show_sheet())
	grid.add_child(Control.new())
	grid.add_child(Control.new())
	_x = _spin(grid, &"LM_IMPORT_X", -31, 31)
	_y = _spin(grid, &"LM_IMPORT_Y", -31, 31)
	var checks := GridContainer.new()
	checks.columns = 2
	side.add_child(checks)
	_flip = CheckBox.new()
	_flip.text = &"LM_IMPORT_FLIP"
	_flip.focus_mode = Control.FOCUS_NONE
	checks.add_child(_flip)
	_colors = CheckBox.new()
	_colors.text = &"LM_IMPORT_COLORS"
	_colors.tooltip_text = &"LM_IMPORT_COLORS_TIP"
	_colors.focus_mode = Control.FOCUS_NONE
	_keep = CheckBox.new()
	_keep.text = &"LM_IMPORT_KEEP"
	_keep.tooltip_text = &"LM_IMPORT_KEEP_TIP"
	_keep.focus_mode = Control.FOCUS_NONE
	checks.add_child(_keep)
	side.add_child(_colors)
	_credit = LineEdit.new()
	_credit.placeholder_text = &"LM_IMPORT_CREDIT"
	_credit.tooltip_text = &"LM_IMPORT_CREDIT_TIP"
	_credit.max_length = MAX_CREDIT
	_credit.text_changed.connect(func(_text: String) -> void: _show_status())
	side.add_child(_credit)
	var buttons := HBoxContainer.new()
	side.add_child(buttons)
	_paste = _button(buttons, &"LM_IMPORT_PASTE", paste)
	_paste.tooltip_text = &"LM_IMPORT_PASTE_TIP"
	_button(buttons, &"BLOCKS_CLOSE", hide)
	_show_sheet()


## Opens the window for a drawing of `size` pixels.
func open(size: Vector2i) -> void:
	drawing_size = size
	_x.max_value = size.x - 1
	_y.max_value = size.y - 1
	_show_sheet()
	reset_size()
	popup_centered()


## Opens a .zip, .bin or .pal file.
func open_file(path: String) -> void:
	match path.get_extension().to_lower():
		"zip":
			open_zip(path)
		"pal":
			load_palette(FileAccess.get_file_as_bytes(path))
		_:
			load_sheet(FileAccess.get_file_as_bytes(path))
			_read_credits_beside(path)


## Lists a zip's .bin and .pal files (shows the first of each) and fills the
## credits from its credits/readme text, if any. False when it has no sheet.
func open_zip(path: String) -> bool:
	_zip_bins.clear()
	_zip_pals.clear()
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		_status.text = tr(&"LM_IMPORT_BAD_ZIP")
		return false
	for name in zip.get_files():
		var lower := name.to_lower()
		if lower.ends_with("/") or lower.contains(".."):
			continue
		var data := zip.read_file(name)
		if data.size() > MAX_ENTRY:
			continue
		if lower.ends_with(".bin"):
			_zip_bins[name] = data
		elif lower.ends_with(".pal"):
			_zip_pals[name] = data
		elif lower.ends_with(".txt") and (lower.contains("credit") or lower.contains("readme")):
			fill_credit(data.get_string_from_utf8())
	zip.close()
	for pair: Array in [[_bin_menu, _zip_bins], [_pal_menu, _zip_pals]]:
		var menu: OptionButton = pair[0]
		menu.clear()
		for name: String in pair[1]:
			menu.add_item(name)
		menu.visible = menu.item_count > 0
	if not _zip_pals.is_empty():
		load_palette(_zip_pals.values()[0])
	return load_sheet(_zip_bins.values()[0]) if not _zip_bins.is_empty() else false


## Fills the credits from a credits text (its first lines, joined), unless
## the creator already wrote them.
func fill_credit(text: String) -> void:
	if _credit.text.strip_edges() != "":
		return
	var lines := Array(text.split("\n", false)).map(func(line: String) -> String: return line.strip_edges())
	_credit.text = " / ".join(lines.filter(func(line: String) -> bool: return line != "")).left(MAX_CREDIT)
	_show_status()


## The credit typed for what is pasted.
func credit() -> String:
	return _credit.text.strip_edges()


## Shows a GFX sheet from its bytes; false when it holds no tiles.
func load_sheet(data: PackedByteArray) -> bool:
	_tiles = SnesGraphics.decode_4bpp(data)
	_cells = Rect2i(0, 0, 2, 2)
	_show_sheet()
	return not _tiles.is_empty()


## Uses a palette from its bytes; false when it is not one.
func load_palette(data: PackedByteArray) -> bool:
	var colors := SnesGraphics.read_palette(data)
	if colors.is_empty():
		_status.text = tr(&"LM_IMPORT_BAD_PAL")
		return false
	_palette = colors
	_show_sheet()
	return true


## Selects whole tiles (for tests and the mouse).
func select(cells: Rect2i) -> void:
	var limit := drawing_size / SnesGraphics.TILE
	_cells = Rect2i(cells.position, cells.size.clamp(Vector2i.ONE, limit))
	_sheet.queue_redraw()
	_show_status()


## Pastes the selection into the drawing (only with the credits filled in).
func paste() -> void:
	if _tiles.is_empty() or credit() == "":
		return
	var pixels := SnesGraphics.cut(_tiles, _cells, _flip.button_pressed)
	var colors := SnesGraphics.row_colors(_palette, int(_row.value)) if _colors.button_pressed else PackedColorArray()
	on_paste.call(pixels, _cells.size * SnesGraphics.TILE, Vector2i(int(_x.value), int(_y.value)), colors, credit(), _keep.button_pressed)


func _show_sheet() -> void:
	if _sheet == null:
		return
	_sheet.texture = ImageTexture.create_from_image(SnesGraphics.sheet_image(_tiles, _palette, int(_row.value))) if not _tiles.is_empty() else null
	_sheet.queue_redraw()
	_show_status()


func _show_status() -> void:
	if _paste != null:
		_paste.disabled = _tiles.is_empty() or credit() == ""
	if _tiles.is_empty():
		_status.text = tr(&"LM_IMPORT_NO_GFX")
	else:
		_status.text = tr(&"LM_IMPORT_STATUS") % [_tiles.size(), _cells.size.x * SnesGraphics.TILE, _cells.size.y * SnesGraphics.TILE]


func _on_sheet_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		var cell := Vector2i(button.position) / SnesGraphics.TILE
		if button.pressed:
			_drag_from = cell
			select(Rect2i(cell, Vector2i.ONE))
		else:
			_drag_from = Vector2i(-1, -1)
	elif motion != null and _drag_from.x >= 0:
		var cell := Vector2i(motion.position) / SnesGraphics.TILE
		var start := Vector2i(mini(cell.x, _drag_from.x), mini(cell.y, _drag_from.y))
		select(Rect2i(start, (cell - _drag_from).abs() + Vector2i.ONE))


func _draw_selection() -> void:
	if _tiles.is_empty():
		return
	var rect := Rect2(_cells.position * SnesGraphics.TILE, _cells.size * SnesGraphics.TILE)
	_sheet.draw_rect(rect, Color(1, 0.85, 0.2), false, 1.0)


## A credits or readme text next to an opened .bin fills the credits.
func _read_credits_beside(path: String) -> void:
	var folder := path.get_base_dir()
	for name in DirAccess.get_files_at(folder):
		var lower := name.to_lower()
		if lower.ends_with(".txt") and (lower.contains("credit") or lower.contains("readme")):
			fill_credit(FileAccess.get_file_as_string(folder.path_join(name)).left(MAX_ENTRY))
			return


func _entry_menu(parent: Control, picked: Callable) -> OptionButton:
	var menu := OptionButton.new()
	menu.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	menu.focus_mode = Control.FOCUS_NONE
	menu.fit_to_longest_item = false
	menu.clip_text = true
	menu.custom_minimum_size = Vector2(60, 0)
	menu.item_selected.connect(picked)
	menu.hide()
	parent.add_child(menu)
	return menu


func _spin(grid: GridContainer, key: StringName, low: int, high: int) -> SpinBox:
	var label := Label.new()
	label.text = key
	label.tooltip_text = String(key) + "_TIP"
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	grid.add_child(label)
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.custom_minimum_size = Vector2(SPIN_WIDTH, 0)
	spin.tooltip_text = String(key) + "_TIP"
	grid.add_child(spin)
	return spin


func _button(parent: Control, text: StringName, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button
