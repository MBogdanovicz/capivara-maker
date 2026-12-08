extends RefCounted
## Headless tests for the wall-run triangle (reference level batch 5c). Run
## from physics_tests.gd, whose helpers they use.

const ROOM := [
	"#..................#",
	"#..................#",
	"#..................#",
	"#.............####.#",
	"#.............####.#",
	"#.............####.#",
	"#.............####.#",
	"#.............####.#",
	"#S.........../####.#",
	"####################",
]

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_walk_up_the_ramp()
	await test_run_up_the_wall()
	await test_fall_off_the_wall()
	await test_butt_slide()
	await test_belly_slide()
	await test_flight_lands_on_ramp()


## Walking: the ramp is a 45 degree slope under the center point, no run.
func test_walk_up_the_ramp() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	t._input.direction = 1
	await t._wait_for(func() -> bool: return p.wall_run.on_triangle and p.global_position.x >= 13 * 16 + 6, 200)
	var surface := 8 * 16 + 15 - (int(p.global_position.x) & 15)
	t._check(p.wall_run.on_triangle and is_equal_approx(p.global_position.y, surface),
		"walking onto the ramp stands on its surface (y %.1f, expected %d)" % [p.global_position.y, surface])
	await t._frames(20)
	t._input.direction = 0
	t._check(not p.wall_run.is_running() and p.global_position.x <= 13 * 16 + 10, "too slow: no wall run, stopped by the wall")


func _run_to_wall() -> void:
	await t._setup(PackedStringArray(ROOM))
	t._input.direction = 1
	t._input.run_held = true
	await t._wait_for(func() -> bool: return t._player.wall_run.on_wall(), 200)


## ROM $00:F005/$00:EAE9: running in, it goes up the ramp, up the wall and
## lands on top.
func test_run_up_the_wall() -> void:
	await _run_to_wall()
	var p := t._player
	t._check(p.wall_run.on_wall() and is_equal_approx(p.global_position.x, 14 * 16), "running in, it gets on the wall, snapped next to it")
	var y := p.global_position.y
	await t._frames(2)
	t._check(p.global_position.y < y - 3.0, "it goes up at its running speed")
	await t._wait_for(func() -> bool: return not p.wall_run.is_running(), 120)
	await t._wait_for(func() -> bool: return p.is_on_floor(), 30)
	t._input.direction = 0
	t._input.run_held = false
	t._check(p.is_on_floor() and absf(p.global_position.y - 3 * 16) < 0.5 and p.global_position.x > 14 * 16,
		"it ends standing on top of the wall (%.1f, %.1f)" % [p.global_position.x, p.global_position.y])


## ROM $00:EB48: letting go of run drops below 35 and it falls off.
func test_fall_off_the_wall() -> void:
	await _run_to_wall()
	var p := t._player
	t._input.run_held = false
	t._input.direction = 0
	await t._wait_for(func() -> bool: return not p.wall_run.is_running(), 30)
	t._check(not p.wall_run.is_running() and p.x_raw >> 8 <= -31 and p.y_speed < 0.0 and p.global_position.x < 14 * 16 - 4,
		"too slow on the wall: pushed away at 32 and up")
	t._input.direction = 0


## ROM $00:EEEF/$00:D692: down on the ramp starts a butt slide down it; a
## direction ends it.
func test_butt_slide() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	p.global_position = Vector2(13 * 16 + 8, 8 * 16)
	await t._frames(3)
	t._input.down_held = true
	await t._frames(4)
	t._check(p.slide.pose == SlopeSlide.BUTT and not p.is_ducking and p.x_raw < 0,
		"down on the ramp: a butt slide away from the wall (pose %d, x %d)" % [p.slide.pose, p.x_raw])
	t._input.down_held = false
	t._input.direction = 1
	await t._frames(1)
	t._input.direction = 0
	t._check(p.slide.pose == 0, "a direction ends the butt slide")


## ROM $00:EF99/$01:A8E6: the belly slide ignores left/right, slows by 1 per
## frame, knocks out enemies and ends when it stops.
func test_belly_slide() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var bug := t._spawn_bug(Vector2(4 * 16, 9 * 16), -1)
	p.slide.start_belly()
	p.x_raw = 32 * 256
	t._input.direction = -1
	await t._frames(1)
	t._check(p.slide.is_belly() and p.x_raw == 31 * 256, "left/right do nothing: it slows by 1 (%d)" % p.x_raw)
	t._input.direction = 0
	await t._wait_for(func() -> bool: return bug.mode == PillBug.Mode.DEAD, 60)
	t._check(bug.mode == PillBug.Mode.DEAD and p._invulnerable == 0, "sliding into a walker knocks it out, unhurt (mode %d, inv %d)" % [bug.mode, p._invulnerable])
	await t._wait_for(func() -> bool: return p.x_raw == 0, 60)
	await t._frames(1)
	t._check(not p.slide.is_sliding(), "the slide ends when it stops")


## Landing on the ramp counts as landing: a flight ends there.
func test_flight_lands_on_ramp() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	p.set_power(Capybara.Power.KITE)
	p.global_position = Vector2(13 * 16 + 8, 6 * 16)
	p.kite.phase = 3
	await t._wait_for(func() -> bool: return p.wall_run.on_triangle, 30)
	await t._frames(1)
	t._check(not p.kite.is_flying(), "landing on the ramp ends the flight")
