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
