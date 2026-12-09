extends RefCounted
## Headless tests for the anteater (the mount, reference level batch 7). Run
## from physics_tests.gd, whose helpers they use.

const ROOM := [
	"#..................#",
	"#..................#",
	"#..................#",
	"#....A.............#",
	"#..................#",
	"#..................#",
	"#S.................#",
	"####################",
]
const FLOOR_Y := 7 * 16.0
const JabutiScene := preload("res://scenes/enemies/jabuti.tscn")

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_egg_hatches()
	await test_idle_hop()
	await test_mount_and_turn()
	await test_dismount()
	await test_enemy_hits_anteater()
	await test_stomp_while_riding()
	await test_dismount_on_spinner()
	await test_tongue_timing()
	await test_tongue_eats_bug()
	await test_tongue_collects_item()
	await test_tongue_bonks()
	await test_shell_in_mouth_and_spit()
	await test_spit_while_ducking()
	await test_swallow()
	await test_key_in_mouth_opens_keyhole()
	await test_big_rider_fits_under_block()
	await test_hops_on_triangle()
	await test_air_dismount_keeps_speed()
	await test_spring_off_triangle()
	await test_no_flight_while_riding()
	await test_hit_while_riding_takes_off()


func _anteater_at(x: float) -> Anteater:
	var a := Anteater.new()
	t._level.add_child(a)
	a.global_position = Vector2(x, FLOOR_Y)
	a.state = Anteater.State.IDLE
	return a


func _ride(x: float) -> Anteater:
	var a := _anteater_at(x)
	await t._frames(4)
	var p := t._player
	p.global_position = Vector2(x, FLOOR_Y - 30.0)
	p.y_speed = 0.0
	await t._wait_for(func() -> bool: return p.mount != null, 60)
	await t._frames(4)
	return a


func _find_eggs() -> Array:
	var eggs := []
	for node in t._level.find_children("*", "AnteaterEgg", true, false):
		eggs.append(node)
	return eggs


## ROM $02:89D7, $01:9590, $01:F799, $01:A2B5: the block's egg flies up, lands,
## cracks for 32 frames and hatches the anteater, which grows for 64 frames
## while everything stands still. A second egg gives a 1-up.
func test_egg_hatches() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	p.global_position = Vector2(5 * 16 + 8, FLOOR_Y)
	await t._frames(2)
	await t._press_jump()
	t._input.jump_held = true
	var found := await t._wait_for(func() -> bool: return not _find_eggs().is_empty(), 60)
	t._input.jump_held = false
	t._check(found, "hitting the anteater block brings out an egg")
	if not found:
		return
	var egg: AnteaterEgg = _find_eggs()[0]
	var rose := 0.0
	var start_y := egg.global_position.y
	var shown_below := false
	for i in 30:
		await t._frames(1)
		var bottom := 4 * 16.0 + t._level.bump_offset(Vector2i(5, 3))
		if egg.visible and egg.global_position.y > bottom + 0.01:
			shown_below = true
		rose = maxf(rose, start_y - egg.global_position.y)
	t._check(rose > 20.0, "the egg flies up out of the block (%.0f px)" % rose)
	t._check(not shown_below, "it never shows under the bumped block")
	var cracked := await t._wait_for(func() -> bool: return is_instance_valid(egg) and egg.is_cracking(), 120)
	t._check(cracked and absf(egg.global_position.y - 3 * 16.0) < 1.0, "it lands on the block and cracks")
	await t._wait_for(func() -> bool: return not is_instance_valid(egg), 40)
	var mounts := t.get_tree().get_nodes_in_group(&"mounts")
	t._check(mounts.size() == 1, "the egg hatches an anteater")
	var x := p.global_position.x
	t._input.direction = 1
	await t._frames(30)
	t._check(WorldClock.is_frozen() and p.global_position.x == x, "the world stands still while it grows")
	await t._frames(40)
	t._check(not WorldClock.is_frozen() and p.global_position.x > x, "then the game goes on")
	t._input.direction = 0


## ROM $01:ECEC: alone on the ground it keeps hopping at -16.
func test_idle_hop() -> void:
	await t._setup(PackedStringArray(ROOM))
	var a := _anteater_at(200)
	var top := FLOOR_Y
	for i in 40:
		await t._frames(1)
		top = minf(top, a.global_position.y)
	t._check(FLOOR_Y - top > 1.0 and FLOOR_Y - top < 6.0, "it hops in place (%.1f px)" % (FLOOR_Y - top))


## ROM $01:ED10-ED40, $01:EB48, $01:ED78: falling onto the saddle mounts it;
## the other direction turns it in 8 frames.
func test_mount_and_turn() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var a := await _ride(200)
	t._check(p.mount == a and a.is_ridden(), "falling onto the saddle mounts the anteater")
	t._check(absf(p.global_position.y - FLOOR_Y) < 1.0 and absf(a.global_position.x - p.global_position.x - 2.0 * a.facing) < 0.01,
		"they share the feet; it sits 2 px ahead")
	t._check(p.body_size().y > 25.0, "the rider's body is taller")
	var facing := a.facing
	t._input.direction = -facing
	await t._frames(7)
	var before := a.facing
	await t._frames(3)
	t._input.direction = 0
	t._check(before == facing and a.facing == -facing and p.facing == a.facing, "it turns after 8 frames, and the capybara with it")


## ROM $01:ED9E, $00:D654: the spin button on the ground throws the rider off
## at -64, spinning, 16 subpx/frame away from the anteater.
func test_dismount() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var a := await _ride(200)
	t._input.spin_pressed = true
	await t._frames(1)
	t._input.spin_pressed = false
	t._check(p.mount == null and not a.is_ridden(), "spin gets off the anteater")
	t._check(p.y_speed <= -55.0 and p.is_spinning, "with a spin jump (%.0f)" % p.y_speed)
	t._check(signf(p.x_speed) == signf(p.global_position.x - a.global_position.x) and absf(p.x_speed) >= 15.0,
		"away from the anteater (x %.0f)" % p.x_speed)
	await t._frames(60)
	t._check(p.mount == null and p.body_size().y < 25.0, "and lands on foot")


## ROM $01:F6EC-F74B: an enemy walking into the ridden anteater throws the
## rider up and the anteater runs off; the capybara itself is not hurt.
func test_enemy_hits_anteater() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	p.set_power(Capybara.Power.BIG)
	var a := await _ride(120)
	t._spawn_bug(Vector2(150, FLOOR_Y), -1)
	var thrown := await t._wait_for(func() -> bool: return p.mount == null, 120)
	t._check(thrown and p.power == Capybara.Power.BIG, "the enemy knocks the rider off, unhurt")
	t._check(p.y_speed < 0.0 and p.is_invulnerable(), "thrown up, blinking")
	var x := a.global_position.x
	await t._frames(30)
	t._check(a.state == Anteater.State.RUNAWAY and absf(a.global_position.x - x) > 20.0, "the anteater runs away")


## ROM $01:A91C: on the anteater a stomp works like a spin jump (the enemy
## vanishes) but bounces like a plain stomp.
func test_stomp_while_riding() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	await _ride(120)
	var bug := t._spawn_bug(Vector2(160, FLOOR_Y), 0)
	p.global_position.y = FLOOR_Y - 40.0
	p.global_position.x = 160.0
	p.y_speed = 20.0
	var hit := await t._wait_for(func() -> bool: return bug.mode == PillBug.Mode.DEAD or p.y_speed < 0.0, 40)
	t._check(hit and bug.mode == PillBug.Mode.DEAD, "the stomped enemy vanishes")
	t._check(p.y_speed < -30.0 and p.mount != null, "with a full stomp bounce, still riding (%.0f)" % p.y_speed)


## Getting off on a spinner block does not break it: the spin flag is set
## after this frame's block contact ($00:D656) and the capybara moves up.
func test_dismount_on_spinner() -> void:
	var rows := ROOM.duplicate()
	rows[6] = "#S.........T.......#"
	await t._setup(PackedStringArray(rows))
	var p := t._player
	p.set_power(Capybara.Power.BIG)
	var a := _anteater_at(11 * 16 + 8)
	a.global_position.y = FLOOR_Y - 16.0
	await t._frames(4)
	p.global_position = Vector2(11 * 16 + 8, FLOOR_Y - 50.0)
	p.y_speed = 0.0
	await t._wait_for(func() -> bool: return p.mount != null, 60)
	await t._frames(4)
	t._input.spin_pressed = true
	await t._frames(1)
	t._input.spin_pressed = false
	await t._frames(40)
	t._check(p.mount == null and t._level.tile_at(Vector2i(11, 6)) == AsciiLevel.SPINNER,
		"getting off on a spinner block leaves it whole")
	# Spinning back down onto the anteater keeps the spin: the block breaks.
	p.global_position = Vector2(a.global_position.x, a.global_position.y - 40.0)
	p.y_speed = 10.0
	p.is_spinning = true
	await t._wait_for(func() -> bool: return p.mount != null, 60)
	await t._frames(3)
	t._check(p.mount != null and t._level.tile_at(Vector2i(11, 6)) != AsciiLevel.SPINNER,
		"mounting it with a spin jump breaks the spinner under it")


func _press_run() -> void:
	t._input.run_pressed = true
	await t._frames(1)


func _shell_at(feet: Vector2) -> Jabuti:
	var shell: Jabuti = JabutiScene.instantiate()
	t._level.add_child(shell)
	shell.global_position = feet
	shell.walk_speed = 0
	return shell


## Catches what stands just ahead of the ridden anteater (right side).
func _catch(node: Node2D, ahead: float) -> Anteater:
	var a := await _ride(100.0)
	node.global_position = Vector2(a.global_position.x + ahead * a.facing, FLOOR_Y)
	await t._frames(1)
	await _press_run()
	await t._wait_for(func() -> bool: return a.tongue.state == AnteaterTongue.State.IN and not a.tongue.is_out() \
			and a.tongue.state != AnteaterTongue.State.OUT, 4)
	return a


## ROM $01:F1DF, $01:F0B1, $01:F1C2, $01:F314, $01:F332: the tongue is out on
## the 9th frame counting the press, grows 3 a frame up to 33, waits 8 frames and
## comes back 4 a frame. The anteater cannot turn while it is out.
func test_tongue_timing() -> void:
	await t._setup(PackedStringArray(ROOM))
	var a := await _ride(100.0)
	var facing := a.facing
	await _press_run()
	var waited := 1
	while not a.tongue.is_out() and waited < 20:
		await t._frames(1)
		waited += 1
	t._check(waited == 9, "the tongue is out on the 9th frame (%d)" % waited)
	var longest := 0
	var held := 0
	t._input.direction = -facing
	var frames := 0
	while a.tongue.is_out() and frames < 60:
		longest = maxi(longest, a.tongue.length)
		if a.tongue.length >= AnteaterTongue.FULL:
			held += 1
		await t._frames(1)
		frames += 1
	t._input.direction = 0
	t._check(longest == 33 and held == 8, "it reaches 33 and stays there 8 frames (%d, %d)" % [longest, held])
	t._check(not a.tongue.is_out() and a.facing == facing, "it comes back, and the anteater did not turn meanwhile")


## ROM $01:F524, TryEatSprite, $01:F0D3: the tongue catches an enemy, brings
## it back, and the anteater eats it for a coin.
func test_tongue_eats_bug() -> void:
	await t._setup(PackedStringArray(ROOM))
	var bug := t._spawn_bug(Vector2(200, FLOOR_Y), 0)
	var coins := t._player.coins
	var id := bug.get_instance_id()
	await _catch(bug, 30.0)
	var caught := await t._wait_for(func() -> bool: return is_instance_valid(instance_from_id(id)) \
			and not (instance_from_id(id) as Node).is_in_group(&"enemies"), 30)
	t._check(caught, "the tongue catches the bug")
	var eaten := await t._wait_for(func() -> bool: return not is_instance_valid(instance_from_id(id)), 40)
	t._check(eaten and t._player.coins == coins + 1, "the anteater eats it and a coin is added")


## ROM $01:F3B9 ($167A bit 6): an item is collected instead of eaten.
func test_tongue_collects_item() -> void:
	await t._setup(PackedStringArray(ROOM))
	var item := PowerItem.new()
	item.kind = PowerItem.Kind.ONE_UP
	t._level.add_child(item)
	item.global_position = Vector2(200, FLOOR_Y)
	var lives := t._player.lives
	var coins := t._player.coins
	var id := item.get_instance_id()
	await _catch(item, 30.0)
	var gone := await t._wait_for(func() -> bool: return not is_instance_valid(instance_from_id(id)), 60)
	t._check(gone and t._player.lives == lives + 1 and t._player.coins == coins, "an eaten 1-up gives a life, not a coin")


## TryEatSprite ($1686 bit 0): an inedible enemy only bonks the tongue.
func test_tongue_bonks() -> void:
	await t._setup(PackedStringArray(ROOM))
	var monkey := Macaco.new()
	t._level.add_child(monkey)
	monkey.global_position = Vector2(200, FLOOR_Y)
	var a := await _catch(monkey, 30.0)
	await t._frames(30)
	t._check(is_instance_valid(monkey) and monkey.is_in_group(&"enemies") and a.tongue.mouth == null,
			"the monkey is not eaten")


## ROM $01:F344-F370, $01:F1F0-F2DF: a jabuti stays in the mouth as an empty
## shell; a run press spits it 16 px ahead, sliding at 48.
func test_shell_in_mouth_and_spit() -> void:
	await t._setup(PackedStringArray(ROOM))
	var shell := _shell_at(Vector2(200, FLOOR_Y))
	var a := await _catch(shell, 30.0)
	var kept := await t._wait_for(func() -> bool: return a.tongue.mouth == shell, 40)
	t._check(kept and not shell.visible and not shell.is_in_group(&"enemies"), "the jabuti stays in the mouth")
	await t._frames(10)
	await _press_run()
	t._check(a.tongue.mouth == null and shell.visible and shell.is_in_group(&"enemies"), "a run press spits it")
	t._check(shell.mode == PillBug.Mode.KICKED and shell.x_speed == 48.0 * a.facing and not shell.is_occupied(),
			"as an empty sliding shell at 48 (%s, %.0f)" % [shell.mode, shell.x_speed])
	t._check(absf(shell.global_position.x - a.global_position.x - 16.0 * a.facing) < 4.0, "16 px ahead")


## ROM DATA_01F301: spat while ducking, it drops stunned at 16.
func test_spit_while_ducking() -> void:
	await t._setup(PackedStringArray(ROOM))
	var shell := _shell_at(Vector2(200, FLOOR_Y))
	var a := await _catch(shell, 30.0)
	await t._wait_for(func() -> bool: return a.tongue.mouth == shell, 40)
	t._input.down_held = true
	await t._frames(3)
	await _press_run()
	t._input.down_held = false
	t._check(shell.mode == PillBug.Mode.STUNNED and shell.x_speed == 16.0 * a.facing,
			"spat while ducking it is stunned at 16 (%s, %.0f)" % [shell.mode, shell.x_speed])


## ROM $01:F1A2: what stays in the mouth is swallowed after 255 steps of 4
## frames, with the gulp coin.
func test_swallow() -> void:
	await t._setup(PackedStringArray(ROOM))
	var shell := _shell_at(Vector2(200, FLOOR_Y))
	var coins := t._player.coins
	var a := await _catch(shell, 30.0)
	await t._wait_for(func() -> bool: return a.tongue.mouth == shell, 40)
	await t._frames(1000)
	t._check(a.tongue.mouth == shell, "it is still in the mouth after 1000 frames")
	var swallowed := await t._wait_for(func() -> bool: return a.tongue.mouth == null, 30)
	t._check(swallowed and t._player.coins == coins + 1, "then it is swallowed for a coin")


## ROM $01:E1DB-E1F1: riding with the key in the mouth, the capybara opens a
## keyhole by touching it.
func test_key_in_mouth_opens_keyhole() -> void:
	await t._setup(PackedStringArray(ROOM))
	var key := GoldKey.new()
	t._level.add_child(key)
	key.global_position = Vector2(200, FLOOR_Y)
	var a := await _catch(key, 30.0)
	var kept := await t._wait_for(func() -> bool: return a.tongue.has_key(), 40)
	t._check(kept, "the key stays in the mouth")
	var hole := Keyhole.new()
	t._level.add_child(hole)
	hole.global_position = t._player.global_position + Vector2(-4, 0)
	await t._frames(2)
	t._check(hole.is_open, "the keyhole opens")


## ROM $00:E89E (+$30): a big rider's head point is 32 px above the feet and
## only hits a block once inside it, so it rides under a block 32 px up.
func test_big_rider_fits_under_block() -> void:
	await t._setup(PackedStringArray([
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#.........###......#",
		"#..................#",
		"#S.................#",
		"####################",
	]))
	t._player.set_power(Capybara.Power.BIG)
	await _ride(80.0)
	t._input.direction = 1
	await t._frames(150)
	t._input.direction = 0
	t._check(t._player.mount != null and t._player.global_position.x > 13 * 16 + 8,
			"the big rider passes under a block 32 px up (x %.0f)" % t._player.global_position.x)


## ROM $01:ECEC with object clipping 5: alone on a wall-run triangle, the
## anteater stands on the ramp and keeps hopping.
func test_hops_on_triangle() -> void:
	await t._setup(PackedStringArray([
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#S.........../#....#",
		"####################",
	]))
	var a := _anteater_at(13 * 16 + 8)
	a.global_position.y = 6 * 16 - 4
	await t._frames(30)
	var top := 999.0
	var bottom := -999.0
	for i in 30:
		await t._frames(1)
		top = minf(top, a.global_position.y)
		bottom = maxf(bottom, a.global_position.y)
	var surface := 6 * 16 + 7.0
	t._check(absf(bottom - surface) < 1.0 and bottom - top > 1.0,
			"it hops on the ramp (lowest %.1f, surface %.0f, hop %.1f)" % [bottom, surface, bottom - top])


## ROM $01:ED9E, $01:ECE1: the anteater gets the rider's X speed when left,
## and keeps it until it lands.
func test_air_dismount_keeps_speed() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var a := await _ride(60.0)
	t._input.direction = 1
	t._input.run_held = true
	await t._frames(50)
	await t._press_jump()
	t._input.jump_held = true
	await t._frames(6)
	var speed := p.x_speed
	t._input.spin_pressed = true
	await t._frames(1)
	var x := a.global_position.x
	await t._frames(6)
	t._input.direction = 0
	t._input.run_held = false
	t._input.jump_held = false
	t._check(p.mount == null and absf(a.x_speed - speed) <= 3.0 and a.global_position.x - x > 8.0,
			"left in the air at %.0f, it flies on (%.0f, %.1f px)" % [speed, a.x_speed, a.global_position.x - x])
	await t._wait_for(func() -> bool: return a.is_on_floor(), 60)
	await t._frames(2)
	t._check(a.x_speed == 0.0, "and stops when it lands")


## ROM $00:F01A: riding onto a wall-run triangle, facing the wall, springs
## the anteater up at -128.
func test_spring_off_triangle() -> void:
	await t._setup(PackedStringArray([
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#S.........../#....#",
		"####################",
	]))
	var p := t._player
	await _ride(150.0)
	t._input.direction = 1
	var sprang := await t._wait_for(func() -> bool: return p.y_speed <= -100.0, 90)
	t._check(sprang and p.mount != null, "riding onto the triangle springs it up (%.0f)" % p.y_speed)
	var top := p.global_position.y
	for i in 60:
		await t._frames(1)
		top = minf(top, p.global_position.y)
	t._input.direction = 0
	t._check(6 * 16 - top > 64.0, "high up (%.0f px)" % (6 * 16 - top))


## A running jump at P-speed on the anteater with the kite.
func _p_speed_jump_riding() -> Anteater:
	var air := "#" + ".".repeat(78) + "#"
	await t._setup(PackedStringArray([air, air, air, air, air, air, "#S" + ".".repeat(77) + "#", "#".repeat(80)]))
	var p := t._player
	p.set_power(Capybara.Power.KITE)
	var a := await _ride(40.0)
	t._input.direction = 1
	t._input.run_held = true
	await t._wait_for(func() -> bool: return p.is_p_speed(), 200)
	t._input.jump_held = true
	await t._press_jump()
	return a


## ROM $00:D7EE: no flight while riding, so a running jump only falls (no
## dive, no quake) and lands without the belly slide.
func test_no_flight_while_riding() -> void:
	var a := await _p_speed_jump_riding()
	var p := t._player
	var flew := false
	var landed := await t._wait_for(func() -> bool:
		flew = flew or p.kite.is_flying()
		return p.is_on_floor(), 600)
	await t._frames(2)
	t._input.direction = 0
	t._input.run_held = false
	t._input.jump_held = false
	t._check(landed and not flew, "riding, a running jump never takes off (landed %s, flew %s)" % [landed, flew])
	t._check(p.mount != null and not p.slide.is_sliding(), "it lands still riding, without a belly slide")


## Knocked off during that fall, the take-off window is still open (it stays
## at 1 while floating, ROM `$00:D8F6`), so the capybara takes off as soon
## as it falls again.
func test_hit_while_riding_takes_off() -> void:
	var a := await _p_speed_jump_riding()
	var p := t._player
	await t._wait_for(func() -> bool: return p.y_speed > 0.0, 400)
	t._check(not p.kite.is_flying(), "riding, it floats down without flying")
	a.hit()
	var flew := await t._wait_for(func() -> bool: return p.kite.is_flying(), 60)
	t._input.direction = 0
	t._input.run_held = false
	t._input.jump_held = false
	t._check(p.mount == null and flew, "thrown off by a hit mid-jump, it flies with the kite")
