class_name PackWindow
extends Window
## The pack window (File > Pack): the levels of the open pack (PackData).
## A single level joins a pack with "Add this level"; picking a level of the
## pack edits it, and saving it then saves the whole pack (user://packs).
## The overworld maps of the pack are edited in a later step.

const LIST_SIZE := Vector2(180, 88)

var editor: LevelEditor
## Runs a callable now, or after the player agrees to drop unsaved changes.
var unless_unsaved: Callable

var _name: LineEdit
var _list: ItemList
var _ids: Array[String] = []
var _add: Button
var _play: Button
var _map: Button
var _row_buttons: Array[Button] = []
## Pack option key -> its check box (PackPlay.OPTION_*).
var _options: Dictionary = {}
var _status: Label
var _open_menu: PopupMenu
var _confirm: ConfirmationDialog
var _after_confirm: Callable


func _ready() -> void:
	title = tr(&"PACK_TITLE")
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
	var column := VBoxContainer.new()
	back.add_child(column)
	var name_row := HBoxContainer.new()
	column.add_child(name_row)
	var label := Label.new()
	label.text = &"PACK_NAME"
	name_row.add_child(label)
	_name = LineEdit.new()
	_name.max_length = LevelFormat.MAX_NAME
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.text_changed.connect(_rename)
	name_row.add_child(_name)
	_list = ItemList.new()
	_list.custom_minimum_size = LIST_SIZE
	_list.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_list.item_activated.connect(func(_index: int) -> void: _edit_selected())
	_list.item_selected.connect(func(_index: int) -> void: _refresh_buttons())
	column.add_child(_list)
	var levels := HBoxContainer.new()
	column.add_child(levels)
	_add = _button(levels, &"PACK_ADD_THIS", _add_level)
	_row_buttons.append(_button(levels, &"PACK_EDIT", _edit_selected))
	_row_buttons.append(_button(levels, &"PACK_REMOVE", _ask_remove))
	_row_buttons.append(_button(levels, &"↑", func() -> void: _move(-1)))
	_row_buttons.append(_button(levels, &"↓", func() -> void: _move(1)))
	var files := HBoxContainer.new()
	column.add_child(files)
	_button(files, &"PACK_NEW", _new_pack)
	_button(files, &"PACK_OPEN", _show_open)
	_button(files, &"PACK_SAVE", save)
	_play = _button(files, &"PACK_PLAY", play)
	_play.tooltip_text = &"PACK_PLAY_TIP"
	_map = _button(files, &"PACK_EDIT_MAP", edit_map)
	_map.tooltip_text = &"PACK_EDIT_MAP_TIP"
	var options := HBoxContainer.new()
	column.add_child(options)
	_option(options, PackPlay.OPTION_SAVE_ALWAYS, &"PACK_SAVE_ALWAYS")
	_option(options, PackPlay.OPTION_INFINITE_LIVES, &"PACK_INFINITE_LIVES")
	_status = Label.new()
	_status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_status.custom_minimum_size.x = LIST_SIZE.x
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	_open_menu = PopupMenu.new()
	_open_menu.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_open_menu.index_pressed.connect(func(index: int) -> void: _open_pack(_open_menu.get_item_text(index)))
	add_child(_open_menu)
	_confirm = ConfirmationDialog.new()
	_confirm.confirmed.connect(func() -> void: _after_confirm.call())
	add_child(_confirm)


func open() -> void:
	_status.text = ""
	popup_centered()
	_reload()


## Saves the pack (asks for a name first when it has none). False on failure.
func save() -> bool:
	var pack := EditorSession.pack
	if pack == null:
		return false
	var pack_name := EditorSession.clean_name(pack.name)
	if pack_name == "":
		if not visible:
			open()
		_status.text = tr(&"PACK_NEEDS_NAME")
		_name.grab_focus()
		return false
	if EditorSession.save_pack() != OK:
		_say(tr(&"EDITOR_SAVE_FAILED") % pack_name)
		return false
	_say(tr(&"EDITOR_SAVED") % pack_name)
	editor.changed.emit()
	return true


## Plays the pack from its overworld map (the editor key comes back).
func play() -> void:
	var pack := EditorSession.pack
	if pack == null or pack.levels.is_empty():
		return
	EditorSession.playtesting = false
	PackPlay.start(pack, EditorSession.EDITOR_SCENE)
	editor.get_tree().change_scene_to_file.call_deferred(PackPlay.OVERWORLD_SCENE)


## Opens the map editor on the pack's maps (the level stays open in memory).
func edit_map() -> void:
	if EditorSession.pack == null:
		return
	hide()
	editor.get_tree().change_scene_to_file.call_deferred(EditorSession.MAP_EDITOR_SCENE)


func _say(text: String) -> void:
	_status.text = text
	if not visible:
		editor.notice.emit(StringName(text))


func _reload() -> void:
	var pack := EditorSession.pack
	_name.editable = pack != null
	if pack != null and _name.text != pack.name:
		_name.text = pack.name
	elif pack == null:
		_name.text = ""
	_list.clear()
	_ids.clear()
	if pack != null:
		for id: String in pack.levels:
			var level: LevelData = pack.levels[id]
			var text := level.name if level.name != "" else tr(&"EDITOR_UNTITLED")
			if id == EditorSession.pack_level:
				text = "▶ " + text
			_list.add_item(text)
			_ids.append(id)
			if id == EditorSession.pack_level:
				_list.select(_list.item_count - 1)
	_refresh_buttons()


func _refresh_buttons() -> void:
	_add.text = &"PACK_ADD_NEW" if EditorSession.in_pack() else &"PACK_ADD_THIS"
	_add.tooltip_text = String(_add.text) + "_TIP"
	var none := _list.get_selected_items().is_empty()
	for button in _row_buttons:
		button.disabled = none
	_add.disabled = EditorSession.pack != null and EditorSession.pack.levels.size() >= PackData.MAX_LEVELS
	_play.disabled = EditorSession.pack == null or EditorSession.pack.levels.is_empty()
	_map.disabled = EditorSession.pack == null
	for key: String in _options:
		var box: CheckBox = _options[key]
		box.disabled = EditorSession.pack == null
		box.set_pressed_no_signal(EditorSession.pack != null and EditorSession.pack.options.get(key, false) == true)


func _selected() -> String:
	var selected := _list.get_selected_items()
	return _ids[selected[0]] if not selected.is_empty() else ""


func _changed() -> void:
	EditorSession.pack_dirty = true
	_reload()
	editor.changed.emit()


func _rename(text: String) -> void:
	if EditorSession.pack != null and EditorSession.pack.name != text:
		EditorSession.pack.name = text
		EditorSession.pack_dirty = true
		editor.changed.emit()


## Adds the level being edited (it joins the pack) or, when it is already in
## the pack, a new blank level, which opens.
func _add_level() -> void:
	if EditorSession.pack == null:
		EditorSession.pack = PackData.new()
		EditorSession.pack.name = editor.level.name
		EditorSession.pack_file = ""
	var pack := EditorSession.pack
	if EditorSession.in_pack():
		var id := pack.add_level(LevelEditor.blank_level())
		_edit_level(id)
	else:
		EditorSession.pack_level = pack.add_level(editor.level)
		EditorSession.file_name = ""
	_changed()


func _edit_selected() -> void:
	var id := _selected()
	if id == "" or id == EditorSession.pack_level:
		return
	if EditorSession.in_pack():
		_edit_level(id)
	else:
		unless_unsaved.call(func() -> void: _edit_level(id))


func _edit_level(id: String) -> void:
	var pack := EditorSession.pack
	editor.new_level(pack.levels[id])
	EditorSession.pack_level = id
	_reload()
	editor.changed.emit()


func _ask_remove() -> void:
	var id := _selected()
	if id == "":
		return
	var level: LevelData = EditorSession.pack.levels[id]
	_confirm.dialog_text = tr(&"PACK_REMOVE_CONFIRM") % (level.name if level.name != "" else tr(&"EDITOR_UNTITLED"))
	_after_confirm = func() -> void:
		if id == EditorSession.pack_level:
			# The level stays open as a level on its own, not saved yet.
			EditorSession.pack_level = ""
			EditorSession.dirty = true
		EditorSession.pack.remove_level(id)
		_changed()
	_confirm.popup_centered()


func _move(step: int) -> void:
	var id := _selected()
	if id != "":
		EditorSession.pack.move_level(id, step)
		_changed()


## Runs `action` now, or after the player agrees to drop the pack's unsaved
## changes.
func _unless_pack_unsaved(action: Callable) -> void:
	var unsaved := EditorSession.pack_dirty or (EditorSession.in_pack() and EditorSession.dirty)
	if not unsaved:
		action.call()
		return
	_after_confirm = action
	_confirm.dialog_text = tr(&"PACK_DISCARD_CHANGES")
	_confirm.popup_centered()


## A new empty pack. A level of the old pack is closed; a level on its own
## stays open, ready to be added.
func _new_pack() -> void:
	_unless_pack_unsaved(func() -> void:
		var was_in_pack := EditorSession.in_pack()
		_set_pack(PackData.new(), "")
		if was_in_pack:
			editor.new_level()
		_reload())


func _show_open() -> void:
	_open_menu.clear()
	for pack_name in EditorSession.saved_levels(EditorSession.PACKS_DIR):
		_open_menu.add_item(pack_name)
	if _open_menu.item_count == 0:
		_status.text = tr(&"PACK_NONE_SAVED")
		return
	_open_menu.popup(Rect2i(Vector2i(DisplayServer.mouse_get_position()), Vector2i.ZERO))


## Opens level `level_id` of a saved pack (the open pack's copy, with its
## unsaved changes, when it is that pack). Used by the editor's Open list.
func open_pack(pack_name: String, level_id: String) -> void:
	if EditorSession.pack != null and EditorSession.pack_file == pack_name and EditorSession.pack.levels.has(level_id):
		if EditorSession.in_pack():
			_edit_level(level_id)
		else:
			unless_unsaved.call(func() -> void: _edit_level(level_id))
		return
	_open_pack(pack_name, level_id)


## Opens a saved pack and its first level (or `level_id`).
func _open_pack(pack_name: String, level_id := "") -> void:
	var errors: Array[String] = []
	var pack := PackFormat.load_file(EditorSession.pack_path(pack_name), errors)
	if pack == null:
		_status.text = tr(&"EDITOR_OPEN_FAILED") % (errors[0] if not errors.is_empty() else pack_name)
		return
	var open_it := func() -> void:
		_set_pack(pack, pack_name)
		if pack.levels.is_empty():
			editor.new_level()
		else:
			_edit_level(level_id if pack.levels.has(level_id) else pack.levels.keys()[0])
		_reload()
	_unless_pack_unsaved(func() -> void:
		if EditorSession.in_pack():
			open_it.call()
		else:
			unless_unsaved.call(open_it))


func _set_pack(pack: PackData, file: String) -> void:
	if EditorSession.in_pack():
		EditorSession.dirty = false
	EditorSession.pack = pack
	EditorSession.pack_file = file
	EditorSession.pack_level = ""
	EditorSession.pack_dirty = false
	editor.changed.emit()


## A check box for pack option `key` (a deviation from the original, off by
## default: stored only when on).
func _option(parent: Container, key: String, text: StringName) -> void:
	var box := CheckBox.new()
	box.text = text
	box.tooltip_text = String(text) + "_TIP"
	box.toggled.connect(func(on: bool) -> void:
		if EditorSession.pack == null:
			return
		if on:
			EditorSession.pack.options[key] = true
		else:
			EditorSession.pack.options.erase(key)
		_changed())
	parent.add_child(box)
	_options[key] = box


func _button(parent: Container, key: StringName, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(pressed)
	parent.add_child(button)
	return button
