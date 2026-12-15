class_name MapEditorPanel
extends Control
## The map editor's controls: the Map menu (maps, new/remove submap, size,
## save), the tools, the palette (terrain tiles or spot kinds), the selected
## spot's link and the status line.

enum MapItem { NEW = 100, REMOVE, SIZE, SAVE }

var editor: MapEditor

var _map_menu: MenuButton
var _tool_buttons: Array[Button] = []
var _eraser: Button
var _palette: ItemList
## What the palette shows: [tool, art version].
var _palette_key: Array = []
var _draw_button: Button
var _tiles_window: MapTileWindow
var _models: Array[StringName] = []
var _spot_box: PanelContainer
var _spot_label: Label
var _spot_link: OptionButton
var _link_ids: Array[String] = []
var _reveal_menu: OptionButton
var _flag_menu: OptionButton
var _flag_names: Array[String] = []
## Exit per item of _reveal_menu (-1 = not painting).
var _reveal_exits: Array[int] = []
var _status: Label
var _size_window: PopupPanel
var _width: SpinBox
var _height: SpinBox
var _message := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = EditorPanel.make_theme()
	_build_bar()
	_build_side()
	_build_size_window()
	editor.changed.connect(_refresh)
	_refresh()


func _build_bar() -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	add_child(bar)
	var row := HBoxContainer.new()
	bar.add_child(row)
	_map_menu = MenuButton.new()
	_map_menu.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_map_menu.about_to_popup.connect(_fill_map_menu)
	_map_menu.get_popup().id_pressed.connect(_on_map_item)
	row.add_child(_map_menu)
	var group := ButtonGroup.new()
	for entry: Array in [[&"MAP_TOOL_TERRAIN", MapEditor.Tool.TERRAIN], [&"MAP_TOOL_PATH", MapEditor.Tool.PATH], [&"MAP_TOOL_SPOTS", MapEditor.Tool.SPOTS]]:
		var button := _button(row, entry[0], func() -> void: editor.select_tool(entry[1]))
		button.toggle_mode = true
		button.button_group = group
		button.tooltip_text = String(entry[0]) + "_TIP"
		_tool_buttons.append(button)
	_eraser = _button(row, &"EDITOR_ERASER", func() -> void: editor.erasing = _eraser.button_pressed)
	_eraser.toggle_mode = true
	_button(row, &"↶", editor.undo).tooltip_text = &"EDITOR_UNDO"
	_button(row, &"↷", editor.redo).tooltip_text = &"EDITOR_REDO"
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	_button(row, &"PACK_PLAY", editor.play).tooltip_text = &"PACK_PLAY_TIP"
	_button(row, &"MAP_BACK", editor.back).tooltip_text = &"MAP_BACK_TIP"


func _build_side() -> void:
	var box := PanelContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	box.offset_top = 20
	box.offset_bottom = -14
	add_child(box)
	var column := VBoxContainer.new()
	box.add_child(column)
	_palette = ItemList.new()
	_palette.custom_minimum_size = Vector2(92, 0)
	_palette.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_palette.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_palette.item_selected.connect(_on_palette)
	column.add_child(_palette)
	_draw_button = _button(column, &"MAP_DRAW_TILES", func() -> void:
		_tiles_window.open(editor.tile))
	_draw_button.tooltip_text = &"MAP_DRAW_TILES_TIP"
	_tiles_window = MapTileWindow.new()
	_tiles_window.editor = editor
	add_child(_tiles_window)
	_spot_box = PanelContainer.new()
	column.add_child(_spot_box)
	var spot_column := VBoxContainer.new()
	_spot_box.add_child(spot_column)
	_spot_label = Label.new()
	_spot_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	spot_column.add_child(_spot_label)
	_spot_link = OptionButton.new()
	_spot_link.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_spot_link.custom_minimum_size.x = 92
	_spot_link.fit_to_longest_item = false
	_spot_link.item_selected.connect(_on_link)
	spot_column.add_child(_spot_link)
	_reveal_menu = OptionButton.new()
	_reveal_menu.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_reveal_menu.custom_minimum_size.x = 92
	_reveal_menu.fit_to_longest_item = false
	_reveal_menu.tooltip_text = &"MAP_REVEAL_TIP"
	_reveal_menu.item_selected.connect(func(index: int) -> void: editor.paint_reveals(_reveal_exits[index]))
	spot_column.add_child(_reveal_menu)
	_flag_menu = OptionButton.new()
	_flag_menu.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_flag_menu.custom_minimum_size.x = 92
	_flag_menu.fit_to_longest_item = false
	_flag_menu.tooltip_text = &"MAP_FLAG_TIP"
	_flag_menu.item_selected.connect(func(index: int) -> void: editor.set_spot_flag(_flag_names[index]))
	spot_column.add_child(_flag_menu)
	var status_bar := PanelContainer.new()
	status_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	status_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(status_bar)
	_status = Label.new()
	_status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	status_bar.add_child(_status)


func _build_size_window() -> void:
	_size_window = PopupPanel.new()
	add_child(_size_window)
	var column := VBoxContainer.new()
	_size_window.add_child(column)
	var label := Label.new()
	label.text = &"MAP_SIZE_TITLE"
	column.add_child(label)
	var row := HBoxContainer.new()
	column.add_child(row)
	_width = _spin(row)
	_height = _spin(row)
	_button(column, &"EDITOR_OK", func() -> void:
		_size_window.hide()
		editor.resize_map(int(_width.value), int(_height.value)))


func _spin(row: HBoxContainer) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = OverworldMap.MIN_SIZE
	spin.max_value = OverworldMap.MAX_SIZE
	row.add_child(spin)
	return spin


func _button(parent: Control, text: StringName, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button


# --- Updating ------------------------------------------------------------------

func _refresh() -> void:
	_map_menu.text = _map_name(editor.map)
	for i in _tool_buttons.size():
		_tool_buttons[i].set_pressed_no_signal(i == editor.tool)
	if _palette_key != [editor.tool, EditorSession.pack.art_version]:
		_fill_palette()
	_draw_button.visible = editor.tool == MapEditor.Tool.TERRAIN
	_refresh_spot()
	var text := _message
	_message = ""
	if text == "" and editor.reveal_exit >= 0:
		text = tr(&"MAP_REVEAL_STATUS") % [_exit_name(editor.reveal_exit), editor.revealed_by(editor.reveal_exit).size()]
	elif text == "":
		var title := EditorSession.pack.name if EditorSession.pack.name != "" else tr(&"EDITOR_UNTITLED")
		if EditorSession.pack_dirty:
			title += "*"
		text = tr(&"MAP_STATUS") % [title, editor.map.width, editor.map.height, editor.hover_cell.x, editor.hover_cell.y]
	_status.text = text


func _map_name(map: OverworldMap) -> String:
	if map == EditorSession.pack.maps[0]:
		return tr(&"MAP_MAIN")
	return tr(&"MAP_SUB") % map.id.trim_prefix("sub")


func _fill_palette() -> void:
	_palette_key = [editor.tool, EditorSession.pack.art_version]
	_palette.clear()
	_models.clear()
	match editor.tool:
		MapEditor.Tool.TERRAIN:
			for i in OverworldDraw.tile_count():
				_palette.add_item(tr(OverworldDraw.TILE_NAMES[i]), _swatch(OverworldDraw.TILE_COLORS[i]))
			var textures := OverworldDraw.tile_textures(EditorSession.pack)
			for i in textures.size():
				var icon := AtlasTexture.new()
				icon.atlas = textures[i]
				icon.region = Rect2(0, 0, BlockArt.SIZE, BlockArt.SIZE)
				var tile_name: String = EditorSession.pack.map_tiles[i].name
				_palette.add_item(tile_name if tile_name != "" else tr(&"EDITOR_UNTITLED"), icon)
			_palette.select(mini(editor.tile, _palette.item_count - 1))
		MapEditor.Tool.SPOTS:
			for model in OverworldMap.MODELS:
				_models.append(model)
				_palette.add_item(tr(OverworldDraw.MODEL_NAMES[model]), _swatch(OverworldDraw.SPOT_COLORS[model]))
			_palette.select(_models.find(editor.model))
		MapEditor.Tool.PATH:
			_palette.add_item(tr(&"MAP_PATH_HINT"))
			_palette.set_item_selectable(0, false)


static func _swatch(color: Color) -> Texture2D:
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func _on_palette(index: int) -> void:
	if editor.tool == MapEditor.Tool.TERRAIN:
		editor.select_tile(index)
	elif editor.tool == MapEditor.Tool.SPOTS:
		editor.select_model(_models[index])


## The selected spot: its kind and what it opens (a level or another map).
func _refresh_spot() -> void:
	var spot := editor.selected_spot()
	_spot_box.visible = not spot.is_empty()
	if spot.is_empty():
		return
	_spot_label.text = tr(OverworldDraw.MODEL_NAMES.get(StringName(spot.model), &""))
	_spot_link.clear()
	_link_ids.clear()
	_fill_reveal_menu(spot)
	_fill_flag_menu(spot)
	_spot_link.visible = spot.has("level") or spot.has("target")
	if spot.has("level"):
		for id: String in EditorSession.pack.levels:
			var level: LevelData = EditorSession.pack.levels[id]
			_spot_link.add_item(level.name if level.name != "" else tr(&"EDITOR_UNTITLED"))
			_link_ids.append(id)
		_spot_link.select(_link_ids.find(spot.level))
	elif spot.has("target"):
		_spot_link.add_item(tr(&"MAP_NOWHERE"))
		_link_ids.append("")
		for map in EditorSession.pack.maps:
			if map != editor.map:
				_spot_link.add_item(_map_name(map))
				_link_ids.append(map.id)
		_spot_link.select(maxi(0, _link_ids.find(spot.target)))


## "Reveals": one item per exit of the spot's level (with how many cells it
## reveals); picking one paints its cells on the map.
func _fill_reveal_menu(spot: Dictionary) -> void:
	_reveal_menu.clear()
	_reveal_exits.clear()
	_reveal_menu.visible = spot.has("level")
	if not spot.has("level"):
		return
	_reveal_menu.add_item(tr(&"MAP_REVEAL_NONE"))
	_reveal_exits.append(-1)
	var exits := PackPlay.exits_of(EditorSession.pack.levels.get(spot.level))
	for exit: int in spot.get("reveals", {}):
		if not exit in exits:
			exits.append(exit)  # Kept from before the level lost that exit.
	exits.sort()
	for exit in exits:
		_reveal_menu.add_item(tr(&"MAP_REVEAL_EXIT") % [_exit_name(exit), spot.get("reveals", {}).get(exit, []).size()])
		_reveal_exits.append(exit)
	_reveal_menu.select(maxi(0, _reveal_exits.find(editor.reveal_exit)))


## A palace's flag: "Flag: none" or one of the pack switches of the levels.
func _fill_flag_menu(spot: Dictionary) -> void:
	_flag_menu.clear()
	_flag_names.clear()
	_flag_menu.visible = spot.get("model") == "palace"
	if not _flag_menu.visible:
		return
	_flag_names.append("")
	_flag_names.append_array(EditorSession.pack.flag_names())
	var flag: String = spot.get("flag", "")
	if flag != "" and not flag in _flag_names:
		_flag_names.append(flag)  # No level uses it any more.
	for each in _flag_names:
		_flag_menu.add_item(tr(&"MAP_FLAG") % (each if each != "" else tr(&"MAP_FLAG_NONE")))
	_flag_menu.select(_flag_names.find(flag))


func _exit_name(exit: int) -> String:
	return tr(&"MAP_EXIT_NORMAL") if exit == PackPlay.EXIT_NORMAL else tr(&"MAP_EXIT_SECRET") % exit


func _on_link(index: int) -> void:
	var spot := editor.selected_spot()
	if spot.has("level"):
		editor.set_spot_level(_link_ids[index])
	else:
		editor.set_spot_target(_link_ids[index])


func _fill_map_menu() -> void:
	var popup := _map_menu.get_popup()
	popup.clear()
	var maps := EditorSession.pack.maps
	for i in maps.size():
		popup.add_radio_check_item(_map_name(maps[i]), i)
		popup.set_item_checked(i, maps[i] == editor.map)
	popup.add_separator()
	popup.add_item(tr(&"MAP_NEW_SUB"), MapItem.NEW)
	popup.set_item_disabled(popup.get_item_index(MapItem.NEW), maps.size() >= PackData.MAX_MAPS)
	popup.add_item(tr(&"MAP_REMOVE_SUB"), MapItem.REMOVE)
	popup.set_item_disabled(popup.get_item_index(MapItem.REMOVE), editor.map == maps[0])
	popup.add_item(tr(&"MAP_SIZE"), MapItem.SIZE)
	popup.add_item(tr(&"PACK_SAVE"), MapItem.SAVE)


func _on_map_item(id: int) -> void:
	match id:
		MapItem.NEW:
			editor.add_map()
		MapItem.REMOVE:
			editor.remove_map()
		MapItem.SIZE:
			_width.value = editor.map.width
			_height.value = editor.map.height
			_size_window.popup_centered()
		MapItem.SAVE:
			var result := editor.save()
			if result == OK:
				_message = tr(&"EDITOR_SAVED") % EditorSession.pack_file
			elif result == ERR_INVALID_PARAMETER:
				_message = tr(&"MAP_SAVE_NEEDS_NAME")
			else:
				_message = tr(&"EDITOR_SAVE_FAILED") % EditorSession.pack.name
			_refresh()
		_:
			editor.show_map(EditorSession.pack.maps[id].id)
