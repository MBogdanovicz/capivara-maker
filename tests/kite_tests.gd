extends RefCounted
## Headless tests for the kite form (the flying power) and its item.
## Run from physics_tests.gd, whose helpers they use.

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_terminal_fall_speed()
	await test_kite_block_and_item_motion()
	await test_collect_kite()
	await test_slow_fall()
	await test_consistent_float_delay()
	await test_takeoff_and_flight()
	await test_dive_and_climb()
	await test_kite_spin_hits_enemy_behind()
	await test_flight_turn_around_option()
	await test_double_twirl_keeps_way()
	await test_spin_keeps_camera_facing()
	await test_dive_landing_quake()
	await test_hit_in_flight_keeps_kite()
	await test_dive_quake_hop_hits_block_above()
	await test_hop_in_gap_hits_block_by_wall()


## A tall, wide room: the capybara starts at the bottom left.
func _sky_map(width: int, height: int) -> PackedStringArray:
	var air := "#" + ".".repeat(width - 2) + "#"
	var rows := PackedStringArray()
	for i in height - 2:
		rows.append(air)
	rows.append("#S" + ".".repeat(width - 3) + "#")
	rows.append("#".repeat(width))
	return rows


func _kite_capybara(width := 30, height := 8) -> Capybara:
	await t._setup(_sky_map(width, height))
	t._player.set_power(Capybara.Power.KITE)
	return t._player


## The original caps a fall at 64 before adding gravity (ROM $00:D930).
func test_terminal_fall_speed() -> void:
	await t._setup(_sky_map(10, 40))
	var p := t._player
	p.global_position.y -= 400.0
	await t._frames(30)
	t._check(p.y_speed == 70.0, "falling without jump held reaches 70 (64 + 6), got %.0f" % p.y_speed)
	t._input.jump_held = true
	await t._frames(2)
	t._check(p.y_speed == 67.0, "holding jump it settles at 67 (64 + 3), got %.0f" % p.y_speed)
	t._input.jump_held = false


func test_kite_block_and_item_motion() -> void:
	var room := t._block_room("K")
	await t._setup(room)
	t._input.jump_held = true
	await t._press_jump()
	await t._wait_for(func() -> bool: return t._first_item() != null, 60)
	var item := t._first_item()
	t._check(item != null and item.kind == PowerItem.Kind.GUAVA, "a kite block gives a guava to a small capybara")
	await t._setup(room)
	t._player.set_power(Capybara.Power.BIG)
	t._input.jump_held = true
	await t._press_jump()
	await t._wait_for(func() -> bool: return t._first_item() != null, 60)
	item = t._first_item()
	t._input.jump_held = false
	t._check(item != null and item.kind == PowerItem.Kind.KITE and item.y_speed < -40.0,
			"a big capybara gets a kite, which shoots up (y speed %.0f)" % (item.y_speed if item else 0.0))
	if item == null:
		return
	var start_y := item.global_position.y
	var item_id := item.get_instance_id()
	await t._wait_for(func() -> bool: return (instance_from_id(item_id) as PowerItem).x_speed != 0.0, 60)
	t._check(item.global_position.y < start_y - 60.0, "it rises about 70 px before floating (rose %.0f)" % (start_y - item.global_position.y))
	var xs: Array[float] = [item.x_speed]
	var ys: Array[float] = [item.y_speed]
	for i in 40:
		await t._frames(1)
		xs.append(item.x_speed)
		ys.append(item.y_speed)
	t._check(xs[0] == 2.0 and xs[15] == 32.0 and xs[16] == 30.0, "the kite swings: +2 per frame up to 32, then back (%s)" % [xs.slice(0, 18)])
	t._check(ys.slice(0, 16).count(16.0) == 16 and ys.slice(16, 32).count(-4.0) == 16 and ys[32] == 14.0,
			"it falls 16 swinging right, rises 4 swinging back to the middle, falls 14 past it (%s)" % [ys.slice(0, 34)])


func test_collect_kite() -> void:
	await t._setup(t._flat_map(20))
	var p := t._player
	p.collect_item(PowerItem.Kind.KITE)
	t._check(p.power == Capybara.Power.KITE and p.is_transforming() and WorldClock.is_frozen(),
			"a small capybara takes the kite directly, and the world waits")
	await t._frames(Capybara.KITE_FRAMES)
	t._check(not p.is_transforming() and p.body_size() == Capybara.BIG_BODY_SIZE, "after 24 frames it plays on, big")


## Holding jump while falling caps the fall at 16 (ROM $00:D91B).
func test_slow_fall() -> void:
	var p := await _kite_capybara(10, 30)
	p.global_position.y -= 300.0
	t._input.jump_held = true
	var max_fall := 0.0
	for i in 40:
		await t._frames(1)
		max_fall = maxf(max_fall, p.y_speed)
	t._check(max_fall <= 19.0 and p.y_speed == 16.0, "holding jump the kite falls at 16 (max %.0f)" % max_fall)
	t._input.jump_held = false


## With the consistent-float option, the fast fall starts the same number of
## frames after releasing jump whatever the frame (6 here).
func test_consistent_float_delay() -> void:
	var delays: Array[int] = []
	for extra in [0, 3, 7, 11]:
		var p := await _kite_capybara(10, 40)
		p.global_position.y -= 500.0
		t._input.jump_held = true
		await t._frames(30 + extra)
		t._input.jump_held = false
		var delay := 0
		for i in 30:
			await t._frames(1)
			if p.y_speed > 16.0:
				break
			delay += 1
		delays.append(delay)
	t._check(delays == [6, 6, 6, 6], "the fast fall always starts 6 frames after releasing jump (%s)" % [delays])


## A P-speed run jump holding jump climbs at a steady 56, then the flight
## starts as the capybara begins to fall with run held (ROM $00:D7E4).
func _take_off(p: Capybara) -> void:
	t._input.direction = 1
	t._input.run_held = true
	await t._wait_for(func() -> bool: return p.is_p_speed(), 200)
	t._input.jump_held = true
	await t._press_jump()


func test_takeoff_and_flight() -> void:
	var p := await _kite_capybara(150, 40)
	await _take_off(p)
	var steady := 0
	for i in 60:
		await t._frames(1)
		if p.y_speed == -56.0:
			steady += 1
	t._check(steady >= 30, "the take-off climbs at a steady 56 (%d frames)" % steady)
	var flying := await t._wait_for(func() -> bool: return p.kite.is_flying(), 120)
	t._check(flying and p.state == Capybara.State.FLY, "the flight starts when the climb ends")
	t._input.direction = 0
	await t._frames(30)
	t._check(p.kite.phase == 3 and p.y_speed <= 51.0, "without a direction it glides in phase 3 (phase %d, y %.0f)" % [p.kite.phase, p.y_speed])
	t._input.run_held = false
	var ended := await t._wait_for(func() -> bool: return not p.kite.is_flying(), 60)
	t._check(ended, "releasing run ends the flight")
	t._input.jump_held = false
	await t._wait_for(func() -> bool: return p.is_on_floor(), 300)


## Pushing forward dives (phase 6, fast fall); pulling back after a dive climbs.
func test_dive_and_climb() -> void:
	var p := await _kite_capybara(300, 60)
	await _take_off(p)
	await t._wait_for(func() -> bool: return p.kite.is_flying(), 200)
	t._input.direction = 1
	await t._frames(60)
	t._check(p.kite.phase == 6 and p.y_speed >= 64.0, "holding forward dives (phase %d, y %.0f)" % [p.kite.phase, p.y_speed])
	t._check(PlayerPhysics.whole_speed(p.x_raw) >= 47, "flying forward keeps about 48 sideways (%d)" % PlayerPhysics.whole_speed(p.x_raw))
	t._input.direction = -1
	var climbed := await t._wait_for(func() -> bool: return p.y_speed < -20.0, 60)
	t._check(climbed and p.facing == 1, "pulling back after the dive climbs, still facing forward (y %.0f)" % p.y_speed)
	t._input.direction = 0
	t._input.run_held = false
	t._input.jump_held = false
	await t._wait_for(func() -> bool: return p.is_on_floor(), 400)


func test_kite_spin_hits_enemy_behind() -> void:
	var p := await _kite_capybara(30, 8)
	p.global_position.x += 64.0
	var bug := t._spawn_bug(p.global_position + Vector2(-18, 0), 0)
	p.facing = 1
	t._input.run_held = true
	t._input.run_pressed = true
	await t._frames(1)
	t._check(p.kite.is_spinning(), "a run press starts a kite spin")
	var hit := await t._wait_for(func() -> bool: return bug.mode == PillBug.Mode.STUNNED, 18)
	t._check(hit and bug.y_speed < 0.0 and bug.upside_down, "the kite knocks over an enemy behind the capybara")
	t._input.run_held = false
	await t._frames(20)


func test_flight_turn_around_option() -> void:
	for reverses in [true, false]:
		var results: Array[bool] = []
		for extra in [0, 1, 2, 3, 4, 5, 6, 7]:
			var p := await _kite_capybara(200, 40)
			p.physics = p.physics.duplicate()
			p.physics.kite_turn_always_reverses = reverses
			await _take_off(p)
			await t._wait_for(func() -> bool: return p.kite.is_flying(), 200)
			t._input.direction = 0
			await t._frames(extra)
			var before := p.facing
			t._input.run_pressed = true
			await t._frames(KiteCape.SPIN_FRAMES + 1)
			results.append(p.facing == -before)
			t._input.run_held = false
			t._input.jump_held = false
			await t._wait_for(func() -> bool: return p.is_on_floor(), 300)
		if reverses:
			t._check(not results.has(false), "with the option, a kite spin in flight always turns around (%s)" % [results])
		else:
			t._check(results.has(false) and results.has(true), "without it, the turn depends on the frame (%s)" % [results])


## Landing from a dive shakes the ground: enemies standing on it are knocked over.
func test_dive_landing_quake() -> void:
	var p := await _kite_capybara(300, 40)
	var bug := t._spawn_bug(Vector2(260 * AsciiLevel.TILE_SIZE, p.global_position.y), 0)
	var shakes: Array[int] = []
	p.ground_pounded.connect(func(frames: int) -> void: shakes.append(frames))
	await _take_off(p)
	await t._wait_for(func() -> bool: return p.kite.is_flying(), 200)
	t._input.direction = 1
	await t._wait_for(func() -> bool: return p.is_on_floor(), 400)
	t._check(shakes == [KiteCape.QUAKE_FRAMES] and bug.mode == PillBug.Mode.STUNNED,
			"landing from a dive shakes the ground and knocks over a walker (%s, mode %d)" % [shakes, bug.mode])
	t._check(not p.kite.is_flying(), "landing ends the flight")
	t._input.direction = 0
	t._input.run_held = false
	t._input.jump_held = false


func test_hit_in_flight_keeps_kite() -> void:
	var p := await _kite_capybara(200, 40)
	await _take_off(p)
	await t._wait_for(func() -> bool: return p.kite.is_flying(), 200)
	p._get_hurt()
	t._check(p.power == Capybara.Power.KITE and p.is_spinning and not p.kite.is_flying() and p.is_invulnerable(),
			"a hit in flight breaks the flight into a spin and keeps the kite")
	t._input.direction = 0
	t._input.run_held = false
	t._input.jump_held = false
	await t._wait_for(func() -> bool: return p.is_on_floor(), 300)


## Each press is one twirl: two quick twirls in flight keep the way.
func test_double_twirl_keeps_way() -> void:
	var p := await _kite_capybara(200, 40)
	await _take_off(p)
	await t._wait_for(func() -> bool: return p.kite.is_flying(), 200)
	t._input.direction = 0
	var results: Array[bool] = []
	for gap in [3, 6, 9, 13]:
		var before := p.facing
		t._input.run_pressed = true
		await t._frames(gap)
		t._input.run_pressed = true
		await t._frames(KiteCape.SPIN_FRAMES + 1)
		results.append(p.facing == before)
	t._check(not results.has(false), "two quick twirls in flight end facing the same way (%s)" % [results])
	t._input.run_held = false
	t._input.jump_held = false
	await t._wait_for(func() -> bool: return p.is_on_floor(), 300)


## The camera reads view_facing, which ignores the flips of a spin.
func test_spin_keeps_camera_facing() -> void:
	await t._setup(t._flat_map(20))
	var p := t._player
	t._input.spin_held = true
	t._input.spin_pressed = true
	var views: Array[int] = []
	for i in 20:
		await t._frames(1)
		views.append(p.view_facing)
	t._check(views.count(views[0]) == views.size(), "spinning does not flip the camera's facing (%s)" % [views])
	t._input.spin_held = false
	await t._wait_for(func() -> bool: return p.is_on_floor(), 120)



## A walker knocked up by the dive quake hits a block two tiles above it when
## the block is over its center; under only its edge it rises past the corner
## (the original's single top point, ROM $01:92C9).
func test_dive_quake_hop_hits_block_above() -> void:
	for case: Array in [[260.5, true], [261.2, false]]:
		var rows := _sky_map(300, 40)
		rows[36] = rows[36].substr(0, 260) + "?" + rows[36].substr(261)
		await t._setup(rows)
		var p := t._player
		p.set_power(Capybara.Power.KITE)
		var bug := t._spawn_bug(Vector2(case[0] * AsciiLevel.TILE_SIZE, p.global_position.y), 0)
		await _take_off(p)
		await t._wait_for(func() -> bool: return p.kite.is_flying(), 200)
		t._input.direction = 1
		await t._wait_for(func() -> bool: return p.is_on_floor(), 400)
		var top := bug.global_position.y
		for i in 30:
			await t._frames(1)
			top = minf(top, bug.global_position.y)
		var hit := t._level.tile_at(Vector2i(260, 36)) == AsciiLevel.USED
		if case[1]:
			t._check(hit, "a bug hopping from the dive quake hits the block over its center")
		else:
			t._check(not hit and top < 36 * AsciiLevel.TILE_SIZE,
					"a block over only its edge is not hit and it rises past the corner (top %.1f)" % top)
		t._input.direction = 0
		t._input.run_held = false
		t._input.jump_held = false



## A bug standing in a 1-tile gap under a spinner, knocked up toward a wall
## it reaches in the same frame as the block: the original's side point is
## not in the wall yet, so the block is hit (ROM $01:95A1, clipping set 0).
func test_hop_in_gap_hits_block_by_wall() -> void:
	var rows := PackedStringArray()
	for i in 6:
		rows.append("#" + ".".repeat(18) + "#")
	rows.append("#S........BTB......#")
	rows.append("#.........B.B......#")
	rows.append("#.........B.B......#")
	rows.append("#".repeat(20))
	await t._setup(rows)
	var bug := t._spawn_bug(Vector2(11.5 * AsciiLevel.TILE_SIZE, 9 * AsciiLevel.TILE_SIZE), 0)
	await t._frames(3)
	bug.bump_from_below(bug.global_position.x + 30.0, KiteCape.HIT_HOP_SPEED)
	await t._frames(8)
	t._check(t._level.tile_at(Vector2i(11, 6)) != AsciiLevel.SPINNER,
			"hopping left in a 1-tile gap, it hits the spinner above")

