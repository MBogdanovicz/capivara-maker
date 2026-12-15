class_name BlockEditor
extends PanelContainer
## The blocks editor (the original editor's Map16 editor with its graphics):
## the level's drawn blocks (BlockArt), each a 16 x 16 pixel drawing in one of
## the level's palettes, with animation frames and the block it acts like.
## Pixel art is only drawn here: images are never imported.
##
## Every change is one undo step of the level editor (LevelEditor's drawn
## block functions); a pencil stroke is applied when the button is let go.

enum Tool { PENCIL, FILL, PICKER }

const CANVAS_SIZE := 144
const SWATCH := 12
const SIDE_WIDTH := 84
## Color channels in the original's 15-bit colors: 0..31.
const CHANNEL_MAX := 31

var editor: LevelEditor

var _id: StringName = &""
var _art: Dictionary = {}
var _frame := 0
var _color := 0
var _tool := Tool.PENCIL
var _stroking := false
var _ids: Array[StringName] = []

var _list: ItemList
var _name: LineEdit
var _acts: OptionButton
var _used_label: Label
var _used: OptionButton
## Ids in _used's order ("" = the plain used block).
var _used_ids: Array[StringName] = []
var _pixel_hitbox: CheckBox
var _rules_button: Button
var _rules_window: RulesWindow
## Solidity for the capybara and for sprites (BlockArt.SOLIDITY).
var _solid: Array[OptionButton] = []
var _canvas: PixelCanvas
var _preview: PixelCanvas
var _frame_label: Label
var _speed: SpinBox
var _palette: SpinBox
## The palette the swatches show and edit (the block's, when one is shown).
var _shown_palette := 0
var _palette_users: Label
## slot_users(), filled when first shown.
var _slot_users: Dictionary = {}
var _swatches: Array[Button] = []
var _channels: Array[SpinBox] = []
var _body: Array[Control] = []
var _import_window: GraphicsImportWindow


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.1, 0.1, 0.14)
	back.set_content_margin_all(2)
	add_theme_stylebox_override(&"panel", back)
	var row := HBoxContainer.new()
	add_child(row)
	_build_list(row)
	_build_canvas(row)
	_build_colors(row)
	editor.changed.connect(_reload)
	hide()


## Opens the editor on `id` (or the first drawn block).
func open(id: StringName = &"") -> void:
	_color = 0  # Starts on transparent: the line under the canvas tells who uses the palette.
	show()
	_id = id
	_reload()


# --- Building -----------------------------------------------------------------

func _build_list(row: HBoxContainer) -> void:
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(SIDE_WIDTH, 0)
	row.add_child(column)
	var title := Label.new()
	title.text = &"BLOCKS_TITLE"
	column.add_child(title)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_list.item_selected.connect(func(index: int) -> void:
		_id = _ids[index]
		_frame = 0
		_reload())
	column.add_child(_list)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	_button(buttons, &"BLOCKS_NEW", _add_block).tooltip_text = &"BLOCKS_NEW_TIP"
	var remove := _button(buttons, &"BLOCKS_DELETE", func() -> void: editor.remove_drawn_block(_id))
	remove.tooltip_text = &"BLOCKS_DELETE_TIP"
	_body.append(remove)
	_name = LineEdit.new()
	_name.max_length = LevelFormat.MAX_NAME
	_name.placeholder_text = &"BLOCKS_NAME"
	_name.text_submitted.connect(func(_text: String) -> void: _name.release_focus())
	_name.focus_exited.connect(func() -> void: _change("name", _name.text.strip_edges()))
	column.add_child(_name)
	_body.append(_name)
	var acts := Label.new()
	acts.text = &"BLOCKS_ACTS_LIKE"
	acts.tooltip_text = &"BLOCKS_ACTS_LIKE_TIP"
	acts.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(acts)
	_acts = OptionButton.new()
	_acts.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_acts.focus_mode = Control.FOCUS_NONE
	_acts.fit_to_longest_item = false  # Long model names would widen the column.
	_acts.clip_text = true
	_acts.item_selected.connect(_use_model)
	column.add_child(_acts)
	_body.append(_acts)
	# Solid for the capybara | for sprites, side by side in the narrow
	# column (full names in the tooltips).
	var solid_label := Label.new()
	solid_label.text = &"BLOCKS_SOLID"
	solid_label.tooltip_text = &"BLOCKS_SOLID_TIP"
	solid_label.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(solid_label)
	var solid := HBoxContainer.new()
	column.add_child(solid)
	for key: String in ["solid_player", "solid_sprites"]:
		var options := OptionButton.new()
		options.focus_mode = Control.FOCUS_NONE
		options.fit_to_longest_item = false
		options.clip_text = true
		options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		options.custom_minimum_size = Vector2(SIDE_WIDTH / 2.0 - 2.0, 0)
		options.tooltip_text = "BLOCKS_" + key.to_upper()
		for kind in BlockArt.SOLIDITY:
			options.add_item("BLOCKS_SOLID_" + String(kind).to_upper())
		options.item_selected.connect(func(index: int) -> void: _change(key, BlockArt.SOLIDITY[index]))
		solid.add_child(options)
		_solid.append(options)
		_body.append(options)
	_used_label = Label.new()
	_used_label.text = &"BLOCKS_USED"
	_used_label.tooltip_text = &"BLOCKS_USED_TIP"
	_used_label.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(_used_label)
	_used = OptionButton.new()
	_used.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_used.focus_mode = Control.FOCUS_NONE
	_used.fit_to_longest_item = false
	_used.clip_text = true
	_used.item_selected.connect(func(index: int) -> void: _change("used", _used_ids[index]))
	column.add_child(_used)
	_body.append(_used)
	_pixel_hitbox = CheckBox.new()
	_pixel_hitbox.text = &"BLOCKS_PIXEL_HITBOX"
	_pixel_hitbox.tooltip_text = &"BLOCKS_PIXEL_HITBOX_TIP"
	_pixel_hitbox.focus_mode = Control.FOCUS_NONE
	_pixel_hitbox.toggled.connect(func(on: bool) -> void: _change("pixel_hitbox", on))
	column.add_child(_pixel_hitbox)
	_body.append(_pixel_hitbox)
	_rules_button = _button(column, &"", func() -> void: _rules_window.open(_art.get("rules", [])))
	_rules_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_rules_button.tooltip_text = tr(&"RULES_TIP")  # Not auto-translated: the text has a count.
	_body.append(_rules_button)
	_rules_window = RulesWindow.new()
	_rules_window.editor = editor
	_rules_window.changed.connect(func(rules: Array) -> void: _change("rules", rules))
	_rules_window.pick_requested.connect(_pick_spot)
	add_child(_rules_window)


func _build_canvas(row: HBoxContainer) -> void:
	var column := VBoxContainer.new()
	row.add_child(column)
	_canvas = PixelCanvas.new()
	_canvas.custom_minimum_size = Vector2.ONE * CANVAS_SIZE
	_canvas.pixel_pressed.connect(_on_pixel)
	_canvas.stroke_ended.connect(_end_stroke)
	column.add_child(_canvas)
	_body.append(_canvas)
	var frames := HBoxContainer.new()
	column.add_child(frames)
	_body.append(_button(frames, &"◀", func() -> void: _show_frame(_frame - 1)))
	_frame_label = Label.new()
	_frame_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_frame_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_frame_label.tooltip_text = tr(&"BLOCKS_FRAME_TIP")
	frames.add_child(_frame_label)
	_body.append(_button(frames, &"▶", func() -> void: _show_frame(_frame + 1)))
	var add := _button(frames, &"+", _add_frame)
	add.tooltip_text = &"BLOCKS_FRAME_ADD"
	_body.append(add)
	var remove := _button(frames, &"−", _remove_frame)
	remove.tooltip_text = &"BLOCKS_FRAME_DELETE"
	_body.append(remove)
	var speed_label := Label.new()
	speed_label.text = &"BLOCKS_SPEED"
	speed_label.tooltip_text = &"BLOCKS_SPEED_TIP"
	speed_label.mouse_filter = Control.MOUSE_FILTER_PASS
	frames.add_child(speed_label)
	_speed = SpinBox.new()
	_speed.min_value = 1
	_speed.max_value = BlockArt.MAX_SPEED
	_speed.value_changed.connect(func(value: float) -> void: _change("speed", int(value)))
	frames.add_child(_speed)
	_body.append(_speed)
	_palette_users = Label.new()
	_palette_users.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_palette_users.autowrap_mode = TextServer.AUTOWRAP_WORD
	_palette_users.custom_minimum_size = Vector2(CANVAS_SIZE, 0)
	_palette_users.modulate = Color(1, 1, 1, 0.7)
	column.add_child(_palette_users)


func _build_colors(row: HBoxContainer) -> void:
	var column := VBoxContainer.new()
	row.add_child(column)
	var tools := HBoxContainer.new()
	column.add_child(tools)
	var group := ButtonGroup.new()
	for entry: Array in [[&"BLOCKS_PENCIL", Tool.PENCIL], [&"BLOCKS_FILL", Tool.FILL], [&"BLOCKS_PICKER", Tool.PICKER]]:
		var button := _button(tools, entry[0], func() -> void: _tool = entry[1])
		button.tooltip_text = String(entry[0]) + "_TIP"
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = entry[1] == _tool
		_body.append(button)
	var top := HBoxContainer.new()
	column.add_child(top)
	_preview = PixelCanvas.new()
	_preview.preview = true
	_preview.custom_minimum_size = Vector2(32, 32)
	_preview.tooltip_text = &"BLOCKS_PREVIEW_TIP"
	top.add_child(_preview)
	var palette := VBoxContainer.new()
	top.add_child(palette)
	var palette_label := Label.new()
	palette_label.text = &"BLOCKS_PALETTE"
	palette_label.tooltip_text = &"BLOCKS_PALETTE_TIP"
	palette_label.mouse_filter = Control.MOUSE_FILTER_PASS
	palette.add_child(palette_label)
	_palette = SpinBox.new()
	_palette.min_value = 1
	_palette.max_value = BlockArt.PALETTES
	_palette.value_changed.connect(_on_palette_changed)
	palette.add_child(_palette)
	var grid := GridContainer.new()
	grid.columns = 4
	column.add_child(grid)
	var swatch_group := ButtonGroup.new()
	for index in BlockArt.COLORS + 1:
		var swatch := Button.new()
		swatch.custom_minimum_size = Vector2.ONE * SWATCH
		swatch.clip_text = true
		swatch.focus_mode = Control.FOCUS_NONE
		swatch.toggle_mode = true
		swatch.button_group = swatch_group
		swatch.pressed.connect(func() -> void: _pick_color(index))
		grid.add_child(swatch)
		_swatches.append(swatch)
	_swatches[0].text = "∅"
	_swatches[0].tooltip_text = &"BLOCKS_TRANSPARENT"
	var channels := GridContainer.new()
	channels.columns = 2
	column.add_child(channels)
	for channel: StringName in [&"BLOCKS_RED", &"BLOCKS_GREEN", &"BLOCKS_BLUE"]:
		var label := Label.new()
		label.text = channel
		channels.add_child(label)
		var spin := SpinBox.new()
		spin.max_value = CHANNEL_MAX
		spin.tooltip_text = &"BLOCKS_CHANNEL_TIP"
		spin.value_changed.connect(func(_value: float) -> void: _apply_channels())
		channels.add_child(spin)
		_channels.append(spin)
	var last := HBoxContainer.new()
	column.add_child(last)
	var import := _button(last, &"LM_IMPORT", func() -> void:
		if not _art.is_empty():
			_import_window.open(Vector2i.ONE * BlockArt.SIZE))
	import.tooltip_text = &"LM_IMPORT_BLOCK_TIP"
	_body.append(import)
	_button(last, &"BLOCKS_CLOSE", hide)
	_import_window = GraphicsImportWindow.new()
	_import_window.on_paste = _paste_import
	add_child(_import_window)


func _button(parent: Control, text: StringName, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button


# --- Showing ------------------------------------------------------------------

## Shows the level's blocks again (after any change, an undo included).
func _reload() -> void:
	if not visible or _stroking or editor.level == null:
		return
	var blocks := editor.level.blocks
	_ids.assign(blocks.keys())
	if not blocks.has(_id):
		_id = _ids[0] if not _ids.is_empty() else &""
	_art = (blocks[_id] as Dictionary).duplicate(true) if _id != &"" else {}
	_list.clear()
	for id in _ids:
		var icon := ImageTexture.create_from_image(BlockArt.render(blocks[id], editor.level.palettes).get_region(Rect2i(0, 0, BlockArt.SIZE, BlockArt.SIZE)))
		_list.add_item(blocks[id].name, icon)
	if _id != &"":
		_list.select(_ids.find(_id))
	for control in _body:
		if control is BaseButton:
			(control as BaseButton).disabled = _art.is_empty()
		elif control is LineEdit:
			(control as LineEdit).editable = not _art.is_empty()
		elif control is SpinBox:
			(control as SpinBox).editable = not _art.is_empty()
	_fill_acts()
	_fill_used()
	if _art.is_empty():
		_canvas.art = {}
		_preview.art = {}
		_canvas.queue_redraw()
		_frame_label.text = ""
		_show_palette()
		return
	_shown_palette = _art.palette
	_frame = clampi(_frame, 0, (_art.frames as Array).size() - 1)
	_name.text = _art.name
	_name.tooltip_text = SpriteEditor.credits_tip(_art)
	_acts.select(BlockTemplates.models().find(_art.get("model", _art.acts_like)))
	_solid[0].select(BlockArt.SOLIDITY.find(_art.get("solid_player", &"acts_like")))
	_solid[1].select(BlockArt.SOLIDITY.find(_art.get("solid_sprites", &"acts_like")))
	_speed.set_value_no_signal(_art.speed)
	_show_art()


## The Model menu: the base blocks, then the templates (BlockTemplates).
func _fill_acts() -> void:
	_acts.clear()
	for model in BlockTemplates.models():
		var template := String(model).trim_prefix("template:")
		_acts.add_item(EditorOverlay.block_label(null, model) if template == String(model) else tr("TEMPLATE_" + template.to_upper()))


## The looks a hit surprise or item spinner block can take: the plain used
## block or any drawn block. Shown only for blocks that get used.
func _fill_used() -> void:
	var shown: bool = not _art.is_empty() and _art.acts_like in BlockIds.CONTAINERS
	_used_label.visible = shown
	_used.visible = shown
	_used.clear()
	_used_ids.assign([&""])
	_used.add_item(tr(&"BLOCKS_USED_PLAIN"))
	for id in _ids:
		_used.add_item(editor.level.blocks[id].name)
		_used_ids.append(id)
	if shown:
		_used.select(maxi(0, _used_ids.find(_art.get("used", &""))))
	_rules_button.text = tr(&"RULES_BUTTON") % (_art.get("rules", []) as Array).size()
	if _rules_window.visible and not _art.is_empty():
		_rules_window.show_rules(_art.get("rules", []))
	_pixel_hitbox.visible = not _art.is_empty() and _art.acts_like in BlockArt.TOUCH_EFFECTS
	_pixel_hitbox.set_pressed_no_signal(_art.get("pixel_hitbox", false))


func _show_art() -> void:
	for canvas: PixelCanvas in [_canvas, _preview]:
		canvas.art = _art
		canvas.palettes = editor.level.palettes
		canvas.frame = _frame
		canvas.queue_redraw()
	_frame_label.text = "%d/%d" % [_frame + 1, (_art.frames as Array).size()]
	_show_palette()


## The swatches and color boxes of the shown palette, and the game's blocks
## that use it.
func _show_palette() -> void:
	_palette.set_value_no_signal(_shown_palette + 1)
	if _slot_users.is_empty():
		_slot_users = slot_users()
	_palette_users.text = tr(&"BLOCKS_PALETTE_USERS") % _users_text(BlockArt.BASE_USERS[_shown_palette])
	if _color > 0:
		# With a color picked the line tells who uses that color; with the
		# transparent one, who uses the palette (to find the palette).
		_palette_users.text = tr(&"BLOCKS_COLOR_USERS") % _color_users(_color)
	for index in range(1, _swatches.size()):
		_swatches[index].tooltip_text = tr(&"BLOCKS_COLOR_USERS") % _color_users(index)
	var colors := editor.level.palettes[_shown_palette]
	for index in _swatches.size():
		var color := Color(0, 0, 0, 0) if index == 0 else colors[index - 1]
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			var box := StyleBoxFlat.new()
			box.bg_color = color
			box.set_content_margin_all(0)  # A border must not make it grow.
			box.set_border_width_all(2 if state.contains("pressed") else 0)
			box.border_color = Color.WHITE
			_swatches[index].add_theme_stylebox_override(state, box)
	for index in _swatches.size():
		_swatches[index].set_pressed_no_signal(index == _color)
	for spin in _channels:
		spin.editable = _color > 0
	if _color > 0:
		var color := colors[_color - 1]
		for i in 3:
			_channels[i].set_value_no_signal(roundi(color[i] * CHANNEL_MAX))


## Who uses color `index` of the shown palette: the game's blocks, then the
## drawn blocks of this level that have a pixel in it.
func _color_users(index: int) -> String:
	var blocks: Array = _slot_users.get(Vector2i(_shown_palette, index - 1), []).duplicate()
	for id in _ids:
		var art: Dictionary = editor.level.blocks[id]
		if art.palette != _shown_palette:
			continue
		for frame: PackedByteArray in art.frames:
			if index in frame:
				blocks.append(id)
				break
	return _users_text(blocks)


## Block names (without the editor's drag hints), or "-".
func _users_text(blocks: Array) -> String:
	var names: Array[String] = []
	for block: StringName in blocks:
		var label := EditorOverlay.block_label(editor.level, block).get_slice(" (", 0)
		if not label in names:
			names.append(label)
	return ", ".join(names) if not names.is_empty() else "-"


func _show_frame(frame: int) -> void:
	if _art.is_empty():
		return
	_frame = posmod(frame, (_art.frames as Array).size())
	_show_art()


# --- Editing ------------------------------------------------------------------

## Fills the block with a ready-made behavior (one undo step).
## A model gives the block its behavior and rules to edit (one undo step).
func _use_model(index: int) -> void:
	if _art.is_empty():
		return
	var model := BlockTemplates.models()[index]
	var done := [false]
	editor.edit_level(func() -> void: done[0] = BlockTemplates.apply_model(editor.level, _id, model))
	if not done[0]:
		editor.notice.emit(&"TEMPLATES_FULL")
	_reload()


func _add_block() -> void:
	var id := editor.add_drawn_block(tr(&"BLOCKS_DEFAULT_NAME") % (editor.level.blocks.size() + 1))
	if id == &"":
		return
	_id = id
	_frame = 0
	_reload()


func _change(key: String, value: Variant) -> void:
	if _art.is_empty() or _art.get(key) == value:
		return
	if key == "name" and value == "":
		_name.text = _art.name
		return
	_art[key] = value
	editor.set_drawn_block(_id, _art)


## A teleport rule's spot: the windows step aside and the next click on the
## room (any room: the Room menu still works) sets it.
func _pick_spot(index: int, action: int) -> void:
	_rules_window.hide()
	hide()
	editor.notice.emit(&"RULES_PICK_NOTICE")
	editor.picking = func(room_id: String, cell: Vector2i) -> void:
		show()
		_reload()
		_rules_window.open(_art.get("rules", []))
		_rules_window.set_spot(index, action, room_id, cell)


func _add_frame() -> void:
	var frames: Array = _art.frames
	if frames.size() >= BlockArt.MAX_FRAMES:
		return
	frames.insert(_frame + 1, (frames[_frame] as PackedByteArray).duplicate())
	_frame += 1
	editor.set_drawn_block(_id, _art)


func _remove_frame() -> void:
	var frames: Array = _art.frames
	if frames.size() <= 1:
		return
	frames.remove_at(_frame)
	_frame = mini(_frame, frames.size() - 1)
	editor.set_drawn_block(_id, _art)


func _pick_color(index: int) -> void:
	_color = index
	if _art.is_empty():
		_show_palette()
	else:
		_show_art()


## The R, G and B boxes changed the selected color of the block's palette.
func _apply_channels() -> void:
	if _color == 0:
		return
	var color := Color(_channels[0].value / CHANNEL_MAX, _channels[1].value / CHANNEL_MAX, _channels[2].value / CHANNEL_MAX)
	var palette := _shown_palette
	var index := _color - 1
	if editor.level.palettes[palette][index] != color:
		editor.edit_level(func() -> void: editor.level.palettes[palette][index] = color)


func _on_palette_changed(value: float) -> void:
	_shown_palette = int(value) - 1
	_color = 0  # Shows who uses the new palette.
	if _art.is_empty():
		_show_palette()
	else:
		_change("palette", _shown_palette)


func _on_pixel(pixel: Vector2i, erase: bool) -> void:
	if _art.is_empty():
		return
	var pixels: PackedByteArray = _art.frames[_frame]
	var at := pixel.y * BlockArt.SIZE + pixel.x
	var color := 0 if erase else _color
	match _tool:
		Tool.PICKER when not erase:
			_pick_color(pixels[at])
			return
		Tool.FILL:
			pixels = fill(pixels, pixel, color)
		_:
			pixels[at] = color
	_art.frames[_frame] = pixels
	_stroking = true
	_show_art()


## Imported tiles pasted into the shown frame (GraphicsImportWindow), which is
## erased first unless `keep`; asked to, the palette row's colors replace
## the block's level palette (every block using it changes).
func _paste_import(pixels: PackedByteArray, size: Vector2i, offset: Vector2i, colors: PackedColorArray, credit: String, keep: bool) -> void:
	if _art.is_empty():
		return
	var under: PackedByteArray = _art.frames[_frame] if keep else BlockArt.blank_frame()
	_art.frames[_frame] = SnesGraphics.paste(under, BlockArt.SIZE, BlockArt.SIZE, pixels, size, offset)
	LevelFormat.add_credit(_art, credit)
	editor.set_drawn_block(_id, _art)
	var palette: int = _art.palette
	if colors.size() == BlockArt.COLORS and editor.level.palettes[palette] != colors:
		editor.edit_level(func() -> void: editor.level.palettes[palette] = colors)


func _end_stroke() -> void:
	if not _stroking:
		return
	_stroking = false
	editor.set_drawn_block(_id, _art)


## Flood fill: the pixels joined to `start` with its color become `color`.
static func fill(pixels: PackedByteArray, start: Vector2i, color: int, width := BlockArt.SIZE, height := BlockArt.SIZE) -> PackedByteArray:
	var target := pixels[start.y * width + start.x]
	if target == color:
		return pixels
	var todo: Array[Vector2i] = [start]
	while not todo.is_empty():
		var pixel: Vector2i = todo.pop_back()
		if pixel.x < 0 or pixel.y < 0 or pixel.x >= width or pixel.y >= height:
			continue
		if pixels[pixel.y * width + pixel.x] != target:
			continue
		pixels[pixel.y * width + pixel.x] = color
		todo.append_array([pixel + Vector2i.LEFT, pixel + Vector2i.RIGHT, pixel + Vector2i.UP, pixel + Vector2i.DOWN])
	return pixels


## Palette slot (Vector2i(palette, index)) -> the game's blocks drawn with
## that color, for the blocks editor.
static func slot_users() -> Dictionary:
	var names := {
		AsciiLevel.SURPRISE: &"base:surprise", AsciiLevel.SPINNER: &"base:spinner",
		AsciiLevel.SPINNING: &"base:spinner", AsciiLevel.DISGUISED: &"base:spinner", AsciiLevel.MESSAGE: &"base:message",
		AsciiLevel.TRIANGLE_R: &"base:triangle", AsciiLevel.TRIANGLE_L: &"base:triangle",
		AsciiLevel.HILL_LEFT: &"base:hill_side", AsciiLevel.HILL_RIGHT: &"base:hill_side",
		AsciiLevel.PIPE_DOOR_V: &"base:pipe", AsciiLevel.PIPE_DOOR_H: &"base:pipe",
		AsciiLevel.PIPE_DOOR_DOWN: &"base:pipe", AsciiLevel.PIPE_DOOR_RIGHT: &"base:pipe",
		AsciiLevel.POST: &"base:goal", AsciiLevel.MIDWAY: &"base:checkpoint", AsciiLevel.BIG_COIN_BOTTOM: &"base:big_coin_top",
	}
	for looks: Dictionary in [AsciiLevel.BLOCK_LOOKS, AsciiLevel.DECOR_LOOKS]:
		for block: StringName in looks:
			if not names.has(looks[block]):
				names[looks[block]] = block
	var slots := BlockArt.base_slots()
	var image: Image = AsciiLevel.create_tile_set().get_meta(&"base_image")
	var users := {}
	for y in image.get_height():
		for x in image.get_width():
			var color := image.get_pixel(x, y)
			var block: StringName = names.get(Vector2i(x / AsciiLevel.TILE_SIZE, 0), &"")
			if color.a < 1.0 or not slots.has(color) or block == &"":
				continue
			var list: Array = users.get_or_add(slots[color], [])
			if not block in list:
				list.append(block)
	return users
