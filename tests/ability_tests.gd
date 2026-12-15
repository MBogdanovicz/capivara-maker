extends RefCounted
## Headless tests for a drawn character's abilities (PlayerPhysics can_*
## toggles and ExtraMoves). Run from physics_tests.gd, whose helpers they use.

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_no_spin_jumps_normally()
	await test_no_run_walks()
	await test_no_duck()
	await test_no_carry_kicks()
	await test_no_climb()
	await test_float()
	await test_air_jumps()
	await test_charged_jump()
	test_clean_and_window()


## Sets up a flat room with the capybara's physics changed by `values`.
func _start(values: Dictionary, rows := PackedStringArray()) -> Capybara:
	await t._setup(rows if not rows.is_empty() else t._flat_map(30))
	t._player.physics = CharacterArt.apply_physics(t._player.physics, values)
	return t._player


func test_no_spin_jumps_normally() -> void:
	var c := await _start({&"can_spin": false})
	t._input.spin_pressed = true
	t._input.spin_held = true
	await t._frames(1)
	var expected := -c.physics.jump_speeds[0] + c.physics.gravity_held
	t._check(not c.is_spinning and c.y_speed == expected, "without spinning the spin button jumps normally (%.0f)" % c.y_speed)
	t._input.spin_held = false
	await t._wait_for(func() -> bool: return c.is_on_floor(), 120)


func test_no_run_walks() -> void:
	var c := await _start({&"can_run": false})
	t._input.run_held = true
	t._input.direction = 1
	await t._frames(90)
	t._check(PlayerPhysics.whole_speed(absi(c.x_raw)) <= c.physics.walk_cap and c.p_meter == 0,
		"without running it keeps walking speed and no P-meter (%d, %d)" % [PlayerPhysics.whole_speed(c.x_raw), c.p_meter])
	t._input.run_held = false
	t._input.direction = 0


func test_no_duck() -> void:
	var c := await _start({&"can_duck": false})
	t._input.down_held = true
	await t._frames(3)
	t._check(not c.is_ducking, "without ducking down does nothing")
	t._input.down_held = false


func test_no_carry_kicks() -> void:
	var c := await _start({&"can_carry": false})
	var bug := t._spawn_bug(c.global_position + Vector2(10, 0), 0)
	bug.stomp()
	t._input.run_held = true
	await t._wait_for(func() -> bool: return bug.x_speed != 0.0, 30)
	t._check(c.carried == null and bug.x_speed != 0.0, "without carrying a stunned enemy is kicked")
	t._input.run_held = false
	bug.queue_free()


func test_no_climb() -> void:
	var rows := PackedStringArray(["#..........#", "#....w.....#", "#....w.....#", "#....w.....#", "#S...w.....#", "############"])
	var c := await _start({&"can_climb": false}, rows)
	c.global_position = Vector2(88, 80)
	await t._frames(3)
	t._input.up_held = true
	await t._frames(5)
	t._check(not c.climb.active, "without climbing up on a vine does nothing")
	t._input.up_held = false


func test_float() -> void:
	var c := await _start({&"float_frames": 30})
	t._input.jump_held = true
	await t._press_jump()
	await t._wait_for(func() -> bool: return c.y_speed >= 0.0, 60)
	var y := c.global_position.y
	await t._frames(20)
	t._check(c.y_speed == 0.0 and is_equal_approx(c.global_position.y, y), "holding jump at the top floats (%.1f)" % (c.global_position.y - y))
	await t._frames(12)
	t._check(c.y_speed > 0.0, "until the float runs out")
	t._input.jump_held = false
	await t._wait_for(func() -> bool: return c.is_on_floor(), 120)
	t._input.jump_held = true
	await t._press_jump()
	await t._wait_for(func() -> bool: return c.y_speed >= 0.0, 60)
	await t._frames(3)
	t._input.jump_held = false
	await t._frames(2)
	t._input.jump_held = true
	await t._frames(2)
	t._check(c.y_speed > 0.0, "letting go ends the float for that jump")
	t._input.jump_held = false
	await t._wait_for(func() -> bool: return c.is_on_floor(), 120)


func test_air_jumps() -> void:
	var c := await _start({&"air_jumps": 1})
	await t._press_jump()
	await t._frames(10)
	var before := c.y_speed
	await t._press_jump()
	t._check(c.y_speed < before - 30.0 and c.y_speed < 0.0, "a press in the air jumps again (%.0f)" % c.y_speed)
	await t._frames(5)
	before = c.y_speed
	await t._press_jump()
	t._check(c.y_speed > before, "only once (air jumps: 1)")
	await t._wait_for(func() -> bool: return c.is_on_floor(), 180)
	await t._frames(2)
	await t._press_jump()
	await t._frames(10)
	before = c.y_speed
	await t._press_jump()
	t._check(c.y_speed < before - 30.0, "landing gives it back")
	await t._wait_for(func() -> bool: return c.is_on_floor(), 180)


func test_charged_jump() -> void:
	var c := await _start({&"charge_frames": 20, &"charge_jump_speed": 128})
	t._input.down_held = true
	await t._frames(10)
	t._check(not c.moves.is_charged(c.physics), "a short duck does not charge")
	await t._frames(12)
	t._check(c.moves.is_charged(c.physics), "ducking long enough charges")
	t._input.jump_held = true
	await t._press_jump()
	t._check(c.y_speed == -128.0 + c.physics.gravity_held, "the charged jump starts at its speed (%.0f)" % c.y_speed)
	t._input.jump_held = false
	t._input.down_held = false
	await t._wait_for(func() -> bool: return c.is_on_floor(), 180)
	await t._frames(2)
	await t._press_jump()
	t._check(c.y_speed == -c.physics.jump_speeds[0] + c.physics.gravity_released, "the next jump is normal (%.0f)" % c.y_speed)
	await t._wait_for(func() -> bool: return c.is_on_floor(), 180)


func test_clean_and_window() -> void:
	var clean := CharacterArt.clean_physics({"can_spin": false, "can_run": 3, "air_jumps": 9})
	t._check(clean == {&"can_spin": false, &"air_jumps": 3}, "abilities are yes/no, moves in range (%s)" % clean)
	var window := CharacterPhysicsWindow.new()
	var stored := [{}]
	window.on_apply = func(values: Dictionary) -> void: stored[0] = values
	t.add_child(window)
	window.open({&"walk_cap": 24})
	(window._fields[&"can_carry"] as CheckBox).button_pressed = false
	t._check(stored[0] == {&"walk_cap": 24, &"can_carry": false}, "the window stores abilities turned off (%s)" % stored[0])
	window._use_preset(CharacterPhysicsWindow.MOVE_ID + CharacterArt.MOVE_PRESETS.keys().find(&"double_jump"))
	t._check(stored[0] == {&"walk_cap": 24, &"can_carry": false, &"air_jumps": 1}, "a ready-made move is added to the rest (%s)" % stored[0])
	window.queue_free()
