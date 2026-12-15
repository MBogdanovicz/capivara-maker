class_name SpriteEditor
extends PanelContainer
## The sprites editor: the level's drawn sprites (SpriteArt). Each takes its
## behavior from a Model (a fixed sprite) and has its own pixel art per state
## of the Model, its own 15 colors and the box it touches the capybara with.
## Pixel art is only drawn here: images are never imported.
##
## With `for_character` it edits the level's drawn playable characters
## instead (CharacterArt): art per form and state, physics instead of
## properties, no Model, box or rules, and which one the level plays with.
##
## Every change is one undo step of the level editor (LevelEditor.edit_level);
## a pencil stroke is applied when the button is let go.

enum Tool { PENCIL, FILL, PICKER }

const CANVAS_SIZE := 144
const SWATCH := 12
const SIDE_WIDTH := 84
## Color channels in the original's 15-bit colors: 0..31.
const CHANNEL_MAX := 31

var editor: LevelEditor
## Edits the level's characters (CharacterArt) instead of its sprites.
var for_character := false

var _id: StringName = &""
var _art: Dictionary = {}
var _state: StringName = &""
var _frame := 0
var _color := 1
var _tool := Tool.PENCIL
var _stroking := false
var _ids: Array[StringName] = []

var _list: ItemList
var _name: LineEdit
var _model: OptionButton
var _size: OptionButton
## Box x, y, width, height.
var _box: Array[SpinBox] = []
var _states: OptionButton
var _canvas: PixelCanvas
var _preview: PixelCanvas
var _frame_label: Label
var _speed: SpinBox
var _swatches: Array[Button] = []
var _channels: Array[SpinBox] = []
var _body: Array[Control] = []
var _props_window: SpritePropsWindow
var _rules_button: Button
var _rules_window: RulesWindow
var _physics_window: CharacterPhysicsWindow
var _import_window: GraphicsImportWindow
## Characters: the level plays with the shown one.
var _play: CheckBox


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


## Opens the editor on `id` (or the first drawn sprite).
func open(id: StringName = &"") -> void:
	show()
	_id = id
	_reload()


# --- Building -----------------------------------------------------------------

func _build_list(row: HBoxContainer) -> void:
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(SIDE_WIDTH, 0)
	row.add_child(column)
	var title := Label.new()
	title.text = &"CHARACTERS_TITLE" if for_character else &"SPRITES_TITLE"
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
	_button(buttons, &"BLOCKS_NEW", _add_sprite).tooltip_text = &"CHARACTERS_NEW_TIP" if for_character else &"SPRITES_NEW_TIP"
	var remove := _button(buttons, &"BLOCKS_DELETE", _remove_sprite)
	remove.tooltip_text = &"CHARACTERS_DELETE_TIP" if for_character else &"SPRITES_DELETE_TIP"
	_body.append(remove)
	_name = LineEdit.new()
	_name.max_length = LevelFormat.MAX_NAME
	_name.placeholder_text = &"BLOCKS_NAME"
	_name.text_submitted.connect(func(_text: String) -> void: _name.release_focus())
	_name.focus_exited.connect(func() -> void:
		var text := _name.text.strip_edges()
		if text != "":
			_change(func(art: Dictionary) -> void: art.name = text))
	column.add_child(_name)
	_body.append(_name)
	if for_character:
		_build_character_rows(column)
	else:
		_model = _menu(column, &"SPRITES_MODEL", _use_model)
		for model in SpriteArt.MODELS:
			_model.add_item(tr(EditorOverlay.sprite_name_key(model)))
	_size = _menu(column, &"SPRITES_SIZE", _use_size)
	for size in SpriteArt.SIZES:
		_size.add_item("%d x %d" % [size.x, size.y])
	if for_character:
		_build_hitbox(column)
		return
	var box_label := Label.new()
	box_label.text = &"SPRITES_BOX"
	box_label.tooltip_text = &"SPRITES_BOX_TIP"
	box_label.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(box_label)
	var grid := GridContainer.new()
	grid.columns = 2
	column.add_child(grid)
	for i in 4:
		var spin := SpinBox.new()
		spin.min_value = 0 if i < 2 else 1
		spin.max_value = SpriteArt.MAX_SIZE
		spin.custom_minimum_size = Vector2(SIDE_WIDTH / 2.0 - 2.0, 0)
		spin.tooltip_text = ["SPRITES_BOX_X", "SPRITES_BOX_Y", "SPRITES_BOX_W", "SPRITES_BOX_H"][i]
		spin.value_changed.connect(func(_value: float) -> void: _apply_box())
		grid.add_child(spin)
		_box.append(spin)
		_body.append(spin)
	# Both on one row: the list above needs the height.
	var more := HBoxContainer.new()
	column.add_child(more)
	var props := _button(more, &"SPRITES_PROPS", _open_props)
	props.tooltip_text = &"SPRITES_PROPS_TIP"
	_body.append(props)
	_props_window = SpritePropsWindow.new()
	_props_window.on_apply = func(values: Dictionary) -> void:
		_change(func(art: Dictionary) -> void: art.props = values)
	add_child(_props_window)
	_build_rules(more)


## The rules button (its text counts them) and window: sprite triggers, or
## a character's.
func _build_rules(row: HBoxContainer) -> void:
	_rules_button = _button(row, &"", func() -> void:
		if not _art.is_empty():
			_rules_window.open(_art.get("rules", [])))
	_rules_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_rules_button.tooltip_text = tr(&"CHARACTERS_RULES_TIP" if for_character else &"SPRITES_RULES_TIP")  # Not auto-translated: the text has a count.
	_body.append(_rules_button)
	_rules_window = RulesWindow.new()
	_rules_window.editor = editor
	_rules_window.for_sprite = not for_character
	_rules_window.for_character = for_character
	_rules_window.changed.connect(func(rules: Array) -> void: _change(func(art: Dictionary) -> void: art.rules = rules))
	_rules_window.pick_requested.connect(_pick_spot)
	add_child(_rules_window)


## A character's rows: plays in this level, its physics and its rules (in
## place of the Model menu, box and properties).
func _build_character_rows(column: VBoxContainer) -> void:
	_play = CheckBox.new()
	_play.text = &"CHARACTERS_PLAY"
	_play.tooltip_text = &"CHARACTERS_PLAY_TIP"
	_play.focus_mode = Control.FOCUS_NONE
	_play.toggled.connect(func(on: bool) -> void:
		var id := _id if on else &""
		editor.edit_level(func() -> void: editor.level.character = id))
	column.add_child(_play)
	_body.append(_play)
	var row := HBoxContainer.new()
	column.add_child(row)
	var physics := _button(row, &"CHARACTERS_PHYSICS", func() -> void:
		if not _art.is_empty():
			_physics_window.open(_art.get("props", {})))
	physics.tooltip_text = &"CHARACTERS_PHYSICS_TIP"
	_body.append(physics)
	_physics_window = CharacterPhysicsWindow.new()
	_physics_window.on_apply = func(values: Dictionary) -> void:
		_change(func(art: Dictionary) -> void: art.props = values)
	add_child(_physics_window)
	_build_rules(row)


## A character's hitbox: width and height of the body of the shown state's
## form (small, or big for the other forms), centered on the feet.
func _build_hitbox(column: VBoxContainer) -> void:
	var label := Label.new()
	label.text = &"CHARACTERS_HITBOX"
	label.tooltip_text = &"CHARACTERS_HITBOX_TIP"
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(label)
	var grid := GridContainer.new()
	grid.columns = 2
	column.add_child(grid)
	for i in 2:
		var spin := SpinBox.new()
		spin.min_value = CharacterArt.MIN_BODY[i]
		spin.max_value = CharacterArt.MAX_BODY[i]
		spin.custom_minimum_size = Vector2(SIDE_WIDTH / 2.0 - 2.0, 0)
		spin.tooltip_text = ["SPRITES_BOX_W", "SPRITES_BOX_H"][i]
		spin.value_changed.connect(func(_value: float) -> void: _apply_box())
		grid.add_child(spin)
		_box.append(spin)
		_body.append(spin)


## Which body of the character's hitbox the shown state uses (0 small, 1 big).
func _body_index() -> int:
	return CharacterArt.body_of(StringName(String(_state).get_slice("_", 0)))


## The box drawn on the canvas: a character's body for the shown state
## (centered on the feet), else the sprite's box.
func _shown_box() -> Rect2i:
	if not for_character:
		return _art.box
	var body: Vector2i = _art.hitbox[_body_index()]
	var box := Rect2i((_art.width - body.x) / 2, _art.height - body.y, body.x, body.y)
	return box.intersection(Rect2i(0, 0, _art.width, _art.height))


## The name field's tip: who made the graphics imported into it, if any.
static func credits_tip(art: Dictionary) -> String:
	var credits: Array = art.get("credits", [])
	return "" if credits.is_empty() else TranslationServer.translate(&"LM_CREDITS") + "\n" + "\n".join(credits)


## The drawn things this editor edits: id -> art.
func _collection() -> Dictionary:
	return editor.level.characters if for_character else editor.level.sprites


## The name shown for an art state (characters: "form: state").
func _state_name(state: StringName) -> String:
	if not for_character:
		return tr("SPRITES_STATE_" + String(state).to_upper())
	var parts := String(state).split("_", true, 1)
	var form := tr("CHARACTER_FORM_" + parts[0].to_upper())
	if FormArt.is_custom(parts[0]):
		form = editor.level.forms.get(StringName(parts[0]), {}).get("name", parts[0])
	return "%s: %s" % [form, tr("CHARACTER_STATE_" + parts[1].to_upper())]


## The art states to draw: a character also has them for each drawn form.
func _state_list() -> Array:
	var states: Array = SpriteArt.states_of(_art.model)
	if for_character and editor.level != null:
		states = states.duplicate()
		for form: StringName in editor.level.forms:
			for state: StringName in CharacterArt.STATES:
				states.append(StringName("%s_%s" % [form, state]))
	return states


func _menu(column: VBoxContainer, label_text: StringName, action: Callable) -> OptionButton:
	var label := Label.new()
	label.text = label_text
	label.tooltip_text = String(label_text) + "_TIP"
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(label)
	var menu := OptionButton.new()
	menu.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	menu.focus_mode = Control.FOCUS_NONE
	menu.fit_to_longest_item = false
	menu.clip_text = true
	menu.item_selected.connect(action)
	column.add_child(menu)
	_body.append(menu)
	return menu


func _build_canvas(row: HBoxContainer) -> void:
	var column := VBoxContainer.new()
	row.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	var state_label := Label.new()
	state_label.text = &"SPRITES_STATE"
	state_label.tooltip_text = &"SPRITES_STATE_TIP"
	state_label.mouse_filter = Control.MOUSE_FILTER_PASS
	top.add_child(state_label)
	_states = OptionButton.new()
	_states.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_states.focus_mode = Control.FOCUS_NONE
	_states.item_selected.connect(func(index: int) -> void:
		_state = _state_list()[index]
		_frame = 0
		_reload())
	top.add_child(_states)
	_body.append(_states)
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
	_speed.max_value = SpriteArt.MAX_SPEED
	_speed.value_changed.connect(func(value: float) -> void:
		_change(func(art: Dictionary) -> void: art.states[_state].speed = int(value)))
	frames.add_child(_speed)
	_body.append(_speed)
	var hint := Label.new()
	hint.text = &"SPRITES_FACING"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint.custom_minimum_size = Vector2(CANVAS_SIZE, 0)
	hint.modulate = Color(1, 1, 1, 0.7)
	column.add_child(hint)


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
	_preview = PixelCanvas.new()
	_preview.preview = true
	_preview.custom_minimum_size = Vector2(32, 32)
	_preview.tooltip_text = &"BLOCKS_PREVIEW_TIP"
	column.add_child(_preview)
	var colors_label := Label.new()
	colors_label.text = &"SPRITES_COLORS"
	colors_label.tooltip_text = &"SPRITES_COLORS_TIP"
	colors_label.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(colors_label)
	var grid := GridContainer.new()
	grid.columns = 4
	column.add_child(grid)
	var swatch_group := ButtonGroup.new()
	for index in SpriteArt.COLORS + 1:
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
			_import_window.open(Vector2i(_art.width, _art.height)))
	import.tooltip_text = &"LM_IMPORT_TIP"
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

## Shows the level's sprites again (after any change, an undo included).
func _reload() -> void:
	if not visible or _stroking or editor.level == null:
		return
	var sprites := _collection()
	_ids.assign(sprites.keys())
	if not sprites.has(_id):
		_id = _ids[0] if not _ids.is_empty() else &""
	_art = (sprites[_id] as Dictionary).duplicate(true) if _id != &"" else {}
	_list.clear()
	for id in _ids:
		_list.add_item(sprites[id].name, ImageTexture.create_from_image(SpriteArt.icon(sprites[id])))
	if _id != &"":
		_list.select(_ids.find(_id))
	for control in _body:
		if control is BaseButton:
			(control as BaseButton).disabled = _art.is_empty()
		elif control is LineEdit:
			(control as LineEdit).editable = not _art.is_empty()
		elif control is SpinBox:
			(control as SpinBox).editable = not _art.is_empty()
	if for_character:
		_play.set_pressed_no_signal(_id != &"" and editor.level.character == _id)
	_rules_button.text = tr(&"RULES_BUTTON") % (_art.get("rules", []) as Array).size()
	if _rules_window.visible and not _art.is_empty():
		_rules_window.show_rules(_art.get("rules", []))
	if _art.is_empty():
		_canvas.art = {}
		_preview.art = {}
		_canvas.queue_redraw()
		_preview.queue_redraw()
		_frame_label.text = ""
		_states.clear()
		return
	_name.text = _art.name
	_name.tooltip_text = credits_tip(_art)
	if not for_character:
		_model.select(SpriteArt.MODELS.find(_art.model))
	_size.select(SpriteArt.SIZES.find(Vector2i(_art.width, _art.height)))
	var states := _state_list()
	if not _state in states:
		_state = states[0]
	if not _art.states.has(_state):  # A drawn form's state, still blank.
		_art.states[_state] = {"frames": [SpriteArt.blank_frame(_art.width, _art.height)], "speed": SpriteArt.DEFAULT_SPEED}
	if for_character:
		var body: Vector2i = _art.hitbox[_body_index()]
		_box[0].set_value_no_signal(body.x)
		_box[1].set_value_no_signal(body.y)
	else:
		var box: Rect2i = _art.box
		var values := [box.position.x, box.position.y, box.size.x, box.size.y]
		for i in _box.size():
			_box[i].max_value = _art.width if i % 2 == 0 else _art.height
			_box[i].set_value_no_signal(values[i])
	_states.clear()
	for state: StringName in states:
		_states.add_item(_state_name(state))
	_states.select(states.find(_state))
	_show_art()


func _show_art() -> void:
	var state: Dictionary = _art.states[_state]
	_frame = clampi(_frame, 0, (state.frames as Array).size() - 1)
	for canvas: PixelCanvas in [_canvas, _preview]:
		canvas.art = state
		canvas.colors = _art.colors
		canvas.width = _art.width
		canvas.height = _art.height
		canvas.box = _shown_box()
		canvas.frame = _frame
		canvas.queue_redraw()
	_speed.set_value_no_signal(state.speed)
	_frame_label.text = "%d/%d" % [_frame + 1, (state.frames as Array).size()]
	_show_colors()


func _show_colors() -> void:
	var colors: PackedColorArray = _art.get("colors", SpriteArt.default_colors())
	for index in _swatches.size():
		var color := Color(0, 0, 0, 0) if index == 0 else colors[index - 1]
		for look: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			var box := StyleBoxFlat.new()
			box.bg_color = color
			box.set_content_margin_all(0)
			box.set_border_width_all(2 if look.contains("pressed") else 0)
			box.border_color = Color.WHITE
			_swatches[index].add_theme_stylebox_override(look, box)
		_swatches[index].set_pressed_no_signal(index == _color)
	for i in 3:
		_channels[i].editable = _color > 0 and not _art.is_empty()
		if _color > 0:
			_channels[i].set_value_no_signal(roundi(colors[_color - 1][i] * CHANNEL_MAX))


func _show_frame(frame: int) -> void:
	if _art.is_empty():
		return
	_frame = posmod(frame, (_art.states[_state].frames as Array).size())
	_show_art()


# --- Editing ------------------------------------------------------------------

## Applies `edit` to a copy of the shown sprite and stores it (one undo step).
func _change(edit: Callable) -> void:
	if _art.is_empty():
		return
	var art := _art.duplicate(true)
	edit.call(art)
	var collection := _collection()
	if art == collection.get(_id):
		return
	var id := _id
	editor.edit_level(func() -> void: collection[id] = art)


func _add_sprite() -> void:
	var collection := _collection()
	if collection.size() >= (CharacterArt.MAX_CHARACTERS if for_character else SpriteArt.MAX_SPRITES):
		return
	var id := editor.level.next_character_id() if for_character else editor.level.next_sprite_id()
	var art: Dictionary
	if for_character:
		art = CharacterArt.new_character(tr(&"CHARACTERS_DEFAULT_NAME") % (collection.size() + 1))
	else:
		art = SpriteArt.new_sprite(tr(&"SPRITES_DEFAULT_NAME") % (collection.size() + 1))
	_id = id
	_frame = 0
	editor.edit_level(func() -> void: collection[id] = art)


## Removes the sprite and every placed copy of it.
func _remove_sprite() -> void:
	var id := _id
	if for_character:
		editor.edit_level(func() -> void:
			editor.level.characters.erase(id)
			if editor.level.character == id:
				editor.level.character = &"")
		return
	editor.edit_level(func() -> void:
		editor.level.sprites.erase(id)
		for room: RoomData in editor.level.rooms.values():
			room.sprites.assign(room.sprites.filter(func(sprite: Dictionary) -> bool: return sprite.type != id)))


func _use_model(index: int) -> void:
	_change(func(art: Dictionary) -> void:
		art.model = SpriteArt.MODELS[index]
		art.box = SpriteArt.default_box(art.model, art.width, art.height)
		art.props = SpriteTweaks.clean(art.model, art.get("props", {}))
		SpriteArt.fit_states(art))


## A teleport rule's spot: the windows step aside and the next click on the
## room sets it (as in the blocks editor).
func _pick_spot(index: int, action: int) -> void:
	_rules_window.hide()
	hide()
	editor.notice.emit(&"RULES_PICK_NOTICE")
	editor.picking = func(room_id: String, cell: Vector2i) -> void:
		show()
		_reload()
		_rules_window.open(_art.get("rules", []))
		_rules_window.set_spot(index, action, room_id, cell)


func _open_props() -> void:
	if not _art.is_empty():
		_props_window.forms = editor.level.forms
		_props_window.open(_art.model, _art.get("props", {}))


func _use_size(index: int) -> void:
	var size: Vector2i = SpriteArt.SIZES[index]
	_change(func(art: Dictionary) -> void: SpriteArt.resize(art, size.x, size.y))


func _apply_box() -> void:
	if for_character:
		var index := _body_index()
		var body := Vector2i(int(_box[0].value), int(_box[1].value))
		_change(func(art: Dictionary) -> void: art.hitbox[index] = body)
		return
	var box := Rect2i(int(_box[0].value), int(_box[1].value), int(_box[2].value), int(_box[3].value))
	_change(func(art: Dictionary) -> void: art.box = SpriteArt.clamp_box(box, art.width, art.height))


func _add_frame() -> void:
	var at := _frame
	if (_art.states[_state].frames as Array).size() >= SpriteArt.MAX_FRAMES:
		return
	_frame += 1
	_change(func(art: Dictionary) -> void:
		var frames: Array = art.states[_state].frames
		frames.insert(at + 1, (frames[at] as PackedByteArray).duplicate()))


func _remove_frame() -> void:
	var at := _frame
	if (_art.states[_state].frames as Array).size() <= 1:
		return
	_frame = maxi(0, _frame - 1)
	_change(func(art: Dictionary) -> void: (art.states[_state].frames as Array).remove_at(at))


func _pick_color(index: int) -> void:
	_color = index
	_show_colors()


func _apply_channels() -> void:
	if _color == 0:
		return
	var color := Color(_channels[0].value / CHANNEL_MAX, _channels[1].value / CHANNEL_MAX, _channels[2].value / CHANNEL_MAX)
	var index := _color - 1
	_change(func(art: Dictionary) -> void: art.colors[index] = color)


func _on_pixel(pixel: Vector2i, erase: bool) -> void:
	if _art.is_empty():
		return
	var width: int = _art.width
	var frames: Array = _art.states[_state].frames
	var pixels: PackedByteArray = frames[_frame]
	var at := pixel.y * width + pixel.x
	var color := 0 if erase else _color
	match _tool:
		Tool.PICKER when not erase:
			_pick_color(pixels[at])
			return
		Tool.FILL:
			pixels = BlockEditor.fill(pixels, pixel, color, width, _art.height)
		_:
			pixels[at] = color
	frames[_frame] = pixels
	_stroking = true
	_show_art()


## Imported tiles pasted into the shown frame (GraphicsImportWindow), which is
## erased first unless `keep`, with the palette row's colors when asked.
func _paste_import(pixels: PackedByteArray, size: Vector2i, offset: Vector2i, colors: PackedColorArray, credit: String, keep: bool) -> void:
	var state := _state
	var frame := _frame
	_change(func(art: Dictionary) -> void:
		var frames: Array = art.states[state].frames
		var under: PackedByteArray = frames[frame] if keep else SpriteArt.blank_frame(art.width, art.height)
		frames[frame] = SnesGraphics.paste(under, art.width, art.height, pixels, size, offset)
		if colors.size() == SpriteArt.COLORS:
			art.colors = colors
		LevelFormat.add_credit(art, credit))


func _end_stroke() -> void:
	if not _stroking:
		return
	_stroking = false
	var art := _art.duplicate(true)
	var id := _id
	var collection := _collection()
	editor.edit_level(func() -> void: collection[id] = art)
