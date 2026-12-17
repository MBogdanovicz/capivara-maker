extends RefCounted
## Headless tests for the level pieces: big coins, the midway tape, blocks that
## look like spinners but hold a coin, decoration tiles, pipes and the goal
## tape. Run from physics_tests.gd, whose helpers they use.

const TILE := AsciiLevel.TILE_SIZE

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_big_coin_counts_and_gives_life_on_fifth()
	await test_midway_tape_makes_small_big()
	await test_disguised_block_gives_coin_once()
	await test_decoration_is_not_solid_and_pipe_is()
	await test_goal_tape_moves_up_first_and_ends_level()
	await test_low_jump_lands_on_top_of_ledge()
	await test_camera_box_and_scroll_point()
	await test_thrown_up_bug_hits_block()
	await test_goal_turns_enemies_into_coins()
	await test_fifth_hit_stops_first_spinner()
	await test_turn_block_zip_pushes_down()
	await test_inside_block_is_pushed_out_slowly()
	await test_bumped_coin_leaves_invisible_block()
	await test_spinner_leaves_coin_on_top()
	await test_thrown_up_inside_block_duplicates_it()
	await test_block_dupe_while_jumping()
	await test_block_dupe_floating_spinner()


func _map(ground_row: String) -> PackedStringArray:
	var air := "#" + ".".repeat(ground_row.length() - 2) + "#"
	return PackedStringArray([air, air, air, air, ground_row, "#".repeat(ground_row.length())])


## Walking through a big coin takes both halves and counts one coin; the fifth
## one in the level also gives a life (ROM $00:F33F, $00:F377).
func test_big_coin_counts_and_gives_life_on_fifth() -> void:
	# Big coins are two cells tall: top in row 3, bottom in row 4.
	var rows := _map("#S..................#")
	rows[3] = "#...D.......D.......#"
	await t._setup(rows)
	var coins: int = t._player.coins
	t._input.direction = 1
	await t._wait_for(func() -> bool: return t._player.big_coins == 1, 120)
	t._check(t._player.big_coins == 1 and t._player.coins == coins + 1, "a big coin counts one big coin and one coin")
	var cell := Vector2i(4, 3)
	t._check(t._level.tile_at(cell) == Vector2i(-1, -1) and t._level.tile_at(cell + Vector2i.DOWN) == Vector2i(-1, -1), "both halves are gone")
	t._player.big_coins = 4
	var lives := t._player.lives
	await t._wait_for(func() -> bool: return t._player.big_coins == 5, 120)
	t._input.direction = 0
	t._check(t._player.lives == lives + 1, "the fifth big coin gives a life")


func test_midway_tape_makes_small_big() -> void:
	await t._setup(_map("#S....M...........#"))
	var reached := [false]
	t._level.midway_reached.connect(func() -> void: reached[0] = true)
	t._level.midway_reached.connect(t._player.reach_midway)
	t._input.direction = 1
	await t._wait_for(func() -> bool: return reached[0], 120)
	t._input.direction = 0
	t._check(reached[0] and t._player.power == Capybara.Power.BIG, "the midway tape makes a small capybara big at once")
	t._check(t._level.tile_at(Vector2i(6, 4)) == Vector2i(-1, -1), "and the tape is gone")
	t._check(t._level.midway_position == Vector2(6.5, 5) * TILE, "the restart point is under the tape")


func test_disguised_block_gives_coin_once() -> void:
	var rows := _map("#S................#")
	rows[2] = "#.t...............#"
	await t._setup(rows)
	var coins := t._player.coins
	t._player.global_position.x = 2.5 * TILE
	await t._press_jump()
	await t._wait_for(func() -> bool: return t._player.is_on_floor(), 90)
	await t._frames(10)
	t._check(t._player.coins == coins + 1, "a spinner-looking block with a coin gives it when hit")
	t._check(t._level.tile_at(Vector2i(2, 2)) == AsciiLevel.USED, "and becomes a used block")


func test_decoration_is_not_solid_and_pipe_is() -> void:
	var rows := _map("#S.........p.......#")
	rows[3] = "#..,,,,............#"
	await t._setup(rows)
	t._player.global_position = Vector2(4.5 * TILE, 3 * TILE - 4)
	await t._frames(40)
	t._check(absf(t._player.global_position.y - 5 * TILE) < 0.5, "the capybara falls through ground fill to the floor (y %.1f)" % t._player.global_position.y)
	t._input.direction = 1
	await t._frames(120)
	t._input.direction = 0
	t._check(t._player.global_position.x < 11 * TILE, "a pipe blocks the way (x %.1f)" % t._player.global_position.x)


## The tape starts going up at 1 px per frame (ROM $01:C0A5); crossing its
## column above its start height ends the level.
func test_goal_tape_moves_up_first_and_ends_level() -> void:
	var rows := _map("#S........F........#")
	await t._setup(rows)
	var tape := GoalTape.new()
	t._level.add_child(tape)
	tape.setup(RoomData.feet_of(RoomData.from_ascii(rows).sprites[0].cell))
	var start_y := tape.sprite_position.y
	var result := [-1]
	tape.reached.connect(func(broke: bool) -> void: result[0] = 1 if broke else 0)
	await t._frames(10)
	t._check(is_equal_approx(start_y - tape.sprite_position.y, 10.0), "the tape rises 1 px per frame (%.1f)" % (start_y - tape.sprite_position.y))
	t._input.direction = 1
	await t._wait_for(func() -> bool: return result[0] != -1, 240)
	t._input.direction = 0
	t._check(result[0] != -1, "walking past the posts reaches the goal")
	var dx := t._player.global_position.x - tape.sprite_position.x
	t._check(dx >= 0.0 and dx < 16.0, "in the tape's column (dx %.1f)" % dx)
	tape.queue_free()


## A jump that peaks with the feet a few pixels below a ledge top still lands
## on the top, not 6 px inside it (ROM $00:EE11: inside by less than 8 lands).
func test_low_jump_lands_on_top_of_ledge() -> void:
	await t._setup(PackedStringArray(["#........#", "#........#", "#........#", "#..____..#", "#........#", "#.S......#", "##########"]))
	t._player.global_position.x = 4.5 * TILE
	await t._frames(2)
	for hold in [5, 6]:
		t._player.global_position = Vector2(4.5 * TILE, 6 * TILE)
		await t._frames(3)
		t._input.jump_held = true
		await t._press_jump()
		await t._frames(hold - 1)
		t._input.jump_held = false
		await t._frames(60)
		var y := t._player.global_position.y
		t._check(absf(y - 3 * TILE) < 0.5, "a low jump (held %d frames) lands on the ledge top (feet %.1f, top %d)" % [hold, y, 3 * TILE])


## ROM $00:F6DB/$00:F8AB/$00:CE4C: turning inside the 24 px box moves nothing;
## walking right pushes the box and the scroll point slides to $5E; walking
## back left inside the box moves nothing.
func test_camera_box_and_scroll_point() -> void:
	await t._setup(t._flat_map(200))
	var p := t._player
	var camera := DeadzoneCamera.new()
	t._level.add_child(camera)
	camera.set_target(p)
	camera.snap_to_target()
	await t._frames(2)
	var x := camera.global_position.x
	t._input.direction = -1
	await t._frames(2)
	t._input.direction = 1
	await t._frames(2)
	t._input.direction = 0
	await t._frames(30)
	var moved := camera.global_position.x - x
	t._check(moved == 0.0 and camera.scroll_point == 0x80, "turning in place does not move the camera (moved %.1f)" % moved)
	t._input.direction = 1
	t._input.run_held = true
	await t._frames(120)
	var left := camera.global_position.x - camera.get_viewport_rect().size.x / 2.0
	var shift := (camera.get_viewport_rect().size.x - 256.0) / 2.0
	var s := floorf(p.global_position.x - 8.0) - left - shift
	# The camera here runs before the capybara's move (up to 3 px a frame).
	var settled := camera.scroll_point == 0x5E and s >= 0x5E + 12 and s <= 0x5E + 12 + 4
	t._check(settled, "running right slides the point to $5E (point %X, player at %.0f)" % [camera.scroll_point, s])
	t._input.run_held = false
	t._input.direction = 0
	await t._frames(60)
	x = camera.global_position.x
	t._input.direction = -1
	await t._frames(12)
	t._input.direction = 0
	await t._frames(30)
	t._check(camera.global_position.x == x, "walking back inside the box does not move the camera (moved %.1f)" % (camera.global_position.x - x))
	camera.queue_free()


## ROM $01:959D-95D6: a stunned sprite that hits a ceiling hits the block there.
func test_thrown_up_bug_hits_block() -> void:
	await t._setup(t._block_room("?"))
	var bug := t._spawn_bug(Vector2(4.5 * TILE, 6 * TILE), 0)
	bug.mode = PillBug.Mode.STUNNED
	bug.stun_timer = 200
	await t._frames(3)
	bug.release(&"up", 1, 0.0, true, bug.global_position.x)
	await t._frames(20)
	t._check(not t._level.is_hittable(Vector2i(4, 2)), "a bug thrown up into a surprise block hits it")
	bug.queue_free()


## ROM $00:FA80, $00:FBCB: at the goal, living enemies on screen turn into
## coins collected by themselves (16 frames of smoke, then a coin rising from
## -48 that slows by 2 until 32); off-screen ones are erased; the key stays.
func test_goal_turns_enemies_into_coins() -> void:
	await t._setup(t._flat_map(60))
	var near := t._spawn_bug(Vector2(150, 80), 0)
	var far := t._spawn_bug(Vector2(800, 80), 0)
	var key := GoldKey.new()
	t._level.add_child(key)
	key.global_position = Vector2(180, 80)
	await t._frames(2)
	var coins := t._player.coins
	var made := GoalCoin.convert_all(t.get_tree(), t._level, Rect2(0, 0, 384, 216))
	await t._frames(1)
	t._check(made == 1 and not is_instance_valid(near) and not is_instance_valid(far) and is_instance_valid(key),
		"the enemy on screen turns into a coin, the one off screen is erased, the key stays")
	await t._frames(16 + 37)
	t._check(t._player.coins == coins, "the coin is not counted while it rises")
	await t._frames(4)
	t._check(t._player.coins == coins + 1, "then it is collected by itself (%d)" % (t._player.coins - coins))
	key.queue_free()


## Only four blocks bounce or spin at a time (ROM bounce sprite slots): a
## fifth spinner hit stops the first one, which turns solid at once.
func test_fifth_hit_stops_first_spinner() -> void:
	var rows := _map("#S.........#")
	rows[1] = "#..TTTTT...#"
	await t._setup(rows)
	for x in range(3, 7):
		t._level.hit_from_below(Vector2i(x, 1), t._player)
	await t._frames(20)
	t._check(t._level.tile_at(Vector2i(3, 1)) == AsciiLevel.SPINNING, "four spinners spin together")
	t._level.hit_from_below(Vector2i(7, 1), t._player)
	t._check(t._level.tile_at(Vector2i(3, 1)) == AsciiLevel.SPINNER, "a fifth stops the first one")
	t._check(t._level.tile_at(Vector2i(4, 1)) != AsciiLevel.SPINNER, "the others keep spinning")
	t._level.hit_from_below(Vector2i(3, 1), t._player)
	t._check(t._level.tile_at(Vector2i(4, 1)) == AsciiLevel.SPINNER, "the next hit stops the second one")
	await t._frames(AsciiLevel.SPIN_FRAMES + 5)
	for x in range(3, 8):
		t._check(t._level.tile_at(Vector2i(x, 1)) == AsciiLevel.SPINNER, "all stop in time (%d)" % x)


## The turn block zip: a big capybara inside a column of spinning spinners
## when a fifth hit stops the top one. Its head point hits it again, the
## bouncing block is solid and pushes it down to just below it, into the next
## one, and so on, about a block per frame (ROM `$00:ED28`, `$02:87B6`).
func test_turn_block_zip_pushes_down() -> void:
	var rows := PackedStringArray(["#..........#", "#....T.....#", "#....T.....#", "#....T.....#", "#....T.TT..#", "#S.........#", "############"])
	await t._setup(rows)
	var p := t._player
	p.set_power(Capybara.Power.BIG)
	await t._frames(80)
	for y in [1, 2, 3, 4]:
		t._level.hit_from_below(Vector2i(5, y), p)
	await t._frames(12)
	p.global_position = Vector2(5 * TILE + 8, 3 * TILE)
	p.y_speed = 0.0
	await t._frames(1)
	t._level.hit_from_below(Vector2i(7, 4), p)
	var y0 := p.global_position.y
	await t._frames(3)
	t._check(p.global_position.y - y0 > 2.5 * TILE, "it zips down about a block per frame (%.0f px in 3 frames)" % (p.global_position.y - y0))


## Inside a block a side point pushes the capybara 1 px per frame toward the
## side of the cell its middle is in, never all at once (ROM `$00:EA0D`).
func test_inside_block_is_pushed_out_slowly() -> void:
	var rows := _map("#S.........#")
	rows[4] = "#....TTTTT.#"
	await t._setup(rows)
	var p := t._player
	t._level.hit_from_below(Vector2i(5, 4), p)
	await t._frames(10)
	p.global_position = Vector2(5 * TILE + 12, 5 * TILE)
	await t._frames(1)
	for x in range(6, 10):
		t._level.hit_from_below(Vector2i(x, 4), p)
	t._check(t._level.tile_at(Vector2i(5, 4)) == AsciiLevel.SPINNER, "the spinner it stands in stops")
	var biggest := 0.0
	var x := p.global_position.x
	for i in 20:
		await t._frames(1)
		biggest = maxf(biggest, absf(p.global_position.x - x))
		x = p.global_position.x
	t._check(biggest <= 1.0 and absf(p.global_position.y - 5 * TILE) < 0.5, "pushed 1 px at a time (largest step %.1f)" % biggest)


## A coin on top of a bumped block is collected but leaves an invisible solid
## block in its place (ROM $02:931A); the level rule leaves the cell empty.
func test_bumped_coin_leaves_invisible_block() -> void:
	for fixed: bool in [false, true]:
		var rows := _map("#S........#")
		rows[1] = "#.o.......#"
		rows[2] = "#.?.......#"
		await t._setup(rows)
		t._player.physics.bump_coin_leaves_no_block = fixed
		var coins := t._player.coins
		t._player.global_position.x = 2.5 * TILE
		await t._press_jump()
		await t._wait_for(func() -> bool: return t._player.is_on_floor(), 90)
		var cell := Vector2i(2, 1)
		var center := (Vector2(cell) + Vector2(0.5, 0.5)) * TILE
		t._check(t._player.coins == coins + 2, "a coin on a bumped block is collected, with the block's own (rule %s)" % fixed)
		if fixed:
			t._check(t._level.tile_at(cell) == Vector2i(-1, -1), "with the rule on the coin leaves nothing")
		else:
			var solid := t._level.is_solid(t._level.to_global(center), true)
			t._check(t._level.tile_at(cell) == AsciiLevel.HIDDEN_SOLID and solid, "the collected coin leaves an invisible solid block")


## A spinner's bounce (TurnBlockSpr) never looks at the tile above: a coin on
## it stays where it is.
func test_spinner_leaves_coin_on_top() -> void:
	var rows := _map("#S........#")
	rows[1] = "#.o.......#"
	rows[2] = "#.T.......#"
	await t._setup(rows)
	var coins := t._player.coins
	t._player.global_position.x = 2.5 * TILE
	await t._press_jump()
	await t._wait_for(func() -> bool: return t._player.is_on_floor(), 90)
	t._check(t._player.coins == coins and t._level.tile_at(Vector2i(2, 1)) == AsciiLevel.COIN,
		"a coin on a bumped spinner block stays")


## A bug thrown up from inside a block's side (ROM $01:959D-95D6): the block
## is hit at the row of the bug's top, so with its top 1-2 px above the
## block's a copy appears one tile higher and the block itself stays; the
## rule off hits the touched block.
func test_thrown_up_inside_block_duplicates_it() -> void:
	# [top after the first 7 px move, rule, cell bumped, cell left untouched]
	for c: Array in [[31.0, true, Vector2i(4, 1), Vector2i(4, 2)], [30.0, true, Vector2i(4, 1), Vector2i(4, 2)],
			[32.0, true, Vector2i(4, 2), Vector2i(4, 1)], [31.0, false, Vector2i(4, 2), Vector2i(4, 1)]]:
		await t._setup(t._block_room("?"))
		t._player.physics.block_dupe = c[1]
		var bug := t._spawn_bug(Vector2(4 * TILE + 3.0, c[0] + 16.0 + 7.0), 0)
		bug.mode = PillBug.Mode.CARRIED
		bug.collision_mask = 0
		await t._frames(1)
		bug.global_position = Vector2(4 * TILE + 3.0, c[0] + 16.0 + 7.0)
		bug.release(&"up", 1, 0.0, false, bug.global_position.x)
		await t._frames(40)
		var bumped: Vector2i = c[2]
		var kept: Vector2i = c[3]
		t._check(t._level.tile_at(bumped) == AsciiLevel.USED, "top at %.0f, rule %s: the block at %s is hit" % [c[0], c[1], bumped])
		var left := t._level.tile_at(kept)
		t._check(left == (AsciiLevel.SURPRISE if kept.y == 2 else Vector2i(-1, -1)),
			"top at %.0f, rule %s: %s is left as it was" % [c[0], c[1], kept])
		if is_instance_valid(bug):
			bug.queue_free()
	# Top point still above the block: it flies on up, nothing is hit.
	await t._setup(t._block_room("?"))
	var high := t._spawn_bug(Vector2(4 * TILE + 3.0, 29.0 + 16.0 + 7.0), 0)
	high.mode = PillBug.Mode.CARRIED
	high.collision_mask = 0
	await t._frames(1)
	high.global_position = Vector2(4 * TILE + 3.0, 29.0 + 16.0 + 7.0)
	high.release(&"up", 1, 0.0, false, high.global_position.x)
	var lowest := high.global_position.y
	for i in 20:
		await t._frames(1)
		lowest = minf(lowest, high.global_position.y)
	t._check(t._level.tile_at(Vector2i(4, 2)) == AsciiLevel.SURPRISE and t._level.tile_at(Vector2i(4, 1)) == Vector2i(-1, -1)
		and lowest < 29.0, "top point above the block: it flies up and hits nothing (highest feet %.0f)" % lowest)
	high.queue_free()


## In play: jumping beside a surprise block with a bug in the hands and
## throwing it up at the right height makes a copy above the block.
func test_block_dupe_while_jumping() -> void:
	var rows := PackedStringArray([
		"#..........#",
		"#.....?....#",
		"#.....B....#",
		"#.....B....#",
		"#.....B....#",
		"#S....B....#",
		"############",
	])
	var dupes := 0
	var hits := 0
	var ups := 0
	var pillar := 0
	for release_frame in range(1, 30):
		await t._setup(rows)
		var p := t._player
		var bug := t._spawn_bug(Vector2(4 * TILE, 6 * TILE), 0)
		bug.mode = PillBug.Mode.STUNNED
		bug.stun_timer = 255
		p.global_position = Vector2(3 * TILE, 6 * TILE)
		t._input.run_held = true
		t._input.direction = 1
		await t._wait_for(func() -> bool: return p.carried == bug, 30)
		# Walk up to the block's left side (the capybara stands under col 5).
		await t._frames(40)
		t._input.direction = 0
		await t._frames(10)
		t._input.jump_held = true
		await t._press_jump()
		await t._frames(release_frame)
		t._input.up_held = true
		t._input.run_held = false
		var feet := bug.global_position.y
		await t._frames(1)
		t._input.up_held = false
		t._input.jump_held = false
		var highest := bug.global_position.y
		for i in 60:
			await t._frames(1)
			highest = minf(highest, bug.global_position.y)
		if t._level.tile_at(Vector2i(6, 0)) == AsciiLevel.USED and t._level.tile_at(Vector2i(6, 1)) == AsciiLevel.SURPRISE:
			dupes += 1
		elif t._level.tile_at(Vector2i(6, 1)) == AsciiLevel.USED:
			hits += 1
		elif highest < TILE:
			ups += 1
		elif feet - 7.0 - 14.0 >= 2 * TILE:
			pillar += 1  # Its top point met the plain block under the surprise block.
	# Nothing else: a throw never just lands on the block.
	t._check(dupes > 0 and hits > 0 and ups > 0 and dupes + hits + ups + pillar == 29,
		"each release height duplicates the block, hits it or flies over it (%d, %d, %d, %d under it)" % [dupes, hits, ups, pillar])


## Like the video case: a spinner floating two tiles over the ground, the
## capybara jumping against its side (higher or lower jumps) and throwing a
## bug up. Every release hits the spinner, copies it one tile up or throws
## the bug through it; the bug is never just put on top of it.
func test_block_dupe_floating_spinner() -> void:
	var rows := PackedStringArray([
		"#..........#",
		"#..........#",
		"#..........#",
		"#.....T....#",
		"#..........#",
		"#S.........#",
		"############",
	])
	var dupes := 0
	var hits := 0
	var ups := 0
	var total := 0
	for hold in [4, 8, 12, 99]:
		for release_frame in range(1, 16):
			total += 1
			await t._setup(rows)
			var p := t._player
			p.global_position = Vector2(6 * TILE - 6.1, 6 * TILE)
			var bug := t._spawn_bug(Vector2(6 * TILE + 5.0, 6 * TILE), 0)
			bug.mode = PillBug.Mode.STUNNED
			bug.stun_timer = 255
			t._input.run_held = true
			await t._wait_for(func() -> bool: return p.carried == bug, 30)
			await t._frames(10)
			t._input.jump_held = true
			await t._press_jump()
			for f in release_frame:
				if f == hold:
					t._input.jump_held = false
				await t._frames(1)
			t._input.up_held = true
			t._input.run_held = false
			await t._frames(1)
			t._input.up_held = false
			t._input.jump_held = false
			var highest := bug.global_position.y
			for i in 60:
				await t._frames(1)
				highest = minf(highest, bug.global_position.y)
			if t._level.tile_at(Vector2i(6, 2)) != Vector2i(-1, -1):
				dupes += 1
			elif t._level.tile_at(Vector2i(6, 3)) == AsciiLevel.SPINNING:
				hits += 1
			elif highest < 2 * TILE:
				ups += 1
	t._check(dupes > 0 and hits > 0 and ups > 0 and dupes + hits + ups == total,
		"floating spinner: each release copies it, hits it or throws the bug through it (%d, %d, %d of %d)" % [dupes, hits, ups, total])
