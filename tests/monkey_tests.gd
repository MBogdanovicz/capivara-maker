extends RefCounted
## Headless tests for the reference level's batch 4: the macaco (pitching and
## charging enemy, reference sprite $98) and its thrown nuts. Run from
## physics_tests.gd, whose helpers they use.

const TILE := AsciiLevel.TILE_SIZE
const GROUND := 80.0

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_pitcher_throws_in_bursts()
	await test_pitcher_jumps_when_capybara_is_high()
	await test_three_stomps_kill()
	await test_side_touch_hurts()
	await test_five_embers_kill()
	await test_charger_jumps_at_walls_and_breaks_spinners()
	await test_kite_spin_knocks_nut_away()
	await test_walker_turns_but_monkey_does_not()


func _monkey(x: float, dir: int) -> Macaco:
	var monkey := Macaco.new()
	t._level.add_child(monkey)
	monkey.global_position = Vector2(x, GROUND)
	monkey.direction = dir
	return monkey


func _nuts() -> Array[ThrownNut]:
	var list: Array[ThrownNut] = []
	for node in t.get_tree().get_nodes_in_group(&"sparks"):
		if node is ThrownNut and not node.is_queued_for_deletion():
			list.append(node)
	return list


## ROM $02:C3CB-C4B4: pattern 0 reloads the burst timer with $7F, which runs
## at 7/8 speed; nuts leave at $66 and $46 (2 per burst), 16 px ahead of its
## left edge at its tile top when facing right, at 24 per frame.
func test_pitcher_throws_in_bursts() -> void:
	await t._setup(t._flat_map(40))
	t._player._invulnerable = 9999
	var monkey := _monkey(200.0, 1)
	monkey.setup_pitcher(0)
	t._player.global_position.x = 360.0
	await t._wait_for(func() -> bool: return monkey.thrown > 0, 120)
	var nuts := _nuts()
	t._check(nuts.size() == 1 and nuts[0].x_speed == 24.0, "the first nut flies right at 24 (got %d nuts)" % nuts.size())
	if nuts.size() == 1:
		var at := nuts[0].position - Vector2(nuts[0].x_speed / 16.0, 0)
		t._check(at.is_equal_approx(Vector2(208, GROUND - 16.0)), "it starts 16 px past its left edge, tile top (%s)" % at)
	await t._frames(60)
	t._check(monkey.thrown == 2, "pattern 0 throws 2 nuts a burst (got %d)" % monkey.thrown)


## ROM $02:C3D0-C3E4: the capybara's feet more than 32 px above its feet make
## it jump at -56; it hangs still for 16 frames.
func test_pitcher_jumps_when_capybara_is_high() -> void:
	await t._setup(t._flat_map(40))
	var monkey := _monkey(200.0, -1)
	await t._frames(2)
	var p := t._player
	p._invulnerable = 9999
	p.global_position = Vector2(150, GROUND - 40.0)
	p.y_speed = 0.0
	await t._wait_for(func() -> bool: return monkey._pitch_jumping, 3)
	t._check(monkey._pitch_jumping and monkey.y_speed == -56.0, "it jumps at -56 (y speed %.0f)" % monkey.y_speed)
	var hung := 0
	for i in 70:
		await t._frames(1)
		if monkey.y_speed == 0.0 and not monkey.is_on_floor():
			hung += 1
	t._check(hung == 16, "it hangs in the air 16 frames (got %d)" % hung)


func _stomp(monkey: Macaco) -> void:
	var p := t._player
	p.global_position = Vector2(monkey.global_position.x + 4.0, monkey.global_position.y - 22.0)
	p.y_speed = 16.0
	await t._wait_for(func() -> bool: return p.y_speed < 0.0, 10)


## ROM $02:C79D-C80F: a stomp bounces the capybara and pushes it away at 32;
## the first leaves it dizzy (stomps then only bounce); about 90 frames later
## it rushes fast. The third stomp kills it.
func test_three_stomps_kill() -> void:
	await t._setup(t._flat_map(40))
	var monkey := _monkey(300.0, -1)
	var p := t._player
	p.set_power(Capybara.Power.BIG)
	await t._frames(2)
	await _stomp(monkey)
	t._check(monkey.state == Macaco.State.HURT and monkey.hits == 1, "the first stomp makes it dizzy")
	t._check(p.y_speed < 0.0 and p.x_raw == 32 * 256, "the capybara bounces and is pushed away at 32 (x_raw %d)" % p.x_raw)
	await t._frames(8)
	await _stomp(monkey)
	t._check(monkey.hits == 1, "a stomp while dizzy does not count (hits %d)" % monkey.hits)
	p.global_position = Vector2(40, GROUND)
	await t._wait_for(func() -> bool: return monkey.state == Macaco.State.CHARGE, 140)
	await t._frames(2)
	t._check(monkey.state == Macaco.State.CHARGE and absf(monkey.x_speed) == 24.0, "then it rushes fast (x %.0f)" % monkey.x_speed)
	monkey.state = Macaco.State.LOOK
	monkey.timer = 999
	await _stomp(monkey)
	await t._wait_for(func() -> bool: return monkey.state != Macaco.State.HURT, 140)
	monkey.state = Macaco.State.LOOK
	monkey.timer = 999
	await _stomp(monkey)
	t._check(monkey.mode == PillBug.Mode.DEAD, "the third stomp kills it (hits %d)" % monkey.hits)
	t._check(p.power == Capybara.Power.BIG, "and the capybara was never hurt")


## ROM $02:C810: touching it with the feet level with its feet hurts.
func test_side_touch_hurts() -> void:
	await t._setup(t._flat_map(40))
	var p := t._player
	p.set_power(Capybara.Power.BIG)
	p._invulnerable = 0
	var monkey := _monkey(p.global_position.x + 14.0, -1)
	await t._wait_for(func() -> bool: return p.is_transforming(), 10)
	t._check(p.is_transforming() and monkey.mode != PillBug.Mode.DEAD, "walking into it hurts the capybara")


## ROM $02:A333-A352: embers count in the same counter as stomps ($1528) and
## the fifth kills it.
func test_five_embers_kill() -> void:
	await t._setup(t._flat_map(40))
	var monkey := _monkey(300.0, -1)
	for i in 4:
		monkey.turn_into_coin(1)
	t._check(monkey.mode != PillBug.Mode.DEAD, "four embers do not kill it")
	monkey.turn_into_coin(1)
	t._check(monkey.mode == PillBug.Mode.DEAD and monkey.y_speed == -48.0, "the fifth does, flying up at -48")


## ROM $02:C25B-C2EF: on the ground a wall makes it jump at -64; rushing
## fast it breaks a spinner block and the one above and runs on.
func test_charger_jumps_at_walls_and_breaks_spinners() -> void:
	var air := "#" + ".".repeat(38) + "#"
	var rows := PackedStringArray([air, air, air,
		"#" + ".".repeat(20) + "T" + ".".repeat(17) + "#",
		"#S" + ".".repeat(19) + "T" + ".".repeat(9) + "##" + ".".repeat(6) + "#",
		"#".repeat(40)])
	await t._setup(rows)
	t._player.global_position.x = 600.0  # Far away: it does not see it.
	t._player._invulnerable = 9999
	var monkey := _monkey(420.0, -1)
	monkey.state = Macaco.State.CHARGE
	monkey.timer = 999
	monkey.pattern = 0x20
	await t._wait_for(func() -> bool: return monkey.global_position.x < 21 * TILE, 120)
	t._check(t._level.tile_at(Vector2i(21, 4)) == Vector2i(-1, -1) and t._level.tile_at(Vector2i(21, 3)) == Vector2i(-1, -1),
		"rushing fast, it breaks both spinner blocks")
	t._check(monkey.y_speed >= 0.0, "and does not jump")
	monkey.global_position = Vector2(470, GROUND)
	monkey.direction = 1
	monkey.pattern = 0
	monkey.timer = 999
	var lowest := 0.0
	for i in 60:
		await t._frames(1)
		lowest = minf(lowest, monkey.y_speed)
	# -64, then gravity in the same frame (ROM $02:C2EA, $02:C303).
	t._check(lowest == -61.0, "a wall makes it jump at -64 (got %.0f after gravity)" % lowest)


## ROM $02:9631: the kite's spin knocks a thrown nut away.
func test_kite_spin_knocks_nut_away() -> void:
	await t._setup(t._flat_map(40))
	var p := t._player
	p.set_power(Capybara.Power.KITE)
	p._invulnerable = 100
	var nut := ThrownNut.new()
	nut.setup(p.global_position + Vector2(-p.facing * 12.0 - 4.0, -12.0), 0.0)
	t._level.add_child(nut)
	p.kite.hit_things(p, 1)
	await t._frames(1)
	t._check(not is_instance_valid(nut) or nut.is_queued_for_deletion(), "the kite's spin knocks a nut away")


## ROM $01:A56D: touching sprites turn away from each other unless $1686
## bit 4 is set: the monkey ($11) keeps its way, the walker turns.
func test_walker_turns_but_monkey_does_not() -> void:
	await t._setup(t._flat_map(40))
	var monkey := _monkey(260.0, -1)
	var bug := t._spawn_bug(Vector2(200.0, GROUND), 1)
	await t._wait_for(func() -> bool: return bug.direction == -1, 120)
	t._check(bug.direction == -1 and monkey.direction == -1, "the walker turns back; the monkey keeps facing left (monkey %d)" % monkey.direction)
	monkey.queue_free()
	bug.queue_free()
