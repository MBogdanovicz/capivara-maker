extends RefCounted
## Headless tests for pipes (reference level batch 5a): going in down, up and
## sideways, and coming out (ROM $00:D19B-D278, $00:F3C4-F43E, $00:A740).
## Run from physics_tests.gd, whose helpers they use.

const TILE := AsciiLevel.TILE_SIZE

var t: PhysicsTests
var _entered := -1


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_down_into_pipe()
	await test_off_center_does_not_enter()
	await test_up_into_hanging_pipe()
	await test_sideways_into_pipe()
	await test_coming_out()


func _on_entered(action: int) -> void:
	_entered = action


func _setup(rows: Array) -> Capybara:
	await t._setup(PackedStringArray(rows))
	_entered = -1
	t._player.pipe.entered.connect(_on_entered)
	return t._player


## Down on top of a pipe end, centered: 32 frames at 1 px/frame, world frozen,
## then the level switch is asked for.
func test_down_into_pipe() -> void:
	var p := await _setup(["#...........#", "#...........#", "#...........#",
		"#S...vv.....#", "#....pp.....#", "#############"])
	p.global_position = Vector2(96, 48)
	await t._frames(3)
	t._input.down_held = true
	await t._wait_for(func() -> bool: return p.pipe.is_active(), 3)
	t._input.down_held = false
	var start_y := p.global_position.y
	t._check(p.pipe.action == PipeTravel.DOWN and WorldClock.is_frozen(), "down on a centered pipe end takes the capybara in, world frozen")
	await t._frames(32)
	t._check(is_equal_approx(p.global_position.y - start_y, 32.0) and _entered == -1, "32 px down in 32 frames (%.1f)" % (p.global_position.y - start_y))
	await t._frames(1)
	t._check(_entered == PipeTravel.DOWN and not p.visible, "then the level switch is asked for")


## More than 5 px left of the pipe's middle: no.
func test_off_center_does_not_enter() -> void:
	var p := await _setup(["#...........#", "#...........#", "#...........#",
		"#S...vv.....#", "#....pp.....#", "#############"])
	p.global_position = Vector2(90, 48)
	await t._frames(3)
	t._input.down_held = true
	await t._frames(3)
	t._input.down_held = false
	t._check(not p.pipe.is_active(), "6 px left of the middle it does not go in")
	p.global_position = Vector2(91, 48)
	await t._frames(2)
	t._input.down_held = true
	await t._frames(2)
	t._input.down_held = false
	t._check(p.pipe.is_active(), "5 px left of the middle it does")
	p.pipe.cancel(p)


## Up held with the head against a hanging pipe's end.
func test_up_into_hanging_pipe() -> void:
	var p := await _setup(["#....pp.....#", "#....pp.....#", "#....vv.....#",
		"#...........#", "#S..........#", "#############"])
	p.global_position = Vector2(96, 80)
	await t._frames(3)
	t._input.up_held = true
	await t._press_jump()
	await t._wait_for(func() -> bool: return p.pipe.is_active(), 30)
	t._input.up_held = false
	t._input.jump_held = false
	t._check(p.pipe.action == PipeTravel.UP, "jumping into it holding up takes the capybara in")
	p.pipe.cancel(p)


## Toward a sideways mouth while standing: 0.5 px per frame.
func test_sideways_into_pipe() -> void:
	var p := await _setup(["#...........#", "#...........#", "#...........#",
		"#.......pp..#", "#S......hp..#", "#############"])
	p.global_position = Vector2(110, 80)
	await t._frames(2)
	t._input.direction = 1
	await t._wait_for(func() -> bool: return p.pipe.is_active(), 30)
	t._input.direction = 0
	t._check(p.pipe.action == PipeTravel.RIGHT, "walking into the mouth takes the capybara in")
	var x := p.global_position.x
	await t._frames(10)
	t._check(is_equal_approx(p.global_position.x - x, 5.0), "it moves 0.5 px per frame (%.1f)" % (p.global_position.x - x))
	p.pipe.cancel(p)


## Coming out up: 30 frames, then it stands on the pipe; down: 15 frames
## small, 28 big.
func test_coming_out() -> void:
	var p := await _setup(["#...........#", "#...........#", "#...........#",
		"#S...pp.....#", "#....pp.....#", "#############"])
	p.global_position = Vector2(96, 78)
	p.pipe.start_exit(p, 3)
	await t._frames(30)
	t._check(p.pipe.is_active() and is_equal_approx(p.global_position.y, 48.0), "30 px up in 30 frames (y %.1f)" % p.global_position.y)
	await t._frames(1)
	t._check(not p.pipe.is_active() and p.global_position.y == 48.0, "then it stands on the pipe")
	p.pipe.start_exit(p, 4)
	t._check(p.pipe.timer == 15, "coming out down takes 15 frames small (%d)" % p.pipe.timer)
	p.pipe.cancel(p)
	p.set_power(Capybara.Power.BIG)
	p.pipe.start_exit(p, 4)
	t._check(p.pipe.timer == 28, "and 28 big (%d)" % p.pipe.timer)
	p.pipe.cancel(p)
