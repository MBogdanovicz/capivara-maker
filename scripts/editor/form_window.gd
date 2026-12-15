class_name FormWindow
extends Window
## The forms editor: the level's drawn forms (power-ups, FormArt). Each plays
## as a Model (one of the capybara's forms) with its own size, the form it
## goes to when hurt and, optionally, its own physics (the same window as the
## characters'). Its look is drawn in the characters editor (one state list
## per form); a sprite with Model "form item" gives it.
##
## Every change is one undo step of the level editor (LevelEditor.edit_level).

const LIST_SIZE := Vector2(96, 120)
const FIELD_WIDTH := 112

var editor: LevelEditor

var _ids: Array[StringName] = []
var _id: StringName = &""
var _list: ItemList
var _name: LineEdit
var _model: OptionButton
var _size: OptionButton
var _damage: OptionButton
## The damage choices shown: DAMAGE_* then the other forms' ids.
var _damage_ids: Array[StringName] = []
var _fields: Array[Control] = []
var _physics_window: CharacterPhysicsWindow
var _shot_window: ShotWindow
var _rules_button: Button
var _rules_window: RulesWindow


func _ready() -> void:
	title = tr(&"FORMS_TITLE")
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
	_list.custom_minimum_size = LIST_SIZE
	_list.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_list.item_selected.connect(func(index: int) -> void:
		_id = _ids[index]
		_reload())
	left.add_child(_list)
	var buttons := HBoxContainer.new()
	left.add_child(buttons)
	_button(buttons, &"BLOCKS_NEW", _add_form).tooltip_text = &"FORMS_NEW_TIP"
	_fields.append(_button(buttons, &"BLOCKS_DELETE", _remove_form))
	var right := VBoxContainer.new()
	row.add_child(right)
	_name = LineEdit.new()
	_name.custom_minimum_size.x = FIELD_WIDTH
	_name.max_length = LevelFormat.MAX_NAME
	_name.tooltip_text = &"FORMS_NAME_TIP"
	_name.text_submitted.connect(func(_text: String) -> void: _set_name())
	_name.focus_exited.connect(_set_name)
	right.add_child(_name)
	_fields.append(_name)
	_model = _menu(right, &"FORMS_MODEL", FormArt.MODELS.map(func(m: StringName) -> String: return "CHARACTER_FORM_" + String(m).to_upper()),
		func(index: int) -> void: _change(func(form: Dictionary) -> void:
			form.model = index
			form.big = index != Capybara.Power.SMALL))
	_size = _menu(right, &"FORMS_SIZE", ["FORMS_SIZE_SMALL", "FORMS_SIZE_BIG"],
		func(index: int) -> void: _change(func(form: Dictionary) -> void: form.big = index == 1))
	_damage = _menu(right, &"FORMS_DAMAGE", [], func(index: int) -> void:
		var to := _damage_ids[index]
		_change(func(form: Dictionary) -> void: form.damage_to = to))
	var physics := _button(right, &"CHARACTERS_PHYSICS", func() -> void:
		if _id != &"":
			_physics_window.open(_form().get("props", {})))
	physics.tooltip_text = &"FORMS_PHYSICS_TIP"
	_fields.append(physics)
	var pair := HBoxContainer.new()  # Shot and rules share a row: the screen is short.
	right.add_child(pair)
	var shot := _button(pair, &"FORMS_SHOT", func() -> void:
		if _id != &"":
			_shot_window.sprites = editor.level.sprites
			_shot_window.open(_form().get("shot", {})))
	shot.tooltip_text = &"FORMS_SHOT_TIP"
	_fields.append(shot)
	_shot_window = ShotWindow.new()
	_shot_window.on_apply = func(values: Dictionary) -> void:
		_change(func(form: Dictionary) -> void: form.shot = values)
	add_child(_shot_window)
	_physics_window = CharacterPhysicsWindow.new()
	_physics_window.on_apply = func(values: Dictionary) -> void:
		_change(func(form: Dictionary) -> void: form.props = values)
	add_child(_physics_window)
	_rules_button = _button(pair, &"", func() -> void:
		if _id != &"":
			_rules_window.open(_form().get("rules", [])))
	_rules_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_rules_button.tooltip_text = tr(&"FORMS_RULES_TIP")  # Not auto-translated: the text has a count.
	_fields.append(_rules_button)
	_rules_window = RulesWindow.new()
	_rules_window.editor = editor
	_rules_window.for_character = true
	_rules_window.changed.connect(func(rules: Array) -> void: _change(func(form: Dictionary) -> void: form.rules = rules))
	_rules_window.pick_requested.connect(_pick_spot)
	add_child(_rules_window)
	editor.changed.connect(_reload)


func open() -> void:
	popup_centered()
	_reload()


func _form() -> Dictionary:
	return editor.level.forms.get(_id, {}) if editor.level != null else {}


func _reload() -> void:
	if not visible or editor.level == null:
		return
	var forms := editor.level.forms
	_ids.assign(forms.keys())
	if not forms.has(_id):
		_id = _ids[0] if not _ids.is_empty() else &""
	_list.clear()
	for id in _ids:
		_list.add_item(forms[id].name)
	for control in _fields:
		if control is BaseButton:
			(control as BaseButton).disabled = _id == &""
		elif control is LineEdit:
			(control as LineEdit).editable = _id != &""
	if _id == &"":
		_name.text = ""
		_rules_button.text = tr(&"RULES_BUTTON") % 0
		return
	_list.select(_ids.find(_id))
	var form := _form()
	_rules_button.text = tr(&"RULES_BUTTON") % (form.get("rules", []) as Array).size()
	if _rules_window.visible:
		_rules_window.show_rules(form.get("rules", []))
	_name.text = form.name
	_model.select(form.model)
	_size.select(1 if form.big else 0)
	_damage_ids.assign([FormArt.DAMAGE_SMALL, FormArt.DAMAGE_BIG, FormArt.DAMAGE_DIE])
	_damage.clear()
	for key in ["FORMS_DAMAGE_SMALL", "FORMS_DAMAGE_BIG", "FORMS_DAMAGE_DIE"]:
		_damage.add_item(tr(key))
	for id in _ids:
		if id != _id:
			_damage_ids.append(id)
			_damage.add_item(forms[id].name)
	_damage.select(maxi(0, _damage_ids.find(form.damage_to)))


func _change(edit: Callable) -> void:
	if _id == &"":
		return
	var form := _form().duplicate(true)
	edit.call(form)
	var id := _id
	editor.edit_level(func() -> void: editor.level.forms[id] = form)


## A teleport rule's spot: the windows step aside and the next click on the
## room sets it (as in the blocks editor).
func _pick_spot(index: int, action: int) -> void:
	_rules_window.hide()
	hide()
	editor.notice.emit(&"RULES_PICK_NOTICE")
	editor.picking = func(room_id: String, cell: Vector2i) -> void:
		open()
		_rules_window.open(_form().get("rules", []))
		_rules_window.set_spot(index, action, room_id, cell)


func _set_name() -> void:
	var text := _name.text.strip_edges()
	if _id != &"" and text != "" and text != _form().name:
		_change(func(form: Dictionary) -> void: form.name = text)


func _add_form() -> void:
	if editor.level.forms.size() >= FormArt.MAX_FORMS:
		return
	var id := editor.level.next_form_id()
	var form := FormArt.new_form(tr(&"FORMS_DEFAULT_NAME") % String(id).trim_prefix(FormArt.PREFIX))
	_id = id
	editor.edit_level(func() -> void: editor.level.forms[id] = form)


## Removes the form: forms hurt into it go back to small, items that gave it
## give nothing, and the characters lose its art.
func _remove_form() -> void:
	var id := _id
	editor.edit_level(func() -> void: remove_form(editor.level, id))


static func remove_form(level: LevelData, id: StringName) -> void:
	level.forms.erase(id)
	for form: Dictionary in level.forms.values():
		if form.damage_to == id:
			form.damage_to = FormArt.DAMAGE_SMALL
	for sprite: Dictionary in level.sprites.values():
		if sprite.get("props", {}).get("form") == id:
			sprite.props.erase("form")
	for character: Dictionary in level.characters.values():
		for state: StringName in character.states.keys():
			if String(state).begins_with(String(id) + "_"):
				character.states.erase(state)


func _menu(parent: VBoxContainer, label_key: StringName, items: Array, picked: Callable) -> OptionButton:
	var label := Label.new()
	label.text = label_key
	label.tooltip_text = String(label_key) + "_TIP"
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(label)
	var menu := OptionButton.new()
	menu.focus_mode = Control.FOCUS_NONE
	menu.custom_minimum_size.x = FIELD_WIDTH
	menu.fit_to_longest_item = false
	menu.clip_text = true
	menu.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	for key: String in items:
		menu.add_item(tr(key))
	menu.item_selected.connect(picked)
	parent.add_child(menu)
	_fields.append(menu)
	return menu


func _button(parent: Container, key: StringName, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(pressed)
	parent.add_child(button)
	return button
