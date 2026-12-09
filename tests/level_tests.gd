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
	await t._setup(_map("#S........F........#"))
	var tape := GoalTape.new()
	t._level.add_child(tape)
	tape.setup(t._level.goal_spawns[0])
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
