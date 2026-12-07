extends RefCounted
## Headless tests for jump input timing and the carried-object turn pose.
## Run from physics_tests.gd, whose helpers they use.

const DROP := [
	"#....#",
	"#.S..#",
	"#....#",
	"#....#",
	"#....#",
	"#....#",
	"######",
]

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_jump_only_on_new_press_while_standing()
	await test_no_jump_after_leaving_ledge()
	await test_turn_with_item_shows_front_pose()
	await test_turning_pose_centers_item()
	await test_kick_during_front_pose()
	await test_ember_lives_until_it_leaves_the_screen()
	await test_spin_break_bounces()
	await test_block_hit_throws_item_up()
	await test_p_jump_keeps_p_speed()


## The original jumps only on a press made while standing (ROM $00:D5F2), so
## a press just before landing, held through the landing, does not jump again.
func test_jump_only_on_new_press_while_standing() -> void:
	# Dry run: find the frame the capybara lands on.
	await t._setup(PackedStringArray(DROP), false)
	var landing_frame := -1
	for i in 120:
		await t._frames(1)
		if t._player.is_on_floor():
			landing_frame = i
			break
	t._check(landing_frame > 5, "capybara falls and lands (frame %d)" % landing_frame)

	for early: int in [1, 3]:
		await t._setup(PackedStringArray(DROP), false)
		await t._frames(landing_frame - early)
		t._input.jump_held = true
		await t._press_jump()
		var jumped := false
		for i in 15:
			await t._frames(1)
			if t._player.y_speed < 0.0:
				jumped = true
		t._input.jump_held = false
		t._check(not jumped and t._player.is_on_floor(),
				"jump pressed %d frame(s) before landing and held does not jump on landing" % early)

	# A press on the first frame standing jumps right away.
	await t._setup(PackedStringArray(DROP), false)
	await t._frames(landing_frame + 1)
	await t._press_jump()
	t._check(t._player.y_speed < 0.0, "jump pressed on the first frame on the ground jumps")


func test_no_jump_after_leaving_ledge() -> void:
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
	await t._setup(ledge)
	t._input.direction = 1
	var left_ground := false
	for i in 120:
		await t._frames(1)
		if not t._player.is_on_floor():
			left_ground = true
			break
	t._check(left_ground, "capybara walked off the ledge")
	await t._press_jump()
	t._check(t._player.y_speed >= 0.0, "no jump right after walking off a ledge (no coyote time)")
	t._input.direction = 0


## Carried object X offset from the capybara's frame-start position.
func _carry_offset(bug: PillBug) -> float:
	return bug.global_position.x - t._player._frame_start_pos.x


func _grab_curled_bug() -> PillBug:
	var bug := t._spawn_bug(t._player.global_position + Vector2(10, 0), 0)
	bug.stomp()
	t._input.run_held = true
	await t._wait_for(func() -> bool: return t._player.carried == bug, 30)
	await t._frames(3)
	return bug


## ROM $00:D6DB / $01:A0B1: a turn while carrying starts an 8-frame front pose;
## the item sits 4 px on the old side for 4 frames, then 4 px on the new side,
## then back to 11 px in front. No turn is possible during the pose.
func test_turn_with_item_shows_front_pose() -> void:
	await t._setup(t._flat_map(30))
	var bug := await _grab_curled_bug()
	t._check(t._player.carried == bug, "picked up the pill bug for the turn test")
	t._check(_carry_offset(bug) == 11.0, "carried item sits 11 px in front (got %.1f)" % _carry_offset(bug))
	t._input.direction = -1
	var offsets: Array[float] = []
	for i in 10:
		await t._frames(1)
		offsets.append(_carry_offset(bug))
	var expected: Array[float] = [4.0, 4.0, 4.0, 4.0, -4.0, -4.0, -4.0, -4.0, -11.0, -11.0]
	t._check(offsets == expected, "front pose offsets 4,4,4,4,-4,-4,-4,-4,-11 (got %s)" % [offsets])
	# A turn back during the pose is ignored.
	t._input.direction = 1
	await t._frames(1)
	t._input.direction = -1
	await t._frames(1)
	t._check(t._player.facing == 1 and t._player._face_screen_timer == 7, "front pose started again")
	t._input.direction = 1
	await t._frames(1)
	t._check(t._player.facing == 1, "the turn back during the front pose is ignored")
	t._input.direction = 0
	t._input.run_held = false
	await t._frames(1)


## While a direction is held against the speed the item is centered
## (ROM $01:A0CD: turning pose -> offset 0), on the ground and in the air.
func test_turning_pose_centers_item() -> void:
	for airborne: bool in [false, true]:
		await t._setup(t._flat_map(40))
		var bug := await _grab_curled_bug()
		t._input.direction = 1
		await t._frames(40)
		if airborne:
			t._input.jump_held = true
			await t._press_jump()
			await t._frames(3)
		t._input.direction = -1
		await t._frames(2)
		var centered := _carry_offset(bug) == 0.0 and t._player.x_raw > 0
		t._check(centered, "item centered while turning around %s (offset %.1f)" % [
				"in the air" if airborne else "on the ground", _carry_offset(bug)])
		var ended := await t._wait_for(func() -> bool: return t._player.x_raw <= 0, 40)
		await t._frames(10)
		t._check(ended and _carry_offset(bug) == -11.0,
				"item back in front after the turn (offset %.1f)" % _carry_offset(bug))
		t._input.direction = 0
		t._input.jump_held = false
		t._input.run_held = false
		await t._frames(1)


## A kick during the front pose leaves the item where it was held, next to the
## capybara's center (ROM $01:A00D skips the carry position on release).
func test_kick_during_front_pose() -> void:
	await t._setup(t._flat_map(30))
	var bug := await _grab_curled_bug()
	t._input.direction = -1
	await t._frames(5)
	var held_x := bug.global_position.x
	var held_offset := _carry_offset(bug)
	t._input.direction = 0
	t._input.run_held = false
	await t._frames(1)
	t._check(bug.mode == PillBug.Mode.STUNNED and bug.x_speed < 0.0,
			"releasing during the front pose kicks toward the new facing")
	# In tests enemies run before the capybara, so the bug has not moved yet.
	t._check(absf(held_offset) == 4.0 and bug.global_position.x == held_x,
			"kicked from 4 px off center (held %.1f, now %.1f from there)" % [held_offset, bug.global_position.x - held_x])


## Embers are erased when they leave the screen (ROM $02:A1A7), not at a fixed
## distance from the capybara: with the camera stopped at the level's left edge
## an ember shot from there crosses the whole screen.
func test_ember_lives_until_it_leaves_the_screen() -> void:
	await t._setup(t._flat_map(40))
	# A camera stopped at the level's left edge.
	var camera := Camera2D.new()
	camera.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	t.add_child(camera)
	camera.make_current()
	await t._frames(1)
	t._player.set_power(Capybara.Power.PEPPER)
	t._input.run_pressed = true
	await t._frames(1)
	var embers := t._player._my_embers()
	t._check(embers.size() == 1, "shot an ember for the screen test")
	if embers.is_empty():
		camera.queue_free()
		return
	var id := embers[0].get_instance_id()
	var screen_w := t.get_viewport().get_visible_rect().size.x
	var last_x := 0.0
	for i in 200:
		var ember := instance_from_id(id) as Ember
		if ember == null or ember.is_queued_for_deletion():
			break
		last_x = ember.global_position.x
		await t._frames(1)
	camera.queue_free()
	var left_edge := last_x - Ember.SIZE.x / 2.0
	t._check(left_edge < screen_w and left_edge + 3.0 >= screen_w,
			"ember erased only as it leaves the screen (last left edge %.1f, screen %.0f)" % [left_edge, screen_w])


## Breaking a spinner block with a spin jump gives a small hop (Y speed -48,
## ROM $02:876F) and keeps the spin; a stack is broken one hop at a time.
func test_spin_break_bounces() -> void:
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
	await t._setup(room, false)
	t._player.set_power(Capybara.Power.BIG)
	t._player.is_spinning = true
	var first := Vector2i(4, 3)
	var broke := await t._wait_for(func() -> bool: return t._level.tile_at(first) == Vector2i(-1, -1), 60)
	t._check(broke and t._player.y_speed == -48.0 and t._player.is_spinning,
			"breaking a spinner block hops up at 48 and keeps spinning (y speed %.1f)" % t._player.y_speed)
	var landed := await t._wait_for(func() -> bool: return t._player.is_on_floor() and t._player.y_speed == 0.0, 120)
	t._check(landed and t._level.tile_at(Vector2i(4, 4)) == Vector2i(-1, -1)
			and absf(t._player.global_position.y - 7 * PhysicsTests.TILE) < 1.0,
			"the spin breaks the whole stack and lands on the ground (y %.1f)" % t._player.global_position.y)


## A block hit under an item throws it up at 64 and away from the capybara
## (ROM $02:94A2); the pepper only hops straight up.
func test_block_hit_throws_item_up() -> void:
	var cell := Vector2i(4, 2)
	for case: Array in [[PowerItem.Kind.GUAVA, 8.0, 1], [PowerItem.Kind.GUAVA, -8.0, -1], [PowerItem.Kind.PEPPER, 3.0, 1]]:
		await t._setup(t._block_room("T"))
		t._input.jump_held = true
		await t._press_jump()
		var hit := await t._wait_for(func() -> bool: return t._level._quakes.has(cell), 40)
		t._input.jump_held = false
		var item := PowerItem.new()
		item.kind = case[0]
		item.direction = -case[2]  # Walking toward the capybara.
		t._level.add_child(item)
		item.global_position = Vector2(t._player.global_position.x + case[1], 2 * PhysicsTests.TILE)
		var hopped := await t._wait_for(func() -> bool: return item.y_speed < -40.0, 8)
		var name := "guava" if case[0] == PowerItem.Kind.GUAVA else "pepper"
		t._check(hit and hopped and item.direction == case[2],
				"%s %+.0f px from the capybara is thrown up and away (dir %d, y %.1f)" % [name, case[1], item.direction, item.y_speed])
		if case[0] == PowerItem.Kind.PEPPER:
			var x0 := item.global_position.x
			await t._frames(3)
			t._check(item.global_position.x == x0, "the pepper does not move sideways after the hop")
		item.queue_free()


## A jump started at full P-speed keeps the meter full and the sprint cap in the
## air while run and a direction are held (ROM `$72` = 0x0C, `$00:D713`). If run
## lets go for a moment, the meter refills in the air as soon as the speed is 35
## or more again, and the capybara speeds back up to 48 before landing.
func test_p_jump_keeps_p_speed() -> void:
	await t._setup(t._flat_map(400))
	t._input.direction = 1
	t._input.run_held = true
	await t._frames(200)
	t._input.jump_held = true
	await t._press_jump()
	var low := 99
	for i in 30:
		await t._frames(1)
		low = mini(low, absi(PlayerPhysics.whole_speed(t._player.x_raw)))
	t._check(low >= 47 and t._player.is_p_speed(), "P-jump holds P-speed (lowest %d)" % low)
	t._input.run_held = false
	await t._frames(9)
	t._input.run_held = true
	await t._frames(5)
	t._check(t._player.is_p_speed() and not t._player.is_on_floor(),
			"meter refills in the air (meter %d)" % t._player.p_meter)
	await t._frames(9)
	var speed := absi(PlayerPhysics.whole_speed(t._player.x_raw))
	t._check(speed >= 47 and not t._player.is_on_floor(), "back to P-speed in the air (speed %d)" % speed)
