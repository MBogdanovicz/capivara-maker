extends RefCounted
## Headless tests for playing a pack on its overworld: the walker on the
## paths (OverworldWalker), the ready-made map and PackPlay's progress. Run
## from physics_tests.gd, whose helpers they use.

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	test_auto_layout()
	test_walk_speed()
	test_path_turns_and_crossings()
	test_uncleared_level_blocks()
	test_paths_saved()
	test_progress()
	test_exits_total()
	test_reveals()
	test_palace_flags()
	await test_reveal_animation()
	await test_transition()


func _pack(count: int) -> PackData:
	var pack := PackData.new()
	for i in count:
		var level := LevelEditor.blank_level()
		level.name = "Level %d" % (i + 1)
		pack.add_level(level)
	return pack


func _walker(map: OverworldMap, cell: Vector2i) -> OverworldWalker:
	var walker := OverworldWalker.new()
	walker.map = map
	walker.cell = cell
	walker.target = cell
	return walker


## Walks until it stops; returns the frames taken (-1 when it never stops).
func _walk(walker: OverworldWalker, dir: Vector2i) -> int:
	if not walker.try_walk(dir):
		return 0
	for frame in 2000:
		if walker.step():
			return frame + 1
	return -1


func test_auto_layout() -> void:
	var pack := _pack(10)
	var map := OverworldMap.auto_layout(pack.levels.keys())
	t._check(map.spots.size() == 11 and map.spots[0].model == "start", "the ready-made map has the start and every level")
	var walker := _walker(map, Vector2i(map.spots[0].x, map.spots[0].y))
	for i in 10:
		var spot: Dictionary = map.spots[i + 1]
		var dir := Vector2i.RIGHT if i < 7 else (Vector2i.DOWN if i == 7 else Vector2i.LEFT)
		_walk(walker, dir)
		t._check(walker.cell == Vector2i(spot.x, spot.y), "the path leads to level %d" % (i + 1))
	PackPlay.start(pack)
	t._check(PackPlay.current_map().spots.size() == 11 and pack.maps[0].spots.is_empty(), "a pack with an empty main map plays on the ready-made one, not stored")
	t._check(PackPlay.cell == Vector2i(map.spots[0].x, map.spots[0].y), "play starts at the start spot")
	PackPlay.stop()


func test_walk_speed() -> void:
	var map := OverworldMap.new()
	map.spots.append({"x": 2, "y": 2, "model": "start"})
	map.spots.append({"x": 3, "y": 2, "model": "start"})
	var walker := _walker(map, Vector2i(2, 2))
	# 16 px at $D0/256 px per frame (ROM $04:9414): 20 frames.
	t._check(_walk(walker, Vector2i.RIGHT) == 20 and walker.cell == Vector2i(3, 2), "one tile takes 20 frames")
	t._check(not walker.try_walk(Vector2i.UP), "no path, no walking")


func test_path_turns_and_crossings() -> void:
	var map := OverworldMap.new()
	map.spots.append({"x": 1, "y": 1, "model": "start"})
	for cell: Vector2i in [Vector2i(2, 1), Vector2i(3, 1), Vector2i(3, 2), Vector2i(3, 3), Vector2i(4, 3), Vector2i(3, 4)]:
		map.set_path(cell, true)
	var walker := _walker(map, Vector2i(1, 1))
	_walk(walker, Vector2i.RIGHT)
	t._check(walker.cell == Vector2i(3, 3), "the capybara follows the bend and stops at the crossing")
	_walk(walker, Vector2i.DOWN)
	t._check(walker.cell == Vector2i(3, 4), "and stops at a dead end")
	_walk(walker, Vector2i.UP)
	t._check(walker.cell == Vector2i(3, 3), "back to the crossing")


func test_uncleared_level_blocks() -> void:
	var map := OverworldMap.new()
	map.spots.append({"x": 1, "y": 1, "model": "start"})
	map.spots.append({"x": 3, "y": 1, "model": "level", "level": "1"})
	map.spots.append({"x": 5, "y": 1, "model": "level", "level": "2"})
	map.set_path(Vector2i(2, 1), true)
	map.set_path(Vector2i(4, 1), true)
	var cleared := {}
	var walker := _walker(map, Vector2i(1, 1))
	walker.is_cleared = func(spot: Dictionary) -> bool: return cleared.has(spot.level)
	_walk(walker, Vector2i.RIGHT)
	t._check(walker.cell == Vector2i(3, 1), "the capybara stops on the level")
	t._check(not walker.try_walk(Vector2i.RIGHT), "a level not cleared blocks the way on")
	t._check(walker.try_walk(Vector2i.LEFT), "but it can go back")
	walker.step()
	walker.cell = Vector2i(3, 1)
	walker.target = walker.cell
	cleared["1"] = true
	t._check(walker.try_walk(Vector2i.RIGHT), "a cleared level lets it through")


func test_paths_saved() -> void:
	var pack := _pack(1)
	pack.maps[0].set_path(Vector2i(4, 5), true)
	var errors: Array[String] = []
	var back := PackFormat.from_json(PackFormat.to_json(pack), errors)
	var saved := back != null and back.maps[0].walkable(Vector2i(4, 5)) and not back.maps[0].walkable(Vector2i(5, 5))
	t._check(saved, "paths are saved (%s)" % ", ".join(errors))
	var data: Dictionary = PackFormat.to_dict(pack)
	data.version = 1
	data.maps[0].erase("paths")
	back = PackFormat.from_dict(data, errors)
	t._check(back != null and not back.maps[0].walkable(Vector2i(4, 5)), "a version 1 pack loads without paths")


func test_progress() -> void:
	PackPlay.start(_pack(2))
	PackPlay.enter("1")
	t._check(PackPlay.playing() and PackPlay.level().name == "Level 1", "entering a spot plays its level")
	PackPlay.midway_level = "1"
	PackPlay.power = Capybara.Power.BIG
	PackPlay.died()
	var back := not PackPlay.playing() and PackPlay.lives == Capybara.START_LIVES - 1
	t._check(back and PackPlay.power == Capybara.Power.SMALL, "dying goes back to the map with one life less, small")
	t._check(PackPlay.midway_level == "1", "the midway point is kept")
	PackPlay.enter("1")
	PackPlay.finish(PackPlay.EXIT_SECRET)
	PackPlay.enter("1")
	PackPlay.finish(PackPlay.EXIT_NORMAL)
	PackPlay.enter("1")
	PackPlay.finish(PackPlay.EXIT_NORMAL)
	t._check(PackPlay.cleared("1") and PackPlay.exits_found("1") == 2 and not PackPlay.cleared("2"), "each exit found counts once")
	t._check(PackPlay.midway_level == "", "clearing the level forgets its midway point")
	PackPlay.lives = 1
	PackPlay.enter("2")
	PackPlay.died()
	var over := PackPlay.game_over and PackPlay.lives == Capybara.START_LIVES and not PackPlay.cleared("1")
	t._check(over, "the last life is a game over: without a save the pack starts over, lives too")
	PackPlay.stop()


func test_exits_total() -> void:
	var level := LevelEditor.blank_level()
	t._check(PackPlay.exits_total(level) == 1, "a level has the normal exit")
	level.first_room().sprites.append({"type": &"base:keyhole", "cell": Vector2i(5, 5)})
	t._check(PackPlay.exits_total(level) == 2, "a keyhole adds a secret exit")
	var other := LevelEditor.blank_level()
	var block := {"rules": [{"actions": [{"action": &"end_level", "value": 1}]}]}
	other.blocks[&"level:1"] = block
	t._check(PackPlay.exits_total(other) == 2, "so does a rule that ends the level through the secret exit")
	var many := LevelEditor.blank_level()
	many.first_room().objects.append({"type": &"base:goal", "cell": Vector2i(9, 9), "dir": 0, "length": 4, "exit": 2})
	many.first_room().sprites.append({"type": &"base:keyhole", "cell": Vector2i(5, 5), "extra": 2})
	t._check(PackPlay.exits_of(many) == [0, 2, 3], "goals and keyholes pick their exit: %s" % str(PackPlay.exits_of(many)))
	var errors: Array[String] = []
	var back := LevelFormat.from_json(LevelFormat.to_json(many), errors)
	t._check(back != null and back.first_room().objects[-1].get("exit") == 2, "a goal's exit is saved (%s)" % ", ".join(errors))


## A map where level 1 (at 2,1) reveals the way to level 2 through its
## secret exit: start 1,1 - level 1 at 2,1 - path 3,1 - level 2 at 4,1.
func _reveal_pack() -> PackData:
	var pack := _pack(2)
	var map := pack.maps[0]
	map.spots.append({"x": 1, "y": 1, "model": "start"})
	map.spots.append({"x": 2, "y": 1, "model": "level", "level": "1", "reveals": {1: [Vector2i(3, 1), Vector2i(4, 1)]}})
	map.spots.append({"x": 4, "y": 1, "model": "level", "level": "2"})
	map.set_path(Vector2i(3, 1), true)
	return pack


func test_reveals() -> void:
	var pack := _reveal_pack()
	var errors: Array[String] = []
	var back := PackFormat.from_json(PackFormat.to_json(pack), errors)
	var reveals: Dictionary = back.maps[0].spot_at(Vector2i(2, 1)).get("reveals", {}) if back != null else {}
	t._check(reveals.get(1) == [Vector2i(3, 1), Vector2i(4, 1)], "what an exit reveals is saved, in order (%s)" % ", ".join(errors))
	PackPlay.start(pack)
	var hidden := PackPlay.hidden_cells()
	t._check(hidden.has(Vector2i(3, 1)) and hidden.has(Vector2i(4, 1)) and hidden.size() == 2, "revealed cells start hidden")
	var walker := _walker(pack.maps[0], Vector2i(2, 1))
	walker.hidden = hidden
	t._check(not walker.try_walk(Vector2i.RIGHT), "no walking onto hidden cells")
	PackPlay.enter("1")
	PackPlay.finish(PackPlay.EXIT_NORMAL)
	t._check(PackPlay.reveal_queue.is_empty(), "the normal exit reveals nothing here")
	PackPlay.enter("1")
	PackPlay.finish(PackPlay.EXIT_SECRET)
	t._check(PackPlay.reveal_queue == [Vector2i(3, 1), Vector2i(4, 1)], "finding the secret exit queues its cells in order")
	t._check(PackPlay.hidden_cells().size() == 2, "they stay hidden until the map shows them")
	PackPlay.reveal_queue.clear()
	t._check(PackPlay.hidden_cells().is_empty(), "then they are shown for good")
	PackPlay.enter("1")
	PackPlay.finish(PackPlay.EXIT_SECRET)
	t._check(PackPlay.reveal_queue.is_empty(), "an exit found again reveals nothing new")
	pack.maps[0].spot_at(Vector2i(2, 1)).reveals[1].append(Vector2i(20, 1))
	pack.maps[0].resize(16, 16)
	t._check(pack.maps[0].spot_at(Vector2i(2, 1)).reveals[1] == [Vector2i(3, 1), Vector2i(4, 1)], "shrinking the map drops revealed cells outside it")
	PackPlay.stop()


func test_palace_flags() -> void:
	var pack := _reveal_pack()
	pack.levels["2"].state.switches.append({"name": "Palace", "on": false, "pack": true})
	t._check(pack.flag_names() == ["Palace"], "the pack lists its levels' pack switches")
	var map := pack.maps[0]
	map.spot_at(Vector2i(4, 1)).model = "palace"
	map.spot_at(Vector2i(4, 1)).flag = "Palace"
	var errors: Array[String] = []
	var back := PackFormat.from_json(PackFormat.to_json(pack), errors)
	var saved: bool = back != null and back.maps[0].spot_at(Vector2i(4, 1)).get("flag") == "Palace" and back.levels["2"].state.switches[0].get("pack") == true
	t._check(saved, "a palace's flag and pack switches are saved (%s)" % ", ".join(errors))
	pack.flags = {"Palace": true}
	PackPlay.start(pack)
	t._check(PackPlay.flags == {"Palace": true}, "flags start as the pack sets them")
	PackPlay.stop()


func test_reveal_animation() -> void:
	PackPlay.start(_reveal_pack())
	PackPlay.cell = Vector2i(2, 1)
	PackPlay.enter("1")
	PackPlay.finish(PackPlay.EXIT_SECRET)
	var screen := OverworldScreen.new()
	t.add_child(screen)
	t._check(screen.walker.hidden.size() == 2, "the map opens with the new cells hidden")
	await t._frames(OverworldScreen.REVEAL_FRAMES + 1)
	t._check(not screen.walker.hidden.has(Vector2i(3, 1)) and screen.walker.hidden.has(Vector2i(4, 1)), "they appear one at a time")
	await t._frames(OverworldScreen.REVEAL_FRAMES)
	t._check(screen.walker.hidden.is_empty() and PackPlay.reveal_queue.is_empty(), "until all are shown (%d frames each)" % OverworldScreen.REVEAL_FRAMES)
	await t._frames(OverworldScreen.WALK_DELAY + 2 * 20 + 2)
	t._check(screen.walker.cell == Vector2i(4, 1) and not screen.walker.moving(), "then the capybara walks by itself to the new spot")
	screen.queue_free()
	PackPlay.stop()
	await t._frames(1)


func test_transition() -> void:
	var tree := t.get_tree()
	ScreenTransition.style = ScreenTransition.Style.MOSAIC
	var calls: Array[int] = []
	var frames := [0]
	var counter := func() -> void: frames[0] += 1
	tree.physics_frame.connect(counter)
	ScreenTransition.run(tree, func() -> void: calls.append(frames[0]))
	t._check(tree.paused and ScreenTransition.running(), "the game pauses during a transition")
	ScreenTransition.run(tree, func() -> void: calls.append(-1))
	for i in 80:
		await tree.physics_frame
		if not ScreenTransition.running():
			break
	tree.physics_frame.disconnect(counter)
	t._check(calls.size() == 1 and calls[0] == 30, "one at a time; the action runs 30 frames in (ROM $00:9F37): %s" % str(calls))
	t._check(not tree.paused and not ScreenTransition.running(), "then the screen comes back and the game goes on")
	ScreenTransition.style = ScreenTransition.Style.NONE
	ScreenTransition.run(tree, func() -> void: calls.append(0))
	t._check(calls.size() == 2 and not tree.paused, "without a transition the action runs at once")
