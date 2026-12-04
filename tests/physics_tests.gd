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
	test_localization()


# --- Tests ------------------------------------------------------------------

func test_walk_speed_oscillates() -> void:
	await _setup(_flat_map(120))
	_input.direction = 1
	var speeds := await _record_x_speeds(120)
	var tail := speeds.slice(-10)
	_check(_unique(tail) == [23.0, 24.0, 25.0], "walk speed oscillates over 23/24/25, got %s" % [tail])
	_check(_player.p_meter == 0, "walking does not fill the P-meter (got %d)" % _player.p_meter)


func test_run_fills_p_meter_and_sprints() -> void:
	await _setup(_flat_map(200))
	_input.direction = 1
	_input.run_held = true
	var speeds := await _record_x_speeds(60)
	_check(_unique(speeds.slice(-10)) == [35.0, 36.0, 37.0], "run speed oscillates over 35/36/37, got %s" % [speeds.slice(-10)])
	speeds = await _record_x_speeds(140)
	_check(_player.is_p_speed(), "P-meter is full after running (got %d)" % _player.p_meter)
	_check(_unique(speeds.slice(-10)) == [47.0, 48.0, 49.0], "sprint speed oscillates over 47/48/49, got %s" % [speeds.slice(-10)])
	_input.run_held = false
	await _frames(120)
	_check(_player.p_meter < _player.physics.p_meter_max, "P-meter drains when not running")


func test_variable_jump_height() -> void:
	await _setup(_flat_map(20))
	var full := await _jump_height(40)
	await _setup(_flat_map(20))
	var tap := await _jump_height(1)
	_check(full > 48.0 and full < 96.0, "full jump is 3-6 tiles high (got %.1f px)" % full)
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
