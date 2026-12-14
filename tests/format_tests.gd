extends RefCounted
## Headless tests for the level file format (LevelFormat, RoomData): round
## trips keep everything, and damaged or hostile files never load. Run from
## physics_tests.gd.

const ALL_BLOCKS := [
	"#B=_?GPKATUophvtVw/\\I1234",
	"D.M,|:;()...........",
	"S.E.J.F.............",
]

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	test_round_trip_keeps_everything()
	test_rejects_damaged_files()
	test_reads_version_1()
	await test_test_room_loads()


func _sample_level() -> LevelData:
	var room := RoomData.from_ascii(PackedStringArray(ALL_BLOCKS))
	room.id = "main"
	room.midway = Vector2(40, 32)
	room.set_props(Vector2i(20, 0), {"text": "Olá"})
	room.set_block(Vector2i(20, 0), &"base:message")
	var link := {"room": "main", "pipe": 1, "enter": true}
	room.objects.append({"type": &"base:pipe", "cell": Vector2i(14, 1), "dir": 0, "length": 2, "id": 1, "label": "A", "link": link})
	room.add_sprite(&"base:quero_quero", Vector2i(3, 1), 1)
	var bonus := RoomData.from_ascii(PackedStringArray(["S..", "###"]))
	bonus.id = "bonus"
	bonus.entrance_type = 4
	room.exits[0] = {"room": "bonus", "position": Vector2.ZERO, "type": 0}
	var level := LevelData.new()
	level.name = "Sample"
	level.author = "Tester"
	level.time = 300
	level.options = {"coyote_frames": 3, "keep_dismount_speed": true}
	level.add_room(room)
	level.add_room(bonus)
	return level


func test_round_trip_keeps_everything() -> void:
	var level := _sample_level()
	var errors: Array[String] = []
	var back := LevelFormat.from_json(LevelFormat.to_json(level), errors)
	t._check(back != null and errors.is_empty(), "a saved level loads again (%s)" % "; ".join(errors))
	if back == null:
		return
	var a := level.first_room()
	var b := back.first_room()
	var same_blocks := a.width == b.width and a.height == b.height
	for y in a.height:
		for x in a.width:
			same_blocks = same_blocks and a.block_at(Vector2i(x, y)) == b.block_at(Vector2i(x, y))
	t._check(same_blocks, "every block survives the round trip")
	t._check(a.block_at(Vector2i(0, 2)) == &"base:big_coin_bottom", "a big coin fills the cell below it")
	t._check(b.sprites == a.sprites and b.sprites.size() == 4, "sprites keep type, cell and extra (%d)" % b.sprites.size())
	t._check(b.entrance == a.entrance and b.midway == a.midway and back.time == 300, "entrance, midway and time survive")
	t._check(b.props == a.props and b.prop(Vector2i(20, 0), "text") == "Olá" and back.options == level.options, "block properties and options survive")
	t._check(b.objects == a.objects and b.prop(Vector2i(5, 0), "content") == &"base:guava", "objects survive, old surprise blocks hold their item")
	var ramp: bool = b.block_at(Vector2i(19, 0)) == &"base:triangle" and b.prop(Vector2i(19, 0), "flip") == true
	t._check(ramp and b.block_at(Vector2i(18, 0)) == &"base:triangle", "old ramps become one ramp, flipped or not")
	t._check(b.exits[0].room == "bonus" and back.room("bonus").entrance_type == 4, "exits and entrance types survive")
	t._check(back.name == "Sample" and back.author == "Tester" and back.start_room == "main", "name, author and start room survive")


func test_rejects_damaged_files() -> void:
	var good := LevelFormat.to_dict(_sample_level())
	var cases := {
		"not JSON": "{",
		"another kind of file": JSON.stringify({"format": "other"}),
		"a newer version": _changed(good, func(d: Dictionary) -> void: d.version = LevelFormat.VERSION + 1),
		"an unknown block": _changed(good, func(d: Dictionary) -> void: d.rooms[0].palette.append("evil:block")),
		"layer 1 too short": _changed(good, func(d: Dictionary) -> void: d.rooms[0].layer1.resize(2)),
		"a cell past the palette": _changed(good, func(d: Dictionary) -> void: d.rooms[0].layer1[1] = 999),
		"a sprite outside the room": _changed(good, func(d: Dictionary) -> void: d.rooms[0].sprites[0].x = 9999),
		"an unknown sprite": _changed(good, func(d: Dictionary) -> void: d.rooms[0].sprites[0].type = "evil:sprite"),
		"a pipe linked to a missing room": _changed(good, func(d: Dictionary) -> void: d.rooms[0].objects[0].link.room = "nowhere"),
		"an exit to a missing room": _changed(good, func(d: Dictionary) -> void: d.rooms[0].exits[0].room = "nowhere"),
		"a huge room": _changed(good, func(d: Dictionary) -> void: d.rooms[0].width = 100000),
		"a missing start room": _changed(good, func(d: Dictionary) -> void: d.start_room = "nowhere"),
		"a non-number option": _changed(good, func(d: Dictionary) -> void: d.options.script = {"code": "x"}),
		"an unknown block content": _changed(good, func(d: Dictionary) -> void: d.rooms[0].props[0].content = "evil:item"),
		"a pipe outside the room": _changed(good, func(d: Dictionary) -> void: d.rooms[0].objects[0].length = 200),
		"an old block id in version 2": _changed(good, func(d: Dictionary) -> void: d.rooms[0].palette.append("base:surprise_kite")),
	}
	for what: String in cases:
		var errors: Array[String] = []
		var level := LevelFormat.from_json(cases[what], errors)
		t._check(level == null and not errors.is_empty(), "a file with %s does not load" % what)


## Version 1 files: one block id per variation and a list of message texts.
func test_reads_version_1() -> void:
	var data := {
		"format": "capivara-level", "version": 1, "start_room": "main",
		"rooms": [{
			"id": "main", "width": 3, "height": 1,
			"palette": ["", "base:message_2", "base:surprise_kite"],
			"layer1": [1, 1, 1, 2, 1, 0],
			"messages": ["first", "second"],
		}],
	}
	var errors: Array[String] = []
	var level := LevelFormat.from_json(JSON.stringify(data), errors)
	var room := level.first_room() if level != null else null
	var ok: bool = room != null and room.block_at(Vector2i(0, 0)) == &"base:message" and room.prop(Vector2i(0, 0), "text") == "second"
	t._check(ok and room.prop(Vector2i(1, 0), "content") == &"base:kite", "version 1 files load with their messages and items (%s)" % "; ".join(errors))


func _changed(data: Dictionary, change: Callable) -> String:
	var copy: Dictionary = data.duplicate(true)
	change.call(copy)
	return JSON.stringify(copy)


## The game's own test room is a level file now and builds like before.
func test_test_room_loads() -> void:
	var errors: Array[String] = []
	var level := LevelFormat.load_file("res://levels/test_room.json", errors)
	t._check(level != null, "the test room file loads (%s)" % "; ".join(errors))
	if level == null:
		return
	var room := level.first_room()
	await t._setup(PackedStringArray(["#S#"]), false)
	t._level.load_room(room)
	t._check(t._level.spawn_position == room.entrance and room.entrance != Vector2.ZERO, "the capybara starts at the room's entrance")
	var surprise := t._level.get_used_cells_by_id(AsciiLevel.SOURCE_ID, AsciiLevel.SURPRISE).size()
	t._check(surprise == 5 and room.sprites.size() == 8, "its blocks and sprites are all there (%d surprise blocks, %d sprites)" % [surprise, room.sprites.size()])
