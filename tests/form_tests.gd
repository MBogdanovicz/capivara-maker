extends RefCounted
## Headless tests for the forms made in a level (FormArt, Forms) and the
## sprite Model "form item". Run from physics_tests.gd, whose helpers they use.

const EditorScene := preload("res://scenes/editor/level_editor.tscn")

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	test_round_trip()
	await test_form_physics_and_size()
	await test_hurt_goes_to_damage_form()
	await test_item_gives_form()
	await test_block_gives_drawn_item()
	test_character_art_per_form()
	test_remove_form()
	await test_editor()


func _forms() -> Dictionary:
	var fast := FormArt.new_form("Fast")
	fast.model = Capybara.Power.BIG
	fast.props = {&"walk_cap": 40}
	var tiny := FormArt.new_form("Tiny")
	tiny.model = Capybara.Power.PEPPER
	tiny.big = false
	tiny.damage_to = &"form:1"
	var glass := FormArt.new_form("Glass")
	glass.damage_to = FormArt.DAMAGE_DIE
	return {&"form:1": fast, &"form:2": tiny, &"form:3": glass}


func _form_item(form: StringName) -> Dictionary:
	var sprite := SpriteArt.new_sprite("Fast item", &"base:form_item")
	sprite.props = {&"form": form, &"item_moves": PowerItem.Moves.STILL}
	return sprite


func test_round_trip() -> void:
	var level := LevelEditor.blank_level()
	level.forms = _forms()
	level.sprites[&"sprite:1"] = _form_item(&"form:1")
	var errors: Array[String] = []
	var back := LevelFormat.from_json(LevelFormat.to_json(level), errors)
	t._check(back != null and back.forms.size() == 3, "forms are saved and loaded (%s)" % ", ".join(errors))
	if back == null:
		return
	var tiny: Dictionary = back.forms[&"form:2"]
	t._check(tiny.model == Capybara.Power.PEPPER and not tiny.big and tiny.damage_to == &"form:1", "with Model, size and damage form")
	t._check(back.forms[&"form:1"].props.get(&"walk_cap") == 40, "and their own physics")
	t._check(back.sprites[&"sprite:1"].props.get(&"form") == &"form:1", "a form item keeps the form it gives")
	var data := LevelFormat.to_dict(level)
	data.forms = data.forms.filter(func(f: Dictionary) -> bool: return f.id != "form:1")
	back = LevelFormat.from_dict(data, errors)
	t._check(back != null and back.forms[&"form:2"].damage_to == FormArt.DAMAGE_SMALL, "hurt into a missing form goes back to small")


func test_form_physics_and_size() -> void:
	await t._setup(t._flat_map(20))
	var c := t._player
	var base := c.physics
	c.forms.setup(c, _forms(), base)
	c.forms.set_form(c, &"form:1")
	t._check(c.power == Capybara.Power.BIG and c.is_big() and c.physics.walk_cap == 40, "a form plays as its Model with its physics")
	t._check(base.walk_cap != 40, "the character's physics stay apart")
	c.forms.set_form(c, &"form:2")
	t._check(c.power == Capybara.Power.PEPPER and not c.is_big(), "a pepper form can have a small body")
	t._check(c.physics.walk_cap == base.walk_cap, "a form without physics plays with the character's")
	c.set_power(Capybara.Power.BIG)
	t._check(c.forms.current == &"" and c.physics == base, "a fixed form takes the drawn one away")


func test_hurt_goes_to_damage_form() -> void:
	await t._setup(t._flat_map(20))
	var c := t._player
	c.forms.setup(c, _forms(), c.physics)
	var died := [false]
	c.died.connect(func() -> void: died[0] = true)
	c.forms.set_form(c, &"form:2")
	c._get_hurt()
	t._check(c.forms.current == &"form:1" and c.is_big() and not died[0], "hurt goes to the form's damage form")
	await t._frames(Capybara.SHRINK_FRAMES + 2)
	c._invulnerable = 0
	c._get_hurt()
	t._check(c.forms.current == &"" and c.power == Capybara.Power.SMALL and not died[0], "the default damage form is the small capybara")
	await t._frames(Capybara.SHRINK_FRAMES + 2)
	c._invulnerable = 0
	c.forms.set_form(c, &"form:3")
	c._get_hurt()
	t._check(died[0], "a form can make the capybara die when hurt")


func test_item_gives_form() -> void:
	await t._setup(t._flat_map(20))
	var c := t._player
	c.forms.setup(c, _forms(), c.physics)
	var item := SpriteFactory.make_form_item({&"form": &"form:1", &"item_moves": PowerItem.Moves.STILL})
	t._check(item.kind == PowerItem.Kind.FORM and item.moves_as() == PowerItem.Kind.PEPPER, "a still form item moves like the pepper")
	t._level.add_child(item)
	item.global_position = c.global_position
	item.reset_physics_interpolation()
	await t._frames(3)
	t._check(c.forms.current == &"form:1" and c.physics.walk_cap == 40, "touching it gives its form")
	t._check(c._transform_timer > 0, "with the frozen change animation")
	await t._frames(Capybara.PEPPER_FRAMES + 2)


func test_block_gives_drawn_item() -> void:
	await t._setup(t._block_room("?"))
	var c := t._player
	c.forms.setup(c, _forms(), c.physics)
	var factory := SpriteFactory.new(t._level, c)
	factory.drawn = {&"sprite:1": _form_item(&"form:1")}
	t._level.rules.factory = factory
	var cell := Vector2i(4, 2)
	t._level.refresh_cell(cell, &"base:surprise", {"content": &"sprite:1"})
	t._check(t._level.content_at(cell) == AsciiLevel.Content.DRAWN, "a surprise block can hold a drawn form item")
	t._level.hit_from_below(cell, c)
	var item := t._first_item()
	t._check(item != null and item.kind == PowerItem.Kind.FORM and item.form_id == &"form:1", "hitting it lets the item out")
	t._check(item != null and item.has_meta(&"drawn_sprite"), "with its own art")
	t._check(t._level.content_at(cell) == AsciiLevel.Content.NONE, "and the block is empty then")
	if item != null:
		item.queue_free()
	t._level.rules.factory = null


func test_character_art_per_form() -> void:
	var art := CharacterArt.new_character("Hero")
	var filled := PackedByteArray()
	filled.resize(art.width * art.height)
	filled.fill(1)
	art.states[&"form:1_run"] = {"frames": [filled], "speed": 8}
	SpriteArt.fit_states(art)
	t._check(art.states.has(&"form:1_run"), "a character keeps the art of a drawn form")
	t._check(CharacterArt.pick(art, &"form:1", &"run", &"big") == &"form:1_run", "a drawn form shows its own art")
	t._check(CharacterArt.pick(art, &"form:2", &"run", &"big") == &"", "nothing drawn: no art")
	art.states[&"big_jump"].frames[0] = filled
	t._check(CharacterArt.pick(art, &"form:1", &"jump", &"big") == &"big_jump", "else the art of its Model's form")


func test_remove_form() -> void:
	var level := LevelEditor.blank_level()
	level.forms = _forms()
	level.sprites[&"sprite:1"] = _form_item(&"form:1")
	var art := CharacterArt.new_character("Hero")
	art.states[&"form:1_idle"] = art.states[&"small_idle"].duplicate(true)
	level.characters[&"character:1"] = art
	FormWindow.remove_form(level, &"form:1")
	t._check(not level.forms.has(&"form:1") and level.forms[&"form:2"].damage_to == FormArt.DAMAGE_SMALL, "removing a form: forms hurt into it go small")
	t._check(not level.sprites[&"sprite:1"].props.has(&"form"), "its items give nothing")
	t._check(not art.states.has(&"form:1_idle"), "and the characters lose its art")


func test_editor() -> void:
	EditorSession.level = null
	var editor: LevelEditor = EditorScene.instantiate()
	t.add_child(editor)
	await t._frames(1)
	var windows := editor.find_children("*", "FormWindow", true, false)
	t._check(windows.size() == 1, "the editor has a forms editor")
	if windows.size() == 1:
		var forms: FormWindow = windows[0]
		forms.open()
		forms._add_form()
		forms._add_form()
		t._check(editor.level.forms.size() == 2, "New makes a form")
		forms._model.select(Capybara.Power.SMALL)
		forms._model.item_selected.emit(Capybara.Power.SMALL)
		var form: Dictionary = editor.level.forms[forms._id]
		t._check(form.model == Capybara.Power.SMALL and not form.big, "the Model menu changes it (a small Model makes it small)")
		t._check(forms._damage.item_count == 4, "it can be hurt into the other form")
		forms._physics_window.on_apply.call({&"walk_cap": 30})
		t._check(editor.level.forms[forms._id].props == {&"walk_cap": 30}, "its physics are stored")
		forms._shot_window.sprites = editor.level.sprites
		forms._shot_window.open({})
		forms._shot_window._use_preset(&"straight")
		var shot: Dictionary = editor.level.forms[forms._id].shot
		t._check(shot.get(&"speed_x") == 64 and shot.get(&"gravity") == 0 and not shot.has(&"max"), "a ready-made shot is stored (only what differs from the ember)")
		forms._shot_window._on.button_pressed = false
		t._check(editor.level.forms[forms._id].shot.is_empty(), "turning the shot off removes it")
		forms._shot_window.hide()
		forms.hide()
	editor.edit_level(func() -> void: editor.level.sprites[&"sprite:1"] = _form_item(&"form:1"))
	var cell := Vector2i(3, 3)
	editor.tool = LevelEditor.Tool.BLOCKS
	editor.select_block(&"base:surprise")
	editor._apply_at(cell)
	editor.tool = LevelEditor.Tool.SPRITES
	editor.select_sprite(&"sprite:1")
	editor._apply_at(cell)
	t._check(editor.room.prop(cell, "content", &"") == &"sprite:1" and editor.room.sprites.is_empty(), "a form item dropped on a surprise block goes inside")
	var props := SpritePropsWindow.new()
	props.forms = editor.level.forms
	t.add_child(props)
	props.open(&"base:form_item", {&"form": &"form:2"})
	t._check(props.props().get(&"form") == &"form:2", "the properties window picks the form")
	props.queue_free()
	editor.queue_free()
	await t._frames(1)
