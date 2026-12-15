extends RefCounted
## Headless tests for drawn sprites (SpriteArt, SpriteLook, the sprites
## editor). Run from physics_tests.gd, whose helpers they use.

const BlockTests := preload("res://tests/block_tests.gd")
const EditorScene := preload("res://scenes/editor/level_editor.tscn")
const MainScene := preload("res://scenes/main.tscn")

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	test_format_round_trip()
	test_resize_keeps_the_feet()
	await test_factory_and_states()
	await test_editor_adds_and_undoes()
	await test_playtest_spawns_drawn_sprite()
	test_tweaks_defaults_and_clean()
	await test_unstompable_drawn_sprite_hurts()
	await test_spin_bounces_off_unstompable_drawn_sprite()
	await test_props_window_stores_changes_only()
	await test_rules_bounce_off_without_model_contact()
	await test_rules_on_own_moments()
	await test_rules_on_switch()
	await test_model_less_sprite()
	await test_spawn_sprite_rule()
	await test_stomp_results()
	await test_through_blocks()
	await test_capybara_near_condition()
	await test_cannon_block_shoots_both_ways()
	await test_placed_bullet_flies()


func _sample() -> Dictionary:
	var sprite := SpriteArt.new_sprite("Turtle", &"base:jabuti")
	SpriteArt.resize(sprite, 16, 24)
	sprite.colors[0] = Color("#123456")
	var shell: PackedByteArray = sprite.states[&"shell"].frames[0]
	shell[5] = 3
	sprite.states[&"shell"].frames[0] = shell
	sprite.box = Rect2i(3, 10, 10, 14)
	var rule := BlockRules.new_rule()
	rule.trigger = &"hits_wall"
	rule.actions = [BlockRules.new_action(&"sprite_bounce")]
	sprite.rules = [rule]
	return sprite


func test_format_round_trip() -> void:
	var level := LevelEditor.blank_level()
	level.sprites[&"sprite:1"] = _sample()
	level.first_room().add_sprite(&"sprite:1", Vector2i(4, 10), 0, {})
	var errors: Array[String] = []
	var back := LevelFormat.from_json(LevelFormat.to_json(level), errors)
	t._check(back != null and errors.is_empty(), "a level with a drawn sprite loads back (%s)" % ", ".join(errors))
	if back == null:
		return
	var sprite: Dictionary = back.sprites.get(&"sprite:1", {})
	t._check(sprite == level.sprites[&"sprite:1"], "the drawn sprite comes back the same")
	t._check(back.first_room().sprites[0].type == &"sprite:1", "and so does its placed copy")
	var data := LevelFormat.to_dict(level)
	(data.sprite_art as Array)[0].model = "base:nothing"
	errors.clear()
	t._check(LevelFormat.from_dict(data, errors) == null, "a damaged drawn sprite does not load")
	data = LevelFormat.to_dict(level)
	data.sprite_art = []
	errors.clear()
	t._check(LevelFormat.from_dict(data, errors) == null, "a placed sprite whose drawing is missing does not load")


## Resizing keeps the drawing's bottom middle in place.
func test_resize_keeps_the_feet() -> void:
	var sprite := SpriteArt.new_sprite("A")
	var walk: PackedByteArray = sprite.states[&"walk"].frames[0]
	walk[15 * 16 + 8] = 1
	sprite.states[&"walk"].frames[0] = walk
	SpriteArt.resize(sprite, 32, 32)
	var frame: PackedByteArray = sprite.states[&"walk"].frames[0]
	t._check(frame.size() == 32 * 32 and frame[31 * 32 + 16] == 1, "resizing keeps the bottom middle pixel")


func test_factory_and_states() -> void:
	await t._setup(PackedStringArray(["#..........#", "#S.........#", "###########"]))
	var factory := SpriteFactory.new(t._level, t._player)
	factory.drawn = {&"sprite:1": _sample()}
	var node := factory.make({"type": &"sprite:1", "cell": Vector2i(5, 1), "extra": 0, "position": Vector2(80, 32)})
	var jabuti := node as Jabuti
	t._check(jabuti != null and node.get_meta(&"sprite_type") == &"base:jabuti", "a drawn sprite is its Model")
	if jabuti == null:
		return
	var look: SpriteLook = null
	for child in node.get_children():
		if child is SpriteLook:
			look = child
	t._check(look != null and node.self_modulate.a == 0.0, "with its own art instead of the Model's")
	t._check(jabuti.get_contact_rect() == Rect2(node.global_position + Vector2(-5, -14), Vector2(10, 14)), "and its hitbox (%s)" % jabuti.get_contact_rect())
	var states: Array = SpriteArt.STATES[&"base:jabuti"]
	t._check(SpriteLook.state_of(jabuti, states) == &"walk", "walking shows the walk state")
	jabuti.mode = PillBug.Mode.STUNNED
	t._check(SpriteLook.state_of(jabuti, states) == &"shell", "in its shell shows the shell state")
	node.queue_free()
	var board := Springboard.new()
	board.look = 2
	t._check(SpriteLook.state_of(board, SpriteArt.STATES[&"base:springboard"]) == &"down", "a squashed springboard shows its squashed state")
	board.free()


func test_editor_adds_and_undoes() -> void:
	EditorSession.level = null
	var editor: LevelEditor = EditorScene.instantiate()
	t.add_child(editor)
	await t._frames(1)
	var sprites: SpriteEditor = null
	for node in editor.find_children("*", "", true, false):
		if node is SpriteEditor and not (node as SpriteEditor).for_character:
			sprites = node
	t._check(sprites != null, "the editor has a sprites editor")
	if sprites != null:
		sprites.open()
		sprites._add_sprite()
		t._check(editor.level.sprites.size() == 1, "New draws a sprite")
		sprites._use_model(SpriteArt.MODELS.find(&"base:springboard"))
		var sprite: Dictionary = editor.level.sprites.values()[0]
		t._check(sprite.model == &"base:springboard" and sprite.states.has(&"down"), "the Model gives it its states")
		editor.undo()
		editor.undo()
		t._check(editor.level.sprites.is_empty(), "undo takes it away")
	editor.queue_free()
	EditorSession.level = null
	await t._frames(1)


func test_playtest_spawns_drawn_sprite() -> void:
	var level := LevelEditor.blank_level()
	level.first_room().entrance = RoomData.feet_of(Vector2i(6, LevelEditor.NEW_HEIGHT - 3))
	level.sprites[&"sprite:1"] = _sample()
	level.first_room().add_sprite(&"sprite:1", Vector2i(12, LevelEditor.NEW_HEIGHT - 3), 0, {})
	EditorSession.level = level
	EditorSession.playtesting = true
	var game := MainScene.instantiate()
	t.add_child(game)
	await t._frames(3)
	var found := false
	for node in t.get_tree().get_nodes_in_group(&"enemies"):
		if node.get_meta(&"drawn_sprite", &"") == &"sprite:1":
			found = true
	t._check(found, "the playtest spawns the drawn sprite")
	game.queue_free()
	EditorSession.level = null
	EditorSession.playtesting = false
	await t._frames(1)


func test_tweaks_defaults_and_clean() -> void:
	var walker := SpriteTweaks.defaults(&"base:pill_bug")
	t._check(walker.stompable and walker.carryable and walker.walk_speed == 8 and walker.gravity == 3,
		"a pill bug Model gives its own values (%s)" % walker)
	t._check(not SpriteTweaks.defaults(&"base:bromeliad").stompable, "the bromeliad Model cannot be stomped")
	var props := SpriteTweaks.clean(&"base:pill_bug", {"walk_speed": 500, "stompable": "no", "carryable": false, "wings": true})
	t._check(props == {&"walk_speed": 64, &"carryable": false}, "clean keeps known values in range (%s)" % props)
	t._check(SpriteTweaks.clean(&"base:gold_key", {"walk_speed": 4}).is_empty(), "and drops what the Model does not use")
	var bug: PillBug = SpriteFactory.PillBugScene.instantiate()
	SpriteTweaks.apply(bug, {&"walk_speed": 20, &"stompable": false, &"bump_proof": true})
	t._check(bug.walk_speed == 20 and not bug.can_be_stomped() and not bug.is_bumpable(), "apply gives the node the values")
	bug.free()


func test_unstompable_drawn_sprite_hurts() -> void:
	await t._setup(t._flat_map(40))
	var bug := _spiky(Vector2(200, 64))
	var p := t._player
	p.set_power(Capybara.Power.BIG)
	p._invulnerable = 0
	p.global_position = Vector2(200, 44)
	p.y_speed = 32.0
	await t._wait_for(func() -> bool: return p.is_transforming() or p.power == Capybara.Power.SMALL, 12)
	t._check(p.power == Capybara.Power.SMALL or p.is_transforming(), "landing on a drawn sprite that cannot be stomped hurts")
	t._check(bug.mode == PillBug.Mode.WALK, "and the sprite is not stomped")


func test_spin_bounces_off_unstompable_drawn_sprite() -> void:
	await t._setup(t._flat_map(40))
	var bug := _spiky(Vector2(200, 64))
	var p := t._player
	p.set_power(Capybara.Power.BIG)
	p._invulnerable = 0
	p.is_spinning = true
	p.global_position = Vector2(200, 44)
	p.y_speed = 32.0
	var bounced := await t._wait_for(func() -> bool: return p.y_speed < 0.0, 12)
	t._check(bounced and p.power == Capybara.Power.BIG and bug.mode == PillBug.Mode.WALK,
		"a spin jump bounces off a drawn sprite that cannot be stomped, unhurt, and leaves it alone")


func _spiky(feet: Vector2, props := {&"stompable": false}, rules := [], model := &"base:pill_bug") -> PillBug:
	var sprite := SpriteArt.new_sprite("Spiky", model)
	sprite.props = props
	sprite.rules = rules
	t._level.rules.load_sprites({&"sprite:1": sprite})
	var factory := SpriteFactory.new(t._level, t._player)
	factory.drawn = {&"sprite:1": sprite}
	t._level.rules.factory = factory
	var bug := factory.make({"type": &"sprite:1", "cell": Vector2i(12, 3), "extra": 0, "position": feet}) as PillBug
	t._level.add_child(bug)
	bug.global_position = feet
	if model != &"base:none":
		bug.walk_speed = 0
		bug.x_speed = 0
	return bug


func test_props_window_stores_changes_only() -> void:
	var window := SpritePropsWindow.new()
	var stored := [{}]
	window.on_apply = func(values: Dictionary) -> void: stored[0] = values
	t.add_child(window)
	window.open(&"base:pill_bug", {&"walk_speed": 12})
	(window._fields[&"stompable"] as CheckBox).button_pressed = false
	window._apply()
	t._check(stored[0] == {&"walk_speed": 12, &"stompable": false}, "the properties window stores only what differs from the Model (%s)" % stored[0])
	window._show({})
	window._apply()
	t._check(stored[0].is_empty(), "Model values clear them")
	window.queue_free()


func _rule(trigger: StringName, action: StringName, value := -1) -> Dictionary:
	var rule := BlockRules.new_rule()
	rule.trigger = trigger
	var made := BlockRules.new_action(action)
	if value >= 0:
		made.value = value
	rule.actions = [made]
	return rule


func test_rules_bounce_off_without_model_contact() -> void:
	await t._setup(t._flat_map(40))
	var bug := _spiky(Vector2(200, 64), {&"player_contact": false}, [_rule(&"player_top", &"bounce", 1)])
	var p := t._player
	p.set_power(Capybara.Power.BIG)
	p._invulnerable = 0
	p.global_position = Vector2(200, 44)
	p.y_speed = 32.0
	var bounced := await t._wait_for(func() -> bool: return p.y_speed < 0.0, 12)
	t._check(bounced and p.power == Capybara.Power.BIG and bug.mode == PillBug.Mode.WALK,
		"with the Model contact off, a landing rule makes the capybara bounce off unhurt (the sprite lives)")
	await t._frames(40)
	p.global_position = Vector2(bug.global_position.x - 4.0, 80)
	p.y_speed = 0.0
	await t._frames(4)
	t._check(p.power == Capybara.Power.BIG and not p.is_transforming(), "and touching its side does nothing without a rule")


func test_rules_on_own_moments() -> void:
	await t._setup(PackedStringArray(["#..........#", "#S.........#", "#..........#", "###########"]))
	var speed_rule := _rule(&"appears", &"sprite_walk_speed", 16)
	var bug := _spiky(Vector2(120, 48), {}, [speed_rule, _rule(&"hits_wall", &"sprite_bounce", 40)])
	bug.walk_speed = 8
	bug.direction = 1
	await t._frames(2)
	t._check(bug.walk_speed == 16, "an appears rule runs once the sprite is there (walk speed %d)" % bug.walk_speed)
	var hopped := await t._wait_for(func() -> bool: return bug.y_speed < 0.0, 120)
	t._check(hopped, "a hits-a-wall rule runs when it reaches the wall")
	var data := SpriteArt.to_data(SpriteArt.from_data(SpriteArt.to_data(_sample())))
	t._check((data.rules as Array).size() == 1 and data.rules[0].trigger == "hits_wall", "sprite rules are saved and read back")


func test_rules_on_switch() -> void:
	await t._setup(t._flat_map(40))
	var rules := t._level.rules
	rules.reset_state({"switches": [{"name": "A", "on": false}]})
	var rule := _rule(&"switch_changed", &"sprite_coin")
	rule.value = 0
	var bug := _spiky(Vector2(200, 64), {}, [rule])
	await t._frames(2)
	var action := BlockRules.new_action(&"switch")
	action.mode = 2
	rules._run_state(action, t._player)
	rules._run_events()
	await t._frames(1)
	t._check(not is_instance_valid(bug) or bug.mode == PillBug.Mode.DEAD or bug.is_queued_for_deletion(),
		"a switch-changed rule runs on the drawn sprite")


func test_model_less_sprite() -> void:
	await t._setup(t._flat_map(40))
	var bug := _spiky(Vector2(200, 64), {}, [_rule(&"player_touch", &"coins", 1)], &"base:none")
	bug.walk_speed = SpriteTweaks.defaults(&"base:none").walk_speed
	var x := bug.global_position.x
	var p := t._player
	p.set_power(Capybara.Power.BIG)
	p._invulnerable = 0
	var coins := p.coins
	p.global_position = Vector2(200, 44)
	p.y_speed = 32.0
	await t._frames(12)
	t._check(p.power == Capybara.Power.BIG and bug.mode == PillBug.Mode.WALK and is_equal_approx(bug.global_position.x, x),
		"a sprite with no Model stands still and touching it neither hurts nor stomps")
	t._check(p.coins == coins + 1, "only its rules act (a touch rule gave a coin: %d -> %d)" % [coins, p.coins])


func test_spawn_sprite_rule() -> void:
	await t._setup(t._flat_map(40))
	var spawn := _rule(&"every_n", &"spawn_sprite", 16)
	spawn.value = 1
	spawn.actions[0].offset = Vector2i(0, -2)
	spawn.actions[0].amount = -32
	_spiky(Vector2(200, 64), {}, [spawn], &"base:none")
	t._player.global_position = Vector2(100, 80)
	await t._frames(2)
	var made := t.get_tree().get_nodes_in_group(&"rule_spawned")
	t._check(made.size() >= 1 and made[0] is PillBug, "a spawn rule makes the sprite")
	if not made.is_empty():
		var bug: PillBug = made[0]
		t._check(bug.direction == -1 and bug.y_speed < 0.0, "facing and moving toward the capybara, thrown up (dir %d, y %.0f)" % [bug.direction, bug.y_speed])
	await t._frames(40)
	t._check(t.get_tree().get_nodes_in_group(&"rule_spawned").size() <= BlockRules.MAX_SPAWNED, "never more than the spawn limit at once")


func test_stomp_results() -> void:
	for result in [2, 1]:
		await t._setup(t._flat_map(40))
		var props := {&"player_contact": true, &"stompable": true, &"stomp_result": result, &"gravity": 0}
		var bug := _spiky(Vector2(200, 40), props, [], &"base:none")
		var p := t._player
		p.global_position = Vector2(200, 24)
		p.y_speed = 32.0
		var hit := await t._wait_for(func() -> bool: return bug.mode == PillBug.Mode.DEAD, 12)
		t._check(hit and p.y_speed < 0.0, "a stomp kills a sprite set to %s and the capybara bounces" % ["falls", "smushed"][result - 1])
		var y := bug.global_position.y
		await t._frames(10)
		if result == 2:
			t._check(bug.global_position.y > y + 1.0, "falling off the screen: it falls straight down even with gravity 0")
		else:
			t._check(bug.smushed and is_equal_approx(bug.global_position.y, y), "smushed: it stays flat where it was")


func test_through_blocks() -> void:
	await t._setup(PackedStringArray(["#..........#", "#S...#.....#", "###########"]))
	var bug := _spiky(Vector2(56, 32), {&"through_blocks": true, &"gravity": 0}, [], &"base:none")
	bug.x_speed = 32.0
	bug.direction = 1
	await t._frames(30)
	t._check(bug.global_position.x > 100.0 and is_equal_approx(bug.global_position.y, 32.0),
		"a sprite that goes through blocks flies through a wall (x %.0f)" % bug.global_position.x)


func test_capybara_near_condition() -> void:
	await t._setup(t._flat_map(40))
	var rule := _rule(&"every_n", &"coins", 1)
	rule.value = 1
	var near := BlockRules.new_condition(&"capybara_near")
	near.not = true
	rule.conditions = [near]
	_spiky(Vector2(200, 80), {}, [rule], &"base:none")
	var p := t._player
	p.global_position = Vector2(210, 80)
	var coins := p.coins
	await t._frames(5)
	t._check(p.coins == coins, "'not capybara near' stops the rule while the capybara is next to it")
	p.global_position = Vector2(260, 80)
	await t._frames(5)
	t._check(p.coins > coins, "and lets it run once the capybara is away")


## A cannon: a solid drawn block in the air whose rule makes a bullet (a
## Model-less sprite that goes through blocks) inside it, toward the capybara.
func test_cannon_block_shoots_both_ways() -> void:
	var level := LevelData.new()
	var cannon: Dictionary = BlockTests._art(&"base:dirt")
	var rule := _rule(&"every_n", &"spawn_sprite", 32)
	rule.value = 20
	rule.actions[0].target = &"sprite:1"
	cannon.rules = [rule]
	level.blocks[&"level:1"] = cannon
	var bullet := SpriteArt.new_sprite("Bullet", &"base:none")
	bullet.props = {&"through_blocks": true, &"gravity": 0, &"walk_speed": 32, &"player_contact": true}
	await t._setup(t._flat_map(16))
	t._level.use_level_art(level.blocks, BlockArt.default_palettes())
	t._level.build(t._flat_map(16))
	var factory := SpriteFactory.new(t._level, t._player)
	factory.drawn = {&"sprite:1": bullet}
	t._level.rules.factory = factory
	t._level.rules.load_sprites({&"sprite:1": bullet})
	t._level.refresh_cell(Vector2i(8, 2), &"level:1")
	for side: int in [1, -1]:
		for node in t.get_tree().get_nodes_in_group(&"rule_spawned"):
			node.free()
		t._player.global_position = Vector2(8 * 16 + 8 + side * 80, 5 * 16)
		await t._wait_for(func() -> bool: return not t.get_tree().get_nodes_in_group(&"rule_spawned").is_empty(), 25)
		var made := t.get_tree().get_nodes_in_group(&"rule_spawned")
		var shot: PillBug = made[0] if not made.is_empty() else null
		var start := shot.global_position if shot != null else Vector2.ZERO
		await t._frames(5)
		var ok := shot != null and is_instance_valid(shot) and is_equal_approx(start.y, 48.0) \
			and signf(shot.global_position.x - start.x) == side
		t._check(ok, "a cannon block in the air shoots from its own cell toward the capybara (side %d, at %s)" % [side, start])


func test_placed_bullet_flies() -> void:
	await t._setup(t._flat_map(30))
	t._player.global_position = Vector2(60, 80)
	var bug := _spiky(Vector2(300, 32), {&"through_blocks": true, &"gravity": 0, &"walk_speed": 32}, [], &"base:none")
	await t._frames(10)
	t._check(bug.global_position.x < 290.0 and is_equal_approx(bug.global_position.y, 32.0),
		"a placed Model-less sprite flies toward the capybara at its walk speed (x %.0f)" % bug.global_position.x)
