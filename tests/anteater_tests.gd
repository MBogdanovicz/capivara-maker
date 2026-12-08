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
	for i in 30:
		await t._frames(1)
		rose = maxf(rose, start_y - egg.global_position.y)
	t._check(rose > 20.0, "the egg flies up out of the block (%.0f px)" % rose)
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
