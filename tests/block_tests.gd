extends RefCounted
## Headless tests for drawn blocks (BlockArt): saving them, how they behave in
## the game through their acts-like block, the hazard blocks, and the blocks
## editor's level functions. Run from physics_tests.gd.

const EditorScene := preload("res://scenes/editor/level_editor.tscn")

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	test_round_trip_keeps_drawn_blocks()
	test_rejects_bad_drawn_blocks()
	test_fill()
	test_palettes_recolor_the_game_blocks()
	await test_drawn_block_acts_like_its_block()
	await test_spikes_hurt()
	await test_lava_kills()
	await test_pixel_hitbox()
	await test_blocks_editor()
	await test_rules()
	await test_rules_on_passable_blocks()
	test_rules_data()
	await test_rule_timing_and_conditions()
	await test_solidity_per_kind()
	await test_growing_block()
	await test_wall_jump_and_sticky_ceiling()
	await test_exit_pipe()
	test_level_state_data()
	await test_switch_blocks()
	await test_counters_and_timers()
	await test_state_window()
	await test_sprite_rules()


static func _art(acts_like: StringName) -> Dictionary:
	var art := BlockArt.new_block("Brick")
	art.acts_like = acts_like
	art.palette = 3
	var frame := BlockArt.blank_frame()
	frame[0] = 15
	frame[255] = 2
	art.frames = [frame, BlockArt.blank_frame()]
	art.speed = 12
	return art


func _level_with_block() -> LevelData:
	var level := LevelEditor.blank_level()
	level.blocks[&"level:1"] = _art(&"base:ground")
	level.blocks[&"level:2"] = _art(&"base:surprise")
	level.blocks[&"level:2"].used = &"level:1"
	var rule := BlockRules.new_rule()
	rule.actions[0] = BlockRules.new_action(&"teleport")
	rule.actions[0].room = "main"
	rule.actions[0].cell = Vector2i(7, 3)
	level.blocks[&"level:1"].solid_sprites = &"none"
	level.blocks[&"level:2"].rules = [rule]
	level.palettes[3][14] = Color(1, 0, 0)
	level.first_room().set_block(Vector2i(4, 4), &"level:1")
	return level


func test_round_trip_keeps_drawn_blocks() -> void:
	var level := _level_with_block()
	var errors: Array[String] = []
	var back := LevelFormat.from_json(LevelFormat.to_json(level), errors)
	t._check(back != null and errors.is_empty(), "a level with drawn blocks loads again (%s)" % "; ".join(errors))
	if back == null:
		return
	t._check(back.blocks == level.blocks, "drawn blocks keep name, acts-like, palette, frames, speed and used look")
	t._check(back.palettes == level.palettes and back.palettes[3][14] == Color(1, 0, 0), "the level's palettes survive")
	t._check(back.first_room().block_at(Vector2i(4, 4)) == &"level:1", "a placed drawn block survives")


func test_rejects_bad_drawn_blocks() -> void:
	var level := _level_with_block()
	level.first_room().set_block(Vector2i(5, 4), &"level:9")
	var errors: Array[String] = []
	t._check(LevelFormat.from_json(LevelFormat.to_json(level), errors) == null, "a room using a block the level does not draw is refused")
	var data := LevelFormat.to_dict(_level_with_block())
	data.blocks[0].acts_like = "base:pipe"
	errors.clear()
	t._check(LevelFormat.from_dict(data, errors) == null, "a block acting like something it cannot is refused")
	data = LevelFormat.to_dict(_level_with_block())
	data.blocks[0].frames = ["zz"]
	errors.clear()
	t._check(LevelFormat.from_dict(data, errors) == null, "damaged pixels are refused")


func test_fill() -> void:
	var pixels := BlockArt.blank_frame()
	for y in BlockArt.SIZE:
		pixels[y * BlockArt.SIZE + 8] = 1  # A wall down the middle.
	var filled := BlockEditor.fill(pixels, Vector2i(2, 2), 5)
	t._check(filled[0] == 5 and filled[7] == 5 and filled[8] == 1 and filled[9] == 0, "fill stops at another color")


func test_drawn_block_acts_like_its_block() -> void:
	await t._setup(t._flat_map(12))
	var level: AsciiLevel = t._level
	var blocks := {&"level:1": _art(&"base:ground"), &"level:2": _art(&"base:coin")}
	level.use_level_art(blocks, BlockArt.default_palettes())
	level.build(t._flat_map(12))
	var floor_cell := Vector2i(3, 5)
	level.refresh_cell(floor_cell, &"level:1")
	t._check(level.get_cell_source_id(floor_cell) == AsciiLevel.DRAWN_SOURCE_ID, "a drawn block shows its own art")
	t._check(level.tile_at(floor_cell) == AsciiLevel.GROUND, "and works as the block it acts like")
	level.refresh_cell(Vector2i(4, 5), BlockIds.EMPTY)
	level.refresh_cell(Vector2i(4, 5), &"level:1")
	t._player.global_position = Vector2(4.5 * 16, 4 * 16)
	await t._frames(10)
	t._check(t._player.is_on_floor() and absf(t._player.global_position.y - 80.0) < 0.5, "the capybara stands on a drawn ground block")
	var coins := t._player.coins
	level.refresh_cell(Vector2i(4, 4), &"level:2")
	await t._frames(2)
	t._check(t._player.coins == coins + 1 and level.tile_at(Vector2i(4, 4)) == Vector2i(-1, -1), "a drawn coin is collected")
	blocks[&"level:3"] = _art(&"base:spinner")
	level.use_level_art(blocks, BlockArt.default_palettes())
	level.build(t._flat_map(12))
	var spinner := Vector2i(8, 1)
	level.refresh_cell(spinner, &"level:3")
	level.hit_from_below(spinner, t._player)
	await t._frames(AsciiLevel.SPIN_FRAMES + 2)
	var back: bool = level.tile_at(spinner) == AsciiLevel.SPINNER and level.get_cell_source_id(spinner) == AsciiLevel.DRAWN_SOURCE_ID
	t._check(back, "a drawn spinner gets its own look back after spinning")
	var surprise := _art(&"base:surprise")
	surprise.used = &"level:1"
	blocks[&"level:4"] = surprise
	level.use_level_art(blocks, BlockArt.default_palettes())
	level.build(t._flat_map(12))
	var crate := Vector2i(9, 1)
	level.refresh_cell(crate, &"level:4")
	level.hit_from_below(crate, t._player)
	await t._frames(AsciiLevel.BUMP_FRAMES + 2)
	var used: bool = level.tile_at(crate) == AsciiLevel.USED and level.get_cell_atlas_coords(crate) == Vector2i(level.drawn_region(&"level:1").position / 16)
	t._check(used and level.get_cell_alternative_tile(crate) == AsciiLevel.USED_ALT, "a hit drawn surprise block takes the look chosen for it")
	var data := level.get_cell_tile_data(crate)
	t._check(data != null and data.get_collision_polygons_count(0) == 1, "and stays solid")


func test_spikes_hurt() -> void:
	await t._setup(t._flat_map(12))
	t._player.set_power(Capybara.Power.BIG)
	await t._frames(2)
	t._check(t._player.power == Capybara.Power.BIG, "a big capybara on plain ground stays big")
	for x in range(1, 5):
		t._level.refresh_cell(Vector2i(x, 5), &"base:spikes")
	await t._frames(2)
	t._check(t._player.power == Capybara.Power.SMALL, "standing on spikes hurts")
	t._check(t._player.is_on_floor(), "spikes are solid")


func test_lava_kills() -> void:
	await t._setup(t._flat_map(12))
	var deaths := [0]
	t._player.died.connect(func() -> void: deaths[0] += 1)
	t._player.set_power(Capybara.Power.BIG)
	for x in range(1, 5):
		t._level.refresh_cell(Vector2i(x, 5), &"base:lava")
	var died := await t._wait_for(func() -> bool: return deaths[0] > 0, 30)
	t._check(died, "falling into lava kills even a big capybara")


func test_blocks_editor() -> void:
	EditorSession.level = null
	var editor: LevelEditor = EditorScene.instantiate()
	t.add_child(editor)
	await t._frames(1)
	var id := editor.add_drawn_block("Rock")
	t._check(id == &"level:1" and editor.level.blocks[id].name == "Rock", "the blocks editor adds a block to the level")
	var art: Dictionary = editor.level.blocks[id].duplicate(true)
	art.acts_like = &"base:ground"
	art.frames[0][17] = 3
	editor.set_drawn_block(id, art)
	t._check(editor.level.blocks[id].frames[0][17] == 3, "painting changes the block")
	editor.select_block(id)
	editor.paint(Vector2i(6, 10))
	var level: AsciiLevel = editor.get_node("Level")
	t._check(level.tile_at(Vector2i(6, 10)) == AsciiLevel.GROUND, "the drawn block is painted in the room")
	t._check(not editor.block_tile(id).is_empty(), "the palette has its art")
	editor.edit_level(func() -> void: editor.level.palettes[0][2] = Color(0, 0, 1))
	t._check(editor.level.palettes[0][2] == Color(0, 0, 1), "palette colors can be changed")
	editor.undo()
	t._check(editor.level.palettes[0][2] != Color(0, 0, 1), "undo restores the color")
	editor.remove_drawn_block(id)
	t._check(not editor.level.blocks.has(id) and editor.room.block_at(Vector2i(6, 10)) == BlockIds.EMPTY, "deleting a block removes its placed copies")
	editor.undo()
	t._check(editor.level.blocks.has(id) and editor.room.block_at(Vector2i(6, 10)) == id, "undo brings both back")
	await _test_rules_window(editor, id)
	editor.queue_free()
	EditorSession.level = null
	await t._frames(1)


## Pixel hitbox: a coin drawn only in the right quarter of its cell is
## collected only once the capybara's body reaches the drawing.
func test_pixel_hitbox() -> void:
	await t._setup(t._flat_map(12))
	var art := _art(&"base:coin")
	var frame := BlockArt.blank_frame()
	for y in range(8, 16):
		for x in range(12, 16):
			frame[y * BlockArt.SIZE + x] = 1
	art.frames = [frame]
	art.pixel_hitbox = true
	t._level.use_level_art({&"level:1": art}, BlockArt.default_palettes())
	t._level.build(t._flat_map(12))
	var cell := Vector2i(6, 4)
	t._level.refresh_cell(cell, &"level:1")
	t._player.global_position = Vector2(6 * 16, 5 * 16)
	await t._frames(2)
	t._check(t._level.tile_at(cell) == AsciiLevel.COIN, "touching the empty part of a pixel-hitbox block does nothing")
	t._player.global_position = Vector2(6 * 16 + 9, 5 * 16)
	await t._frames(2)
	t._check(t._level.tile_at(cell) == Vector2i(-1, -1), "touching its drawn pixels does")


func test_palettes_recolor_the_game_blocks() -> void:
	var level := AsciiLevel.new()
	t.add_child(level)
	var palettes := BlockArt.default_palettes()
	var slots := BlockArt.base_slots()
	var all_mapped := true
	var base: Image = level.tile_set.get_meta(&"base_image")
	for y in base.get_height():
		for x in base.get_width():
			var color := base.get_pixel(x, y)
			all_mapped = all_mapped and (color.a < 1.0 or slots.has(color))
	t._check(all_mapped, "every color of the game's blocks is a palette slot")
	var users := BlockEditor.slot_users()
	var vine_slot: Vector2i = slots[Color("#3f8f3a")]
	t._check(&"base:vine" in users.get(vine_slot, []), "the blocks editor can tell which slot colors the vine")
	palettes[0][0] = Color.YELLOW
	level.use_level_art({}, palettes)
	var image := (level.tile_set.get_source(AsciiLevel.SOURCE_ID) as TileSetAtlasSource).texture.get_image()
	var top := image.get_pixelv(AsciiLevel.GROUND * AsciiLevel.TILE_SIZE + Vector2i(5, 1))
	var below := image.get_pixelv(AsciiLevel.GROUND * AsciiLevel.TILE_SIZE + Vector2i(5, 8))
	t._check(top.is_equal_approx(Color.YELLOW) and not below.is_equal_approx(Color.YELLOW), "changing a palette color recolors the ground's grass only")
	level.queue_free()


## A rule written in the old one-action shape (version 4), converted.
static func _rule(event: StringName, action: StringName, value := 1, target: StringName = &"") -> Dictionary:
	return BlockRules.from_data({"event": String(event), "action": String(action), "value": value, "target": String(target)})


## Rules of drawn blocks: a bounce pad, a teleporter, a block that gives coins
## when hit from below and then turns into another block.
func test_rules() -> void:
	await t._setup(t._flat_map(14))
	var level: AsciiLevel = t._level
	var pad := _art(&"base:ground")
	pad.rules = [_rule(&"top", &"bounce", 3)]
	var door := _art(&"base:dirt")
	door.rules = [_rule(&"touch", &"teleport")]
	door.rules[0].actions[0].cell = Vector2i(10, 4)
	var coins := _art(&"base:block")
	coins.rules = [_rule(&"below", &"coins", 3), _rule(&"below", &"turn_into", 1, &"base:used")]
	level.use_level_art({&"level:1": pad, &"level:2": door, &"level:3": coins}, BlockArt.default_palettes())
	level.build(t._flat_map(14))
	level.refresh_cell(Vector2i(2, 5), &"level:1")
	level.refresh_cell(Vector2i(1, 5), &"level:1")
	t._player.global_position = Vector2(2 * 16, 4 * 16)
	await t._wait_for(func() -> bool: return t._player.is_on_floor(), 20)
	await t._frames(2)
	t._check(t._player.y_speed < -60.0, "landing on a bounce pad throws the capybara up (%.0f)" % t._player.y_speed)
	await t._frames(80)
	var sent: Array = []
	level.teleport_requested.connect(func(room: String, feet: Vector2) -> void: sent.append([room, feet]))
	level.refresh_cell(Vector2i(6, 4), &"level:2")
	t._player.global_position = Vector2(6 * 16 + 8, 5 * 16)
	await t._frames(2)
	t._check(sent.size() == 1 and sent[0][1] == RoomData.feet_of(Vector2i(10, 4)), "touching a teleporter sends the capybara to its spot once (%d)" % sent.size())
	var before := t._player.coins
	level.refresh_cell(Vector2i(9, 2), &"level:3")
	level.hit_from_below(Vector2i(9, 2), t._player)
	t._check(t._player.coins == before + 3, "hitting it from below gives 3 coins")
	t._check(level.tile_at(Vector2i(9, 2)) == AsciiLevel.USED and level.drawn_id(Vector2i(9, 2)) == &"", "and turns it into a used block")


func _test_rules_window(editor: LevelEditor, id: StringName) -> void:
	var panel: EditorPanel = editor.get_node("UI").get_child(0)
	panel.open_blocks_editor()
	var blocks: BlockEditor = panel._blocks
	var window: RulesWindow = blocks._rules_window
	window.open([])
	window._add.pressed.emit()
	window._edit(func() -> void: window._rules[0].actions[0] = RulesWindow._fresh_action(&"teleport"))
	var first: Dictionary = editor.level.blocks[id].rules[0]
	t._check(editor.level.blocks[id].rules.size() == 1 and first.actions[0].action == &"teleport", "the rules window adds a teleport rule")
	window._edit(func() -> void: window._rules[0].conditions.append(BlockRules.new_condition(&"held")))
	t._check(editor.level.blocks[id].rules[0].conditions.size() == 1, "a card takes a condition")
	blocks._pick_spot(0, 0)
	t._check(not blocks.visible and editor.picking.is_valid(), "picking the spot hides the windows")
	editor.picking.call("main", Vector2i(5, 6))
	editor.picking = Callable()
	var action: Dictionary = editor.level.blocks[id].rules[0].actions[0]
	t._check(action.room == "main" and action.cell == Vector2i(5, 6) and blocks.visible, "the clicked cell becomes the spot")
	editor.undo()
	t._check(editor.level.blocks[id].rules[0].actions[0].room == "", "undo takes the spot back")
	window.hide()
	blocks.hide()
	await t._frames(1)


## Rules of passable and top-only blocks: a vine fires "stood on" while the
## feet are in it (spinning too), a platform fires "hit from below" when the
## head passes up through it.
func test_rules_on_passable_blocks() -> void:
	await t._setup(t._flat_map(14))
	var level: AsciiLevel = t._level
	var vine := _art(&"base:vine")
	vine.rules = [_rule(&"spin_top", &"coins", 2)]
	var platform := _art(&"base:one_way")
	platform.rules = [_rule(&"below", &"coins", 5)]
	level.use_level_art({&"level:1": vine, &"level:2": platform}, BlockArt.default_palettes())
	level.build(t._flat_map(14))
	level.refresh_cell(Vector2i(3, 4), &"level:1")
	var before := t._player.coins
	t._player.is_spinning = true
	t._player.global_position = Vector2(3 * 16 + 8, 5 * 16)
	await t._frames(2)
	t._check(t._player.coins == before + 2, "spinning inside a vine fires its rule (%d)" % (t._player.coins - before))
	t._player.is_spinning = false
	level.refresh_cell(Vector2i(8, 2), &"level:2")
	before = t._player.coins
	t._player.global_position = Vector2(8 * 16 + 8, 5 * 16)
	t._player.y_speed = -64.0
	await t._wait_for(func() -> bool: return t._player.coins > before, 30)
	t._check(t._player.coins == before + 5, "jumping up through a platform fires its hit-from-below rule")


## Old rules convert (spin landing = feet on top + spinning) and new ones
## survive a save; damaged ones are refused.
func test_rules_data() -> void:
	var old := _rule(&"spin_top", &"coins", 4)
	t._check(old.trigger == &"top" and old.timing == &"start" and old.conditions.size() == 1 and old.conditions[0].kind == &"spinning",
		"an old spin-landing rule becomes feet on top + spinning")
	var rule := BlockRules.new_rule()
	rule.timing = &"every"
	rule.conditions = [BlockRules.new_condition(&"x_speed_above"), BlockRules.new_condition(&"held")]
	rule.conditions[1].not = true
	rule.actions.append(BlockRules.new_action(&"coins"))
	var place := BlockRules.new_action(&"turn_into")
	place.offset = Vector2i(-2, 3)
	place.search = 1
	place.target = &"base:block"
	var push := BlockRules.new_action(&"add_x")
	push.aim = 1
	push.value = -40
	var note := BlockRules.new_action(&"message")
	note.text = "Olá"
	rule.actions.append_array([place, push, note])
	t._check(BlockRules.from_data(JSON.parse_string(JSON.stringify(BlockRules.to_data(rule)))) == rule, "a rule with conditions and two actions survives a save")
	var bad := BlockRules.to_data(rule)
	bad.trigger = "nowhere"
	t._check(BlockRules.from_data(bad).is_empty(), "an unknown trigger is refused")
	bad = BlockRules.to_data(rule)
	bad.conditions[0].kind = "mood"
	t._check(BlockRules.from_data(bad).is_empty(), "an unknown condition is refused")


## Timing and conditions: a floor block counts coins every frame the feet are
## on it while Up is held, and gives 10 when they leave it.
func test_rule_timing_and_conditions() -> void:
	await t._setup(t._flat_map(14))
	var level: AsciiLevel = t._level
	var floor := _art(&"base:ground")
	var every := BlockRules.new_rule()
	every.timing = &"every"
	every.conditions = [BlockRules.new_condition(&"held")]
	every.conditions[0].value = BlockRules.BUTTONS.find(&"up")
	every.actions = [BlockRules.new_action(&"coins")]
	var leave := BlockRules.new_rule()
	leave.timing = &"end"
	leave.actions = [BlockRules.new_action(&"coins")]
	leave.actions[0].value = 10
	floor.rules = [every, leave]
	level.use_level_art({&"level:1": floor}, BlockArt.default_palettes())
	level.build(t._flat_map(14))
	for x in range(1, 13):
		level.refresh_cell(Vector2i(x, 5), &"level:1")
	t._player.global_position = Vector2(6 * 16 + 8, 5 * 16)
	await t._frames(3)
	var before := t._player.coins
	await t._frames(5)
	t._check(t._player.coins == before, "without Up held the every-frame rule waits")
	t._input.up_held = true
	await t._frames(5)
	t._input.up_held = false
	var gained := t._player.coins - before
	t._check(gained >= 4 and gained <= 5, "with Up held it gives a coin each frame (%d)" % gained)
	before = t._player.coins
	t._player.global_position = Vector2(6 * 16 + 8, 2 * 16)
	await t._frames(2)
	t._check(t._player.coins - before == 10, "leaving the block fires its end rule (%d)" % (t._player.coins - before))


## Solidity per kind of thing: a sprite-only floor lets the capybara fall
## through and holds a walker; a capybara-only floor does the opposite.
func test_solidity_per_kind() -> void:
	var air := "#" + ".".repeat(12) + "#"
	var rows := PackedStringArray([air, air, air, air, "#S" + ".".repeat(11) + "#", "#".repeat(14), air, "#".repeat(14)])
	await t._setup(rows)
	var level: AsciiLevel = t._level
	var sprite_only := _art(&"base:ground")
	sprite_only.solid_player = &"none"
	var player_only := _art(&"base:ground")
	player_only.solid_sprites = &"none"
	level.use_level_art({&"level:1": sprite_only, &"level:2": player_only}, BlockArt.default_palettes())
	level.build(rows)
	for x in range(2, 7):
		level.refresh_cell(Vector2i(x, 5), &"level:1")
	for x in range(8, 13):
		level.refresh_cell(Vector2i(x, 5), &"level:2")
	t._check(level.solid_tile(Vector2i(3, 5)) == Vector2i(-1, -1) and level.solid_tile(Vector2i(3, 5), false) == AsciiLevel.GROUND,
		"a sprite-only block is passable for the capybara only")
	var walker := t._spawn_bug(Vector2(4 * 16 + 8, 5 * 16), 0)
	var faller := t._spawn_bug(Vector2(10 * 16 + 8, 5 * 16), 0)
	t._player.global_position = Vector2(4 * 16 + 8, 4 * 16)
	await t._frames(40)
	t._check(absf(t._player.global_position.y - 7 * 16) < 0.5, "the capybara falls through a sprite-only floor (%.1f)" % t._player.global_position.y)
	t._check(absf(walker.global_position.y - 5 * 16) < 0.5, "a walker stands on it (%.1f)" % walker.global_position.y)
	t._check(absf(faller.global_position.y - 7 * 16) < 0.5, "a walker falls through a capybara-only floor (%.1f)" % faller.global_position.y)
	t._player.global_position = Vector2(10 * 16 + 8, 4 * 16)
	await t._frames(30)
	t._check(absf(t._player.global_position.y - 5 * 16) < 0.5, "the capybara stands on it (%.1f)" % t._player.global_position.y)


static func _rule_of(trigger: StringName, timing: StringName, actions: Array) -> Dictionary:
	var rule := BlockRules.new_rule()
	rule.trigger = trigger
	rule.timing = timing
	rule.actions = actions
	return rule


## A growing block: hit from below, it bumps and puts a copy of itself on the
## first free cell above.
func test_growing_block() -> void:
	await t._setup(t._flat_map(14))
	var level: AsciiLevel = t._level
	var grow := BlockRules.new_action(&"turn_into")
	grow.target = &"level:1"
	grow.offset = Vector2i(0, -1)
	grow.search = 1
	var block := _art(&"base:block")
	block.rules = [_rule_of(&"below", &"start", [BlockRules.new_action(&"bump"), grow])]
	level.use_level_art({&"level:1": block}, BlockArt.default_palettes())
	level.build(t._flat_map(14))
	level.refresh_cell(Vector2i(6, 3), &"level:1")
	t._player.global_position = Vector2(2 * 16, 5 * 16)
	level.hit_from_below(Vector2i(6, 3), t._player)
	t._check(level.drawn_id(Vector2i(6, 2)) == &"level:1", "a growing block puts a copy on the cell above")
	await t._frames(12)
	level.hit_from_below(Vector2i(6, 3), t._player)
	t._check(level.drawn_id(Vector2i(6, 1)) == &"level:1", "hit again, the copy goes on the first free cell above")
	await t._frames(12)
	t._check(level.drawn_id(Vector2i(6, 3)) == &"level:1", "the hit block shows again after its bump")


## A wall-jump wall (side, every frame, in the air and jump pressed: jump and
## go away from the wall) and a sticky ceiling (head from below while jump is
## held: vertical speed 0).
func test_wall_jump_and_sticky_ceiling() -> void:
	await t._setup(t._flat_map(14))
	var level: AsciiLevel = t._level
	var away := BlockRules.new_action(&"set_x")
	away.aim = 1
	away.value = 24
	var wall_rule := _rule_of(&"side", &"every", [BlockRules.new_action(&"jump"), away])
	wall_rule.conditions = [BlockRules.new_condition(&"on_ground"), BlockRules.new_condition(&"pressed")]
	wall_rule.conditions[0].not = true
	var wall := _art(&"base:block")
	wall.rules = [wall_rule]
	var hold := BlockRules.new_action(&"set_y")
	hold.value = 0
	var sticky_rule := _rule_of(&"below", &"every", [hold])
	sticky_rule.conditions = [BlockRules.new_condition(&"held")]
	var sticky := _art(&"base:block")
	sticky.rules = [sticky_rule]
	level.use_level_art({&"level:1": wall, &"level:2": sticky}, BlockArt.default_palettes())
	level.build(t._flat_map(14))
	for y in range(1, 5):
		level.refresh_cell(Vector2i(8, y), &"level:1")
	var half := t._player.body_size().x / 2.0
	t._player.global_position = Vector2(8 * 16 - half, 3 * 16)
	t._player.y_speed = 8.0
	await t._frames(1)
	await t._press_jump()
	await t._frames(1)
	var jumped := "jump pressed against the wall jumps away from it (%.0f, %d)" % [t._player.y_speed, t._player.x_raw]
	t._check(t._player.y_speed < -40.0 and t._player.x_raw < 0, jumped)
	await t._frames(60)
	level.refresh_cell(Vector2i(4, 1), &"level:2")
	t._player.global_position = Vector2(4 * 16 + 8, 2 * 16 + t._player.body_size().y)
	t._player.y_speed = 0.0
	t._player.x_raw = 0
	t._input.jump_held = true
	await t._frames(20)
	var stuck_y := t._player.global_position.y
	t._input.jump_held = false
	await t._frames(20)
	t._check(absf(stuck_y - (2 * 16 + t._player.body_size().y)) < 1.0, "holding jump under a sticky ceiling hangs there (%.1f)" % stuck_y)
	t._check(t._player.is_on_floor(), "letting go falls")


## An exit pipe: on top holding down, the capybara goes in like into a pipe,
## then the level ends.
func test_exit_pipe() -> void:
	await t._setup(t._flat_map(14))
	var level: AsciiLevel = t._level
	var go_in := BlockRules.new_action(&"enter_pipe")
	var end := BlockRules.new_action(&"end_level")
	var rule := _rule_of(&"top", &"every", [go_in, end])
	rule.conditions = [BlockRules.new_condition(&"held")]
	rule.conditions[0].value = BlockRules.BUTTONS.find(&"down")
	var pipe := _art(&"base:ground")
	pipe.rules = [rule]
	level.use_level_art({&"level:1": pipe}, BlockArt.default_palettes())
	level.build(t._flat_map(14))
	level.refresh_cell(Vector2i(6, 5), &"level:1")
	var ended: Array = []
	level.end_requested.connect(func(exit: int, _keep_moving: bool) -> void: ended.append(exit))
	t._player.global_position = Vector2(6 * 16 + 8, 5 * 16)
	await t._frames(3)
	t._input.down_held = true
	await t._frames(2)
	t._input.down_held = false
	t._check(t._player.pipe.is_entering() and ended.is_empty(), "down on the exit pipe goes in first")
	await t._wait_for(func() -> bool: return not ended.is_empty(), 60)
	t._check(ended == [0], "then the level ends through its normal exit")


func _state_defs() -> Dictionary:
	var defs := LevelState.new_state()
	defs.switches = [{"name": "On", "on": true}]
	defs.counters = [{"name": "Hits", "value": 0}]
	defs.timers = [{"name": "Clock"}]
	return defs


## The level state survives a save; a damaged one is refused.
func test_level_state_data() -> void:
	var level := _level_with_block()
	level.state = _state_defs()
	var errors: Array[String] = []
	var back := LevelFormat.from_json(LevelFormat.to_json(level), errors)
	t._check(back != null and back.state == level.state, "switches, counters and timers survive a save")
	t._check(LevelState.from_data({"switches": [{"name": 3}]}) == null, "a damaged level state is refused")
	var rule := BlockRules.new_rule()
	rule.trigger = &"every_n"
	rule.value = 30
	rule.conditions = [BlockRules.new_condition(&"counter_is")]
	rule.conditions[0].op = 2
	rule.conditions[0].amount = 4
	var switch := BlockRules.new_action(&"switch")
	switch.mode = 2
	rule.actions = [switch]
	t._check(BlockRules.from_data(JSON.parse_string(JSON.stringify(BlockRules.to_data(rule)))) == rule, "a state rule survives a save")


## On/off blocks: hitting the switch block flips switch 0; solid blocks turn
## into passable ones while it is off, and back.
func test_switch_blocks() -> void:
	await t._setup(t._flat_map(14))
	var level: AsciiLevel = t._level
	var flip := BlockRules.new_action(&"switch")
	flip.mode = 2
	var switch := _art(&"base:block")
	switch.rules = [_rule_of(&"below", &"start", [flip])]
	var to_off := BlockRules.new_action(&"turn_into")
	to_off.target = &"level:3"
	var solid := _art(&"base:block")
	solid.rules = [_rule_of(&"switch_changed", &"start", [to_off])]
	solid.rules[0].conditions = [BlockRules.new_condition(&"switch_on")]
	solid.rules[0].conditions[0].not = true
	var to_on := BlockRules.new_action(&"turn_into")
	to_on.target = &"level:2"
	var dotted := _art(&"base:dirt")
	dotted.rules = [_rule_of(&"switch_changed", &"start", [to_on])]
	dotted.rules[0].conditions = [BlockRules.new_condition(&"switch_on")]
	level.use_level_art({&"level:1": switch, &"level:2": solid, &"level:3": dotted}, BlockArt.default_palettes())
	level.rules.reset_state(_state_defs())
	level.build(t._flat_map(14))
	level.refresh_cell(Vector2i(3, 2), &"level:1")
	for x in range(8, 11):
		level.refresh_cell(Vector2i(x, 3), &"level:2")
	level.hit_from_below(Vector2i(3, 2), t._player)
	t._check(not level.rules.state.switch_on(0) and level.drawn_id(Vector2i(9, 3)) == &"level:3", "the switch turns the solid blocks passable")
	await t._frames(20)
	level.hit_from_below(Vector2i(3, 2), t._player)
	t._check(level.rules.state.switch_on(0) and level.drawn_id(Vector2i(10, 3)) == &"level:2", "hit again, they come back")


## A counter (3 hits give 10 coins once), a timer (runs out 30 frames after
## being started) and an every-N-frames rule.
func test_counters_and_timers() -> void:
	await t._setup(t._flat_map(14))
	var level: AsciiLevel = t._level
	var count := BlockRules.new_action(&"counter_add")
	var start := BlockRules.new_action(&"timer_start")
	start.amount = 30
	var hits := _art(&"base:block")
	var prize := BlockRules.new_action(&"coins")
	prize.value = 10
	var reached := _rule_of(&"counter_changed", &"start", [prize])
	reached.conditions = [BlockRules.new_condition(&"counter_is")]
	reached.conditions[0].amount = 3
	var ring := BlockRules.new_action(&"coins")
	ring.value = 7
	hits.rules = [_rule_of(&"below", &"start", [count, start]), reached, _rule_of(&"timer_ended", &"start", [ring])]
	var clock := _art(&"base:dirt")
	var tick := _rule_of(&"every_n", &"start", [BlockRules.new_action(&"coins")])
	tick.value = 10
	clock.rules = [tick]
	level.use_level_art({&"level:1": hits, &"level:2": clock}, BlockArt.default_palettes())
	level.rules.reset_state(_state_defs())
	level.build(t._flat_map(14))
	level.refresh_cell(Vector2i(3, 2), &"level:1")
	var before := t._player.coins
	for i in 3:
		level.hit_from_below(Vector2i(3, 2), t._player)
		await t._frames(12)
	t._check(level.rules.state.counter(0) == 3 and t._player.coins - before == 10, "the third hit reaches the counter's rule (%d)" % (t._player.coins - before))
	before = t._player.coins
	await t._frames(25)
	t._check(t._player.coins - before == 7, "the timer runs out 30 frames after the last hit (%d)" % (t._player.coins - before))
	level.refresh_cell(Vector2i(6, 3), &"level:2")
	before = t._player.coins
	await t._frames(40)
	t._check(t._player.coins - before == 4, "an every-10-frames rule runs 4 times in 40 frames (%d)" % (t._player.coins - before))


func test_state_window() -> void:
	EditorSession.level = null
	var editor: LevelEditor = EditorScene.instantiate()
	t.add_child(editor)
	await t._frames(1)
	var window := StateWindow.new()
	window.editor = editor
	editor.add_child(window)
	window.open()
	window._add("switches")
	window._add("counters")
	t._check(editor.level.state.switches.size() == 1 and editor.level.state.counters[0].name != "", "the state window adds a named switch and counter")
	window._set_entry("switches", 0, "on", true)
	t._check(editor.level.state.switches[0].on, "a switch can start on")
	editor.undo()
	t._check(not editor.level.state.switches[0].on, "undo takes it back")
	editor.queue_free()
	await t._frames(1)


## Sprite contacts: a passable trap knocks out the walkers that walk into it,
## and a block breaks when a kicked shell hits its side (not a walker).
func test_sprite_rules() -> void:
	await t._setup(t._flat_map(16))
	var level: AsciiLevel = t._level
	var trap := _art(&"base:dirt")
	trap.rules = [_rule_of(&"sprite_body", &"start", [BlockRules.new_action(&"sprite_kill")])]
	var breaks := _rule_of(&"sprite_side", &"start", [BlockRules.new_action(&"shatter")])
	breaks.conditions = [BlockRules.new_condition(&"sprite_kicked")]
	var wall := _art(&"base:block")
	wall.rules = [breaks]
	level.use_level_art({&"level:1": trap, &"level:2": wall}, BlockArt.default_palettes())
	level.build(t._flat_map(16))
	level.refresh_cell(Vector2i(4, 4), &"level:1")
	level.refresh_cell(Vector2i(12, 4), &"level:2")
	t._player.global_position = Vector2(14 * 16, 5 * 16)
	var walker := t._spawn_bug(Vector2(7 * 16 + 8, 5 * 16), -1)
	await t._wait_for(func() -> bool: return walker.mode == PillBug.Mode.DEAD, 120)
	t._check(walker.mode == PillBug.Mode.DEAD, "a walker that walks into the trap is knocked out")
	var bumper := t._spawn_bug(Vector2(10 * 16 + 8, 5 * 16), 1)
	await t._frames(40)
	t._check(level.drawn_id(Vector2i(12, 4)) == &"level:2", "a walker against the block does not break it")
	bumper.queue_free()
	var shell := t._spawn_bug(Vector2(11 * 16, 5 * 16), 0)
	await t._frames(2)
	shell.stomp()
	shell.kick(1)
	await t._wait_for(func() -> bool: return level.tile_at(Vector2i(12, 4)) == Vector2i(-1, -1), 60)
	t._check(level.tile_at(Vector2i(12, 4)) == Vector2i(-1, -1), "a kicked shell breaks it")
