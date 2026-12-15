class_name MapEditor
extends Node2D
## The overworld map editor (File > Pack > Map): paints terrain tiles and
## paths, places spots (levels, castles, palaces, stars, pipes, the start)
## and links each to a level of the pack or to another map. Edits the open
## pack (EditorSession.pack) in place; saving saves the pack.
##
## Left click / touch paints, right click (or the eraser) erases, middle
## drag or space+drag moves the view, the wheel zooms.

signal changed

enum Tool { TERRAIN, PATH, SPOTS }

const TILE := OverworldDraw.TILE
const MIN_ZOOM := 0.5
const MAX_ZOOM := 4.0
const MAX_UNDO := 50

var map: OverworldMap
var tool := Tool.TERRAIN
var tile := 1
var model := &"level"
var erasing := false
## The spot being edited (Vector2i(-1, -1) = none).
var selected := Vector2i(-1, -1)
var hover_cell := Vector2i(-1, -1)
## The exit of the selected level spot whose revealed cells the clicks
## paint (-1 = not painting).
var reveal_exit := -1

var _camera: Camera2D
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _stroke := false
var _stroke_erase := false
var _dragging_view := false


func _ready() -> void:
	_camera = Camera2D.new()
	add_child(_camera)
	if EditorSession.pack == null:
		EditorSession.pack = PackData.new()
	var pack := EditorSession.pack
	var main := pack.maps[0]
	if main.spots.is_empty() and not pack.levels.is_empty():
		# A first map to start from: the ready-made layout the game used.
		var ready_map := OverworldMap.auto_layout(pack.levels.keys())
		ready_map.id = main.id
		pack.maps[0] = ready_map
		EditorSession.pack_dirty = true
	show_map(pack.maps[0].id)
	var panel := MapEditorPanel.new()
	panel.editor = self
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(panel)


func pack() -> PackData:
	return EditorSession.pack


func show_map(id: String) -> void:
	var next := pack().map(id)
	if next == null:
		return
	map = next
	selected = Vector2i(-1, -1)
	reveal_exit = -1
	_undo.clear()
	_redo.clear()
	_camera.position = Vector2(map.width, map.height) * TILE / 2.0
	_camera.reset_physics_interpolation()
	queue_redraw()
	changed.emit()


# --- Editing (also the API the tests use) --------------------------------------

func select_tool(new_tool: Tool) -> void:
	tool = new_tool
	reveal_exit = -1
	changed.emit()


func select_tile(index: int) -> void:
	tile = clampi(index, 0, OverworldDraw.READY_TILES + pack().map_tiles.size() - 1)
	tool = Tool.TERRAIN
	reveal_exit = -1
	changed.emit()


func select_model(new_model: StringName) -> void:
	model = new_model
	tool = Tool.SPOTS
	reveal_exit = -1
	changed.emit()


func begin_stroke(erase: bool) -> void:
	_save_undo()
	_stroke = true
	_stroke_erase = erase or erasing


func stroke_to(cell: Vector2i) -> void:
	if _stroke and map.has_cell(cell):
		_apply(cell, _stroke_erase)


func end_stroke() -> void:
	if _stroke:
		_stroke = false
		_after_edit()


## One click: a whole stroke on one cell.
func paint(cell: Vector2i, erase := false) -> void:
	begin_stroke(erase)
	stroke_to(cell)
	end_stroke()


func _apply(cell: Vector2i, erase: bool) -> void:
	if reveal_exit >= 0:
		_paint_reveal(cell, erase)
		return
	match tool:
		Tool.TERRAIN:
			map.cells[cell.y * map.width + cell.x] = 0 if erase else tile
		Tool.PATH:
			map.set_path(cell, not erase)
		Tool.SPOTS:
			if erase:
				map.spots = map.spots.filter(func(s: Dictionary) -> bool: return s.x != cell.x or s.y != cell.y)
				if selected == cell:
					selected = Vector2i(-1, -1)
			elif not map.spot_at(cell).is_empty():
				selected = cell
				reveal_exit = -1
			else:
				_place_spot(cell)


func _place_spot(cell: Vector2i) -> void:
	var spot := {"x": cell.x, "y": cell.y, "model": String(model)}
	if model in OverworldMap.LEVEL_MODELS:
		var level := _free_level()
		if level == "":
			changed.emit()
			return
		spot.level = level
	elif model == &"star" or model == &"pipe":
		spot.target = ""
	if model == &"start":
		map.spots = map.spots.filter(func(s: Dictionary) -> bool: return s.model != "start")
	map.spots.append(spot)
	selected = cell
	reveal_exit = -1


## The first level of the pack no map opens yet (else the first level).
func _free_level() -> String:
	var used := {}
	for each in pack().maps:
		for spot in each.spots:
			used[spot.get("level", "")] = true
	for id: String in pack().levels:
		if not used.has(id):
			return id
	return pack().levels.keys()[0] if not pack().levels.is_empty() else ""


func selected_spot() -> Dictionary:
	return map.spot_at(selected)


## Links the selected spot to a level of the pack.
func set_spot_level(id: String) -> void:
	var spot := selected_spot()
	if spot.has("level") and pack().levels.has(id):
		_save_undo()
		spot.level = id
		_after_edit()


## Starts painting what `exit` of the selected level spot reveals (-1 stops).
func paint_reveals(exit: int) -> void:
	var spot := selected_spot()
	reveal_exit = exit if spot.has("level") and exit >= 0 and exit < PackData.MAX_EXITS else -1
	queue_redraw()
	changed.emit()


## The cells `exit` of the selected spot reveals, in order.
func revealed_by(exit: int) -> Array:
	return selected_spot().get("reveals", {}).get(exit, [])


func _paint_reveal(cell: Vector2i, erase: bool) -> void:
	var spot := selected_spot()
	if spot.is_empty():
		return
	if not spot.has("reveals"):
		spot.reveals = {}
	var cells: Array = spot.reveals.get(reveal_exit, [])
	if erase:
		cells.erase(cell)
	elif not cell in cells:
		if cell != selected and not map.spot_at(cell).is_empty():
			_add_with_paths(cells, cell)
		else:
			cells.append(cell)
	if cells.is_empty():
		spot.reveals.erase(reveal_exit)
	else:
		spot.reveals[reveal_exit] = cells


## A revealed spot brings its paths along: the way from the opening spot
## comes first (in walking order), then the spot, then the paths beyond it.
## Paths that lead to another spot already shown stay shown.
func _add_with_paths(cells: Array, cell: Vector2i) -> void:
	var after: Array[Vector2i] = []
	for branch in map.branches(cell):
		var path: Array = branch.cells
		if branch.end == selected:
			path.reverse()
			for each: Vector2i in path:
				if not each in cells:
					cells.append(each)
		elif branch.end == Vector2i(-1, -1) or branch.end in cells:
			after.append_array(path)
	cells.append(cell)
	for each in after:
		if not each in cells:
			cells.append(each)


## The pack flag the selected palace shows ("" = none).
func set_spot_flag(flag: String) -> void:
	var spot := selected_spot()
	if spot.get("model") == "palace" and spot.get("flag", "") != flag:
		_save_undo()
		if flag == "":
			spot.erase("flag")
		else:
			spot.flag = flag
		_after_edit()


## Points the selected star or pipe to another map ("" = nowhere yet).
func set_spot_target(id: String) -> void:
	var spot := selected_spot()
	if spot.has("target"):
		_save_undo()
		spot.target = id
		_after_edit()


func resize_map(width: int, height: int) -> void:
	_save_undo()
	map.resize(width, height)
	if not map.has_cell(selected):
		selected = Vector2i(-1, -1)
	_after_edit()


## A new submap (up to PackData.MAX_MAPS maps), shown at once.
func add_map() -> bool:
	if pack().maps.size() >= PackData.MAX_MAPS:
		return false
	var n := 1
	while pack().map("sub%d" % n) != null:
		n += 1
	var sub := OverworldMap.new()
	sub.id = "sub%d" % n
	pack().maps.append(sub)
	EditorSession.pack_dirty = true
	show_map(sub.id)
	return true


## Removes the submap on screen (never the main map); stars and pipes to it
## lead nowhere afterwards.
func remove_map() -> bool:
	if map == pack().maps[0]:
		return false
	var gone := map.id
	pack().maps.erase(map)
	for each in pack().maps:
		for spot in each.spots:
			if spot.get("target", "") == gone:
				spot.target = ""
	EditorSession.pack_dirty = true
	show_map(pack().maps[0].id)
	return true


func undo() -> void:
	_swap(_undo, _redo)


func redo() -> void:
	_swap(_redo, _undo)


func _swap(from: Array[Dictionary], to: Array[Dictionary]) -> void:
	if from.is_empty():
		return
	to.append(_snapshot())
	_restore(from.pop_back())
	_after_edit()


func _save_undo() -> void:
	_undo.append(_snapshot())
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	_redo.clear()


func _snapshot() -> Dictionary:
	return {"width": map.width, "height": map.height, "cells": map.cells.duplicate(), "paths": map.paths.duplicate(), "spots": map.spots.duplicate(true)}


func _restore(state: Dictionary) -> void:
	map.width = state.width
	map.height = state.height
	map.cells = state.cells
	map.paths = state.paths
	map.spots.assign(state.spots)
	if map.spot_at(selected).is_empty():
		selected = Vector2i(-1, -1)
		reveal_exit = -1


func _after_edit() -> void:
	EditorSession.pack_dirty = true
	queue_redraw()
	changed.emit()


## The drawn tiles or map colors changed (MapTileWindow).
func art_changed() -> void:
	EditorSession.pack_dirty = true
	queue_redraw()
	changed.emit()


func save() -> Error:
	var result := EditorSession.save_pack()
	changed.emit()
	return result


## Plays the pack from this map editor (the editor key comes back here).
func play() -> void:
	if pack().levels.is_empty():
		return
	PackPlay.start(pack(), EditorSession.MAP_EDITOR_SCENE)
	PackPlay.map_id = map.id
	get_tree().change_scene_to_file.call_deferred(PackPlay.OVERWORLD_SCENE)


## Back to the level editor.
func back() -> void:
	get_tree().change_scene_to_file.call_deferred(EditorSession.EDITOR_SCENE)


# --- View and input ------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if Engine.get_physics_frames() % 4 == 0:
		queue_redraw()  # Animated tiles.


func cell_at_screen(point: Vector2) -> Vector2i:
	var world := get_canvas_transform().affine_inverse() * point
	return Vector2i((world / TILE).floor())


func _draw() -> void:
	if map == null:
		return
	OverworldDraw.draw_map(self, map, pack(), Callable(), Engine.get_physics_frames())
	draw_rect(Rect2(Vector2.ZERO, Vector2(map.width, map.height) * TILE), Color(1, 1, 1, 0.5), false, 1.0)
	if map.has_cell(selected):
		draw_rect(Rect2(Vector2(selected * TILE) - Vector2.ONE, Vector2(TILE + 2, TILE + 2)), Color.WHITE, false, 1.0)
	if reveal_exit >= 0:
		var cells := revealed_by(reveal_exit)
		for i in cells.size():
			var at := Vector2(cells[i] * TILE)
			draw_rect(Rect2(at, Vector2(TILE, TILE)), Color(0.3, 0.9, 1, 0.45))
			draw_string(ThemeDB.fallback_font, at + Vector2(1, TILE - 3), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 8)
	if map.has_cell(hover_cell):
		draw_rect(Rect2(Vector2(hover_cell * TILE), Vector2(TILE, TILE)), Color(1, 1, 1, 0.35), false, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_editor"):
		back()
	elif event is InputEventMouseButton:
		_mouse_button(event)
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _dragging_view:
			_camera.position -= motion.relative / _camera.zoom.x
		var cell := cell_at_screen(motion.position)
		if cell != hover_cell:
			hover_cell = cell
			stroke_to(cell)
			queue_redraw()
			changed.emit()
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == 1:
		_camera.position -= (event as InputEventScreenDrag).relative / _camera.zoom.x
	elif event is InputEventPanGesture:
		_camera.position += (event as InputEventPanGesture).delta * 8.0 / _camera.zoom.x


func _mouse_button(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
			if event.pressed and event.button_index == MOUSE_BUTTON_LEFT and Input.is_physical_key_pressed(KEY_SPACE):
				_dragging_view = true
			elif event.pressed:
				begin_stroke(event.button_index == MOUSE_BUTTON_RIGHT)
				stroke_to(cell_at_screen(event.position))
			else:
				_dragging_view = false
				end_stroke()
		MOUSE_BUTTON_MIDDLE:
			_dragging_view = event.pressed
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				var factor := 1.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8
				_camera.zoom = Vector2.ONE * clampf(_camera.zoom.x * factor, MIN_ZOOM, MAX_ZOOM)
