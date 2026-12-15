extends RefCounted
## Headless tests for the carryable springboard (the original's sprite $2F,
## `SpringBoard` $01:E623). Run from physics_tests.gd, whose helpers they use.

const ROOM := [
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#S.................#",
	"####################",
]
const FLOOR_Y := 8.0 * 16.0

var t: PhysicsTests
var _lowest := 0.0
var _fastest := 0.0
var _held_frames := 0


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_bounce()
	await test_high_bounces()
	await test_side_push_and_carry()
	await test_hit_from_below()
	await test_double_carry()
	await test_slow_grab_takes_one()
	await test_rests_after_release()


func _board_at(x: float) -> Springboard:
	var board := Springboard.new()
	t._level.add_child(board)
	board.global_position = Vector2(x, FLOOR_Y)
	return board


## Drops the capybara on the board and follows it until it is thrown.
func _land(board: Springboard) -> void:
	var p := t._player
	p.global_position = Vector2(board.global_position.x, FLOOR_Y - 64.0)
	p.y_speed = 0.0
	_lowest = -INF
	_fastest = 0.0
	_held_frames = 0
	await t._wait_for(func() -> bool: return board.squash_timer > 0, 60)
	await t._wait_for(func() -> bool:
		if board.squash_timer > 0:
			_held_frames += 1
			_lowest = maxf(_lowest, p.global_position.y)
		_fastest = minf(_fastest, p.y_speed)
		return board.squash_timer == 0 and p.y_speed < 0.0, 40)


## $01:E6E7: landing sets the timer to 17; the capybara is held 16 frames,
## sinking 6 px (DATA_01E61A), then thrown at 80 ($B0).
func test_bounce() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var board := _board_at(100)
	await _land(board)
	t._check(_held_frames == 16, "held 16 frames on the board (%d)" % _held_frames)
	t._check(absf(_lowest - (FLOOR_Y - 8.0)) < 0.5, "sinks to 8 px above the board's feet (%.1f)" % _lowest)
	t._check(_fastest == -80.0, "thrown at 80 (%.0f)" % _fastest)
	t._check(not p.is_spinning, "no spin without spin held")
	await t._frames(10)
	t._check(p.global_position.y < FLOOR_Y - 40.0 and board.look == 0, "flies up, the board is back up")


## $01:E690-E6A6: jump held throws at 128, spin held too and spins.
func test_high_bounces() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var board := _board_at(100)
	t._input.jump_held = true
	await _land(board)
	t._check(_fastest == -128.0, "jump held: thrown at 128 (%.0f)" % _fastest)
	t._input.jump_held = false
	await t._wait_for(func() -> bool: return p.is_on_floor(), 200)
	await t._frames(20)
	t._input.spin_held = true
	await _land(board)
	t._input.spin_held = false
	t._check(_fastest == -128.0 and p.is_spinning, "spin held: thrown at 128 spinning (%.0f)" % _fastest)


## $01:E6CE: at its sides it pushes the capybara out; run held picks it up.
func test_side_push_and_carry() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var board := _board_at(100)
	t._input.direction = 1
	await t._frames(80)
	t._check(p.global_position.x < board.global_position.x - 6.0 and p.carried == null,
		"walking into it: pushed back (%.1f)" % p.global_position.x)
	t._input.run_held = true
	await t._wait_for(func() -> bool: return p.carried == board, 30)
	t._check(p.carried == board, "run picks it up")
	t._input.direction = 0
	t._input.run_held = false
	await t._frames(1)
	t._check(board.mode == PillBug.Mode.STUNNED and absf(board.x_speed) < 10.0, "let go with no direction: dropped")
	t._check(BlockRules.carried_type(board) == &"base:springboard", "block rules see it as a springboard")


## $01:E6C4: from below a rising capybara is stopped.
func test_hit_from_below() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var board := _board_at(100)
	board.global_position.y = FLOOR_Y - 40.0
	board.gravity = 0.0
	p.global_position = Vector2(100, FLOOR_Y)
	await t._press_jump()
	await t._wait_for(func() -> bool: return p.y_speed >= 0.0, 30)
	t._check(p.global_position.y > board.global_position.y + 8.0, "a jump into it from below stops under it (%.1f)" % p.global_position.y)


## $01:E6D7: grabbing the board leaves the carrying flag clear, so a key
## touched later in the same frame is grabbed too (double carry); the other
## way round the key's grab sets the flag ($01:AA42) and the board stays.
func test_double_carry() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var board := _board_at(60)
	var key := GoldKey.new()
	t._level.add_child(key)
	key.global_position = board.global_position
	await t._frames(2)
	t._input.run_held = true
	p.global_position.x = 52.0  # Touching both in the same frame.
	await t._wait_for(func() -> bool: return p.carried != null, 10)
	t._check(p.carried == board and p.carried_too == key, "board then key in one frame: both carried")
	t._input.direction = 0
	await t._frames(10)
	t._check(board.mode == PillBug.Mode.CARRIED and key.mode == PillBug.Mode.CARRIED, "both stay in the hands")
	t._input.run_held = false
	await t._frames(1)
	t._check(p.carried == null and p.carried_too == null and board.mode == PillBug.Mode.STUNNED and key.mode == PillBug.Mode.STUNNED,
		"let go: both dropped")
	await t._setup(PackedStringArray(ROOM))
	p = t._player
	key = GoldKey.new()
	t._level.add_child(key)
	key.global_position = Vector2(60, FLOOR_Y)
	board = _board_at(60)
	t._input.run_held = true
	t._input.direction = 1
	await t._wait_for(func() -> bool: return p.carried != null, 60)
	t._input.direction = 0
	await t._frames(5)
	t._check(p.carried == key and p.carried_too == null and board.mode == PillBug.Mode.STUNNED, "key then board: only the key")
	t._input.run_held = false
	await t._frames(1)


## $01:AB31: the first board's side push moves the capybara before the
## second board checks it, so walking slowly into two stacked boards grabs
## only one; running in deeper can grab both (when the first contact is at
## least 1 px deep, like the original's inclusive box test $03:B72B).
func test_slow_grab_takes_one() -> void:
	var walking := 0
	var running := 0
	for start: float in [60.0, 61.5, 63.0, 64.5]:
		for fast: bool in [false, true]:
			await t._setup(PackedStringArray(ROOM))
			var p := t._player
			_board_at(80)
			_board_at(80)
			await t._frames(2)
			p.global_position.x = start
			p.x_raw = 40 * 256 if fast else 0
			t._input.run_held = true
			t._input.direction = 1
			await t._wait_for(func() -> bool: return p.carried != null, 120)
			t._input.direction = 0
			await t._frames(3)
			if p.carried_too != null:
				if fast:
					running += 1
				else:
					walking += 1
			t._input.run_held = false
			await t._frames(1)
	t._check(walking == 0, "walking into two stacked boards grabs one (%d of 4 took both)" % walking)
	t._check(running > 0, "running into them can grab both (%d of 4)" % running)


## $01:9554 / $01:AA0B: let go, the board rests for its release frame and one
## frame in the stunned status (one more after a kick) before its routine
## runs again; that routine touches the capybara at once (no $154C check).
func test_rests_after_release() -> void:
	for kick: bool in [false, true]:
		await t._setup(PackedStringArray(ROOM))
		var p := t._player
		var board := _board_at(60)
		await t._frames(2)
		t._input.run_held = true
		p.global_position.x = 52.0
		await t._wait_for(func() -> bool: return p.carried == board, 10)
		p.global_position.y = FLOOR_Y - 60.0
		p.y_speed = 0.0
		await t._frames(1)
		t._input.direction = 1 if kick else 0
		t._input.run_held = false
		await t._frames(1)
		var spot := board.global_position
		var still := 0
		for i in 4:
			if board.global_position == spot:
				still += 1
			await t._frames(1)
		t._input.direction = 0
		t._check(still == (3 if kick else 2), "let go in the air (%s): rests %d frames" % ["kick" if kick else "drop", still])
		t._check(board.can_touch_player(), "and can be touched right away")
