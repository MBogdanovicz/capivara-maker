extends RefCounted
## Headless tests for the overworld map editor (MapEditor) and travel between
## maps. Run from physics_tests.gd, whose helpers they use.

const MapScene := preload("res://scenes/editor/map_editor.tscn")

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_editor()
	test_travel()


func _pack(count: int) -> PackData:
	var pack := PackData.new()
	for i in count:
		var level := LevelEditor.blank_level()
		level.name = "Level %d" % (i + 1)
		pack.add_level(level)
	return pack


func test_editor() -> void:
	EditorSession.pack = _pack(3)
	EditorSession.pack_dirty = false
	var editor: MapEditor = MapScene.instantiate()
	t.add_child(editor)
	await t._frames(1)
	var map := editor.map
	t._check(map.spots.size() == 4 and EditorSession.pack_dirty, "an empty main map starts from the ready-made layout")
	t._check(editor.find_children("*", "MapEditorPanel", true, false).size() == 1, "the map editor has its panel")
	editor.select_tile(1)
	editor.paint(Vector2i(0, 0))
	t._check(map.cells[0] == 1, "terrain paints")
	editor.paint(Vector2i(0, 0), true)
	t._check(map.cells[0] == 0, "and erases back to grass")
	editor.select_tool(MapEditor.Tool.PATH)
	editor.begin_stroke(false)
	for x in range(3, 6):
		editor.stroke_to(Vector2i(x, 5))
	editor.end_stroke()
	t._check(map.walkable(Vector2i(3, 5)) and map.walkable(Vector2i(5, 5)), "a dragged path is one stroke")
	editor.undo()
	t._check(not map.walkable(Vector2i(4, 5)), "undo takes the whole stroke back")
	editor.redo()
	t._check(map.walkable(Vector2i(4, 5)), "redo puts it again")
	var level_count := map.spots.size()
	editor.select_model(&"castle")
	editor.paint(Vector2i(6, 5))
	var castle := map.spot_at(Vector2i(6, 5))
	t._check(map.spots.size() == level_count + 1 and castle.model == "castle" and castle.level == "1", "a castle spot opens a level")
	t._check(editor.selected == Vector2i(6, 5), "a new spot is selected")
	editor.set_spot_level("3")
	t._check(map.spot_at(Vector2i(6, 5)).level == "3", "its level can be changed")
	editor.select_model(&"start")
	editor.paint(Vector2i(2, 5))
	var starts := map.spots.filter(func(s: Dictionary) -> bool: return s.model == "start")
	t._check(starts.size() == 1 and starts[0].x == 2, "there is only one start")
	t._check(editor.add_map() and editor.map != map and EditorSession.pack.maps.size() == 2, "a submap is added and shown")
	var sub := editor.map
	editor.resize_map(12, 10)
	t._check(sub.width == 12 and sub.height == 10, "a map can be resized")
	editor.select_model(&"pipe")
	editor.paint(Vector2i(3, 3))
	editor.set_spot_target("main")
	t._check(sub.spot_at(Vector2i(3, 3)).target == "main", "a pipe leads to another map")
	editor.show_map("main")
	editor.select_model(&"pipe")
	editor.paint(Vector2i(7, 5))
	editor.set_spot_target(sub.id)
	editor.show_map(sub.id)
	t._check(editor.remove_map() and EditorSession.pack.maps.size() == 1, "a submap can be removed")
	t._check(map.spot_at(Vector2i(7, 5)).target == "", "pipes to it lead nowhere")
	t._check(not editor.remove_map(), "the main map stays")
	editor.paint(Vector2i(7, 5), true)
	t._check(map.spot_at(Vector2i(7, 5)).is_empty(), "the eraser removes a spot")
	var errors: Array[String] = []
	var back := PackFormat.from_json(PackFormat.to_json(EditorSession.pack), errors)
	t._check(back != null, "the edited pack is valid (%s)" % ", ".join(errors))
	editor.queue_free()
	EditorSession.pack = null
	EditorSession.pack_dirty = false
	await t._frames(1)


func test_travel() -> void:
	var pack := _pack(1)
	var main := pack.maps[0]
	main.spots.append({"x": 1, "y": 1, "model": "start"})
	main.spots.append({"x": 3, "y": 1, "model": "star", "target": "sub1"})
	var sub := OverworldMap.new()
	sub.id = "sub1"
	sub.spots.append({"x": 2, "y": 2, "model": "level", "level": "1"})
	sub.spots.append({"x": 5, "y": 5, "model": "star", "target": "main"})
	pack.maps.append(sub)
	PackPlay.start(pack)
	t._check(PackPlay.travel("sub1") and PackPlay.map_id == "sub1" and PackPlay.cell == Vector2i(5, 5), "a star leads to the star back on the other map")
	t._check(PackPlay.travel("main") and PackPlay.cell == Vector2i(3, 1), "and back")
	t._check(not PackPlay.travel("nowhere"), "a missing map goes nowhere")
	PackPlay.stop()
