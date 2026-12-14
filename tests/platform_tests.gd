extends RefCounted
## Headless tests for moving platforms (MovingPlatform, the original's gray
## falling platform as a preset). Run from physics_tests.gd, whose helpers
## they use.

const ROOM := [
	"#..............................#",
	"#..............................#",
	"#..............................#",
	"#..............................#",
	"#..............................#",
	"#..............................#",
	"#..............................#",
	"#..............................#",
	"#S.............................#",
	"################################",
]

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_falling_platform_speeds()
	await test_bonk_and_sides()
	await test_carrier_moves_while_on()
	await test_rises_when_left()
	await test_sink_then_rise_leaves_room()
	await test_dip_and_bounce_come_back()
	await test_boost_platform()
	test_props_data()
	await test_editor_platform()


## A platform with its top-left at (x, top).
func _platform(x: float, top: float, props: Dictionary) -> MovingPlatform:
	var platform := MovingPlatform.new()
	platform.setup(props)
	t._level.add_child(platform)
	platform.place(Vector2(x + 8.0, top + 16.0))
	return platform


func _drop_on(platform: MovingPlatform, x: float) -> void:
	var p := t._player
	p.global_position = Vector2(x, platform.global_position.y - 20.0)
	p.y_speed = 0.0
	await t._wait_for(func() -> bool: return platform.stood, 60)


## ROM GreyFallingPlat ($03:845B): still until stood on; then 3 (1/16 px a
## frame) for 24 frames, then +2 a frame up to 64. The capybara stands with
## its feet 1 px below its top ($01:B457: Y = sprite Y - $1F).
func test_falling_platform_speeds() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var platform := _platform(64, 64, MovingPlatform.PRESETS[&"falling"])
	await t._frames(30)
	t._check(not platform.moving and platform.global_position.y == 64.0, "the falling platform waits")
	await _drop_on(platform, 96)
	t._check(platform.speed == 3 and platform.moving, "stood on: speed 3 (%d)" % platform.speed)
	t._check(p.global_position.y == platform.global_position.y + 1.0, "feet 1 px below its top (%.1f)" % (p.global_position.y - platform.global_position.y))
	await t._frames(23)
	t._check(platform.speed == 3, "still 3 for 23 more frames (%d)" % platform.speed)
	await t._frames(1)
	t._check(platform.speed == 5, "then +2 a frame (%d)" % platform.speed)
	await t._frames(8)
	var gap := p.global_position.y - platform.global_position.y
	t._check(gap > -4.0 and gap <= 1.0, "the capybara rides it down (%.1f)" % gap)
	await t._frames(32)
	# 63 is still below 64 ($03:8467 CMP #$40), so it ends at 65.
	t._check(platform.speed == 65, "until 64 is passed (%d)" % platform.speed)


## The original's platform is passable from below ($190F bit 0, `$01:B4B4`):
## a jump goes through it and lands on top; walking into it does nothing.
## With `solid_below` on: a rising head gets Y speed 16 and the sides push the
## capybara out to the nearest edge.
func test_bonk_and_sides() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var platform := _platform(64, 96, MovingPlatform.PRESETS[&"falling"])
	p.global_position = Vector2(96, 144)
	await t._frames(2)
	t._input.jump_held = true
	await t._press_jump()
	await t._wait_for(func() -> bool: return platform.moving, 90)
	t._input.jump_held = false
	t._check(platform.moving and p.global_position.y <= 97.0, "a jump goes through it and lands on top (%.1f)" % p.global_position.y)
	await t._setup(PackedStringArray(ROOM))
	p = t._player
	platform = _platform(64, 128, MovingPlatform.PRESETS[&"falling"])
	p.global_position = Vector2(150, 144)
	await t._frames(2)
	t._input.direction = -1
	await t._wait_for(func() -> bool: return p.global_position.x < 100.0, 60)
	t._input.direction = 0
	t._check(p.global_position.x < 100.0, "its sides let the capybara through (%.1f)" % p.global_position.x)
	var props := MovingPlatform.default_props()
	props.solid_below = true
	await t._setup(PackedStringArray(ROOM))
	p = t._player
	platform = _platform(64, 96, props)
	p.global_position = Vector2(96, 144)
	await t._frames(2)
	await t._press_jump()
	await t._wait_for(func() -> bool: return p.y_speed >= 0.0, 30)
	t._check(p.y_speed >= 16.0 or p.global_position.y > 120.0, "solid below: bonked (%.0f)" % p.y_speed)
	t._check(not platform.moving, "a bonk does not start it")
	await t._setup(PackedStringArray(ROOM))
	p = t._player
	platform = _platform(64, 128, props)
	p.global_position = Vector2(150, 144)
	await t._frames(2)
	t._input.direction = -1
	await t._frames(40)
	t._input.direction = 0
	t._check(p.global_position.x >= 64.0 + 64.0 + 5.0, "solid sides: pushed out at the edge (%.1f)" % p.global_position.x)


## While stood on it moves (carrying the capybara along); left, it stops.
func test_carrier_moves_while_on() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var platform := _platform(64, 96, MovingPlatform.PRESETS[&"carrier"])
	await _drop_on(platform, 80)
	var start_x := p.global_position.x
	await t._frames(30)
	t._check(platform.moving and p.global_position.x - start_x > 25.0, "carries the capybara (%.1f px)" % (p.global_position.x - start_x))
	t._check(absf(p.global_position.x - start_x - (platform.global_position.x - 64.0)) < 1.5, "at the platform's pace")
	await t._press_jump()
	await t._frames(3)
	t._check(not platform.moving, "stops once left")


func test_rises_when_left() -> void:
	await t._setup(PackedStringArray(ROOM))
	var platform := _platform(64, 96, MovingPlatform.PRESETS[&"rise_on_leave"])
	await _drop_on(platform, 80)
	await t._frames(10)
	t._check(not platform.moving and platform.global_position.y == 96.0, "still while stood on")
	await t._press_jump()
	await t._frames(20)
	t._check(platform.moving and platform.global_position.y < 96.0, "rises once left (%.0f)" % platform.global_position.y)


func test_sink_then_rise_leaves_room() -> void:
	await t._setup(PackedStringArray(ROOM))
	var platform := _platform(64, 96, MovingPlatform.PRESETS[&"sink_rise"])
	var id := platform.get_instance_id()
	await _drop_on(platform, 80)
	var lowest := platform.global_position.y
	for i in 60:
		await t._frames(1)
		lowest = maxf(lowest, platform.global_position.y)
	t._check(lowest == 96.0 + 31.0, "sinks 31 px (%.0f)" % lowest)
	await t._wait_for(func() -> bool: return not is_instance_valid(instance_from_id(id)), 600)
	t._check(not is_instance_valid(instance_from_id(id)), "rises away and disappears above the room")


## "Comes back": a dip when landed on ends in the placed spot, ready to
## start again.
func test_dip_and_bounce_come_back() -> void:
	await t._setup(PackedStringArray(ROOM))
	var props := MovingPlatform.default_props()
	props.merge({"width": 3, "speed": 16, "accel": -2, "max_speed": 32, "delay": 0, "home": true}, true)
	var platform := _platform(64, 96, props)
	await _drop_on(platform, 80)
	var lowest := platform.global_position.y
	for i in 40:
		await t._frames(1)
		lowest = maxf(lowest, platform.global_position.y)
	t._check(lowest > 98.0 and lowest < 112.0 and platform.global_position.y == 96.0 and not platform.moving,
		"dips (%.0f) and comes back to its spot (%.0f)" % [lowest, platform.global_position.y])
	t._check(absf(t._player.global_position.y - 97.0) < 0.5, "the capybara still stands on it")
	await t._frames(30)
	t._check(not platform.moving, "it does not dip again while stood on")



## Boost platform (community sprite, behavior reference): rests 2 px above
## its spot and dips 2 px when stood on; left, it rises at 40 for 20 frames,
## then +2 a frame (max 48 falling) until it snaps back in place. The plain
## one does not jump again in the air; the gold one does.
func test_boost_platform() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var platform := _platform(64, 96, MovingPlatform.PRESETS[&"boost"])
	t._check(platform.global_position.y == 94.0, "rests 2 px above its spot (%.0f)" % platform.global_position.y)
	await _drop_on(platform, 80)
	await t._frames(1)
	t._check(platform.global_position.y == 96.0 and not platform.moving, "dips 2 px when stood on (%.0f)" % platform.global_position.y)
	t._input.jump_held = true
	t._input.jump_pressed = true
	await t._wait_for(func() -> bool: return platform.moving, 10)
	t._input.jump_pressed = false
	await t._frames(20)
	t._check(platform.global_position.y == 96.0 - 50.0 and platform.speed == 40, "20 frames at 40 (%.1f, %d)" % [platform.global_position.y, platform.speed])
	await t._frames(1)
	t._check(platform.speed == 38, "then 2 less a frame (%d)" % platform.speed)
	t._input.jump_held = false
	p.global_position = Vector2(300, 144)  # Away, so it does not land on it again.
	await t._wait_for(func() -> bool: return not platform.moving, 120)
	t._check(platform.global_position.y == 94.0 and platform.speed == 0, "snaps back in place (%.0f)" % platform.global_position.y)
	await t._setup(PackedStringArray(ROOM))
	p = t._player
	platform = _platform(64, 96, MovingPlatform.PRESETS[&"boost_gold"])
	await _drop_on(platform, 80)
	await t._press_jump()
	await t._wait_for(func() -> bool: return platform.moving, 10)
	await t._frames(26)
	p.global_position = Vector2(80, platform.global_position.y - 2.0)
	p.y_speed = 0.0
	await t._wait_for(func() -> bool: return platform.stood, 10)
	var speed_before := platform.speed
	await t._press_jump()
	await t._wait_for(func() -> bool: return not platform.stood, 10)
	await t._frames(1)
	t._check(platform.speed == 40 and speed_before != 40, "gold: jumps again when left in the air (%d -> %d)" % [speed_before, platform.speed])
	await t._setup(PackedStringArray(ROOM))
	platform = _platform(64, 32, MovingPlatform.PRESETS[&"boost_gold"])
	await _drop_on(platform, 80)
	await t._press_jump()
	await t._wait_for(func() -> bool: return platform.moving, 10)
	await t._wait_for(func() -> bool: return platform.stood, 120)
	var stays := true
	for i in 120:
		await t._frames(1)
		stays = stays and platform.stood
	# Back in place with the capybara on it, it dips again (30 + 2).
	t._check(stays and not platform.moving and platform.global_position.y == 32.0,
		"gold: standing still rides it back down without a new boost (%.0f)" % platform.global_position.y)


func test_props_data() -> void:
	var props := MovingPlatform.clean_props({"width": 99, "start": "nope", "dir": "up", "speed": -500, "delay": 30})
	t._check(props.width == MovingPlatform.MAX_WIDTH and props.start == &"stood_on" and props.dir == &"up", "platform props are cleaned")
	t._check(props.speed == -MovingPlatform.MAX_SPEED and props.delay == 30, "speeds are clamped")
	var level := LevelData.new()
	var room := RoomData.from_ascii(PackedStringArray(ROOM))
	room.id = "main"
	room.add_sprite(&"base:platform", Vector2i(4, 5), 0, MovingPlatform.PRESETS[&"sink_rise"].duplicate())
	level.add_room(room)
	var errors: Array[String] = []
	var back := LevelFormat.from_json(LevelFormat.to_json(level), errors)
	t._check(errors.is_empty() and back != null, "a level with a platform reads back (%s)" % [errors])
	if back != null:
		var sprite: Dictionary = back.rooms[room.id].sprites[0]
		t._check(sprite.get("props") == MovingPlatform.PRESETS[&"sink_rise"], "its properties survive")


func test_editor_platform() -> void:
	EditorSession.level = null
	var editor: LevelEditor = preload("res://scenes/editor/level_editor.tscn").instantiate()
	t.add_child(editor)
	await t._frames(1)
	editor.select_sprite(&"base:platform")
	var asked: Array = []
	editor.platform_requested.connect(func(cell: Vector2i) -> void: asked.append(cell))
	editor.paint(Vector2i(3, 3))
	t._check(asked == [Vector2i(3, 3)] and editor.room.sprites[0].props == MovingPlatform.default_props(), "placing a platform asks for its properties")
	var props := MovingPlatform.PRESETS[&"carrier"].duplicate()
	editor.set_platform(Vector2i(3, 3), props)
	t._check(editor.room.sprites[0].props == props, "the properties are set")
	editor.undo()
	t._check(editor.room.sprites[0].props == MovingPlatform.default_props(), "and undone in one step")
	editor.paint(Vector2i(3, 3))
	t._check(asked.size() == 2 and editor.room.sprites.size() == 1, "clicking it again asks again")
	editor.queue_free()
	EditorSession.level = null
