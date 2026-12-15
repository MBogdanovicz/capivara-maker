extends RefCounted
## Headless tests for drawn playable characters (CharacterArt, CharacterLook,
## the characters editor). Run from physics_tests.gd, whose helpers they use.

const EditorScene := preload("res://scenes/editor/level_editor.tscn")
const MainScene := preload("res://scenes/main.tscn")

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	test_format_round_trip()
	test_physics_clean_and_apply()
	test_pick_falls_back()
	await test_look_states()
	await test_playtest_uses_character()
	await test_editor_adds_plays_and_removes()
	test_physics_window_stores_changes_only()


func _sample() -> Dictionary:
	var art := CharacterArt.new_character("Otter")
	_dot(art, &"small_idle")
	art.hitbox[1] = Vector2i(10, 28)
	art.props = {&"walk_cap": 26, &"jump_speeds": [90, 90, 90, 90, 90, 90, 90, 90]}
	return art


func _dot(art: Dictionary, key: StringName) -> void:
	var frame: PackedByteArray = art.states[key].frames[0]
	frame[frame.size() - 8] = 2
	art.states[key].frames[0] = frame


func test_format_round_trip() -> void:
	var level := LevelEditor.blank_level()
	level.characters[&"character:1"] = _sample()
	level.character = &"character:1"
	var data := LevelFormat.to_dict(level)
	var states: Dictionary = (data.characters as Array)[0].states
	t._check(states.size() == 1 and states.has("small_idle"), "only drawn character states are saved (%d)" % states.size())
	var errors: Array[String] = []
	var back := LevelFormat.from_json(LevelFormat.to_json(level), errors)
	t._check(back != null and errors.is_empty(), "a level with a character loads back (%s)" % ", ".join(errors))
	if back == null:
		return
	t._check(back.character == &"character:1", "with the character it plays with")
	t._check(back.characters[&"character:1"] == level.characters[&"character:1"], "and the character the same (blank states filled again)")
	t._check(back.characters[&"character:1"].hitbox[1] == Vector2i(10, 28), "with its hitbox")
	var bad := CharacterArt.read_hitbox([1, 99, "x", 20])
	t._check(bad[0] == Vector2i(6, 32) and bad[1] == Vector2i(Capybara.BIG_BODY_SIZE), "hitbox values are clamped, damaged ones are the capybara's (%s)" % [bad])
	data = LevelFormat.to_dict(level)
	data.characters = []
	errors.clear()
	t._check(LevelFormat.from_dict(data, errors) == null, "a level playing a missing character does not load")


func test_physics_clean_and_apply() -> void:
	var clean := CharacterArt.clean_physics({"walk_cap": 500, "nope": 3, "gravity_held": 2.0, "jump_speeds": [1, 2], "spin_jump_speeds": [1, 2, 3, 4, 5, 6, 7, 8]})
	t._check(clean == {&"walk_cap": 127, &"gravity_held": 2, &"spin_jump_speeds": [1, 2, 3, 4, 5, 6, 7, 8]}, "physics values are clamped and checked (%s)" % clean)
	var base := PlayerPhysics.new()
	var physics := CharacterArt.apply_physics(base, clean)
	t._check(physics.walk_cap == 127 and physics.spin_jump_speeds[7] == 8 and physics.run_cap == base.run_cap, "the character's values replace the capybara's")
	t._check(base.walk_cap == 20, "on a copy")
	for preset: StringName in CharacterArt.PRESETS:
		var values: Dictionary = CharacterArt.PRESETS[preset]
		t._check(CharacterArt.clean_physics(values) == values, "preset %s is valid" % preset)


func test_pick_falls_back() -> void:
	var art := CharacterArt.new_character("A")
	t._check(CharacterArt.pick(art, &"big", &"run") == &"", "nothing drawn: no art state")
	_dot(art, &"small_idle")
	t._check(CharacterArt.pick(art, &"pepper", &"run") == &"small_idle", "anything falls back to small standing")
	_dot(art, &"big_run")
	t._check(CharacterArt.pick(art, &"pepper", &"run") == &"big_run", "a power form falls back to the big form")
	_dot(art, &"pepper_idle")
	t._check(CharacterArt.pick(art, &"pepper", &"run") == &"big_run", "the same state of the big form comes before the form's standing")
	t._check(CharacterArt.pick(art, &"pepper", &"jump") == &"pepper_idle", "then the form's own standing")


func test_look_states() -> void:
	await t._setup(t._flat_map(20))
	var c := t._player
	var art := CharacterArt.new_character("A")
	CharacterLook.attach(c, art)
	await t._frames(1)
	t._check(c.self_modulate.a == 1.0, "with nothing drawn the capybara's own look stays")
	_dot(art, &"small_idle")
	CharacterLook.attach(c, art)
	await t._frames(1)
	var looks := c.get_children().filter(func(n: Node) -> bool: return n is CharacterLook)
	t._check(looks.size() == 1 and c.self_modulate.a == 0.0, "a drawn character replaces the capybara's look")
	t._check(CharacterLook.state_of(c) == &"idle", "standing shows idle (%s)" % CharacterLook.state_of(c))
	t._input.direction = 1
	await t._frames(10)
	t._check(CharacterLook.state_of(c) == &"walk", "walking shows walk")
	t._input.direction = 0
	t._press_jump()
	await t._frames(2)
	t._check(CharacterLook.state_of(c) == &"jump", "rising shows jump")
	await t._wait_for(func() -> bool: return c.y_speed > 0.0, 60)
	t._check(CharacterLook.state_of(c) == &"fall", "falling shows fall")
	c.set_power(Capybara.Power.KITE)
	t._check(CharacterLook.form_of(c) == &"kite", "the form follows the power")
	_dot(art, &"small_win")
	CharacterLook.attach(c, art)
	c.set_power(Capybara.Power.SMALL)
	CharacterLook.celebrate(c)
	var look: CharacterLook = c.get_children().filter(func(n: Node) -> bool: return n is CharacterLook)[0]
	t._check(look.won, "clearing the level makes it celebrate")
	CharacterLook.attach(c, {})
	t._check(c.self_modulate.a == 1.0, "no character: the capybara again")


func test_playtest_uses_character() -> void:
	var level := LevelEditor.blank_level()
	level.first_room().entrance = RoomData.feet_of(Vector2i(6, LevelEditor.NEW_HEIGHT - 3))
	level.characters[&"character:1"] = _sample()
	level.character = &"character:1"
	EditorSession.level = level
	EditorSession.playtesting = true
	var game := MainScene.instantiate()
	t.add_child(game)
	await t._frames(2)
	var players := game.find_children("*", "Capybara", true, false)
	var player: Capybara = players[0] if not players.is_empty() else null
	var ok := player != null and player.physics.walk_cap == 26 and player.physics.jump_speeds[0] == 90
	t._check(ok, "the playtest plays with the character's physics (%s)" % [player.physics.walk_cap if player != null else "no player"])
	var looks := player.get_children().filter(func(n: Node) -> bool: return n is CharacterLook) if player != null else []
	t._check(looks.size() == 1, "and its art")
	if player != null:
		player.set_power(Capybara.Power.BIG)
		await t._frames(2)
		t._check(player.body_size() == Vector2(10, 28), "and its hitbox (%s)" % player.body_size())
		t._check(player.contact_size() == Capybara.BIG_CONTACT_SIZE + Vector2(-2, 4), "touching enemies follows it (%s)" % player.contact_size())
	game.queue_free()
	EditorSession.level = null
	EditorSession.playtesting = false
	await t._frames(1)


func test_editor_adds_plays_and_removes() -> void:
	EditorSession.level = null
	var editor: LevelEditor = EditorScene.instantiate()
	t.add_child(editor)
	await t._frames(1)
	var characters: SpriteEditor = null
	for node in editor.find_children("*", "", true, false):
		if node is SpriteEditor and (node as SpriteEditor).for_character:
			characters = node
	t._check(characters != null, "the editor has a characters editor")
	if characters != null:
		characters.open()
		characters._add_sprite()
		var id: StringName = editor.level.characters.keys()[0] if not editor.level.characters.is_empty() else &""
		t._check(CharacterArt.is_custom(id) and editor.level.sprites.is_empty(), "New draws a character")
		characters._play.button_pressed = true
		t._check(editor.level.character == id, "the level plays with it")
		characters._state = &"big_idle"
		characters._reload()
		characters._box[1].value = 30
		var hitbox: Array = editor.level.characters[id].hitbox
		t._check(hitbox[1] == Vector2i(12, 30) and hitbox[0] == Vector2i(12, 14), "the hitbox fields change the shown form's body")
		characters._physics_window.on_apply.call({&"run_cap": 40})
		t._check(editor.level.characters[id].props == {&"run_cap": 40}, "its physics are stored")
		characters._remove_sprite()
		t._check(editor.level.characters.is_empty() and editor.level.character == &"", "removing it goes back to the capybara")
		editor.undo()
		t._check(editor.level.character == id, "undo brings it back")
	editor.queue_free()
	EditorSession.level = null
	await t._frames(1)


func test_physics_window_stores_changes_only() -> void:
	var window := CharacterPhysicsWindow.new()
	var stored := [{}]
	window.on_apply = func(values: Dictionary) -> void: stored[0] = values
	t.add_child(window)
	window.open({&"walk_cap": 24})
	(window._fields[&"gravity_held"] as SpinBox).value = 2
	t._check(stored[0] == {&"walk_cap": 24, &"gravity_held": 2}, "the physics window stores only what differs from the capybara (%s)" % stored[0])
	window._use_preset(CharacterArt.PRESETS.keys().find(&"high_jump") + 1)
	t._check(stored[0] == CharacterArt.PRESETS[&"high_jump"], "a preset sets its values (%s)" % stored[0])
	window._show({})
	window._apply()
	t._check(stored[0].is_empty(), "capybara values clear them")
	window.queue_free()
