class_name EditorPanel
extends Control
## The level editor's interface: the tool bar, the block and sprite palette,
## the status line and the open/save windows. Built in code; every text is a
## message id (docs/LOCALIZATION.md).

enum FileItem { NEW, OPEN, SAVE, SAVE_AS, PACK, HEADER, RULES, BLOCKS, SPRITES, CHARACTERS, FORMS }
enum RoomItem { NEW = 1000, DELETE, START, SIZE }

const FONT_SIZE := 8
const PALETTE_WIDTH := 110
const MESSAGE_FRAMES := 180
const TOOLS := [
	[&"EDITOR_TOOL_SELECT", LevelEditor.Tool.SELECT],
	[&"EDITOR_TOOL_BLOCKS", LevelEditor.Tool.BLOCKS],
	[&"EDITOR_TOOL_SPRITES", LevelEditor.Tool.SPRITES],
	[&"EDITOR_TOOL_ENTRANCE", LevelEditor.Tool.ENTRANCE],
	[&"EDITOR_TOOL_EXITS", LevelEditor.Tool.EXITS],
]

var editor: LevelEditor

var _tool_buttons: Array[Button] = []
var _eraser: Button
var _flip: Button
var _box: Button
var _message_window: PopupPanel
var _message_text: TextEdit
var _message_cell := Vector2i.ZERO
var _undo: Button
var _redo: Button
var _palette: ItemList
var _palette_box: PanelContainer
## The select tool's buttons, shown where the palette is.
var _actions: VBoxContainer
var _paste: Button
var _shown_tool := -1
## Hash of the level's drawn blocks and palettes the palette list shows.
var _shown_art := 0
var _extra_row: HBoxContainer
var _extra: SpinBox
## Replaces the extra number for things that end the level: which exit.
var _exit_row: HBoxContainer
var _exit: OptionButton
var _status: Label
var _message_frames := 0
var _open_window: PopupPanel
var _open_list: ItemList
var _save_window: PopupPanel
var _save_name: LineEdit
var _confirm: ConfirmationDialog
var _after_confirm: Callable
## What the palette lists now: block ids or sprite types.
var _palette_ids: Array[StringName] = []
var _room_menu: MenuButton
var _link_window: PopupPanel
var _link_chosen := false
var _windows: LevelWindows
var _blocks: BlockEditor
var _sprites: SpriteEditor
var _characters: SpriteEditor
var _forms: FormWindow
var _pack: PackWindow


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = make_theme()
	_build_tool_bar()
	_build_palette()
	_build_status()
	_build_windows()
	editor.changed.connect(_refresh)
	editor.notice.connect(func(text: StringName) -> void: show_message(tr(text)))
	editor.message_requested.connect(_show_message_editor)
	editor.link_requested.connect(_show_link_choice)
	GameSettings.locale_changed.connect(func(_locale: String) -> void: _fill_palette())
	_fill_palette()
	_refresh()


func _physics_process(_delta: float) -> void:
	if _message_frames > 0:
		_message_frames -= 1
		if _message_frames == 0:
			_refresh()


## Shows a message in the status line for a few seconds.
func show_message(text: String) -> void:
	_status.text = text
	_message_frames = MESSAGE_FRAMES


# --- Building ------------------------------------------------------------------

func _build_tool_bar() -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	add_child(bar)
	var row := HBoxContainer.new()
	bar.add_child(row)
	var file := MenuButton.new()
	file.text = &"EDITOR_MENU_FILE"
	var popup := file.get_popup()
	popup.add_item(&"EDITOR_NEW", FileItem.NEW)
	popup.add_item(&"EDITOR_OPEN", FileItem.OPEN)
	popup.add_item(&"EDITOR_SAVE", FileItem.SAVE)
	popup.add_item(&"EDITOR_SAVE_AS", FileItem.SAVE_AS)
	popup.add_item(&"EDITOR_PACK", FileItem.PACK)
	popup.add_separator()
	popup.add_item(&"EDITOR_HEADER", FileItem.HEADER)
	popup.add_item(&"EDITOR_RULES", FileItem.RULES)
	popup.add_item(&"EDITOR_BLOCKS", FileItem.BLOCKS)
	popup.add_item(&"EDITOR_SPRITES", FileItem.SPRITES)
	popup.add_item(&"EDITOR_CHARACTERS", FileItem.CHARACTERS)
	popup.add_item(&"EDITOR_FORMS", FileItem.FORMS)
	popup.id_pressed.connect(_on_file_item)
	row.add_child(file)
	_room_menu = MenuButton.new()
	_room_menu.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_room_menu.about_to_popup.connect(_fill_room_menu)
	_room_menu.get_popup().id_pressed.connect(_on_room_item)
	row.add_child(_room_menu)
	var group := ButtonGroup.new()
	for entry: Array in TOOLS:
		var button := _button(row, entry[0], func() -> void: editor.select_tool(entry[1]))
		button.tooltip_text = String(entry[0]) + "_TIP"
		button.toggle_mode = true
		button.button_group = group
		_tool_buttons.append(button)
	_eraser = _button(row, &"EDITOR_ERASER", _on_eraser_pressed)
	_eraser.toggle_mode = true
	_eraser.tooltip_text = &"EDITOR_ERASER_TIP"
	# Arrows save room in the bar; the names are in the tooltips.
	_undo = _button(row, &"↶", editor.undo)
	_undo.tooltip_text = &"EDITOR_UNDO"
	_redo = _button(row, &"↷", editor.redo)
	_redo.tooltip_text = &"EDITOR_REDO"
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	_button(row, &"EDITOR_PLAY", editor.play).tooltip_text = &"EDITOR_PLAY_TIP"


func _build_palette() -> void:
	_palette_box = PanelContainer.new()
	_palette_box.anchor_bottom = 1.0
	_palette_box.offset_top = 16
	_palette_box.offset_bottom = -11
	_palette_box.offset_right = PALETTE_WIDTH
	add_child(_palette_box)
	var column := VBoxContainer.new()
	_palette_box.add_child(column)
	_palette = ItemList.new()
	_palette.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_palette.fixed_icon_size = Vector2i(12, 12)
	_palette.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_palette.item_selected.connect(_on_palette_selected)
	_palette.gui_input.connect(_on_palette_input)
	column.add_child(_palette)
	_actions = VBoxContainer.new()
	_actions.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_actions)
	_button(_actions, &"EDITOR_COPY", editor.copy_selection).tooltip_text = &"EDITOR_COPY_TIP"
	_button(_actions, &"EDITOR_CUT", editor.cut_selection).tooltip_text = &"EDITOR_CUT_TIP"
	_button(_actions, &"EDITOR_DELETE", editor.delete_selection).tooltip_text = &"EDITOR_DELETE_TIP"
	_paste = _button(column, &"EDITOR_PASTE", editor.start_paste)
	_paste.tooltip_text = &"EDITOR_PASTE_TIP"
	# Brush options of the blocks tool, under the palette.
	var brush := HBoxContainer.new()
	column.add_child(brush)
	_flip = _button(brush, &"EDITOR_FLIP", editor.toggle_flip)
	_flip.toggle_mode = true
	_flip.tooltip_text = &"EDITOR_FLIP_TIP"
	_box = _button(brush, &"EDITOR_BOX", editor.toggle_box_fill)
	_box.toggle_mode = true
	_box.tooltip_text = &"EDITOR_BOX_TIP"
	# Draws blocks, or sprites while the sprites tool is on.
	_button(brush, &"EDITOR_DRAW", func() -> void:
		if editor.tool == LevelEditor.Tool.SPRITES:
			_open_sprites_editor()
		else:
			open_blocks_editor()).tooltip_text = &"EDITOR_DRAW_TIP"
	_extra_row = HBoxContainer.new()
	column.add_child(_extra_row)
	var label := Label.new()
	label.text = &"EDITOR_EXTRA"
	_extra_row.add_child(label)
	_extra = SpinBox.new()
	_extra.max_value = 255
	_extra.tooltip_text = &"EDITOR_EXTRA_TIP"
	_extra.value_changed.connect(_set_extra)
	_extra_row.add_child(_extra)
	_exit_row = HBoxContainer.new()
	column.add_child(_exit_row)
	var exit_label := Label.new()
	exit_label.text = &"EDITOR_EXIT"
	_exit_row.add_child(exit_label)
	_exit = OptionButton.new()
	_exit.item_selected.connect(_set_extra)
	_exit_row.add_child(_exit)


func _build_status() -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -11
	add_child(bar)
	_status = Label.new()
	_status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	bar.add_child(_status)


func _build_windows() -> void:
	_open_window = PopupPanel.new()
	add_child(_open_window)
	var column := VBoxContainer.new()
	_open_window.add_child(column)
	var title := Label.new()
	title.text = &"EDITOR_OPEN_TITLE"
	column.add_child(title)
	_open_list = ItemList.new()
	_open_list.custom_minimum_size = Vector2(160, 100)
	_open_list.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_open_list.item_activated.connect(func(_index: int) -> void: _open_selected())
	column.add_child(_open_list)
	_button(column, &"EDITOR_OPEN", _open_selected)

	_save_window = PopupPanel.new()
	add_child(_save_window)
	var save_column := VBoxContainer.new()
	_save_window.add_child(save_column)
	var save_title := Label.new()
	save_title.text = &"EDITOR_SAVE_TITLE"
	save_column.add_child(save_title)
	_save_name = LineEdit.new()
	_save_name.custom_minimum_size = Vector2(160, 0)
	_save_name.text_submitted.connect(func(_text: String) -> void: _save_named())
	save_column.add_child(_save_name)
	_button(save_column, &"EDITOR_SAVE", _save_named)

	_message_window = PopupPanel.new()
	add_child(_message_window)
	var message_column := VBoxContainer.new()
	_message_window.add_child(message_column)
	var message_title := Label.new()
	message_title.text = &"EDITOR_MESSAGE_TITLE"
	message_column.add_child(message_title)
	_message_text = TextEdit.new()
	_message_text.custom_minimum_size = Vector2(200, 70)
	_message_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	message_column.add_child(_message_text)
	_button(message_column, &"EDITOR_OK", _save_message)

	_link_window = PopupPanel.new()
	_link_window.popup_hide.connect(func() -> void:
		if not _link_chosen:
			editor.cancel_link())
	add_child(_link_window)
	var link_column := VBoxContainer.new()
	_link_window.add_child(link_column)
	var link_title := Label.new()
	link_title.text = &"EDITOR_LINK_HOW"
	link_column.add_child(link_title)
	_button(link_column, &"EDITOR_LINK_TWO_WAY", func() -> void: _choose_link(true)).tooltip_text = &"EDITOR_LINK_TWO_WAY_TIP"
	_button(link_column, &"EDITOR_LINK_ONE_WAY", func() -> void: _choose_link(false)).tooltip_text = &"EDITOR_LINK_ONE_WAY_TIP"
	_button(link_column, &"EDITOR_CANCEL", func() -> void: _link_window.hide())

	_windows = LevelWindows.new()
	_windows.editor = editor
	add_child(_windows)

	var platforms := PlatformWindow.new()
	platforms.editor = editor
	add_child(platforms)
	editor.platform_requested.connect(platforms.open)

	_blocks = BlockEditor.new()
	_blocks.editor = editor
	_blocks.visibility_changed.connect(func() -> void:
		editor.covered = _blocks.visible
		_refresh())
	add_child(_blocks)

	_sprites = SpriteEditor.new()
	_sprites.editor = editor
	_sprites.visibility_changed.connect(func() -> void:
		editor.covered = _sprites.visible
		_refresh())
	add_child(_sprites)

	_characters = SpriteEditor.new()
	_characters.editor = editor
	_characters.for_character = true
	_characters.visibility_changed.connect(func() -> void:
		editor.covered = _characters.visible
		_refresh())
	add_child(_characters)

	_forms = FormWindow.new()
	_forms.editor = editor
	_forms.visibility_changed.connect(func() -> void:
		editor.covered = _forms.visible
		_refresh())
	add_child(_forms)

	_pack = PackWindow.new()
	_pack.editor = editor
	_pack.unless_unsaved = _unless_unsaved
	add_child(_pack)

	_confirm = ConfirmationDialog.new()
	_confirm.dialog_text = &"EDITOR_DISCARD_CHANGES"
	_confirm.confirmed.connect(func() -> void: _after_confirm.call())
	add_child(_confirm)


## Opens the blocks editor on the selected drawn block (or the first one).
func open_blocks_editor() -> void:
	_blocks.open(editor.block if BlockArt.is_custom(editor.block) else &"")


## Opens the sprites editor on the selected drawn sprite (or the first one).
func _open_sprites_editor() -> void:
	_sprites.open(editor.sprite_type if SpriteArt.is_custom(editor.sprite_type) else &"")


func _button(parent: Control, text: StringName, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button


static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = FONT_SIZE
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.1, 0.1, 0.14, 0.88)
	panel.set_content_margin_all(1)
	theme.set_stylebox(&"panel", &"PanelContainer", panel)
	theme.set_stylebox(&"panel", &"PopupPanel", panel)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = {
			&"normal": Color(0.22, 0.22, 0.3), &"hover": Color(0.3, 0.3, 0.42), &"pressed": Color(0.45, 0.35, 0.2),
			&"hover_pressed": Color(0.55, 0.42, 0.22), &"disabled": Color(0.16, 0.16, 0.2),
		}[state]
		box.set_content_margin_all(2)
		box.content_margin_top = 1
		box.content_margin_bottom = 1
		for type: StringName in [&"Button", &"MenuButton"]:
			theme.set_stylebox(state, type, box)
	theme.set_constant(&"separation", &"HBoxContainer", 2)
	theme.set_constant(&"separation", &"VBoxContainer", 2)
	theme.set_constant(&"v_separation", &"ItemList", 0)
	return theme


# --- Updating ------------------------------------------------------------------

func _fill_palette() -> void:
	_palette.clear()
	_palette_ids.clear()
	var sprites := editor.tool == LevelEditor.Tool.SPRITES
	var drawn: Array = editor.level.blocks.keys() if editor.level != null else []
	var drawn_sprites: Array = editor.level.sprites.keys() if editor.level != null else []
	var ids: Array = BlockIds.CONTENTS + _palette_sprites() + drawn_sprites if sprites else _palette_blocks() + drawn
	for id: StringName in ids:
		var key := StringName(EditorOverlay.block_label(editor.level, id))
		var icon: Texture2D
		if sprites and _palette_ids.size() < BlockIds.CONTENTS.size():
			key = EditorOverlay.item_name_key(id)
			icon = _dot_icon(EditorOverlay.content_color(id))
		elif sprites and SpriteArt.is_custom(id):
			key = editor.level.sprites[id].name
			icon = ImageTexture.create_from_image(SpriteArt.icon(editor.level.sprites[id]))
		elif sprites:
			key = EditorOverlay.sprite_name_key(id)
			icon = _sprite_icon(id)
		else:
			icon = _block_icon(editor.block_tile(&"base:palace_tl" if id == &"base:palace_switch" else id))
		var index := _palette.add_item(tr(key), icon)
		_palette.set_item_tooltip(index, tr(key))
		_palette_ids.append(id)
	var current := _palette_ids.find(editor.block)
	if sprites:
		current = BlockIds.CONTENTS.find(editor.item) if editor.item != &"" else _palette_ids.find(editor.sprite_type, BlockIds.CONTENTS.size())
	if current >= 0:
		_palette.select(current)
		_palette.ensure_current_is_visible()


## An item: a dot in its color.
static func _dot_icon(color: Color) -> Texture2D:
	var image := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	for y in 12:
		for x in 12:
			if Vector2(x - 5.5, y - 5.5).length() < 5.0:
				image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)


## The block's tile (LevelEditor.block_tile()).
static func _block_icon(look: Array) -> Texture2D:
	var tile := RoomData.TILE
	var image := Image.create_empty(tile, tile, false, Image.FORMAT_RGBA8)
	if look.is_empty():
		image.fill(Color(1, 1, 1, 0.25))
		return ImageTexture.create_from_image(image)
	var region: Rect2 = look[1]
	image.blit_rect((look[0] as Texture2D).get_image(), Rect2i(region), Vector2i.ZERO)
	return ImageTexture.create_from_image(image)


## A square in the sprite's marker color.
static func _sprite_icon(type: StringName) -> Texture2D:
	var image := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	image.fill(Color.BLACK)
	image.fill_rect(Rect2i(1, 1, 10, 10), EditorOverlay.SPRITE_COLORS.get(type, Color.MAGENTA))
	return ImageTexture.create_from_image(image)


## Blocks in palette order: every block but the pipe pieces (the pipe is
## dragged out whole) and the bottom half of a big coin (comes with the top).
## Terrain, hill and platform first, then the blocks (the pipe among them),
## then the goal and checkpoint.
static func _palette_blocks() -> Array:
	var blocks: Array = []
	for block: StringName in BlockIds.BLOCKS:
		if not block in BlockIds.OBJECT_PARTS:
			blocks.append(block)
	return [&"base:terrain", &"base:hill", &"base:platform"] + blocks + [&"base:goal", &"base:checkpoint", &"base:palace_switch"]


## Sprite types placed by hand (the goal tape comes with the goal object).
static func _palette_sprites() -> Array:
	return SpriteIds.TYPES.keys().filter(func(type: StringName) -> bool: return type != &"base:goal_tape")


## The tile that stands for an object in the palette and under the pointer.
static func object_look(object: StringName) -> Vector2i:
	var looks := {
		&"base:pipe": AsciiLevel.PIPE_DOOR_V, &"base:checkpoint": AsciiLevel.MIDWAY, &"base:terrain": AsciiLevel.GROUND,
		&"base:hill": AsciiLevel.LEDGE, &"base:platform": AsciiLevel.ONE_WAY,
	}
	return looks.get(object, AsciiLevel.POST)


func _refresh() -> void:
	if editor.room == null:
		return
	for i in _tool_buttons.size():
		_tool_buttons[i].set_pressed_no_signal(TOOLS[i][1] == editor.tool)
	_eraser.set_pressed_no_signal(editor.erasing)
	_flip.set_pressed_no_signal(editor.brush_flip)
	_box.set_pressed_no_signal(editor.box_fill)
	_box.visible = editor.tool == LevelEditor.Tool.BLOCKS and not editor.block in BlockIds.OBJECTS
	_flip.visible = editor.tool == LevelEditor.Tool.BLOCKS and editor.level.acts_like(editor.block) in BlockIds.FLIPPABLE
	_undo.disabled = not editor.history.can_undo()
	_redo.disabled = not editor.history.can_redo()
	var art := [editor.level.blocks, editor.level.palettes, editor.level.sprites].hash()
	if editor.tool != _shown_tool or art != _shown_art:
		_shown_tool = editor.tool
		_shown_art = art
		_fill_palette()
	var linking := editor.tool == LevelEditor.Tool.EXITS
	_palette_box.visible = not linking and editor.tool != LevelEditor.Tool.ENTRANCE
	# The menu shows a room id, so it translates its texts here.
	_room_menu.text = tr(&"EDITOR_ROOM") % editor.room.id
	_room_menu.tooltip_text = tr(&"EDITOR_ROOM_TIP")
	var selecting := editor.tool == LevelEditor.Tool.SELECT
	_palette.visible = not selecting
	_actions.visible = selecting
	_paste.visible = selecting
	var has_selection := editor.selection.has_area()
	for button: Button in _actions.get_children():
		button.disabled = not has_selection
	_paste.disabled = EditSelection.is_empty(EditorSession.clipboard)
	# The Exit / Extra row: for what is about to be placed, or for the
	# sprite or goal picked with the select tool.
	var picked := PickedItem.find(editor) if selecting else {}
	var type: StringName = picked.get("type", &"")
	if editor.tool == LevelEditor.Tool.SPRITES and editor.item == &"":
		type = editor.sprite_type
	elif editor.tool == LevelEditor.Tool.BLOCKS and editor.block == &"base:goal":
		type = &"base:goal"
	var exit_kind := &""
	if type in [&"base:goal", &"base:goal_tape"]:
		exit_kind = &"goal"
	elif type == &"base:keyhole":
		exit_kind = &"keyhole"
	_refresh_exit(exit_kind)
	_extra_row.visible = exit_kind == &"" and type != &"" and SpriteIds.TYPES.get(type, "") != ""
	_extra.set_value_no_signal(editor.sprite_extra)
	if _extra_row.visible:
		_extra_row.tooltip_text = String(EditorOverlay.sprite_name_key(type)) + "_EXTRA"
	if _message_frames == 0:
		_status.text = _status_text()


## The number for the next placed sprite/goal, and for the picked one.
func _set_extra(value: float) -> void:
	editor.sprite_extra = int(value)
	PickedItem.set_value(editor, int(value))


## The exit menu: Normal + Secret 1-3 for goals, Secret 1-3 for keyholes
## (the item index is the stored extra).
func _refresh_exit(kind: StringName) -> void:
	_exit_row.visible = kind != &""
	if kind == &"":
		return
	_exit_row.tooltip_text = &"EDITOR_GOAL_EXIT_TIP" if kind == &"goal" else &"SPRITE_KEYHOLE_EXTRA"
	var names: Array[String] = []
	for exit in range(1, PackData.MAX_EXITS):
		names.append(tr(&"EDITOR_EXIT_SECRET") % exit)
	if kind == &"goal":
		names.push_front(tr(&"EDITOR_EXIT_NORMAL"))
	if _exit.item_count != names.size() or _exit.get_item_text(0) != names[0]:
		_exit.clear()
		for exit_name in names:
			_exit.add_item(exit_name)
	if editor.sprite_extra >= names.size():
		editor.sprite_extra = 0
	_exit.select(editor.sprite_extra)


func _status_text() -> String:
	var cell := editor.hover_cell
	var title := EditorSession.file_name if EditorSession.file_name != "" else tr(&"EDITOR_UNTITLED")
	if EditorSession.in_pack():
		var pack_name := EditorSession.pack.name if EditorSession.pack.name != "" else tr(&"EDITOR_UNTITLED")
		title = "%s: %s" % [pack_name, editor.level.name if editor.level.name != "" else tr(&"EDITOR_UNTITLED")]
	if EditorSession.dirty or (EditorSession.in_pack() and EditorSession.pack_dirty):
		title += "*"
	if not editor.link_from.is_empty():
		return tr(&"EDITOR_EXIT_LINKING")
	if cell.x < 0 or cell.y < 0 or cell.x >= editor.room.width or cell.y >= editor.room.height:
		return title
	var what := ""
	var sprite := editor.room.sprite_index_at(cell)
	var pipe := editor.room.object_at(cell)
	var other: Dictionary = editor.level.partner(editor.room.id, editor.room.objects[pipe]) if pipe >= 0 else {}
	if not other.is_empty():
		var link: Dictionary = editor.room.objects[pipe].link
		var key := &"EDITOR_PIPE_LEADS" if link.enter else &"EDITOR_PIPE_WAY_OUT"
		what = tr(key) % [editor.room.objects[pipe].get("label", ""), link.room]
	elif sprite >= 0:
		what = EditorOverlay.sprite_label(editor.level, editor.room.sprites[sprite].type)
	elif editor.room.block_at(cell) != BlockIds.EMPTY:
		what = EditorOverlay.block_label(editor.level, editor.room.block_at(cell))
	return tr(&"EDITOR_STATUS") % [title, cell.x, cell.y, cell.x / 16, what]


# --- Actions -------------------------------------------------------------------

## Dragging a palette entry onto the room places it where it is let go.
func _on_palette_input(event: InputEvent) -> void:
	var inside := Rect2(Vector2.ZERO, _palette_box.size).has_point(_palette_box.get_local_mouse_position())
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		editor.hover_at(get_viewport().get_mouse_position() if not inside else Vector2(-1e6, -1e6))
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT and not button.pressed and not inside:
		editor.paint(editor.cell_at_screen(get_viewport().get_mouse_position()))


func _on_eraser_pressed() -> void:
	editor.erasing = _eraser.button_pressed
	editor.changed.emit()


func _on_palette_selected(index: int) -> void:
	if editor.tool == LevelEditor.Tool.SPRITES and index < BlockIds.CONTENTS.size():
		editor.select_item(_palette_ids[index])
	elif editor.tool == LevelEditor.Tool.SPRITES:
		editor.select_sprite(_palette_ids[index])
	else:
		editor.select_block(_palette_ids[index])


func _on_file_item(id: int) -> void:
	match id:
		FileItem.NEW:
			_unless_unsaved(editor.new_level)
		FileItem.OPEN:
			_unless_unsaved(_show_open)
		FileItem.SAVE:
			if EditorSession.in_pack():
				_pack.save()
			elif EditorSession.file_name != "":
				_save(EditorSession.file_name)
			else:
				_show_save()
		FileItem.SAVE_AS:
			_show_save()
		FileItem.PACK:
			_pack.open()
		FileItem.HEADER:
			_windows.show_header()
		FileItem.RULES:
			_windows.show_rules()
		FileItem.BLOCKS:
			open_blocks_editor()
		FileItem.SPRITES:
			_open_sprites_editor()
		FileItem.CHARACTERS:
			_characters.open(editor.level.character)
		FileItem.FORMS:
			_forms.open()


## The room menu: the level's rooms (the start one marked), then new, remove
## and "start here".
func _fill_room_menu() -> void:
	var popup := _room_menu.get_popup()
	popup.clear()
	var ids: Array = editor.level.rooms.keys()
	for i in ids.size():
		var label: String = tr(&"EDITOR_ROOM") % ids[i]
		if ids[i] == editor.level.start_room:
			label += " " + tr(&"EDITOR_START_MARK")
		popup.add_radio_check_item(label, i)
		popup.set_item_checked(i, ids[i] == editor.room.id)
	popup.add_separator()
	popup.add_item(tr(&"EDITOR_ROOM_SIZE"), RoomItem.SIZE)
	popup.add_item(tr(&"EDITOR_ROOM_NEW"), RoomItem.NEW)
	popup.add_item(tr(&"EDITOR_ROOM_DELETE"), RoomItem.DELETE)
	popup.set_item_disabled(popup.get_item_index(RoomItem.DELETE), ids.size() <= 1)
	popup.add_item(tr(&"EDITOR_ROOM_START"), RoomItem.START)
	popup.set_item_disabled(popup.get_item_index(RoomItem.START), editor.room.id == editor.level.start_room)


func _on_room_item(id: int) -> void:
	match id:
		RoomItem.NEW:
			editor.add_room()
		RoomItem.DELETE:
			_after_confirm = func() -> void: editor.remove_room()
			_confirm.dialog_text = tr(&"EDITOR_ROOM_DELETE_CONFIRM") % editor.room.id
			_confirm.popup_centered()
		RoomItem.START:
			editor.set_start_room()
		RoomItem.SIZE:
			_windows.show_room_size()
		_:
			editor.show_room(editor.level.rooms.keys()[id])


## Runs `action` now, or after the player agrees to lose unsaved changes.
## A level of the open pack loses nothing: the pack keeps it.
func _unless_unsaved(action: Callable) -> void:
	if not EditorSession.dirty or EditorSession.in_pack():
		action.call()
		return
	_after_confirm = action
	_confirm.dialog_text = tr(&"EDITOR_DISCARD_CHANGES")
	_confirm.popup_centered()


func _show_link_choice() -> void:
	_link_chosen = false
	_link_window.reset_size()
	_link_window.popup_centered()


func _choose_link(two_way: bool) -> void:
	_link_chosen = true
	_link_window.hide()
	editor.confirm_link(two_way)


func _show_message_editor(cell: Vector2i) -> void:
	_message_cell = cell
	_message_text.text = editor.room.prop(cell, "text", "")
	_message_window.popup_centered()
	_message_text.grab_focus()


func _save_message() -> void:
	_message_window.hide()
	editor.set_message(_message_cell, _message_text.text.left(LevelFormat.MAX_TEXT))


func _show_open() -> void:
	_open_list.clear()
	_open_list.add_item(tr(&"EDITOR_TEST_ROOM"))
	_open_list.set_item_metadata(0, "")
	for level_name in EditorSession.saved_levels():
		var index := _open_list.add_item(level_name)
		_open_list.set_item_metadata(index, level_name)
	_add_pack_levels()
	_open_list.select(0)
	_open_window.popup_centered()


## The levels of every saved pack, under a title per pack: a pack keeps its
## own copy of each level (the open pack's, with unsaved changes, if open).
func _add_pack_levels() -> void:
	for pack_name in EditorSession.saved_levels(EditorSession.PACKS_DIR):
		var pack: PackData = EditorSession.pack if EditorSession.pack_file == pack_name else null
		if pack == null:
			pack = PackFormat.load_file(EditorSession.pack_path(pack_name), [] as Array[String])
		if pack == null or pack.levels.is_empty():
			continue
		var title := _open_list.add_item(tr(&"EDITOR_OPEN_PACK") % pack_name)
		_open_list.set_item_selectable(title, false)
		_open_list.set_item_disabled(title, true)
		for id: String in pack.levels:
			var index := _open_list.add_item("   %s. %s" % [id, (pack.levels[id] as LevelData).name])
			_open_list.set_item_metadata(index, {"pack": pack_name, "level": id})


func _open_selected() -> void:
	var selected := _open_list.get_selected_items()
	if selected.is_empty():
		return
	_open_window.hide()
	var picked: Variant = _open_list.get_item_metadata(selected[0])
	if picked is Dictionary:
		_pack.open_pack(picked.pack, picked.level)
		return
	var errors := editor.open_level(picked)
	if not errors.is_empty():
		show_message(tr(&"EDITOR_OPEN_FAILED") % errors[0])


func _show_save() -> void:
	_save_name.text = EditorSession.file_name
	_save_window.popup_centered()
	_save_name.grab_focus()


func _save_named() -> void:
	var level_name := EditorSession.clean_name(_save_name.text)
	if level_name == "":
		return
	_save_window.hide()
	_save(level_name)


func _save(level_name: String) -> void:
	if editor.save_level(level_name) == OK:
		show_message(tr(&"EDITOR_SAVED") % level_name)
	else:
		show_message(tr(&"EDITOR_SAVE_FAILED") % level_name)
