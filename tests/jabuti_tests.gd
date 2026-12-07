extends RefCounted
## Headless tests for the jabuti (shelled walker) and the enemy-to-enemy
## contact rules. Run from physics_tests.gd, whose helpers they use.

const JabutiScene := preload("res://scenes/enemies/jabuti.tscn")
const TILE := AsciiLevel.TILE_SIZE

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_walkers_turn_away_from_each_other()
	await test_jabuti_stomp_pushes_it_out_of_its_shell()
	await test_stomp_with_enemy_after_capybara()
	await test_deep_running_stomp_does_not_kick_new_bare()
	await test_bare_jabuti_slides_dazes_and_walks()
	await test_bare_jabuti_kicked_away_or_squashed()
	await test_shell_kick_slides_and_bounces()
	await test_kicked_shell_against_walkers()
	await test_bare_jabuti_enters_empty_shell()
	await test_bumped_jabuti_climbs_out()
	await test_kicked_shell_hits_block_from_side()


## Two walkers that meet turn away from each other (ROM $01:A56D).
func test_walkers_turn_away_from_each_other() -> void:
	await t._setup(t._flat_map(40))
	var left := t._spawn_bug(t._player.global_position + Vector2(60, 0), 1)
	var right := t._spawn_bug(t._player.global_position + Vector2(100, 0), -1)
	await t._wait_for(func() -> bool: return left.direction == -1, 120)
	t._check(left.direction == -1 and right.direction == 1, "walkers that meet turn away from each other")
	# Contact is tested every other frame at |dx| < 16, so they meet at 14-15.
	var gap := right.global_position.x - left.global_position.x
	t._check(gap >= 14.0, "and do not walk through each other (%.1f px apart)" % gap)


func test_jabuti_stomp_pushes_it_out_of_its_shell() -> void:
	await t._setup(t._flat_map(30))
	var shell := _spawn_jabuti(t._player.global_position + Vector2(4, 0), -1)
	t._player.global_position.y -= 48.0
	var stomped := await t._wait_for(func() -> bool: return shell.mode == PillBug.Mode.STUNNED, 60)
	t._check(stomped and t._player.y_speed < 0.0, "stomping a jabuti bounces off it and leaves its shell")
	await t._frames(1)
	var bare := _bare_jabutis()
	t._check(bare.size() == 1, "one frame later the jabuti is out of the shell (got %d)" % bare.size())
	if bare.is_empty():
		return
	t._check(bare[0].sliding and bare[0].x_speed == 64.0, "it slides away from the capybara at 64 (x %.1f)" % bare[0].x_speed)
	t._check(not shell.is_occupied(), "the shell left behind is empty")
	shell.queue_free()  # The capybara lands back on it and kicks it.
	var lone := _spawn_jabuti(t._player.global_position + Vector2(200, 0), 0)
	lone.stomp()
	await t._frames(2)
	for node in _bare_jabutis():
		node.queue_free()
	await t._frames(600)
	t._check(lone.mode == PillBug.Mode.STUNNED and lone.stun_timer == 0, "an empty shell never wakes up")


## In the main room the enemies run after the capybara in each frame. The
## jabuti must still leave its shell one frame after the stomp, not in the
## same frame, or the capybara is still touching it and kicks it away.
func test_stomp_with_enemy_after_capybara() -> void:
	for dx in [-8, 0, 8]:
		await t._setup(t._flat_map(30))
		var shell: Jabuti = JabutiScene.instantiate()
		t.add_child(shell)  # After the capybara in the tree.
		t._player.global_position.x += 100.0
		shell.global_position = t._player.global_position + Vector2(dx, 0)
		shell.walk_speed = 0
		t._player.global_position.y -= 70.0
		await t._wait_for(func() -> bool: return shell.mode == PillBug.Mode.STUNNED, 60)
		await t._frames(6)
		await t._frames(14)
		var alive := _bare_jabutis().size()
		t._check(alive == 1, "stomped from %d px, the jabuti slides out alive (got %d)" % [dx, alive])
		for node in t.get_tree().get_nodes_in_group(&"enemies"):
			node.queue_free()


## Landing deep on the front while running the way the jabuti slides out: the
## new shell-less jabuti is not kicked at once (honored $154C, see BareJabuti).
func test_deep_running_stomp_does_not_kick_new_bare() -> void:
	await t._setup(t._flat_map(40))
	var p := t._player
	p.global_position += Vector2(40.0, -60.0)
	p.x_speed = 36
	t._input.direction = 1
	t._input.run_held = true
	var shell: Jabuti = JabutiScene.instantiate()
	t.add_child(shell)
	shell.global_position = p.global_position + Vector2(58.0, 60.0)
	shell.direction = -1
	shell.x_speed = -shell.walk_speed
	var shell_id := shell.get_instance_id()
	await t._wait_for(func() -> bool:
		var s := instance_from_id(shell_id) as Jabuti
		return s != null and s.mode == PillBug.Mode.STUNNED, 60)
	await t._frames(12)
	t._check(_bare_jabutis().size() == 1, "a deep running stomp does not kick the jabuti sliding out")
	t._input.direction = 0
	t._input.run_held = false
	for node in t.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()


func test_bare_jabuti_slides_dazes_and_walks() -> void:
	await t._setup(t._flat_map(40))
	var bare := _spawn_bare(t._player.global_position + Vector2(40, 0))
	bare.direction = 1
	bare.start_slide(64.0)
	var frames := [0]
	await t._wait_for(func() -> bool:
		frames[0] += 1
		return not bare.sliding, 60)
	# 64 -> 0 in 32 steps of 2, plus the stop frame and the first frame, when
	# it has not touched the ground yet (ROM $01:89C0-89D4).
	t._check(frames[0] == 34, "the slide slows by 2 a frame and stops 34 frames after spawning (got %d)" % frames[0])
	t._check(bare.daze_timer > 0 and bare.x_speed == 0.0, "then it sits dazed")
	frames[0] = 0
	await t._wait_for(func() -> bool:
		frames[0] += 1
		return bare.daze_timer == 0, 200)
	t._check(frames[0] >= 126 and frames[0] <= 128, "dazed for 127 frames (got %d)" % frames[0])
	t._check(bare.y_speed < 0.0 and bare.direction == -1, "it gets up with a hop, facing the capybara")
	await t._frames(30)
	t._check(bare.x_speed == -8.0, "then walks at 8 toward the capybara (x %.1f)" % bare.x_speed)


func test_bare_jabuti_kicked_away_or_squashed() -> void:
	await t._setup(t._flat_map(30))
	# Far enough that the touch comes after its 16 untouchable frames.
	var bare := _spawn_bare(t._player.global_position + Vector2(70, 0))
	bare.direction = -1
	bare.start_slide(-64.0)
	await t._wait_for(func() -> bool: return bare.mode == PillBug.Mode.DEAD, 40)
	t._check(bare.mode == PillBug.Mode.DEAD and bare.y_speed < 0.0 and bare.x_speed > 0.0,
		"a sliding jabuti is kicked away by a touch, without hurting")
	t._check(t._player.power == Capybara.Power.SMALL and t._player.lives == Capybara.START_LIVES, "the capybara is not hurt")

	await t._setup(t._flat_map(30))
	bare = _spawn_bare(t._player.global_position)
	var id := bare.get_instance_id()
	t._player.global_position.y -= 48.0
	await t._wait_for(func() -> bool: return bare.mode == PillBug.Mode.DEAD, 60)
	t._check(t._player.y_speed < 0.0, "a walking jabuti without its shell is stomped")
	await t._frames(33)
	t._check(not is_instance_valid(instance_from_id(id)), "and is gone after being squashed for 32 frames")


func test_shell_kick_slides_and_bounces() -> void:
	await t._setup(PackedStringArray([
		"#.................#",
		"#.................#",
		"#S................#",
		"###################",
	]))
	var shell := _spawn_jabuti(Vector2(8 * TILE, 3 * TILE), 0)
	shell.stomp()
	await t._frames(2)
	for node in _bare_jabutis():
		node.queue_free()
	await t._frames(10)
	shell.kick(1)
	await t._frames(3)
	t._check(shell.mode == PillBug.Mode.KICKED and shell.x_speed == 46.0, "a kicked shell slides at 46 (x %.1f)" % shell.x_speed)
	var turned := await t._wait_for(func() -> bool: return shell.x_speed < 0.0, 120)
	t._check(turned and shell.x_speed == -46.0, "it bounces off a wall at full speed (x %.1f)" % shell.x_speed)
	shell.stomp()
	var stopped := await t._wait_for(func() -> bool: return shell.x_speed == 0.0, 60)
	t._check(stopped and shell.mode == PillBug.Mode.STUNNED, "a stomp stops a sliding shell")


## A sliding shell knocks out the walker it hits, whatever their sprite slots.
func test_kicked_shell_against_walkers() -> void:
	for shell_first: bool in [true, false]:
		await t._setup(t._flat_map(60))
		var walker: PillBug = null
		var shell: Jabuti = null
		if shell_first:
			shell = _spawn_jabuti(t._player.global_position + Vector2(60, 0), 0)
			walker = t._spawn_bug(t._player.global_position + Vector2(140, 0), 0)
		else:
			walker = t._spawn_bug(t._player.global_position + Vector2(140, 0), 0)
			shell = _spawn_jabuti(t._player.global_position + Vector2(60, 0), 0)
		shell.stomp()
		await t._frames(2)
		for node in _bare_jabutis():
			node.queue_free()
		shell.kick(1)
		var hit := await t._wait_for(func() -> bool: return walker.mode == PillBug.Mode.DEAD, 90)
		var order := "older" if shell_first else "newer"
		t._check(hit and shell.mode == PillBug.Mode.KICKED, "a sliding shell knocks out a walker (%s shell) and keeps going" % order)
		t._check(walker.x_speed == 16.0 and walker.y_speed < 0.0, "the walker flies off in the shell's direction (%s shell)" % order)


func test_bare_jabuti_enters_empty_shell() -> void:
	await t._setup(t._flat_map(40))
	var shell := _spawn_jabuti(t._player.global_position + Vector2(100, 0), 0)
	shell.stomp()
	await t._frames(2)
	for node in _bare_jabutis():
		node.queue_free()
	await t._frames(20)
	var bare := _spawn_bare(t._player.global_position + Vector2(72, 0))
	bare.direction = 1
	bare.x_speed = 8.0
	var walking := await t._wait_for(func() -> bool: return shell.mode == PillBug.Mode.WALK, 120)
	t._check(walking, "a jabuti without a shell jumps into an empty one and walks again")
	t._check(_bare_jabutis().is_empty(), "the shell-less one is gone")

	# A shell upside down is flipped over first.
	await t._setup(t._flat_map(40))
	shell = _spawn_jabuti(t._player.global_position + Vector2(100, 0), 0)
	shell.stomp()
	await t._frames(2)
	for node in _bare_jabutis():
		node.queue_free()
	shell.upside_down = true
	await t._frames(20)
	bare = _spawn_bare(t._player.global_position + Vector2(72, 0))
	bare.direction = 1
	bare.x_speed = 8.0
	var flipped := await t._wait_for(func() -> bool: return not shell.upside_down, 120)
	t._check(flipped and shell.mode == PillBug.Mode.STUNNED, "a shell lying upside down is turned over first")
	walking = await t._wait_for(func() -> bool: return shell.mode == PillBug.Mode.WALK, 150)
	t._check(walking, "and then entered")


func test_bumped_jabuti_climbs_out() -> void:
	await t._setup(t._flat_map(40))
	var shell := _spawn_jabuti(t._player.global_position + Vector2(80, 0), 0)
	shell.bump_from_below(t._player.global_position.x)
	t._check(shell.mode == PillBug.Mode.STUNNED and shell.upside_down and shell.stun_timer == 255,
		"a bumped jabuti hides in its shell upside down")
	t._check(shell.y_speed == -64.0 and shell.x_speed == 8.0, "and hops at 64, 8 away from the capybara")
	var out := await t._wait_for(func() -> bool: return not _bare_jabutis().is_empty(), 520)
	t._check(out, "it climbs out when the stun timer runs out")
	if out:
		var bare: BareJabuti = _bare_jabutis()[0]
		t._check(bare.y_speed < 0.0 and not bare.sliding, "hopping out, not sliding")
		t._check(shell.mode == PillBug.Mode.STUNNED and not shell.is_occupied(), "leaving the shell empty")


func test_kicked_shell_hits_block_from_side() -> void:
	await t._setup(PackedStringArray([
		"#..........#",
		"#..........#",
		"#S.......?.#",
		"############",
	]))
	var shell := _spawn_jabuti(Vector2(5 * TILE, 3 * TILE), 0)
	shell.stomp()
	await t._frames(2)
	for node in _bare_jabutis():
		node.queue_free()
	await t._frames(10)
	var coins := t._player.coins
	shell.kick(1)
	await t._wait_for(func() -> bool: return shell.x_speed < 0.0, 90)
	await t._frames(12)
	t._check(t._level.tile_at(Vector2i(9, 2)) == AsciiLevel.USED, "a sliding shell hits a surprise block from the side")
	t._check(t._player.coins == coins + 1, "and the coin goes to the capybara")


# --- Helpers ----------------------------------------------------------------

## Adds a jabuti; walk_dir 0 makes it stand still.
func _spawn_jabuti(feet: Vector2, walk_dir: int) -> Jabuti:
	var shell: Jabuti = JabutiScene.instantiate()
	t._level.add_child(shell)
	shell.global_position = feet
	if walk_dir == 0:
		shell.walk_speed = 0
	else:
		shell.direction = walk_dir
		shell.x_speed = shell.walk_speed * walk_dir
	return shell


func _spawn_bare(feet: Vector2) -> BareJabuti:
	var bare: BareJabuti = Jabuti.BareJabutiScene.instantiate()
	t._level.add_child(bare)
	bare.global_position = feet
	return bare


func _bare_jabutis() -> Array[BareJabuti]:
	var found: Array[BareJabuti] = []
	for node in t.get_tree().get_nodes_in_group(&"enemies"):
		if node is BareJabuti and not node.is_queued_for_deletion() and node.mode != PillBug.Mode.DEAD:
			found.append(node)
	return found
