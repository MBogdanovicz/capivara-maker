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
	await test_growing_limit_and_shrink()
	await test_on_off_start_state()
	await test_wall_jump_block()
	await test_sticky_ceiling_throw()
	await test_note_block_and_springboard()
	test_presets()
	await test_note_block_escape()
	await test_note_block_hits()
	await test_palace()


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
	# Only for a key (carrying... with a kind picked).
	level.blocks[&"level:1"].rules[0].conditions[0].value = BlockRules.CARRY_TYPES.find(&"base:gold_key")
	var bug := PillBug.new()
	t._check(BlockRules.carried_type(bug) == &"base:pill_bug", "a carried pill bug is told apart from a key")
	bug.free()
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


## Hit from below it grows up to 4 blocks; more hits keep them; with no hit
## for a while they go away.
func test_growing_limit_and_shrink() -> void:
	var level := _level_with(&"growing")
	await _play(level)
	t._level.refresh_cell(Vector2i(8, 5), &"level:1")
	for i in 6:
		t._level.hit_from_below(Vector2i(8, 5), t._player)
		await t._frames(20)
	var grown := range(1, 5).all(func(y: int) -> bool: return t._level.drawn_id(Vector2i(8, y)) == &"level:2")
	t._check(grown and t._level.drawn_id(Vector2i(8, 0)) == BlockIds.EMPTY, "the growing block grows 4 blocks at most")
	await t._frames(BlockTemplates.GROW_FRAMES - 60)
	t._check(t._level.drawn_id(Vector2i(8, 4)) == &"level:2", "the grown part stays a while after the last hit")
	await t._frames(60)
	var gone := range(1, 5).all(func(y: int) -> bool: return t._level.drawn_id(Vector2i(8, y)) == BlockIds.EMPTY)
	t._check(gone and t._level.drawn_id(Vector2i(8, 5)) == &"level:1", "then it shrinks back")


## A level whose switch starts off: every on/off block and switch matches it
## when the room loads, and a hit switch flips to its other state.
func test_on_off_start_state() -> void:
	var level := _level_with(&"on_off_block")
	level.blocks[&"level:9"] = BlockTests._art(&"base:dirt")
	level.blocks[&"level:9"].name = "switch"
	BlockTemplates.apply(level, &"level:9", &"on_off_switch")
	t._check(level.blocks.size() == 4 and level.state.switches.size() == 1, "the switch template makes its off state too")
	var off := level.blocks.keys().filter(func(id: StringName) -> bool: return level.blocks[id].name == "switch (off)")[0] as StringName
	level.state.switches[0].on = false
	await _play(level)
	t._level.refresh_cell(Vector2i(3, 2), &"level:9")
	t._level.refresh_cell(Vector2i(9, 3), &"level:1")
	t._level.rules.room_loaded()
	await t._frames(1)
	var synced := t._level.drawn_id(Vector2i(9, 3)) == &"level:2" and t._level.drawn_id(Vector2i(3, 2)) == off
	t._check(synced, "blocks and switches match the switch's start state when the room loads")
	t._level.hit_from_below(Vector2i(3, 2), t._player)
	await t._frames(20)
	t._check(t._level.drawn_id(Vector2i(3, 2)) == &"level:9" and t._level.drawn_id(Vector2i(9, 3)) == &"level:1", "hitting it turns all on")


## The wall jump block: touching it in the air (ducking too, no direction
## needed), jump goes up 80 and away 32, and holding toward the wall does
## nothing for 24 frames.
func test_wall_jump_block() -> void:
	var level := LevelData.new()
	var id := &"base:wall_jump"
	await _play(level)
	for y in range(1, 5):
		t._level.refresh_cell(Vector2i(8, y), id)
	var half := t._player.body_size().x / 2.0
	t._player.global_position = Vector2(8 * 16 - half, 3 * 16)
	t._player.y_speed = 8.0
	t._player.is_ducking = true
	await t._frames(1)
	await t._press_jump()
	t._input.direction = 1
	var jumped := t._player.y_speed == BlockTemplates.WALL_JUMP_Y and t._player.x_raw == -BlockTemplates.WALL_JUMP_X * 256
	t._check(jumped, "the wall jump block: up 80, away 32 (%.0f, %d)" % [t._player.y_speed, t._player.x_raw])
	await t._frames(20)
	t._check(t._player.x_raw == -BlockTemplates.WALL_JUMP_X * 256 and t._player.facing == -1, "holding toward the wall is ignored meanwhile")
	await t._frames(10)
	t._check(t._player.x_raw > -BlockTemplates.WALL_JUMP_X * 256, "then holding toward it works again")
	t._input.direction = 0


## Jumping into a sticky ceiling with jump held hangs there; leaving it by
## the side throws the capybara up.
func test_sticky_ceiling_throw() -> void:
	var level := _level_with(&"sticky_ceiling")
	await _play(level)
	for x in range(3, 7):
		t._level.refresh_cell(Vector2i(x, 2), &"level:1")
	t._player.global_position = Vector2(5 * 16, 5 * 16)
	await t._frames(2)
	t._input.jump_held = true
	await t._press_jump()
	await t._frames(30)
	var top := t._player.global_position.y - t._player.body_size().y
	t._check(absf(top - 48.0) < 1.0 and not t._player.is_on_floor(), "holding jump hangs under the sticky ceiling (%.1f)" % top)
	t._input.direction = 1
	var half := t._player.body_size().x / 2.0
	await t._wait_for(func() -> bool: return t._player.global_position.x - half >= 7 * 16, 60)
	t._check(t._player.y_speed <= BlockTemplates.STICKY_Y + 6, "leaving it by the side throws it up (%.0f)" % t._player.y_speed)
	t._input.direction = 0
	t._input.jump_held = false


## Frames from landing on `cell` to the launch. Top contact rules see the
## landing the next frame, so a bounce of N frames takes N + 1.
func _land_on(cell: Vector2i) -> int:
	t._player.global_position = Vector2(13 * 16, 5 * 16)
	await t._frames(30)
	t._player.global_position = Vector2(cell.x * 16 + 8, (cell.y - 2) * 16)
	t._player.y_speed = 0.0
	t._player.x_raw = 0
	await t._wait_for(func() -> bool: return t._player.is_on_floor(), 30)
	var frames := 0
	while t._player.y_speed > -40.0 and frames < 40:
		await t._frames(1)
		frames += 1
	return frames


## Note block: held 8 frames, then launched at 96. Springboard: squashed 16
## frames, then 80, or 128 with jump held.
func test_note_block_and_springboard() -> void:
	var level := LevelData.new()
	var note := &"base:note_block"
	level.blocks[&"level:9"] = BlockTests._art(&"base:dirt")
	BlockTemplates.apply(level, &"level:9", &"trampoline")
	var board := &"level:9"
	await _play(level)
	t._level.refresh_cell(Vector2i(5, 5), note)
	t._level.refresh_cell(Vector2i(10, 5), board)
	var frames := await _land_on(Vector2i(5, 5))
	# The launch frame's gravity is in already, as in the original (bounce
	# blocks run before the player).
	t._check(frames == NoteBounce.NOTE_FRAMES + 1 and t._player.y_speed == 6 - BlockTemplates.NOTE_LAUNCH,
		"note block: %d frames, launch %.0f" % [frames, t._player.y_speed])
	await t._wait_for(func() -> bool: return t._player.y_speed > 0.0 and t._player.global_position.y > 70.0, 90)
	t._input.direction = 1
	await t._frames(40)
	t._input.direction = 0
	t._check(t._player.global_position.x > 7 * 16, "the capybara can walk off a bouncing note block (%.0f)" % t._player.global_position.x)
	await t._frames(60)
	frames = await _land_on(Vector2i(10, 5))
	t._check(frames == NoteBounce.BOARD_FRAMES + 1 and t._player.y_speed == -BlockTemplates.BOARD_LAUNCH,
		"springboard: %d frames, launch %.0f" % [frames, t._player.y_speed])
	await t._frames(60)
	t._input.jump_held = true
	await _land_on(Vector2i(10, 5))
	t._input.jump_held = false
	t._check(t._player.y_speed == -BlockTemplates.BOARD_HIGH, "springboard with jump held: %.0f" % t._player.y_speed)


## Built-in blocks: in every level's drawn atlas without being stored, and a
## drawn block acting like one gets its behavior.
func test_presets() -> void:
	var level := LevelData.new()
	var room := RoomData.from_ascii(PackedStringArray(["S..", "###"]))
	room.id = "main"
	level.add_room(room)
	level.blocks[&"level:9"] = BlockTests._art(&"base:dirt")
	level.blocks[&"level:9"].acts_like = &"base:wall_jump"
	var all := BlockPresets.with_builtin(level.blocks)
	var inherits: bool = all[&"level:9"].acts_like == &"base:ground" and not (all[&"level:9"].rules as Array).is_empty()
	t._check(all.has(&"base:note_block") and all.has(&"base:wall_jump") and inherits, "built-ins are drawn blocks and lend their behavior")
	t._check(not level.blocks.has(&"base:note_block"), "built-ins are not stored in the level")
	# One Model menu: a base block (no rules), a built-in or a template (rules to edit).
	level.blocks[&"level:8"] = BlockTests._art(&"base:dirt")
	var as_note := BlockTemplates.apply_model(level, &"level:8", &"base:note_block") and not (level.blocks[&"level:8"].rules as Array).is_empty()
	var as_coin := BlockTemplates.apply_model(level, &"level:8", &"base:coin") and (level.blocks[&"level:8"].rules as Array).is_empty()
	t._check(as_note and as_coin and level.blocks[&"level:8"].acts_like == &"base:coin" and level.blocks[&"level:8"].model == &"base:coin",
		"a model sets the behavior and the rules")
	BlockTemplates.apply_model(level, &"level:8", &"template:conveyor_left")
	var errors: Array[String] = []
	room.set_block(Vector2i(1, 0), &"base:note_block")
	var back := LevelFormat.from_json(LevelFormat.to_json(level), errors)
	t._check(back != null and errors.is_empty() and back.blocks == level.blocks, "a level with built-ins survives a save (%s)" % [errors])

func _bounce_at(cell: Vector2i) -> NoteBounce:
	for node in t._level.get_children():
		if node is NoteBounce and (node as NoteBounce)._cell == cell:
			return node
	return null


## Note block, as in the original (bounce blocks run before the player): a
## spin pressed on the launch frame escapes as a spin jump, one pressed a
## frame early is pulled back; walking while held is free, so the capybara
## can reach the next note block, which takes it over.
func test_note_block_escape() -> void:
	var level := LevelData.new()
	var note := &"base:note_block"
	await _play(level)
	for x in range(5, 8):
		t._level.refresh_cell(Vector2i(x, 5), note)
	for early: bool in [true, false]:
		t._player.global_position = Vector2(13 * 16, 5 * 16)
		await t._frames(30)
		t._player.global_position = Vector2(5 * 16 + 8, 3 * 16)
		t._player.y_speed = 0.0
		await t._wait_for(func() -> bool: return _bounce_at(Vector2i(5, 5)) != null and _bounce_at(Vector2i(5, 5))._frames == (2 if early else 1), 60)
		t._input.spin_pressed = true
		await t._frames(1)
		if early:
			await t._frames(1)
			t._check(not t._player.is_spinning and t._player.y_speed == 6 - BlockTemplates.NOTE_LAUNCH, "a spin a frame early is pulled back")
		else:
			t._check(t._player.is_spinning and t._player.y_speed < -40.0, "a spin on the launch frame escapes spinning (%.0f)" % t._player.y_speed)
	t._player.global_position = Vector2(13 * 16, 5 * 16)
	await t._frames(60)
	t._player.global_position = Vector2(5 * 16 + 4, 3 * 16)
	t._player.y_speed = 0.0
	t._input.direction = 1
	t._input.run_held = true
	await t._wait_for(func() -> bool: return t._player.y_speed < -40.0, 60)
	t._input.direction = 0
	t._input.run_held = false
	t._check(t._player.global_position.x > 6 * 16, "walking while held reaches the next note block (%.0f)" % t._player.global_position.x)


## A note block bumps like any block when hit from below, and landing on one
## also knocks out what stands next to it (SprBlkInteract on every bounce).
func test_note_block_hits() -> void:
	var level := LevelData.new()
	var note := &"base:note_block"
	await _play(level)
	for x in range(5, 7):
		t._level.refresh_cell(Vector2i(x, 5), note)
	t._level.refresh_cell(Vector2i(10, 2), note)
	t._level.hit_from_below(Vector2i(10, 2), t._player)
	await t._frames(2)
	t._check(t._level.bump_offset(Vector2i(10, 2)) < 0.0, "a note block hit from below bounces up (%.1f)" % t._level.bump_offset(Vector2i(10, 2)))
	var bug := t._spawn_bug(Vector2(6 * 16 + 8, 5 * 16), 0)
	await t._frames(2)
	t._player.global_position = Vector2(5 * 16 + 4, 3 * 16)
	t._player.y_speed = 0.0
	await t._wait_for(func() -> bool: return _bounce_at(Vector2i(5, 5)) != null, 30)
	await t._frames(AsciiLevel.QUAKE_FRAMES)
	t._check(bug.mode == PillBug.Mode.STUNNED, "landing on a note block knocks out an enemy near it (quake box)")
	bug.queue_free()




## Palace switch and block: one pack switch ("Palace", off at the start);
## stepping on the switch turns it on and ends the level; the pack's value
## wins over the level's start when played in a pack.
func test_palace() -> void:
	var level := _level_with(&"palace_block")
	level.blocks[&"level:9"] = BlockTests._art(&"base:dirt")
	BlockTemplates.apply(level, &"level:9", &"palace_switch")
	var flag: Dictionary = level.state.switches[0]
	t._check(level.state.switches.size() == 1 and flag.name == "Palace" and flag.pack and not flag.on, "palace templates share one pack switch, off")
	await _play(level)
	t._level.rules.reset_state(level.state, {"Palace": true})
	t._check(t._level.rules.state.pack_flags(level.state) == {"Palace": true}, "in a pack the flag starts as the pack has it")
	t._level.rules.reset_state(level.state)
	var ended: Array[int] = []
	t._level.end_requested.connect(func(exit: int, _keep_moving: bool) -> void: ended.append(exit))
	t._level.refresh_cell(Vector2i(5, 5), &"level:9")
	await _land_on(Vector2i(5, 5))
	await t._frames(2)
	var pressed: bool = t._level.rules.state.pack_flags(level.state) == {"Palace": true}
	t._check(pressed and ended == [0], "stepping on the switch turns the flag on and ends the level: %s" % str(ended))
