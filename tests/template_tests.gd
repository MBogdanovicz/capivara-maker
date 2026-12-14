extends RefCounted
## Headless tests for the block templates (BlockTemplates). Run from
## physics_tests.gd, whose helpers they use.

const BlockTests := preload("res://tests/block_tests.gd")

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	test_every_template_is_valid_data()
	await test_conveyor_and_trampoline()
	await test_on_off_pair()
	await test_key_gate()


## A level whose drawn block level:1 got `template`.
func _level_with(template: StringName) -> LevelData:
	var level := LevelData.new()
	level.blocks[&"level:1"] = BlockTests._art(&"base:dirt")
	t._check(BlockTemplates.apply(level, &"level:1", template), "template %s applies" % template)
	return level


func test_every_template_is_valid_data() -> void:
	for template in BlockTemplates.NAMES:
		var level := _level_with(template)
		var art: Dictionary = level.blocks[&"level:1"]
		var rules: Array = art.rules
		var errors: Array[String] = []
		var room := RoomData.from_ascii(PackedStringArray(["S..", "###"]))
		room.id = "main"
		level.add_room(room)
		var back := LevelFormat.from_json(LevelFormat.to_json(level), errors)
		var same := back != null and back.blocks == level.blocks and back.state == level.state
		var ok := not rules.is_empty() and errors.is_empty() and same
		t._check(ok, "template %s has rules and survives a save (%s)" % [template, errors])
	var twice := _level_with(&"on_off_switch")
	BlockTemplates.apply(twice, &"level:1", &"on_off_block")
	t._check(twice.state.switches.size() == 1 and twice.blocks.size() == 2, "on/off templates share one switch and the block gets its off copy")
	var refused := not BlockTemplates.apply(twice, &"level:9", &"growing") and not BlockTemplates.apply(twice, &"level:1", &"nope")
	t._check(refused, "unknown blocks and templates are refused")


func _play(level: LevelData) -> void:
	await t._setup(t._flat_map(16))
	t._level.use_level_art(level.blocks, BlockArt.default_palettes())
	t._level.rules.reset_state(level.state)
	t._level.build(t._flat_map(16))


func test_conveyor_and_trampoline() -> void:
	var level := _level_with(&"conveyor_right")
	level.blocks[&"level:2"] = BlockTests._art(&"base:dirt")
	BlockTemplates.apply(level, &"level:2", &"trampoline")
	await _play(level)
	for x in range(3, 8):
		t._level.refresh_cell(Vector2i(x, 5), &"level:1")
	t._level.refresh_cell(Vector2i(12, 5), &"level:2")
	t._player.global_position = Vector2(4 * 16, 5 * 16)
	await t._frames(2)
	var start := t._player.global_position.x
	await t._frames(30)
	var moved := t._player.global_position.x - start
	t._check(moved > 28.0 and moved < 32.0 and t._player.x_raw == 0, "a conveyor carries the capybara 1 px a frame, speed untouched (%.1f)" % moved)
	t._player.global_position = Vector2(12 * 16 + 8, 3 * 16)
	t._player.y_speed = 0.0
	await t._wait_for(func() -> bool: return t._player.y_speed < -40.0, 60)
	t._check(t._player.y_speed < -40.0, "a trampoline bounces the capybara high (%.0f)" % t._player.y_speed)


## The switch flips the on/off block into its passable copy and back.
func test_on_off_pair() -> void:
	var level := _level_with(&"on_off_block")
	level.blocks[&"level:9"] = BlockTests._art(&"base:dirt")
	BlockTemplates.apply(level, &"level:9", &"on_off_switch")
	await _play(level)
	t._level.refresh_cell(Vector2i(3, 2), &"level:9")
	t._level.refresh_cell(Vector2i(9, 3), &"level:1")
	t._check(AsciiLevel.has_collision(t._level.solid_tile(Vector2i(9, 3))), "the on/off block starts solid")
	t._level.hit_from_below(Vector2i(3, 2), t._player)
	await t._frames(1)
	t._check(t._level.drawn_id(Vector2i(9, 3)) == &"level:2" and not AsciiLevel.has_collision(t._level.solid_tile(Vector2i(9, 3))),
		"switched off it turns into its passable copy")
	await t._frames(20)
	t._level.hit_from_below(Vector2i(3, 2), t._player)
	await t._frames(1)
	t._check(t._level.drawn_id(Vector2i(9, 3)) == &"level:1", "switched on again it comes back")


func test_key_gate() -> void:
	var level := _level_with(&"key_gate")
	await _play(level)
	for y in range(2, 5):
		t._level.refresh_cell(Vector2i(8, y), &"level:1")
	t._player.global_position = Vector2(5 * 16, 5 * 16)
	t._input.direction = 1
	await t._frames(40)
	t._check(t._level.drawn_id(Vector2i(8, 4)) == &"level:1" and t._player.global_position.x < 8 * 16, "empty-handed, the gate stops the capybara")
	t._input.direction = 0
	var key := GoldKey.new()
	t._level.add_child(key)
	key.global_position = t._player.global_position
	t._input.run_held = true
	await t._wait_for(func() -> bool: return t._player.carried == key, 30)
	t._input.direction = 1
	await t._wait_for(func() -> bool: return t._level.drawn_id(Vector2i(8, 4)) != &"level:1", 60)
	t._input.direction = 0
	t._input.run_held = false
	t._check(t._level.drawn_id(Vector2i(8, 4)) == BlockIds.EMPTY, "carrying something, touching it opens it")
