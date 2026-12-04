extends Node
## Headless movement tests.
##
## Run with:
##   godot --headless --path . --import
##   godot --headless --path . --fixed-fps 60 res://tests/physics_tests.tscn
## The process exits with code 0 when every test passes, 1 otherwise.
##
## Each test builds a tiny level, spawns a capybara driven by scripted input and
## steps real physics frames, so collisions and move_and_slide() are exercised.

const CapybaraScene := preload("res://scenes/player/capybara.tscn")
const PillBugScene := preload("res://scenes/enemies/pill_bug.tscn")
const TILE := AsciiLevel.TILE_SIZE

var _failures: Array[String] = []
var _passed := 0
var _level: AsciiLevel
var _player: Capybara
var _input: PlayerInput


func _ready() -> void:
	await _run_all()
	for failure in _failures:
		printerr("FAIL: ", failure)
	print("%d checks passed, %d failed" % [_passed, _failures.size()])
	get_tree().quit(0 if _failures.is_empty() else 1)


func _run_all() -> void:
	await test_walk_speed_oscillates()
	await test_run_fills_p_meter_and_sprints()
	await test_variable_jump_height()
	await test_coyote_time()
	await test_jump_buffer()
	await test_corner_correction()
	await test_turns_around_in_air()
	await test_one_way_platform()
	await test_jump_apex_frames()
	await test_air_turnaround_frames()
	await test_skid_and_friction_frames()
	test_jump_speed_table()
	await test_spin_jump()
	await test_stomp_bounce()
	await test_spin_kill()
	await test_carry_and_kick()
	await test_throw_up_and_regrab()
	await test_walking_into_enemy_hurts()
	await test_kicked_ball_knocks_out_enemies()
	test_localization()


# --- Tests ------------------------------------------------------------------

func test_walk_speed_oscillates() -> void:
	await _setup(_flat_map(120))
	_input.direction = 1
	var speeds := await _record_x_speeds(120)
	var tail := speeds.slice(-10)
	_check(_unique(tail) == [19.0, 20.0, 21.0], "walk speed hovers at 19-21 around the cap, got %s" % [tail])
	_check(_player.p_meter == 0, "walking does not fill the P-meter (got %d)" % _player.p_meter)


func test_run_fills_p_meter_and_sprints() -> void:
	await _setup(_flat_map(200))
	_input.direction = 1
	_input.run_held = true
	# Sample before the P-meter fills (about 80 frames from a standstill).
	var speeds := await _record_x_speeds(60)
	_check(_unique(speeds.slice(-10)) == [35.0, 36.0, 37.0], "run speed hovers at 35-37, got %s" % [speeds.slice(-10)])
	speeds = await _record_x_speeds(140)
	_check(_player.is_p_speed(), "P-meter is full after running (got %d)" % _player.p_meter)
	var tail := speeds.slice(-10)
	_check(_unique(tail) == [47.0, 48.0, 49.0], "sprint speed hovers at 47-49, got %s" % [tail])
	_check(tail.count(47.0) == 4 and tail.count(48.0) == 4 and tail.count(49.0) == 2,
		"P-speed cycles 47, 48, 47, 49, 48 (ROM 16-bit cycle), got %s" % [tail])
	_input.run_held = false
	await _frames(120)
	_check(_player.p_meter < _player.physics.p_meter_max, "P-meter drains when not running")


func test_variable_jump_height() -> void:
	await _setup(_flat_map(20))
	var full := await _jump_height(40)
	await _setup(_flat_map(20))
	var tap := await _jump_height(1)
	_check(absf(full - 69.2) < 0.6, "standing full jump peaks at 1107 subpx = 69.2 px (got %.1f px)" % full)
	_check(full > tap * 1.5, "holding jump goes much higher than tapping (full %.1f, tap %.1f)" % [full, tap])


func test_coyote_time() -> void:
	# Ledge on the left half, pit on the right.
	var ledge := PackedStringArray([
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#.S................#",
		"#######............#",
		"#######............#",
		"#######............#",
		"####################",
	])
	for late_frames: int in [3, 12]:
		await _setup(ledge)
		_input.direction = 1
		var left_ground := false
		for i in 120:
			await _frames(1)
			if not _player.is_on_floor():
				left_ground = true
				break
		_check(left_ground, "capybara walked off the ledge")
		await _frames(late_frames)
		await _press_jump()
		var jumped := _player.y_speed < 0.0
		if late_frames <= _player.physics.coyote_frames:
			_check(jumped, "jump accepted %d frames after leaving the ledge" % late_frames)
		else:
			_check(not jumped, "jump refused %d frames after leaving the ledge" % late_frames)


func test_jump_buffer() -> void:
	var drop := PackedStringArray([
		"#....#",
		"#.S..#",
		"#....#",
		"#....#",
		"#....#",
		"#....#",
		"######",
	])
	# Dry run: find the frame the capybara lands on.
	await _setup(drop, false)
	var landing_frame := -1
	for i in 120:
		await _frames(1)
		if _player.is_on_floor():
			landing_frame = i
			break
	_check(landing_frame > 5, "capybara falls and lands (frame %d)" % landing_frame)
	# Real run: press jump a few frames before landing.
	await _setup(drop, false)
	await _frames(landing_frame - 3)
	await _press_jump()
	var jumped := false
	for i in 8:
		await _frames(1)
		if _player.y_speed < 0.0:
			jumped = true
			break
	_check(jumped, "jump pressed 3 frames before landing is buffered")


func test_corner_correction() -> void:
	var room := PackedStringArray([
		"#..........#",
		"#..........#",
		"#..........#",
		"#.....B....#",
		"#..........#",
		"#.....S....#",
		"############",
	])
	await _setup(room)
	# Overlap the block's left edge by 2 px.
	var block_left := 6 * TILE
	_player.global_position.x = block_left - Capybara.BODY_SIZE.x / 2.0 + 2.0
	var ground_y := _player.global_position.y
	var height := await _jump_height(40, ground_y)
	var block_top := ground_y - 3 * TILE  # Block occupies row 3, ground top is row 6.
	var head_peak := ground_y - height - Capybara.BODY_SIZE.y
	_check(head_peak < block_top, "corner correction lets the jump slip past the block edge (head peak %.1f, block top %.1f)" % [head_peak, block_top])


func test_turns_around_in_air() -> void:
	await _setup(_flat_map(120))
	_input.direction = 1
	_input.run_held = true
	await _frames(40)
	_input.jump_held = true
	await _press_jump()
	await _frames(3)
	_input.direction = -1
	await _frames(1)
	_check(not _player.is_on_floor(), "still airborne when reversing")
	_check(_player.facing == -1, "facing flips immediately when reversing in the air")
	_check(_player.x_speed > 0.0, "momentum is kept for a while after reversing in the air (x %.1f)" % _player.x_speed)
	_input.jump_held = false
	_input.run_held = false
	_input.direction = 0


func test_one_way_platform() -> void:
	var room := PackedStringArray([
		"#......#",
		"#......#",
		"#......#",
		"#.====.#",
		"#......#",
		"#..S...#",
		"########",
	])
	await _setup(room)
	_input.jump_held = true
	await _press_jump()
	await _frames(60)
	_input.jump_held = false
	await _frames(30)
	var platform_top := 3 * TILE
	_check(_player.is_on_floor() and absf(_player.global_position.y - platform_top) < 1.0,
		"jumps up through a one-way platform and lands on it (y %.1f)" % _player.global_position.y)


func test_jump_apex_frames() -> void:
	await _setup(_flat_map(20))
	var held := await _frames_to_apex(999)
	_check(held == 27, "holding jump: apex after 27 frames like the ROM (got %d)" % held)
	await _setup(_flat_map(20))
	var released := await _frames_to_apex(5)
	_check(released == 16, "releasing on frame 5: apex after 16 frames like the ROM (got %d)" % released)


func test_air_turnaround_frames() -> void:
	await _setup(_flat_map(240))
	_input.direction = 1
	_input.run_held = true
	await _frames(200)
	_check(_player.is_p_speed(), "reached P-speed before the air turnaround test")
	_input.jump_held = true
	await _press_jump()
	_input.direction = -1
	var frames := 0
	while _player.x_speed > 0.0 and frames < 60:
		await _frames(1)
		frames += 1
	_check(frames >= 9 and frames <= 11, "air turnaround from P-speed with run held takes ~10 frames like the ROM (got %d)" % frames)
	_input.jump_held = false
	_input.run_held = false
	_input.direction = 0
	await _frames(90)


func test_skid_and_friction_frames() -> void:
	await _setup(_flat_map(200))
	_input.direction = 1
	_input.run_held = true
	await _frames(60)  # At run speed, before the P-meter fills.
	_input.direction = -1
	var skid := 0
	while _player.x_speed > 0.0 and skid < 60:
		await _frames(1)
		skid += 1
	_check(skid >= 7 and skid <= 9, "ground skid from run speed with run held takes ~8 frames (got %d)" % skid)

	await _setup(_flat_map(200))
	_input.direction = 1
	await _frames(60)
	_input.direction = -1
	skid = 0
	while _player.x_speed > 0.0 and skid < 60:
		await _frames(1)
		skid += 1
	_check(skid >= 8 and skid <= 9, "ground skid from walk speed takes ~8 frames (got %d)" % skid)

	await _setup(_flat_map(200))
	_input.direction = 1
	_input.run_held = true
	await _frames(60)  # At run speed, before the P-meter fills.
	_input.direction = 0
	var slide := 0
	while _player.x_speed > 0.0 and slide < 80:
		await _frames(1)
		slide += 1
	_check(slide >= 35 and slide <= 37, "releasing the d-pad at run speed slides ~36 frames (got %d)" % slide)
	_input.run_held = false


func test_jump_speed_table() -> void:
	var physics := PlayerPhysics.new()
	var cases := {0: 80, 7: 80, 8: 82, 20: 85, 24: 87, 36: 90, 47: 92, 48: 95, -48: 95, 60: 97}
	for speed: int in cases:
		_check(physics.jump_speed_for(speed) == cases[speed],
			"jump speed for |x| = %d is %d (got %d)" % [speed, cases[speed], physics.jump_speed_for(speed)])
	_check(PlayerPhysics.whole_speed(-1) == -1, "negative raw speeds round down like the original's high byte")


func test_spin_jump() -> void:
	await _setup(_flat_map(20))
	_input.spin_held = true
	_input.spin_pressed = true
	await get_tree().physics_frame
	await get_tree().process_frame
	_input.spin_pressed = false
	_check(_player.is_spinning, "spin jump button starts a spin jump")
	_check(_player.y_speed == -71.0, "standing spin jump starts at -74 (got %.1f after one frame of gravity)" % _player.y_speed)
	_input.spin_held = false
	await _frames(60)
	_check(not _player.is_spinning and _player.is_on_floor(), "spin ends on landing")


func test_stomp_bounce() -> void:
	for held: bool in [false, true]:
		await _setup(_flat_map(20))
		var bug := _spawn_bug(_player.global_position + Vector2(0, 0), 0)
		_player.global_position.y -= 48.0
		_input.jump_held = held
		var bounced := await _wait_for(func() -> bool: return bug.mode == PillBug.Mode.STUNNED, 60)
		var expected := -88.0 if held else -48.0
		_check(bounced, "stomping curls the pill bug up")
		_check(_player.y_speed == expected, "stomp bounce is %d with jump %s (got %.1f)" % [expected, "held" if held else "released", _player.y_speed])
		_input.jump_held = false

	# Falling at full speed, the feet can end a frame well inside the bug's box;
	# the original still counts it as a stomp because it checks the position
	# from the start of the frame.
	await _setup(_flat_map(20))
	var target := _spawn_bug(_player.global_position, 0)
	var was_hurt := [false]
	_player.hurt.connect(func() -> void: was_hurt[0] = true)
	_player.global_position.y -= 80.0
	_player.y_speed = 64.0
	var stomped := await _wait_for(func() -> bool: return target.mode == PillBug.Mode.STUNNED, 60)
	_check(stomped and not was_hurt[0], "a fast fall onto a pill bug is a stomp, not a hit")

	await _setup(_flat_map(20))
	was_hurt[0] = false
	_player.hurt.connect(func() -> void: was_hurt[0] = true)
	target = _spawn_bug(_player.global_position + Vector2(0, -20), 0)
	target.gravity = 0
	_input.jump_held = true
	await _press_jump()
	await _wait_for(func() -> bool: return was_hurt[0], 30)
	_check(was_hurt[0] and target.mode == PillBug.Mode.WALK, "jumping up into a pill bug from below hurts")
	_input.jump_held = false


func test_spin_kill() -> void:
	await _setup(_flat_map(20))
	var bug := _spawn_bug(_player.global_position, 0)
	_player.global_position.y -= 48.0
	_player.is_spinning = true
	var killed := await _wait_for(func() -> bool: return bug.mode == PillBug.Mode.DEAD, 60)
	_check(killed, "spin jumping on a pill bug destroys it")
	_check(_player.y_speed == -8.0, "spin kill gives a small bounce (got %.1f)" % _player.y_speed)


func test_carry_and_kick() -> void:
	await _setup(_flat_map(30))
	var bug := _spawn_bug(_player.global_position + Vector2(24, 0), 0)
	bug.stomp()
	_input.run_held = true
	_input.direction = 1
	var grabbed := await _wait_for(func() -> bool: return _player.carried == bug, 90)
	_check(grabbed, "walking into a curled pill bug with run held picks it up")
	_input.direction = 0
	await _frames(5)
	_check(bug.mode == PillBug.Mode.CARRIED, "it stays carried while run is held")
	_input.run_held = false
	await _frames(1)
	_check(bug.mode == PillBug.Mode.KICKED and bug.x_speed == 46.0, "releasing run kicks it forward (mode %d, x %.1f)" % [bug.mode, bug.x_speed])


func test_throw_up_and_regrab() -> void:
	await _setup(_flat_map(30))
	var bug := _spawn_bug(_player.global_position + Vector2(10, 0), 0)
	bug.stomp()
	_input.run_held = true
	await _wait_for(func() -> bool: return _player.carried == bug, 30)
	_check(_player.carried == bug, "picked up the pill bug for the throw test")
	_input.up_held = true
	_input.run_held = false
	await _frames(1)
	_check(bug.mode == PillBug.Mode.KICKED and bug.y_speed < 0.0, "up + release throws it upward (y %.1f)" % bug.y_speed)
	_input.up_held = false
	_input.run_held = true
	var regrabbed := await _wait_for(func() -> bool: return _player.carried == bug, 150)
	_check(regrabbed, "holding run catches it on the way down (regrab)")
	_input.run_held = false


func test_walking_into_enemy_hurts() -> void:
	await _setup(_flat_map(30))
	var was_hurt := [false]
	_player.hurt.connect(func() -> void: was_hurt[0] = true)
	_spawn_bug(_player.global_position + Vector2(40, 0), -1)
	await _wait_for(func() -> bool: return was_hurt[0], 180)
	_check(was_hurt[0], "a walking pill bug hurts the capybara from the side")


func test_kicked_ball_knocks_out_enemies() -> void:
	await _setup(_flat_map(40))
	var ball := _spawn_bug(_player.global_position + Vector2(40, 0), 0)
	var target := _spawn_bug(_player.global_position + Vector2(120, 0), 0)
	ball.stomp()
	ball.kick(1)
	var hit := await _wait_for(func() -> bool: return target.mode == PillBug.Mode.DEAD, 120)
	_check(hit, "a kicked ball knocks out the enemy it hits")


func test_localization() -> void:
	var previous := TranslationServer.get_locale()
	TranslationServer.set_locale("pt_BR")
	_check(tr(&"STATE_RUN") == "correndo", "Portuguese translation loads (got '%s')" % tr(&"STATE_RUN"))
	TranslationServer.set_locale("en")
	_check(tr(&"STATE_RUN") == "running", "English translation loads (got '%s')" % tr(&"STATE_RUN"))
	TranslationServer.set_locale(previous)


# --- Helpers ----------------------------------------------------------------

func _setup(rows: PackedStringArray, settle := true) -> void:
	if _level != null:
		_level.queue_free()
	if _player != null:
		_player.queue_free()
	await get_tree().physics_frame
	_level = AsciiLevel.new()
	add_child(_level)
	_level.build(rows)
	_input = PlayerInput.new()
	_player = CapybaraScene.instantiate()
	_player.scripted_input = _input
	add_child(_player)
	_player.global_position = _level.spawn_position
	if settle:
		await _frames(5)


## Adds a pill bug to the current level. walk_dir 0 makes it stand still.
func _spawn_bug(feet: Vector2, walk_dir: int) -> PillBug:
	var bug: PillBug = PillBugScene.instantiate()
	_level.add_child(bug)
	bug.global_position = feet
	if walk_dir == 0:
		bug.walk_speed = 0
	else:
		bug.direction = walk_dir
	return bug


## Steps frames until condition() is true or max_frames pass.
func _wait_for(condition: Callable, max_frames: int) -> bool:
	for i in max_frames:
		await _frames(1)
		if condition.call():
			return true
	return false


func _flat_map(width: int) -> PackedStringArray:
	var air := "#" + ".".repeat(width - 2) + "#"
	return PackedStringArray([air, air, air, air, "#S" + ".".repeat(width - 3) + "#", "#".repeat(width)])


## Steps n physics frames. Input set before the call is used for those frames;
## the one-shot jump press is cleared after the first frame.
func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		await get_tree().process_frame
		_input.jump_pressed = false
		_input.spin_pressed = false


func _press_jump() -> void:
	_input.jump_pressed = true
	await get_tree().physics_frame
	await get_tree().process_frame
	_input.jump_pressed = false


func _record_x_speeds(n: int) -> Array[float]:
	var speeds: Array[float] = []
	for i in n:
		await _frames(1)
		speeds.append(_player.x_speed)
	return speeds


## Jumps holding the button for hold_frames and returns the peak height in px.
func _jump_height(hold_frames: int, ground_y := NAN) -> float:
	if is_nan(ground_y):
		ground_y = _player.global_position.y
	var peak := ground_y
	_input.jump_held = true
	await _press_jump()
	for i in 90:
		if i >= hold_frames - 1:
			_input.jump_held = false
		await _frames(1)
		peak = minf(peak, _player.global_position.y)
		if _player.is_on_floor() and i > 2:
			break
	_input.jump_held = false
	return ground_y - peak


## Jumps holding the button for hold_frames (the press frame counts) and
## returns how many frames it takes until the capybara stops rising.
func _frames_to_apex(hold_frames: int) -> int:
	_input.jump_held = true
	await _press_jump()
	var frames := 1
	while _player.y_speed < 0.0 and frames < 120:
		if frames >= hold_frames:
			_input.jump_held = false
		await _frames(1)
		frames += 1
	_input.jump_held = false
	return frames


func _unique(values: Array) -> Array:
	var result: Array = []
	for value in values:
		if not result.has(value):
			result.append(value)
	result.sort()
	return result


func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("ok - ", description)
	else:
		_failures.append(description)
