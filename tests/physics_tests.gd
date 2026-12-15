class_name PhysicsTests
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

const JabutiTests := preload("res://tests/jabuti_tests.gd")
const LevelTests := preload("res://tests/level_tests.gd")
const FlierTests := preload("res://tests/flier_tests.gd")
const ReserveTests := preload("res://tests/reserve_tests.gd")
const GardenTests := preload("res://tests/garden_tests.gd")
const MonkeyTests := preload("res://tests/monkey_tests.gd")
const PipeTests := preload("res://tests/pipe_tests.gd")
const VineTests := preload("res://tests/vine_tests.gd")
const WallRunTests := preload("res://tests/wall_run_tests.gd")
const KeyTests := preload("res://tests/key_tests.gd")
const SpringboardTests := preload("res://tests/springboard_tests.gd")
const AnteaterTests := preload("res://tests/anteater_tests.gd")
const ControlTests := preload("res://tests/control_tests.gd")
const DuckTests := preload("res://tests/duck_tests.gd")
const KiteTests := preload("res://tests/kite_tests.gd")
const FormatTests := preload("res://tests/format_tests.gd")
const EditorTests := preload("res://tests/editor_tests.gd")
const BlockTests := preload("res://tests/block_tests.gd")
const PlatformTests := preload("res://tests/platform_tests.gd")
const TemplateTests := preload("res://tests/template_tests.gd")
const SpriteArtTests := preload("res://tests/sprite_art_tests.gd")
const CharacterTests := preload("res://tests/character_tests.gd")
const AbilityTests := preload("res://tests/ability_tests.gd")
const LmImportTests := preload("res://tests/lm_import_tests.gd")
const FormTests := preload("res://tests/form_tests.gd")
const PackTests := preload("res://tests/pack_tests.gd")
const OverworldTests := preload("res://tests/overworld_tests.gd")
const PackSaveTests := preload("res://tests/pack_save_tests.gd")
const MapEditorTests := preload("res://tests/map_editor_tests.gd")
const ShotTests := preload("res://tests/shot_tests.gd")
const CharacterRuleTests := preload("res://tests/character_rule_tests.gd")
const PalaceTests := preload("res://tests/palace_tests.gd")
const CapybaraScene := preload("res://scenes/player/capybara.tscn")
const PillBugScene := preload("res://scenes/enemies/pill_bug.tscn")
const TILE := AsciiLevel.TILE_SIZE

var _failures: Array[String] = []
var _passed := 0
var _level: AsciiLevel
var _player: Capybara
var _input: PlayerInput


func _ready() -> void:
	ScreenTransition.style = ScreenTransition.Style.NONE  # Tests switch rooms at once.
	await _run_all()
	for failure in _failures:
		printerr("FAIL: ", failure)
	print("%d checks passed, %d failed" % [_passed, _failures.size()])
	get_tree().quit(0 if _failures.is_empty() else 1)


func _run_all() -> void:
	await test_walk_speed_oscillates()
	await test_run_fills_p_meter_and_sprints()
	await test_variable_jump_height()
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
	await test_walker_speed_and_turn_on_hit()
	await test_stunned_bug_is_kicked_not_stomped()
	await test_stun_wake_timing()
	await test_release_keeps_or_restarts_timer()
	await test_walker_jump()
	await test_bug_waking_in_hands()
	await test_coin_block()
	await test_coin_tiles_and_extra_life()
	await test_guava_grows_and_freezes_world()
	await test_power_block_gives_pepper_when_big()
	await test_hit_shrinks_big_capybara()
	await test_spinner_block_spins()
	await test_spin_jump_breaks_spinners_when_big()
	await test_bumped_block_knocks_enemy()
	await test_pepper_embers()
	await test_skid_keeps_p_meter()
	await test_p_meter_in_the_air()
	await test_item_always_moves_right()
	await test_ember_spawns_ahead_at_p_speed()
	await test_spin_jump_embers_alternate()
	await test_ember_clears_enemy_ahead_at_p_speed()
	await test_second_run_button_shoots_while_running()
	await test_runs_over_one_tile_gap()
	await JabutiTests.new(self).run_all()
	await ControlTests.new(self).run_all()
	await DuckTests.new(self).run_all()
	await KiteTests.new(self).run_all()
	await LevelTests.new(self).run_all()
	await FlierTests.new(self).run_all()
	await ReserveTests.new(self).run_all()
	await GardenTests.new(self).run_all()
	await MonkeyTests.new(self).run_all()
	await PipeTests.new(self).run_all()
	await VineTests.new(self).run_all()
	await WallRunTests.new(self).run_all()
	await KeyTests.new(self).run_all()
	await SpringboardTests.new(self).run_all()
	await AnteaterTests.new(self).run_all()
	await FormatTests.new(self).run_all()
	await EditorTests.new(self).run_all()
	await BlockTests.new(self).run_all()
	await PlatformTests.new(self).run_all()
	await TemplateTests.new(self).run_all()
	await SpriteArtTests.new(self).run_all()
	await CharacterTests.new(self).run_all()
	await AbilityTests.new(self).run_all()
	await LmImportTests.new(self).run_all()
	await FormTests.new(self).run_all()
	await ShotTests.new(self).run_all()
	await CharacterRuleTests.new(self).run_all()
	await PalaceTests.new(self).run_all()
	await PackTests.new(self).run_all()
	await OverworldTests.new(self).run_all()
	await PackSaveTests.new(self).run_all()
	await MapEditorTests.new(self).run_all()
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
	_check(absf(full - 64.2) < 0.6, "standing full jump peaks at 1027 subpx = 64.2 px (got %.1f px)" % full)
	_check(full > tap * 1.5, "holding jump goes much higher than tapping (full %.1f, tap %.1f)" % [full, tap])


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
	var expected_x := 46.0 + floorf(_player.x_speed / 2.0)
	_check(bug.mode == PillBug.Mode.STUNNED and bug.x_speed == expected_x and bug.y_speed == -20.0,
			"releasing run kicks it forward with a hop (mode %d, x %.1f, y %.1f)" % [bug.mode, bug.x_speed, bug.y_speed])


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
	_check(bug.mode == PillBug.Mode.STUNNED and bug.y_speed < -100.0, "up + release throws it upward (y %.1f)" % bug.y_speed)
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
	var target := _spawn_bug(_player.global_position + Vector2(64, 0), 0)
	ball.stomp()
	ball.kick(1)
	var hit := await _wait_for(func() -> bool: return target.mode == PillBug.Mode.DEAD, 60)
	_check(hit and ball.mode == PillBug.Mode.DEAD, "a kicked bug in the air knocks out the enemy it hits and dies too")
	_check(target.y_speed < 0.0 and target.x_speed > 0.0, "the hit enemy flies off in the kick direction")

	# On the ground it stops within a few frames and harms nobody.
	await _setup(_flat_map(40))
	ball = _spawn_bug(_player.global_position + Vector2(40, 0), 0)
	ball.stomp()
	ball.kick(1)
	var start_x := ball.global_position.x
	await _frames(40)
	_check(ball.mode == PillBug.Mode.STUNNED and ball.x_speed == 0.0, "a kicked bug stops after landing (x %.1f)" % ball.x_speed)
	var slid := ball.global_position.x - start_x
	_check(slid > 20.0 and slid < 48.0, "a kick sends it only a short way (%.1f px)" % slid)


## Walks at 8 subpixels/frame and turns to face the capybara when it hurts it
## from behind (ROM $01:88EC, $01:A903).
func test_walker_speed_and_turn_on_hit() -> void:
	await _setup(_flat_map(40))
	var bug := _spawn_bug(_player.global_position + Vector2(80, 0), 1)
	await _frames(2)
	var x0 := bug.global_position.x
	await _frames(32)
	_check(is_equal_approx(bug.global_position.x - x0, 16.0), "walks 0.5 px per frame (%.2f px in 32)" % (bug.global_position.x - x0))

	await _setup(_flat_map(40))
	var was_hurt := [false]
	_player.hurt.connect(func() -> void: was_hurt[0] = true)
	bug = _spawn_bug(_player.global_position + Vector2(14, 0), 1)
	_input.direction = 1
	await _wait_for(func() -> bool: return was_hurt[0], 60)
	_input.direction = 0
	_check(was_hurt[0] and bug.direction == -1, "touched from behind, it hurts and turns around (dir %d)" % bug.direction)


## Landing on a stunned bug kicks it away; the capybara does not bounce.
func test_stunned_bug_is_kicked_not_stomped() -> void:
	await _setup(_flat_map(30))
	var bug := _spawn_bug(_player.global_position + Vector2(40, 0), 0)
	bug.stomp()
	await _frames(20)
	_player.global_position = bug.global_position + Vector2(-4, -48)
	var kicked := await _wait_for(func() -> bool: return bug.x_speed != 0.0, 60)
	_check(kicked and bug.x_speed == 46.0, "landing on a stunned bug kicks it away (x %.1f)" % bug.x_speed)
	_check(_player.y_speed >= 0.0, "the capybara gets no bounce from it (y %.1f)" % _player.y_speed)
	await _frames(2)
	_check(bug.stun_timer >= 253, "a kick restarts the stun timer (%d)" % bug.stun_timer)


## The stun timer starts at 255 and runs at half speed; it wakes at 3, so a
## stomped bug walks again after 502-503 frames, by frame parity (ROM $01:965C-96D7).
func test_stun_wake_timing() -> void:
	await _setup(_flat_map(30))
	var bug := _spawn_bug(_player.global_position + Vector2(80, 0), -1)
	await _frames(2)
	bug.stomp()
	var frames := 0
	while bug.mode == PillBug.Mode.STUNNED and frames < 700:
		await _frames(1)
		frames += 1
	_check(bug.mode == PillBug.Mode.WALK and frames >= 502 and frames <= 503, "a stunned bug wakes after 502-503 frames (got %d)" % frames)


## A bug that wakes up in the hands keeps the speed it was caught with: held
## on the ground it hurts the capybara (small or big); caught while falling
## fast, it drops away and the capybara bounces off it (ROM $01:AA66, $01:A897).
func test_bug_waking_in_hands() -> void:
	for big: bool in [false, true]:
		await _setup(_flat_map(30))
		if big:
			_player.set_power(Capybara.Power.BIG)
			await _frames(2)
		var was_hurt := [false]
		_player.hurt.connect(func() -> void: was_hurt[0] = true)
		var bug := _spawn_bug(_player.global_position + Vector2(10, 0), 0)
		bug.stomp()
		_input.run_held = true
		await _wait_for(func() -> bool: return _player.carried == bug, 30)
		bug.stun_timer = 6
		await _wait_for(func() -> bool: return was_hurt[0] or bug.mode == PillBug.Mode.STUNNED, 30)
		_input.run_held = false
		_check(was_hurt[0], "a bug waking up in the hands on the ground hurts the %s capybara" % ("big" if big else "small"))

	await _setup(_flat_map(30))
	var falling := _spawn_bug(_player.global_position + Vector2(0, -60), 0)
	falling.stomp()
	_player.global_position.y -= 60.0
	_player._frame_start_pos = _player.global_position
	_input.run_held = true
	_player.grab(falling)
	falling.y_speed = 48.0
	falling.stun_timer = 4
	var bounced := await _wait_for(func() -> bool: return _player.y_speed < -40.0, 12)
	_input.run_held = false
	_check(bounced and falling.mode == PillBug.Mode.STUNNED, "a bug caught while falling fast wakes up, drops and is stomped from the hands")


## Up-throw and drop keep the stun timer; a kick restarts it.
func test_release_keeps_or_restarts_timer() -> void:
	for kind: StringName in [&"up", &"kick"]:
		await _setup(_flat_map(30))
		var bug := _spawn_bug(_player.global_position + Vector2(10, 0), 0)
		bug.stomp()
		_input.run_held = true
		await _wait_for(func() -> bool: return _player.carried == bug, 30)
		await _frames(100)
		_input.up_held = kind == &"up"
		_input.run_held = false
		await _frames(3)
		_input.up_held = false
		if kind == &"up":
			_check(bug.stun_timer < 220, "thrown up, it keeps counting down (%d)" % bug.stun_timer)
		else:
			_check(bug.stun_timer >= 253, "kicked from the hands, the timer restarts (%d)" % bug.stun_timer)


## A bug that wakes up while the capybara is above it at the top of a jump
## counts as a stomp and gives a new bounce. Once bounced, even a rising
## capybara stomps (ROM $01:A8B0, $1697).
func test_walker_jump() -> void:
	await _setup(_flat_map(30))
	var bug := _spawn_bug(_player.global_position + Vector2(0, -40), 0)
	bug.gravity = 0
	bug.stomp()
	bug.stun_timer = 4
	bug.block_player_contact(2)
	_player.global_position.y = bug.global_position.y - 9.0
	_player.y_speed = 0.0
	var bounced := await _wait_for(func() -> bool: return _player.y_speed < -40.0, 12)
	_check(bounced and bug.mode == PillBug.Mode.STUNNED, "a bug waking under the capybara at the jump peak is stomped again")

	for chain: int in [0, 1]:
		await _setup(_flat_map(30))
		var was_hurt := [false]
		_player.hurt.connect(func() -> void: was_hurt[0] = true)
		bug = _spawn_bug(_player.global_position + Vector2(0, -60), 0)
		bug.gravity = 0
		_player.global_position.y = bug.global_position.y - 9.0
		_player.y_speed = -30.0
		_player._bounce_chain = chain
		await _wait_for(func() -> bool: return bug.mode != PillBug.Mode.WALK or was_hurt[0], 6)
		var stomped := bug.mode == PillBug.Mode.STUNNED
		_check(stomped == (chain == 1), "moving up onto a bug is a stomp only after a bounce (chain %d, stomped %s)" % [chain, stomped])


func test_coin_block() -> void:
	await _setup(_block_room("?"))
	var level := _level
	var block := Vector2i(4, 2)
	_input.jump_held = true
	await _press_jump()
	await _frames(40)
	_input.jump_held = false
	_check(_player.coins == 1, "hitting a surprise block from below gives one coin (got %d)" % _player.coins)
	await _frames(10)
	_check(level.tile_at(block) == AsciiLevel.USED, "the surprise block is used after the bump")
	_input.jump_held = true
	await _press_jump()
	await _frames(40)
	_input.jump_held = false
	_check(_player.coins == 1, "a used block gives nothing (got %d)" % _player.coins)


func test_coin_tiles_and_extra_life() -> void:
	await _setup(PackedStringArray(["#.....#", "#.....#", "#.S.oo#", "#######"]))
	_input.direction = 1
	await _frames(60)
	_input.direction = 0
	_check(_player.coins == 2, "walking through coin tiles collects them (got %d)" % _player.coins)
	_check(_level.tile_at(Vector2i(4, 2)) == Vector2i(-1, -1), "a collected coin tile disappears")
	var lives := _player.lives
	for i in 98:
		_player.add_coin()
	_check(_player.coins == 0 and _player.lives == lives + 1, "100 coins give an extra life (coins %d, lives %d)" % [_player.coins, _player.lives])


func test_guava_grows_and_freezes_world() -> void:
	await _setup(_block_room("P"))
	_input.jump_held = true
	await _press_jump()
	await _wait_for(func() -> bool: return _first_item() != null, 30)
	_input.jump_held = false
	var item := _first_item()
	_check(item != null and item.kind == PowerItem.Kind.GUAVA, "a power block gives a guava to a small capybara")
	if item == null:
		return
	var start_y := item.global_position.y
	await _frames(30)
	_check(item.is_emerging() and item.global_position.y < start_y, "the guava rises slowly out of the block")
	await _wait_for(func() -> bool: return not item.is_emerging(), 40)
	await _frames(10)
	_check(absf(item.x_speed) == 16.0, "the guava walks at 16 subpx/frame (got %.1f)" % item.x_speed)
	var bug := _spawn_bug(_player.global_position + Vector2(-40, 0), 1)
	_player.global_position = item.global_position
	await _wait_for(func() -> bool: return _player.is_transforming(), 5)
	_check(_player.is_transforming() and WorldClock.is_frozen(), "touching the guava starts the frozen grow animation")
	var bug_x := bug.global_position.x
	await _frames(20)
	_check(bug.global_position.x == bug_x, "enemies do not move while the capybara grows")
	_check(_player.power == Capybara.Power.SMALL, "still small during the grow animation")
	await _wait_for(func() -> bool: return not _player.is_transforming(), 40)
	_check(_player.power == Capybara.Power.BIG and _player.body_size() == Capybara.BIG_BODY_SIZE,
		"big after 47 frames, with a 24 px tall body")
	_check(not WorldClock.is_frozen(), "the world runs again after growing")


func test_power_block_gives_pepper_when_big() -> void:
	await _setup(_block_room("P"))
	_player.set_power(Capybara.Power.BIG)
	_player.global_position.y = _level.spawn_position.y
	await _frames(2)
	_input.jump_held = true
	await _press_jump()
	await _wait_for(func() -> bool: return _first_item() != null, 30)
	_input.jump_held = false
	var item := _first_item()
	_check(item != null and item.kind == PowerItem.Kind.PEPPER, "a power block gives a pepper to a big capybara")
	if item == null:
		return
	await _wait_for(func() -> bool: return not item.is_emerging(), 70)
	await _frames(5)
	_player.global_position = item.global_position
	await _wait_for(func() -> bool: return _player.is_transforming(), 5)
	_check(_player.power == Capybara.Power.PEPPER, "the pepper gives the pepper form right away")
	var frames := 0
	while _player.is_transforming() and frames < 60:
		await _frames(1)
		frames += 1
	_check(frames >= 30 and frames <= 32, "the pepper animation freezes the world for 32 frames (got %d)" % frames)


func test_hit_shrinks_big_capybara() -> void:
	await _setup(_flat_map(30))
	_player.set_power(Capybara.Power.PEPPER)
	var died := [false]
	var was_hurt := [false]
	_player.died.connect(func() -> void: died[0] = true)
	_player.hurt.connect(func() -> void: was_hurt[0] = true)
	_spawn_bug(_player.global_position + Vector2(40, 0), -1)
	await _wait_for(func() -> bool: return was_hurt[0], 180)
	_check(was_hurt[0] and not died[0], "a hit does not kill a capybara with a power")
	_check(_player.power == Capybara.Power.SMALL, "the pepper form goes straight back to small when hit")
	_check(_player.is_transforming(), "shrinking plays a frozen animation")
	await _wait_for(func() -> bool: return not _player.is_transforming(), 60)
	_check(_player.is_invulnerable(), "invulnerable after shrinking")
	await _frames(120)
	_check(not died[0], "no damage during the 127 invulnerable frames")


func test_spinner_block_spins() -> void:
	await _setup(_block_room("T"))
	var block := Vector2i(4, 2)
	_input.jump_held = true
	await _press_jump()
	await _frames(20)
	_input.jump_held = false
	_check(_level.tile_at(block) != AsciiLevel.SPINNER, "a spinner block hit from below starts spinning")
	await _frames(200)
	_check(_level.tile_at(block) == AsciiLevel.SPINNING, "it lets things through while it spins")
	await _frames(60)
	_check(_level.tile_at(block) == AsciiLevel.SPINNER, "it is solid again after 255 frames")


func test_spin_jump_breaks_spinners_when_big() -> void:
	var room := PackedStringArray([
		"#......#",
		"#...S..#",
		"#......#",
		"#...T..#",
		"#...T..#",
		"#......#",
		"#......#",
		"########",
	])
	await _setup(room, false)
	_player.is_spinning = true
	await _wait_for(func() -> bool: return _player.is_on_floor(), 60)
	_check(_level.tile_at(Vector2i(4, 3)) == AsciiLevel.SPINNER and absf(_player.global_position.y - 3 * TILE) < 1.0,
		"a small capybara's spin jump lands on spinner blocks")

	await _setup(room, false)
	_player.set_power(Capybara.Power.BIG)
	_player.is_spinning = true
	await _wait_for(func() -> bool: return _player.is_on_floor() and _player.y_speed == 0.0, 120)
	_check(_level.tile_at(Vector2i(4, 3)) == Vector2i(-1, -1) and _level.tile_at(Vector2i(4, 4)) == Vector2i(-1, -1),
		"a big capybara's spin jump breaks the spinner blocks")


func test_bumped_block_knocks_enemy() -> void:
	await _setup(_block_room("U"))
	var bug := _spawn_bug(Vector2(4.5 * TILE, 2 * TILE), 0)
	await _frames(5)
	_level.set_cell(Vector2i(4, 2), AsciiLevel.SOURCE_ID, AsciiLevel.SPINNER)
	_input.jump_held = true
	await _press_jump()
	await _wait_for(func() -> bool: return bug.mode != PillBug.Mode.WALK, 40)
	_input.jump_held = false
	_check(bug.mode == PillBug.Mode.STUNNED, "hitting the block under a pill bug curls it up")


func test_pepper_embers() -> void:
	await _setup(_flat_map(40))
	_player.set_power(Capybara.Power.PEPPER)
	var bug := _spawn_bug(_player.global_position + Vector2(80, 0), 0)
	for i in 3:
		_input.run_pressed = true
		await _frames(1)
		_input.run_pressed = false
		await _frames(1)
	var embers := get_tree().get_nodes_in_group(&"embers")
	_check(embers.size() == 2, "at most two embers at a time (got %d)" % embers.size())
	if embers.is_empty():
		return
	var ember := embers[0] as Ember
	var x0 := ember.global_position.x
	await _frames(1)
	_check(absf(ember.global_position.x - x0 - 3.0) < 0.01, "an ember moves 3 px per frame (got %.2f)" % (ember.global_position.x - x0))
	var bug_id := bug.get_instance_id()
	var hit := await _wait_for(func() -> bool: return not is_instance_id_valid(bug_id), 60)
	_check(hit, "an ember defeats the pill bug")
	var coin := _first_item()
	_check(coin != null and coin.kind == PowerItem.Kind.COIN, "the defeated pill bug turns into a coin")


func test_skid_keeps_p_meter() -> void:
	await _setup(_flat_map(240))
	_input.direction = 1
	_input.run_held = true
	await _frames(200)
	_input.direction = -1
	await _frames(2)
	_check(_player.is_p_speed(), "the P-meter stays full while skidding fast with run held (ROM $00:D723)")
	_input.direction = 0
	_input.run_held = false


func test_p_meter_in_the_air() -> void:
	await _setup(_flat_map(240))
	_input.direction = 1
	_input.run_held = true
	await _frames(200)
	_input.jump_held = true
	await _press_jump()
	await _frames(10)
	_check(not _player.is_on_floor() and _player.is_p_speed(), "a jump from P-speed keeps the meter full in the air")

	await _setup(_flat_map(240))
	_input.direction = 1
	_input.run_held = true
	await _frames(60)  # Run speed, meter filling but not full.
	var before := _player.p_meter
	await _press_jump()
	await _frames(5)
	_check(not _player.is_on_floor() and _player.p_meter < before,
		"a jump without a full meter drains it in the air (%d -> %d)" % [before, _player.p_meter])
	_input.jump_held = false
	_input.direction = 0
	_input.run_held = false


func test_item_always_moves_right() -> void:
	await _setup(_block_room("P"))
	_player.global_position.x += 5.0  # Right of the block's center.
	_input.jump_held = true
	await _press_jump()
	await _wait_for(func() -> bool: return _first_item() != null, 30)
	_input.jump_held = false
	var item := _first_item()
	if item == null:
		_check(false, "the block gave an item")
		return
	await _wait_for(func() -> bool: return not item.is_emerging(), 80)
	await _frames(5)
	_check(item.x_speed > 0.0, "an item from a block always moves right (got %.1f)" % item.x_speed)


func test_ember_spawns_ahead_at_p_speed() -> void:
	await _setup(_flat_map(240))
	_player.set_power(Capybara.Power.PEPPER)
	_input.direction = 1
	_input.run_held = true
	await _frames(200)
	_input.run_pressed = true
	await _frames(1)
	var embers := _player._my_embers()
	_check(embers.size() == 1, "run press spits an ember at P-speed")
	if embers.size() == 1:
		var ember := embers[0]
		var gap := ember.global_position.x - _player.global_position.x
		_check(is_equal_approx(gap, 7.0), "the ember starts 4 px ahead and moves 3 px in its first frame (gap %.2f)" % gap)
		var lead := ember.get_contact_rect().end.x - _player.get_contact_rect().end.x
		_check(is_equal_approx(lead, 7.0), "the ember's enemy box reaches 7 px past the capybara's, like the ROM (got %.2f)" % lead)
	_input.direction = 0
	_input.run_held = false


func test_spin_jump_embers_alternate() -> void:
	await _setup(_flat_map(40))
	_player.set_power(Capybara.Power.PEPPER)
	_player.global_position.x += 200.0  # Away from the left wall.
	_player.facing = 1
	_input.spin_held = true
	_input.spin_pressed = true
	var shots: Array[Vector2i] = []  # (frame, direction)
	var seen := {}
	for frame in range(1, 30):
		await _frames(1)
		for ember in _player._my_embers():
			if not seen.has(ember.get_instance_id()):
				seen[ember.get_instance_id()] = true
				shots.append(Vector2i(frame, ember.direction))
	_input.spin_held = false
	_check(shots.size() == 2 and shots[0] == Vector2i(4, 1) and shots[1] == Vector2i(20, -1),
		"a spin jump spits embers on its own: forward on frame 4, backward on frame 20 (got %s)" % [shots])
	await _frames(60)


func test_ember_clears_enemy_ahead_at_p_speed() -> void:
	var hurt_runs: Array[int] = []
	for distance in range(40, 80, 1):
		await _setup(_flat_map(240))
		_player.set_power(Capybara.Power.PEPPER)
		_input.direction = 1
		_input.run_held = true
		await _frames(150)
		var bug := _spawn_bug(_player.global_position + Vector2(distance, 0), -1)
		bug.slot = distance % 4  # Mix the contact frame phases like real play.
		var bug_id := bug.get_instance_id()
		_input.run_pressed = true
		await _frames(1)
		await _wait_for(func() -> bool: return not is_instance_id_valid(bug_id), 30)
		if _player.power != Capybara.Power.PEPPER:
			hurt_runs.append(distance)
	_input.direction = 0
	_input.run_held = false
	# Like the original, embers check enemies only every 4th frame and the
	# capybara contact runs every other frame, so the result depends on the
	# frame phase; with the ROM boxes most runs clear the enemy.
	_check(hurt_runs.size() <= 10, "an ember spat at P-speed usually clears a pill bug running at it (hurt in %d of 40 runs: %s)" % [hurt_runs.size(), hurt_runs])


func test_second_run_button_shoots_while_running() -> void:
	Input.action_press(&"run")
	await get_tree().physics_frame
	Input.action_press(&"run_alt")
	var input := PlayerInput.from_actions()
	Input.action_release(&"run")
	Input.action_release(&"run_alt")
	_check(input.run_held and input.run_pressed, "pressing the second run button while holding the first counts as a new press")


func test_localization() -> void:
	var previous := TranslationServer.get_locale()
	TranslationServer.set_locale("pt_BR")
	_check(tr(&"STATE_RUN") == "correndo", "Portuguese translation loads (got '%s')" % tr(&"STATE_RUN"))
	_check(tr(&"POWER_PEPPER") == "pimenta", "Portuguese power names load (got '%s')" % tr(&"POWER_PEPPER"))
	TranslationServer.set_locale("en")
	_check(tr(&"STATE_RUN") == "running", "English translation loads (got '%s')" % tr(&"STATE_RUN"))
	_check(tr(&"POWER_BIG") == "big", "English power names load (got '%s')" % tr(&"POWER_BIG"))
	TranslationServer.set_locale(previous)


## The feet touch the ground only 3 px either side of the center, and a block
## less than 6 px above the feet after the move is stepped onto (ROM $00:E830,
## $00:EE11). Running with jump held (gravity 3) crosses a one-tile hole at any
## step phase, running alone (gravity 6) only on some, walking never.
func test_runs_over_one_tile_gap() -> void:
	var run_jump_max := 0.0
	var walk_jump_min := 99.0
	var run_falls := 0
	for hole in range(6, 16):
		run_jump_max = maxf(run_jump_max, await _gap_sink(hole, true, true))
		walk_jump_min = minf(walk_jump_min, await _gap_sink(hole, false, true))
		if await _gap_sink(hole, true, false) > 8.0:
			run_falls += 1
	_check(run_jump_max < 6.0, "running with jump held crosses every time (sank up to %.1f px)" % run_jump_max)
	_check(walk_jump_min > 8.0, "walking with jump held always falls in (sank at least %.1f px)" % walk_jump_min)
	_check(run_falls > 0 and run_falls < 10, "running alone falls in on some steps only (%d of 10)" % run_falls)
	var sprint := await _gap_sink(60, true, false)
	_check(sprint < 6.0, "at P-speed it crosses even without jump held (sank %.1f px)" % sprint)


## Runs right over a one-tile hole at column hole; returns how far it sank.
func _gap_sink(hole: int, run: bool, jump: bool) -> float:
	var ground := "#".repeat(hole) + "." + "#".repeat(70 - hole)
	await _setup(PackedStringArray([
		"#" + ".".repeat(69) + "#",
		"#" + ".".repeat(69) + "#",
		"#S" + ".".repeat(68) + "#",
		ground,
		ground,
		"#".repeat(71),
	]))
	_input.direction = 1
	_input.run_held = run
	_input.jump_held = jump
	var start_y := _player.global_position.y
	var lowest := start_y
	for i in 1200:
		await _frames(1)
		lowest = maxf(lowest, _player.global_position.y)
		if _player.global_position.x > (hole + 3) * TILE:
			break
	return lowest - start_y



# --- Helpers ----------------------------------------------------------------

func _setup(rows: PackedStringArray, settle := true) -> void:
	PillBug._next_slot = 0  # Same contact frame phase whatever ran before.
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
		bug.x_speed = bug.walk_speed * walk_dir  # As if it was already walking.
	return bug


## Steps frames until condition() is true or max_frames pass.
func _wait_for(condition: Callable, max_frames: int) -> bool:
	for i in max_frames:
		await _frames(1)
		if condition.call():
			return true
	return false


## Small room with one block four tiles above the capybara's head row.
func _block_room(block: String) -> PackedStringArray:
	return PackedStringArray([
		"#........#",
		"#........#",
		"#..." + block + "....#",
		"#........#",
		"#........#",
		"#........#",
		"#...S....#",
		"##########",
	])


func _first_item() -> PowerItem:
	for node in get_tree().get_nodes_in_group(&"items"):
		if not node.is_queued_for_deletion():
			return node as PowerItem
	return null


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
		_input.run_pressed = false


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
