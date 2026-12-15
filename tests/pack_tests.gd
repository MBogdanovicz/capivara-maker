extends RefCounted
## Headless tests for packs (PackData, PackFormat, OverworldMap) and the
## editor's pack window. Run from physics_tests.gd, whose helpers they use.

const EditorScene := preload("res://scenes/editor/level_editor.tscn")
const SAVE_NAME := "zz pack test"

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	test_round_trip()
	test_bad_packs()
	test_level_list()
	test_map_resize()
	await test_editor()


func _pack() -> PackData:
	var first := LevelEditor.blank_level()
	first.name = "Hills"
	var pack := PackData.from_level(first)
	var second := LevelEditor.blank_level()
	second.name = "Castle"
	pack.add_level(second)
	pack.flags = {"yellow_switch": false}
	pack.options = {"save_always": true}
	var sub := OverworldMap.new()
	sub.id = "sub1"
	sub.resize(16, 12)
	pack.maps.append(sub)
	var main := pack.maps[0]
	main.cells[5] = 3
	main.spots.append({"x": 1, "y": 2, "model": "start"})
	main.spots.append({"x": 4, "y": 2, "model": "level", "level": "1"})
	main.spots.append({"x": 8, "y": 2, "model": "castle", "level": "2"})
	main.spots.append({"x": 8, "y": 6, "model": "pipe", "target": "sub1"})
	return pack


func test_round_trip() -> void:
	var errors: Array[String] = []
	var back := PackFormat.from_json(PackFormat.to_json(_pack()), errors)
	t._check(back != null, "a pack is saved and loaded (%s)" % ", ".join(errors))
	if back == null:
		return
	t._check(back.name == "Hills" and back.levels.keys() == ["1", "2"], "with its levels in order")
	t._check((back.levels["2"] as LevelData).name == "Castle", "each level whole")
	t._check(back.flags == {"yellow_switch": false} and back.options == {"save_always": true}, "with flags and options")
	t._check(back.maps.size() == 2 and back.map("sub1").width == 16 and back.map("sub1").height == 12, "with the main map and a submap")
	var main := back.maps[0]
	t._check(main.cells[5] == 3 and main.spots.size() == 4, "the map keeps tiles and spots")
	t._check(main.spot_at(Vector2i(8, 2)).get("level") == "2" and main.spot_at(Vector2i(8, 6)).get("target") == "sub1", "spots keep their level or target map")
	var alone := back.level_alone("1")
	t._check(alone != null and alone != back.levels["1"] and alone.name == "Hills", "a level of the pack can be taken out to play alone")


func test_bad_packs() -> void:
	var cases := {
		"not a pack": {"format": "capivara-level"},
		"newer version": _with(func(d: Dictionary) -> void: d.version = PackFormat.VERSION + 1),
		"no maps": _with(func(d: Dictionary) -> void: d.maps = []),
		"too many maps": _with(func(d: Dictionary) -> void:
			for i in PackData.MAX_MAPS:
				var extra: Dictionary = d.maps[1].duplicate(true)
				extra.id = "x%d" % i
				d.maps.append(extra)),
		"spot opens a missing level": _with(func(d: Dictionary) -> void: d.maps[0].spots[1].level = "9"),
		"pipe to a missing map": _with(func(d: Dictionary) -> void: d.maps[0].spots[3].target = "nowhere"),
		"spot outside the map": _with(func(d: Dictionary) -> void: d.maps[0].spots[0].x = 99),
		"two spots on one cell": _with(func(d: Dictionary) -> void: d.maps[0].spots[1].x = 1),
		"damaged tiles": _with(func(d: Dictionary) -> void: d.maps[0].cells = [5, 0]),
		"broken level": _with(func(d: Dictionary) -> void: d.levels[0].level.rooms = []),
		"same level id twice": _with(func(d: Dictionary) -> void: d.levels[1].id = "1"),
		"bad flag": _with(func(d: Dictionary) -> void: d.flags = {"": true}),
	}
	for what: String in cases:
		var errors: Array[String] = []
		t._check(PackFormat.from_dict(cases[what], errors) == null and not errors.is_empty(), "a pack with %s is refused" % what)


func _with(change: Callable) -> Dictionary:
	var data: Dictionary = JSON.parse_string(PackFormat.to_json(_pack()))
	change.call(data)
	return data


func test_level_list() -> void:
	var pack := _pack()
	var third := LevelEditor.blank_level()
	var id := pack.add_level(third)
	t._check(id == "3" and pack.id_of(third) == "3", "a new level gets the next free id")
	pack.move_level("3", -1)
	t._check(pack.levels.keys() == ["1", "3", "2"], "levels move up and down the list")
	pack.move_level("1", -1)
	t._check(pack.levels.keys() == ["1", "3", "2"], "the first level cannot move up")
	pack.remove_level("2")
	t._check(not pack.levels.has("2") and pack.maps[0].spot_at(Vector2i(8, 2)).is_empty(), "removing a level removes its map spots")
	t._check(pack.add_level(LevelEditor.blank_level()) == "2", "its id is free again")


func test_map_resize() -> void:
	var map := OverworldMap.new()
	t._check(map.width == 32 and map.height == 32 and map.cells.size() == 1024, "a new map is 32x32 tiles")
	map.cells[2 * 32 + 3] = 7
	map.spots.append({"x": 30, "y": 1, "model": "start"})
	map.resize(20, 40)
	t._check(map.cells.size() == 800 and map.cells[2 * 20 + 3] == 7, "resizing keeps the tiles in place")
	t._check(map.spots.is_empty(), "spots left outside are dropped")
	map.resize(1, 999)
	t._check(map.width == OverworldMap.MIN_SIZE and map.height == OverworldMap.MAX_SIZE, "sizes stay within limits")


func test_editor() -> void:
	EditorSession.level = null
	EditorSession.pack = null
	EditorSession.pack_level = ""
	var editor: LevelEditor = EditorScene.instantiate()
	t.add_child(editor)
	await t._frames(1)
	var windows := editor.find_children("*", "PackWindow", true, false)
	t._check(windows.size() == 1, "the editor has a pack window")
	if windows.size() != 1:
		editor.queue_free()
		return
	var window: PackWindow = windows[0]
	window.open()
	var first := editor.level
	window._add_level()
	t._check(EditorSession.in_pack() and EditorSession.pack.levels.values() == [first], "Add this level puts the open level in a new pack")
	window._add_level()
	t._check(EditorSession.pack.levels.size() == 2 and editor.level != first and EditorSession.pack_level == "2", "then New level adds a blank level and opens it")
	editor.edit_level(func() -> void: editor.level.name = "Second")
	editor.select_block(&"base:ground")
	editor.paint(Vector2i(3, 3))
	window._list.select(0)
	window._edit_selected()
	var kept: bool = (EditorSession.pack.levels["2"] as LevelData).first_room().block_at(Vector2i(3, 3)) == &"base:ground"
	t._check(kept, "blocks placed after a whole-level change stay in the pack's level")
	t._check(editor.level == first and EditorSession.pack_level == "1", "picking a level of the pack edits it")
	t._check(EditorSession.pack_dirty, "the change to the other level waits in the pack")
	window._name.text = SAVE_NAME
	window._rename(SAVE_NAME)
	t._check(window.save() and not EditorSession.dirty and not EditorSession.pack_dirty, "saving saves the pack")
	var errors: Array[String] = []
	var back := PackFormat.load_file(EditorSession.pack_path(SAVE_NAME), errors)
	t._check(back != null and (back.levels["2"] as LevelData).name == "Second", "with every level's changes")
	editor.new_level()
	t._check(not EditorSession.in_pack() and EditorSession.pack != null, "a new level is not in the pack, which stays open")
	window._open_pack(SAVE_NAME)
	t._check(EditorSession.pack_level == "1" and EditorSession.pack_file == SAVE_NAME, "opening a pack edits its first level")
	var panel: EditorPanel = editor.find_children("*", "EditorPanel", true, false)[0]
	panel._show_open()
	panel._open_window.hide()
	var listed := -1
	for index in panel._open_list.item_count:
		if panel._open_list.get_item_metadata(index) is Dictionary and panel._open_list.get_item_metadata(index).level == "2":
			listed = index
	t._check(listed >= 0, "the Open list shows the pack's levels")
	if listed >= 0:
		panel._open_list.select(listed)
		panel._open_selected()
	t._check(EditorSession.pack_level == "2" and editor.level.name == "Second", "and opening one edits the pack's copy")
	window._list.select(1)
	window._after_confirm = Callable()
	window._ask_remove()
	window._confirm.hide()
	window._after_confirm.call()
	t._check(EditorSession.pack.levels.keys() == ["1"], "a level can be removed from the pack")
	window.hide()
	DirAccess.remove_absolute(EditorSession.pack_path(SAVE_NAME))
	EditorSession.pack = null
	EditorSession.pack_level = ""
	EditorSession.pack_dirty = false
	editor.queue_free()
	await t._frames(1)
