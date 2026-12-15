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
	test_drawn_tiles()
	await test_tile_window()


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
	_test_reveal_painting(editor)
	var errors: Array[String] = []
	var back := PackFormat.from_json(PackFormat.to_json(EditorSession.pack), errors)
	t._check(back != null, "the edited pack is valid (%s)" % ", ".join(errors))
	editor.queue_free()
	EditorSession.pack = null
	EditorSession.pack_dirty = false
	await t._frames(1)


func _test_reveal_painting(editor: MapEditor) -> void:
	var map := editor.map
	editor.select_model(&"level")
	editor.paint(Vector2i(6, 5))
	editor.paint_reveals(1)
	t._check(editor.reveal_exit == 1, "a level spot's exit can be painted")
	editor.begin_stroke(false)
	for x in range(7, 10):
		editor.stroke_to(Vector2i(x, 5))
	editor.end_stroke()
	var spot := map.spot_at(Vector2i(6, 5))
	t._check(spot.reveals[1] == [Vector2i(7, 5), Vector2i(8, 5), Vector2i(9, 5)], "painted cells are revealed in stroke order")
	editor.paint(Vector2i(8, 5), true)
	t._check(editor.revealed_by(1) == [Vector2i(7, 5), Vector2i(9, 5)], "right click takes a cell away")
	t._check(map.walkable(Vector2i(6, 5)) and not map.walkable(Vector2i(8, 5)), "painting reveals changes no path")
	editor.undo()
	t._check(editor.revealed_by(1).size() == 3, "undo works on reveals")
	editor.select_tool(MapEditor.Tool.PATH)
	t._check(editor.reveal_exit == -1, "another tool stops painting reveals")
	for cell: Vector2i in [Vector2i(6, 6), Vector2i(6, 7), Vector2i(7, 7), Vector2i(8, 7), Vector2i(10, 7)]:
		editor.paint(cell)
	editor.select_model(&"castle")
	editor.paint(Vector2i(9, 7))
	editor.select_model(&"level")
	editor.paint(Vector2i(6, 5))
	editor.paint_reveals(2)
	editor.paint(Vector2i(9, 7))
	var way := [Vector2i(6, 6), Vector2i(6, 7), Vector2i(7, 7), Vector2i(8, 7), Vector2i(9, 7), Vector2i(10, 7)]
	t._check(editor.revealed_by(2) == way, "a revealed spot brings the path from the opening spot and beyond: %s" % str(editor.revealed_by(2)))
	editor.select_tool(MapEditor.Tool.PATH)
	editor.select_model(&"palace")
	editor.paint(Vector2i(11, 6))
	editor.set_spot_flag("Palace")
	t._check(map.spot_at(Vector2i(11, 6)).get("flag") == "Palace", "a palace picks the pack flag it shows")
	editor.set_spot_flag("")
	t._check(not map.spot_at(Vector2i(11, 6)).has("flag"), "or none")
	editor.select_model(&"star")
	editor.paint(Vector2i(10, 6))
	editor.paint_reveals(0)
	t._check(editor.reveal_exit == -1, "only level spots reveal")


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


func test_drawn_tiles() -> void:
	var pack := _pack(1)
	var first := pack.add_map_tile("Bush")
	var second := pack.add_map_tile("Hut")
	t._check(first == OverworldDraw.READY_TILES and second == first + 1, "drawn tiles come after the ready-made ones")
	var pixels: PackedByteArray = pack.map_tiles[1].frames[0]
	pixels[5] = 3
	pack.map_tiles[1].frames[0] = pixels
	pack.map_tiles[1].frames.append(BlockArt.blank_frame())
	pack.map_palettes[2][0] = Color8(25, 51, 76)
	pack.map_tiles[1].palette = 2
	var map := pack.maps[0]
	map.cells[0] = first
	map.cells[1] = second
	var errors: Array[String] = []
	var back := PackFormat.from_json(PackFormat.to_json(pack), errors)
	t._check(back != null, "drawn tiles are saved (%s)" % ", ".join(errors))
	if back != null:
		var hut: Dictionary = back.map_tiles[1]
		var drawn := (hut.frames as Array).size() == 2 and (hut.frames[0] as PackedByteArray)[5] == 3
		t._check(hut.name == "Hut" and hut.palette == 2 and drawn, "with pixels, frames and palette")
		t._check(back.map_palettes[2][0].is_equal_approx(Color8(25, 51, 76)) and back.maps[0].cells[1] == second, "the map colors and the cells that use them")
	var data: Dictionary = PackFormat.to_dict(pack)
	data.map_tiles.pop_back()
	t._check(PackFormat.from_dict(data, errors) == null, "a cell pointing to a missing drawn tile is refused")
	var version := pack.art_version
	pack.remove_map_tile(first)
	t._check(map.cells[0] == 0 and map.cells[1] == first and pack.map_tiles.size() == 1, "removing a tile turns its cells to grass and moves the later ones down")
	t._check(pack.art_version > version, "and redraws the art")


func test_tile_window() -> void:
	EditorSession.pack = _pack(1)
	var editor: MapEditor = MapScene.instantiate()
	t.add_child(editor)
	await t._frames(1)
	var windows := editor.find_children("*", "MapTileWindow", true, false)
	t._check(windows.size() == 1, "the map editor can draw tiles")
	if windows.size() == 1:
		var window: MapTileWindow = windows[0]
		window.open()
		window._add()
		t._check(EditorSession.pack.map_tiles.size() == 1 and editor.tile == OverworldDraw.READY_TILES, "New makes a drawn tile and picks it to paint")
		window._pick(4)
		window._on_pixel(Vector2i(2, 3), false)
		t._check((EditorSession.pack.map_tiles[0].frames[0] as PackedByteArray)[3 * 16 + 2] == 4, "the canvas paints its pixels")
		window._add_frame()
		t._check((EditorSession.pack.map_tiles[0].frames as Array).size() == 2, "frames can be added")
		window._set_color(Color.RED)
		t._check(EditorSession.pack.map_palettes[0][3] == Color.RED, "the picker changes the palette color")
		window.hide()
		editor.paint(Vector2i(1, 1))
		t._check(editor.map.cells[editor.map.width + 1] == OverworldDraw.READY_TILES, "the drawn tile paints on the map")
	editor.queue_free()
	EditorSession.pack = null
	EditorSession.pack_dirty = false
	await t._frames(1)
