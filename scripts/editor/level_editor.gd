class_name LevelEditor
extends Node2D
## The level editor: paints blocks (the original editor's "direct Map16"
## painting), places sprites and the capybara's entrance, saves and opens
## levels, and starts a playtest.
##
## Mouse and keyboard: left button paints, right button erases, middle button
## (or Space + left) drags the view, wheel zooms; arrows/WASD or a gamepad
## stick pan. Touch: one finger paints, two fingers pan and pinch to zoom.
## Shortcuts are listed in docs/EDITORS.md.

signal changed

enum Tool { BLOCKS, SPRITES, ENTRANCE }

## A new level: 20 screens wide, as tall as the original's horizontal levels.
const NEW_WIDTH := 320
const NEW_HEIGHT := 27
const MIN_ZOOM := 0.25
const MAX_ZOOM := 4.0
## Keyboard and stick panning, in screen pixels per frame.
const PAN_SPEED := 4.0
const NO_CELL := Vector2i(-1, -1)

var level: LevelData
var room: RoomData
var tool := Tool.BLOCKS
## Eraser switch for touch screens (the right mouse button always erases).
var erasing := false
var block: StringName = &"base:ground"
var sprite_type: StringName = &"base:pill_bug"
var sprite_extra := 0
var hover_cell := NO_CELL
var history := EditHistory.new()

var _stroke: Array = []
var _stroke_active := false
var _stroke_erase := false
var _last_cell := NO_CELL
var _dragging_view := false
var _touches: Dictionary = {}
var _pinch_distance := 0.0

@onready var _level: AsciiLevel = $Level
@onready var _camera: Camera2D = $Camera
@onready var _overlay: EditorOverlay = $Overlay


func _ready() -> void:
	_overlay.editor = self
	GameSettings.locale_changed.connect(func(_locale: String) -> void: _overlay.queue_redraw())
	var panel := EditorPanel.new()
	panel.editor = self
	$UI.add_child(panel)
	if EditorSession.level != null:
		_edit(EditorSession.level, EditorSession.room_id)
		if EditorSession.camera_position != Vector2.INF:
			_camera.position = EditorSession.camera_position
		_set_zoom(EditorSession.zoom)
	else:
		new_level()
	EditorSession.playtesting = false


# --- Level and file actions ---------------------------------------------------

## A blank level: ground along the bottom and the entrance at the left.
static func blank_level() -> LevelData:
	var new_room := RoomData.new()
	new_room.id = "main"
	new_room.resize(NEW_WIDTH, NEW_HEIGHT)
	for y in range(NEW_HEIGHT - 2, NEW_HEIGHT):
		for x in NEW_WIDTH:
			new_room.set_block(Vector2i(x, y), &"base:ground")
	new_room.entrance = RoomData.feet_of(Vector2i(2, NEW_HEIGHT - 3))
	var data := LevelData.new()
	data.add_room(new_room)
	return data


func new_level() -> void:
	EditorSession.file_name = ""
	_edit(blank_level(), "")
	_camera.position = room.entrance - Vector2(0, 48)
	_set_zoom(1.0)


## Opens a saved level by name, or the game's test room with "" (as a copy).
## Returns the reasons it could not load (empty on success).
func open_level(level_name: String) -> Array[String]:
	var errors: Array[String] = []
	var path := EditorSession.path_for(level_name) if level_name != "" else EditorSession.TEST_ROOM
	var data := LevelFormat.load_file(path, errors)
	if data == null:
		return errors
	EditorSession.file_name = level_name
	_edit(data, "")
	_camera.position = room.entrance - Vector2(0, 48)
	return errors


func save_level(level_name: String) -> Error:
	if level_name == "":
		return ERR_INVALID_PARAMETER
	DirAccess.make_dir_recursive_absolute(EditorSession.LEVELS_DIR)
	if level.name == "" or level.name == "Test room":
		level.name = level_name
	var result := LevelFormat.save_file(level, EditorSession.path_for(level_name))
	if result == OK:
		EditorSession.file_name = level_name
		EditorSession.dirty = false
		changed.emit()
	return result


## Plays the level being edited; the game comes back here with the editor key.
func play() -> void:
	_store_session()
	EditorSession.playtesting = true
	get_tree().change_scene_to_file(EditorSession.GAME_SCENE)


func _store_session() -> void:
	EditorSession.level = level
	EditorSession.room_id = room.id
	EditorSession.camera_position = _camera.position
	EditorSession.zoom = _camera.zoom.x


func _edit(data: LevelData, room_id: String) -> void:
	level = data
	room = data.room(room_id) if data.rooms.has(room_id) else data.first_room()
	EditorSession.level = data
	EditorSession.dirty = false
	history.clear()
	_level.load_room(room)
	_overlay.queue_redraw()
	changed.emit()


# --- Editing (also the API the tests use) --------------------------------------

func select_tool(new_tool: Tool) -> void:
	tool = new_tool
	changed.emit()


func select_block(id: StringName) -> void:
	block = id
	select_tool(Tool.BLOCKS)


func select_sprite(type: StringName) -> void:
	sprite_type = type
	sprite_extra = 0
	select_tool(Tool.SPRITES)


func begin_stroke(erase: bool) -> void:
	_stroke = []
	_stroke_active = true
	_stroke_erase = erase or erasing
	_last_cell = NO_CELL


## Applies the current tool at `cell`; strokes fill the cells between two
## calls so fast drags leave no gaps.
func stroke_to(cell: Vector2i) -> void:
	if not _stroke_active:
		return
	if _last_cell == NO_CELL or tool == Tool.ENTRANCE:
		_apply_at(cell)
	else:
		var steps := maxi(absi(cell.x - _last_cell.x), absi(cell.y - _last_cell.y))
		for i in range(1, steps + 1):
			var t := float(i) / steps
			_apply_at(Vector2i(roundi(lerpf(_last_cell.x, cell.x, t)), roundi(lerpf(_last_cell.y, cell.y, t))))
	_last_cell = cell


func end_stroke() -> void:
	if not _stroke_active:
		return
	_stroke_active = false
	history.push(_stroke)
	_stroke = []
	changed.emit()


## Paints (or erases) one cell as a whole stroke.
func paint(cell: Vector2i, erase := false) -> void:
	begin_stroke(erase)
	stroke_to(cell)
	end_stroke()


func undo() -> void:
	_cancel_stroke()
	_apply_step(history.take_undo(), false)


func redo() -> void:
	_cancel_stroke()
	_apply_step(history.take_redo(), true)


func _cancel_stroke() -> void:
	if _stroke_active:
		_apply_step(_stroke, false)
		_stroke = []
		_stroke_active = false


func _apply_at(cell: Vector2i) -> void:
	if cell.x < 0 or cell.y < 0 or cell.x >= room.width or cell.y >= room.height:
		return
	match tool:
		Tool.BLOCKS:
			_paint_block(cell, BlockIds.EMPTY if _stroke_erase else block)
		Tool.SPRITES:
			_paint_sprite(cell)
		Tool.ENTRANCE:
			if not _stroke_erase:
				_record({"kind": "entrance", "before": room.entrance, "after": RoomData.feet_of(cell)})


func _paint_block(cell: Vector2i, id: StringName) -> void:
	var before := room.block_at(cell)
	if before == id:
		return
	# A big coin is two cells: painting or erasing one half does both.
	if id == &"base:big_coin_top" and cell.y + 1 < room.height:
		_set_block(cell + Vector2i.DOWN, &"base:big_coin_bottom")
	elif before == &"base:big_coin_top" and room.block_at(cell + Vector2i.DOWN) == &"base:big_coin_bottom":
		_set_block(cell + Vector2i.DOWN, BlockIds.EMPTY)
	elif before == &"base:big_coin_bottom" and room.block_at(cell + Vector2i.UP) == &"base:big_coin_top":
		_set_block(cell + Vector2i.UP, BlockIds.EMPTY)
	_set_block(cell, id)


func _set_block(cell: Vector2i, id: StringName) -> void:
	_record({"kind": "block", "cell": cell, "before": room.block_at(cell), "after": id})


func _paint_sprite(cell: Vector2i) -> void:
	var sprites := room.sprites.duplicate(true)
	var index := sprite_index_at(cell)
	if _stroke_erase:
		if index < 0:
			return
		sprites.remove_at(index)
	else:
		var sprite := {"type": sprite_type, "cell": cell, "extra": sprite_extra}
		if index >= 0 and room.sprites[index] == sprite:
			return
		if index >= 0:
			sprites.remove_at(index)
		sprites.append(sprite)
	_record({"kind": "sprites", "before": room.sprites.duplicate(true), "after": sprites})


func sprite_index_at(cell: Vector2i) -> int:
	for i in room.sprites.size():
		if room.sprites[i].cell == cell:
			return i
	return -1


func _record(change: Dictionary) -> void:
	_apply(change, true)
	_stroke.append(change)
	EditorSession.dirty = true


func _apply_step(step: Array, forward: bool) -> void:
	if step.is_empty():
		return
	if forward:
		for change: Dictionary in step:
			_apply(change, true)
	else:
		for i in range(step.size() - 1, -1, -1):
			_apply(step[i], false)
	EditorSession.dirty = true
	changed.emit()


func _apply(change: Dictionary, forward: bool) -> void:
	var value: Variant = change.after if forward else change.before
	match change.kind:
		"block":
			room.set_block(change.cell, value)
			_level.refresh_cell(change.cell, value)
		"sprites":
			room.sprites.assign((value as Array).duplicate(true))
		"entrance":
			room.entrance = value
	_overlay.queue_redraw()


# --- Input ---------------------------------------------------------------------

func _process(_delta: float) -> void:
	var pan := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if pan != Vector2.ZERO and not _text_has_focus():
		_camera.position += pan * PAN_SPEED / _camera.zoom.x
		_clamp_camera()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_touch_input(event)
	elif _touches.size() >= 2:
		return  # Two fingers: the emulated mouse must not paint.
	elif event is InputEventMouseButton:
		_mouse_button(event)
	elif event is InputEventMouseMotion:
		_mouse_motion(event)
	elif event is InputEventMagnifyGesture:
		_zoom_at((event as InputEventMagnifyGesture).factor, event.position)
	elif event is InputEventPanGesture:
		_camera.position += (event as InputEventPanGesture).delta * 8.0 / _camera.zoom.x
		_clamp_camera()
	elif event is InputEventKey:
		_key_input(event)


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
		MOUSE_BUTTON_WHEEL_UP:
			if event.pressed:
				_zoom_at(1.25, event.position)
		MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				_zoom_at(0.8, event.position)


func _mouse_motion(event: InputEventMouseMotion) -> void:
	var cell := cell_at_screen(event.position)
	if cell != hover_cell:
		hover_cell = cell
		_overlay.queue_redraw()
		changed.emit()
	if _dragging_view:
		_camera.position -= event.relative / _camera.zoom.x
		_clamp_camera()
	elif _stroke_active:
		stroke_to(cell)


func _touch_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			_touches[touch.index] = touch.position
		else:
			_touches.erase(touch.index)
		if _touches.size() >= 2:
			_cancel_stroke()  # A second finger turns the stroke into a pan.
			_pinch_distance = _touch_distance()
		return
	var drag := event as InputEventScreenDrag
	if drag == null or not _touches.has(drag.index):
		return
	_touches[drag.index] = drag.position
	if _touches.size() < 2:
		return
	_camera.position -= drag.relative / 2.0 / _camera.zoom.x
	var distance := _touch_distance()
	if _pinch_distance > 0.0 and distance > 0.0:
		var center: Vector2 = (_touches.values()[0] + _touches.values()[1]) / 2.0
		_zoom_at(distance / _pinch_distance, center)
	_pinch_distance = distance
	_clamp_camera()


func _touch_distance() -> float:
	var points: Array = _touches.values()
	return (points[0] as Vector2).distance_to(points[1]) if points.size() >= 2 else 0.0


func _key_input(event: InputEventKey) -> void:
	if not event.pressed or event.echo or _text_has_focus():
		return
	var ctrl := event.ctrl_pressed or event.meta_pressed
	match event.physical_keycode:
		KEY_Z when ctrl and event.shift_pressed:
			redo()
		KEY_Z when ctrl:
			undo()
		KEY_Y when ctrl:
			redo()
		KEY_1:
			select_tool(Tool.BLOCKS)
		KEY_2:
			select_tool(Tool.SPRITES)
		KEY_3:
			select_tool(Tool.ENTRANCE)
		KEY_E:
			erasing = not erasing
			changed.emit()
		KEY_EQUAL, KEY_KP_ADD:
			_zoom_at(1.25, get_viewport_rect().size / 2.0)
		KEY_MINUS, KEY_KP_SUBTRACT:
			_zoom_at(0.8, get_viewport_rect().size / 2.0)
		_:
			if event.is_action_pressed(&"toggle_editor"):
				play()
			else:
				return
	get_viewport().set_input_as_handled()


func _text_has_focus() -> bool:
	return get_viewport().gui_get_focus_owner() is LineEdit


# --- View ----------------------------------------------------------------------

func current_zoom() -> float:
	return _camera.zoom.x


## The atlas the room's tiles are drawn from (palette icons, cursor preview).
func tile_texture() -> Texture2D:
	return (_level.tile_set.get_source(AsciiLevel.SOURCE_ID) as TileSetAtlasSource).texture


func cell_at_screen(screen_point: Vector2) -> Vector2i:
	return Vector2i((world_at_screen(screen_point) / RoomData.TILE).floor())


## The camera has no smoothing or limits, so its position is the screen center.
func world_at_screen(screen_point: Vector2) -> Vector2:
	return _camera.position + (screen_point - get_viewport_rect().size / 2.0) / _camera.zoom.x


## The part of the room on screen, in pixels.
func view_rect() -> Rect2:
	var size := get_viewport_rect().size / _camera.zoom
	return Rect2(_camera.position - size / 2.0, size)


func _zoom_at(factor: float, screen_point: Vector2) -> void:
	var before := world_at_screen(screen_point)
	_set_zoom(_camera.zoom.x * factor)
	var after := world_at_screen(screen_point)
	_camera.position += before - after
	_clamp_camera()


func _set_zoom(value: float) -> void:
	var z := clampf(value, MIN_ZOOM, MAX_ZOOM)
	_camera.zoom = Vector2(z, z)
	_overlay.queue_redraw()


func _clamp_camera() -> void:
	var size := Vector2(room.width, room.height) * RoomData.TILE
	_camera.position = _camera.position.clamp(Vector2(-64, -64), size + Vector2(64, 64))
	_overlay.queue_redraw()
