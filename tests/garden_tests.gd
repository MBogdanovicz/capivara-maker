extends RefCounted
## Headless tests for the reference level's batch 3: the winged jabuti, the
## jumping bromeliad, the fire lily and the blue shell-less jabuti's shell
## kicks. Run from physics_tests.gd, whose helpers they use.

const TILE := AsciiLevel.TILE_SIZE
const JabutiScene := preload("res://scenes/enemies/jabuti.tscn")

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_winged_jabuti_hops_and_loses_wings()
	await test_bromeliad_jumps_and_floats_back()
	await test_bromeliad_stays_in_while_capybara_is_near()
	await test_bromeliad_cannot_be_stomped()
	await test_fire_lily_spits_four_sparks()
	await test_blue_jabuti_kicks_shell_lying_still()
	await test_blue_jabuti_kicks_stunned_pill_bug()
	await test_blue_jabuti_catches_sliding_shell()
	await test_fire_lily_rests_on_ledge()
	await test_flier_keeps_direction_when_it_hurts()
	await test_kite_spin_puts_out_sparks()
	await test_kite_spin_jump_bounces_off_bromeliad()
	await test_blue_jabutis_pass_a_shell()


func _jabuti(feet: Vector2, dir: int) -> Jabuti:
	var shell: Jabuti = JabutiScene.instantiate()
	t._level.add_child(shell)
	shell.global_position = feet
	shell.direction = dir
	return shell


func _blue(feet: Vector2, dir: int) -> BareJabuti:
	var bare: BareJabuti = Jabuti.BareJabutiScene.instantiate()
	t._level.add_child(bare)
	bare.global_position = feet
	bare.make_blue(dir, BareJabuti.BLUE_WALK_SPEED * dir)
	bare._ledge_turned = false
	return bare


func _pipe_map() -> PackedStringArray:
	var air := "#" + ".".repeat(38) + "#"
	var pipe := "#" + ".".repeat(24) + "pp" + ".".repeat(12) + "#"
	return PackedStringArray([air, air, air, air, air, air, air, air, pipe,
		"#S" + ".".repeat(23) + "pp" + ".".repeat(12) + "#", "#".repeat(40)])


## ROM $01:8C5B-8CB0: 8 px/frame sideways, net gravity 2, hops at -48 when
## placed on an odd row (else -80); a stomp takes the wings.
func test_winged_jabuti_hops_and_loses_wings() -> void:
	await t._setup(t._flat_map(40))
	var low := _jabuti(Vector2(300, 80), -1)
	low.make_winged(23)
	var high := _jabuti(Vector2(450, 80), -1)
	high.make_winged(22)
	var low_min := 0.0
	var high_min := 0.0
	for i in 120:
		await t._frames(1)
		low_min = minf(low_min, low.y_speed)
		high_min = minf(high_min, high.y_speed)
	t._check(low_min == -48.0 and high_min == -80.0, "winged jabutis hop at -48 (odd row) and -80 (got %.0f, %.0f)" % [low_min, high_min])
	t._check(low.x_speed == -8.0, "it moves at 8 its way (x %.0f)" % low.x_speed)
	low.stomp()
	await t._wait_for(func() -> bool: return low.is_on_floor(), 120)
	await t._frames(30)
	t._check(not low.winged and low.mode == PillBug.Mode.WALK and low.is_on_floor() and low.x_speed == -8.0,
		"stomped, it loses its wings and walks on")
	high.bump_from_below(high.global_position.x - 20.0)
	await t._frames(2)
	t._check(not high.winged and high.mode == PillBug.Mode.STUNNED, "bumped into its shell, it is a plain jabuti ($02:9497)")


## ROM $02:E0CD: out at -64, +2 per frame to -16, then +1 every 4th frame up
## to 8, landing back in the pipe top.
func test_bromeliad_jumps_and_floats_back() -> void:
	await t._setup(_pipe_map())
	var plant := JumpingBromeliad.new()
	t._level.add_child(plant)
	plant.place(Vector2(25.5 * TILE, 9 * TILE))
	var rest_y := plant.global_position.y
	await t._frames(2)
	t._check(plant.phase == 1, "with the capybara away it jumps out at once")
	var top := rest_y
	var landed := false
	for i in 400:
		await t._frames(1)
		top = minf(top, plant.global_position.y)
		if plant.phase == 0:
			landed = true
			break
	t._check(rest_y - top > 80.0 and rest_y - top < 110.0, "it rises about 90 px (%.1f)" % (rest_y - top))
	t._check(landed and plant.global_position.y == 9 * TILE, "it floats back into the pipe top (y %.1f)" % plant.global_position.y)


func test_bromeliad_stays_in_while_capybara_is_near() -> void:
	await t._setup(_pipe_map())
	var plant := JumpingBromeliad.new()
	t._level.add_child(plant)
	plant.place(Vector2(25.5 * TILE, 9 * TILE))
	t._player.global_position = Vector2(plant.global_position.x - 20.0, 8 * TILE)
	await t._frames(30)
	t._check(plant.phase == 0, "it stays in while the capybara is within 27 px")


## ROM $01:A8C9-A8E3: landing on it hurts; a spin jump bounces off it.
func test_bromeliad_cannot_be_stomped() -> void:
	await t._setup(t._flat_map(40))
	var plant := JumpingBromeliad.new()
	t._level.add_child(plant)
	plant.global_position = Vector2(200, 60)
	plant.phase = 2
	plant._timer = 999
	var p := t._player
	p.set_power(Capybara.Power.BIG)
	p._invulnerable = 0
	p.global_position = Vector2(200, 40)
	p.y_speed = 32.0
	await t._wait_for(func() -> bool: return p.is_transforming() or p.power == Capybara.Power.SMALL, 12)
	t._check(p.power == Capybara.Power.SMALL or p.is_transforming(), "landing on it hurts")
	t._check(plant.mode != PillBug.Mode.DEAD, "and it is not hurt")
	await t._setup(t._flat_map(40))
	plant = JumpingBromeliad.new()
	t._level.add_child(plant)
	plant.global_position = Vector2(200, 60)
	plant.phase = 2
	plant._timer = 999
	p = t._player
	p.set_power(Capybara.Power.BIG)
	p._invulnerable = 0
	p.is_spinning = true
	p.global_position = Vector2(200, 40)
	p.y_speed = 32.0
	await t._wait_for(func() -> bool: return p.y_speed < 0.0 or p.is_transforming(), 12)
	t._check(p.power == Capybara.Power.BIG and p.y_speed < 0.0 and plant.mode != PillBug.Mode.DEAD,
		"a spin jump bounces off it unharmed")


## ROM $02:DFC9-E0C4: glow 64 frames, then 8 frames into the spit four sparks
## leave; they rise, then fall zigzagging at 8. Embers pass through it.
func test_fire_lily_spits_four_sparks() -> void:
	await t._setup(t._flat_map(40))
	var lily := FireLily.new()
	t._level.add_child(lily)
	lily.global_position = Vector2(400, 80)
	t._check(lily.ember_proof(), "embers pass through it")
	await t._frames(1 + 0x40 + 7)
	t._check(_sparks().is_empty(), "no sparks before the spit time")
	await t._frames(1)
	var sparks := _sparks()
	t._check(sparks.size() == 4, "four sparks leave together (got %d)" % sparks.size())
	if sparks.is_empty():
		return
	var spark := sparks[0]
	await t._frames(120)
	t._check(spark.y_speed > 0.0 and absf(spark.x_speed) == 8.0, "a falling spark zigzags at 8 (x %.0f, y %.0f)" % [spark.x_speed, spark.y_speed])
	var p := t._player
	p.set_power(Capybara.Power.BIG)
	p._invulnerable = 0
	spark.global_position = p.global_position + Vector2(-4, -12)
	await t._frames(1)
	t._check(p.power == Capybara.Power.SMALL or p.is_transforming(), "a spark hurts the capybara")


func _sparks() -> Array[LilySpark]:
	var found: Array[LilySpark] = []
	for node in t._level.get_children():
		if node is LilySpark and not node.is_queued_for_deletion():
			found.append(node)
	return found


## ROM $01:A6D9 + $01:8952-89B2: facing a shell lying still it stops, and
## 32 frames later kicks it at 48.
func test_blue_jabuti_kicks_shell_lying_still() -> void:
	await t._setup(t._flat_map(40))
	var shell := _jabuti(Vector2(260, 80), 1)
	shell.mode = PillBug.Mode.STUNNED
	var blue := _blue(Vector2(200, 80), 1)
	await t._wait_for(func() -> bool: return blue._kick_timer > 0, 120)
	t._check(blue._kick_timer > 0, "it stops in front of the shell")
	var x := blue.global_position.x
	await t._wait_for(func() -> bool: return shell.mode == PillBug.Mode.KICKED, 40)
	t._check(shell.mode == PillBug.Mode.KICKED and shell.x_speed == 48.0, "then kicks it away at 48 (x %.0f)" % shell.x_speed)
	t._check(absf(blue.global_position.x - x) < 0.5, "it stood still while waiting")



## ROM $01:A6D9 + $01:8977-89B4: the blue one kicks any sprite lying still,
## not only shells. A stunned pill bug ($167A bit 4) flies off at 48 with a
## -32 hop and stays stunned with a fresh timer.
func test_blue_jabuti_kicks_stunned_pill_bug() -> void:
	await t._setup(t._flat_map(40))
	var bug := t._spawn_bug(Vector2(260, 80), 0)
	await t._frames(2)
	bug.mode = PillBug.Mode.STUNNED
	bug.stun_timer = 100
	var blue := _blue(Vector2(200, 80), 1)
	await t._wait_for(func() -> bool: return blue._kick_timer > 0, 120)
	t._check(blue._kick_timer > 0, "it stops in front of the stunned pill bug")
	await t._wait_for(func() -> bool: return bug.x_speed > 0.0, 40)
	t._check(bug.x_speed == 48.0 and bug.y_speed == -32.0, "then kicks it at 48 with a -32 hop (x %.0f, y %.0f)" % [bug.x_speed, bug.y_speed])
	await t._frames(2)
	t._check(bug.mode == PillBug.Mode.STUNNED and bug.stun_timer > 240 and blue.mode == PillBug.Mode.WALK,
			"the bug stays stunned with a fresh timer (%d) and nobody dies" % bug.stun_timer)
	await t._wait_for(func() -> bool: return bug.is_on_floor(), 60)
	t._check(bug.global_position.x > 290.0, "it slid away (x %.0f)" % bug.global_position.x)

## ROM $01:A77C + $01:8A15-8A87: a sliding shell coming at it is caught 16 px
## ahead; both slow by 2 a frame to a stop; then it kicks the shell back.
func test_blue_jabuti_catches_sliding_shell() -> void:
	await t._setup(t._flat_map(40))
	var blue := _blue(Vector2(400, 80), -1)
	var shell := _jabuti(Vector2(200, 80), 1)
	shell.mode = PillBug.Mode.STUNNED
	await t._frames(2)
	shell.kick(1)
	await t._wait_for(func() -> bool: return blue._holding, 60)
	t._check(blue._holding and blue.mode == PillBug.Mode.WALK, "it catches the shell instead of being knocked out")
	await t._wait_for(func() -> bool: return shell.mode == PillBug.Mode.STUNNED, 60)
	t._check(shell.mode == PillBug.Mode.STUNNED and shell.x_speed == 0.0 and not blue._holding, "both slide to a stop")
	var hopped := false
	for i in 10:
		await t._frames(1)
		hopped = hopped or not shell.is_on_floor()
	t._check(not hopped, "the stopped shell lies still (no hop that would knock the jabuti out)")
	await t._wait_for(func() -> bool: return shell.mode == PillBug.Mode.KICKED, 120)
	t._check(shell.mode == PillBug.Mode.KICKED and shell.x_speed == -48.0, "then it kicks the shell back (x %.0f)" % shell.x_speed)
	t._check(blue.mode == PillBug.Mode.WALK, "and is still walking")


## Regression: the lily (built in code) stands on a one-way ledge.
func test_fire_lily_rests_on_ledge() -> void:
	var air := "#" + ".".repeat(38) + "#"
	await t._setup(PackedStringArray([air, air, air, "#" + ".".repeat(20) + "_____" + ".".repeat(13) + "#", air,
		"#S" + ".".repeat(37) + "#", "#".repeat(40)]))
	var lily := FireLily.new()
	t._level.add_child(lily)
	lily.global_position = Vector2(22.5 * TILE, 3 * TILE)
	await t._frames(30)
	t._check(lily.is_on_floor() and lily.global_position.y == 3 * TILE, "the fire lily stays on the ledge (y %.1f)" % lily.global_position.y)


## Tweaker $1686 bit 4 (ROM $01:A903): a flier that hurts the capybara from
## behind keeps flying its way.
func test_flier_keeps_direction_when_it_hurts() -> void:
	await t._setup(t._flat_map(40))
	var p := t._player
	p.set_power(Capybara.Power.BIG)
	p._invulnerable = 0
	var bird := QueroQuero.new()
	bird.setup_from_sprite(0x72, 0)
	t._level.add_child(bird)
	# Just ahead of the capybara, flying away from it: touched from behind.
	bird.global_position = p.global_position + Vector2(6, 0)
	bird.start(p.global_position.x + 500.0)
	bird.y_speed = 0.0
	await t._wait_for(func() -> bool: return p.is_transforming(), 20)
	t._check(p.is_transforming() and bird.direction == 1, "it hurts the capybara and keeps its direction")


## ROM $02:9631: the kite's spin hits sparks and puts them out.
func test_kite_spin_puts_out_sparks() -> void:
	await t._setup(t._flat_map(40))
	var p := t._player
	p.set_power(Capybara.Power.KITE)
	var spark := LilySpark.new()
	spark.setup(p.global_position + Vector2(-p.facing * 12.0 - 4.0, -12.0), 0.0, 0.0, 0)
	t._level.add_child(spark)
	p._invulnerable = 100  # Only the kite should matter here.
	p.kite.hit_things(p, 1)  # An odd frame of the spin.
	await t._frames(1)
	t._check(not is_instance_valid(spark) or spark.is_queued_for_deletion(), "the kite's spin puts out a spark beside the capybara")


## Gameplay check by Marcelo: a spin jump in kite form bounces off the
## bromeliad and does not hurt it.
func test_kite_spin_jump_bounces_off_bromeliad() -> void:
	await t._setup(t._flat_map(40))
	var plant := JumpingBromeliad.new()
	t._level.add_child(plant)
	plant.global_position = Vector2(200, 60)
	plant.phase = 2
	plant._timer = 999
	var p := t._player
	p.set_power(Capybara.Power.KITE)
	p._invulnerable = 0
	p.is_spinning = true
	p.global_position = Vector2(203, 40)
	p.y_speed = 32.0
	await t._wait_for(func() -> bool: return p.y_speed < 0.0 or p.is_transforming(), 12)
	await t._frames(4)
	t._check(p.power == Capybara.Power.KITE and plant.mode != PillBug.Mode.DEAD, "the spin jump bounces off the bromeliad, which survives")


## Regression (Marcelo): two blue jabutis facing each other pass a shell
## back and forth. A held shell slowed to 0 keeps its direction ($157C), so
## the catcher is not knocked out by it.
func test_blue_jabutis_pass_a_shell() -> void:
	await t._setup(t._flat_map(60))
	var a := _blue(Vector2(300, 80), 1)
	var b := _blue(Vector2(420, 80), -1)
	var shell := _jabuti(Vector2(340, 80), 1)
	shell.mode = PillBug.Mode.STUNNED
	var caught := false
	for i in 160:
		await t._frames(1)
		caught = caught or b._holding
		if a.mode == PillBug.Mode.DEAD or b.mode == PillBug.Mode.DEAD:
			break
	t._check(caught and a.mode == PillBug.Mode.WALK and b.mode == PillBug.Mode.WALK, "the shell kicked by one is caught by the other; both live")
