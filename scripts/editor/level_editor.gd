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
## The message block at `cell` was placed or clicked: ask for its text.
signal message_requested(cell: Vector2i)
## The platform at `cell` was placed or clicked: ask for its properties.
signal platform_requested(cell: Vector2i)
## Something the player should be told (a message id).
signal notice(text: StringName)
## Two pipes are picked: ask if the link is two-way (then confirm_link()).
signal link_requested

enum Tool { BLOCKS, SPRITES, ENTRANCE, SELECT, EXITS }

## A new level: 20 screens wide, as tall as the original's horizontal levels.
const NEW_WIDTH := 320
const NEW_HEIGHT := 27
const MIN_ZOOM := 0.25
const MAX_ZOOM := 4.0
## Keyboard and stick panning, in screen pixels per frame.
const PAN_SPEED := 4.0
const NO_CELL := Vector2i(-1, -1)
## Goal posts and checkpoint: height when placed with a click, and the least.
const DEFAULT_POSTS := {&"base:goal": GoalTape.POSTS_HEIGHT, &"base:checkpoint": 5}
const MIN_POSTS := {&"base:goal": 3, &"base:checkpoint": 2}

var level: LevelData
var room: RoomData
var tool := Tool.BLOCKS
## Eraser switch for touch screens (the right mouse button always erases).
var erasing := false
var block: StringName = &"base:ground"
var sprite_type: StringName = &"base:pill_bug"
var sprite_extra := 0
## The placed sprite or goal the side panel edits (PickedItem; a click with
## the select tool picks it), or {}.
var picked := {}
## Properties new platforms get (the last ones chosen).
var platform_props := MovingPlatform.default_props()
## The item the sprite tool puts in blocks ("" = it places sprites).
var item: StringName = &""
## Mirror what the brush paints (ramps, hill sides).
var brush_flip := false
## Blocks tool: a drag fills a box with the block instead of a line.
var box_fill := false
var hover_cell := NO_CELL
## A full-screen editor window (the blocks editor) is open: the room ignores
## the pointer, touches and panning; key shortcuts (undo) still work.
var covered := false
## Set by a window that asks for a cell (a block rule's teleport spot): the
## next click calls it with (room id, cell) instead of using the tool.
var picking := Callable()
var history := EditHistory.new()
## Select tool: the selected cells (empty size = none).
var selection := Rect2i()
## True while the clipboard follows the pointer, waiting to be placed.
var pasting := false
## The pipes being linked with the exits tool: {room, pipe: id}, or {}.
var link_from: Dictionary = {}
var link_to: Dictionary = {}

var _stroke: Array = []
var _stroke_active := false
var _stroke_erase := false
## Pipes unlinked by the eraser in this stroke (kept, not erased).
var _unlinked := {}
var _last_cell := NO_CELL
var _pipe_from := NO_CELL
var _pipe_to := NO_CELL
## Unit steps (RoomData.STEPS) the pipe drag took from the mouth.
var _pipe_path: Array = []
var _message_cell := NO_CELL
var _platform_cell := NO_CELL
var _select_from := NO_CELL
var _move_from := NO_CELL
var _select_to := NO_CELL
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
		var unsaved := EditorSession.dirty  # A playtest does not save the level.
		_edit(EditorSession.level, EditorSession.room_id)
		EditorSession.dirty = unsaved
		if EditorSession.camera_position != Vector2.INF:
			_camera.position = EditorSession.camera_position
		_set_zoom(EditorSession.zoom)
	else:
		new_level()
	EditorSession.playtesting = false


# --- Level and file actions ---------------------------------------------------

## A blank level: ground along the bottom and the entrance at the left.
static func blank_level() -> LevelData:
	var data := LevelData.new()
	data.add_room(blank_room("main"))
	return data


static func blank_room(id: String) -> RoomData:
	var new_room := RoomData.new()
	new_room.id = id
	new_room.resize(NEW_WIDTH, NEW_HEIGHT)
	for y in range(NEW_HEIGHT - 2, NEW_HEIGHT):
		for x in NEW_WIDTH:
			new_room.set_block(Vector2i(x, y), &"base:ground")
	new_room.entrance = RoomData.feet_of(Vector2i(2, NEW_HEIGHT - 3))
	return new_room


## Edits `data` (a blank level when null) as a level not saved yet.
func new_level(data: LevelData = null) -> void:
	EditorSession.leave_level()
	EditorSession.file_name = ""
	_edit(data if data != null else blank_level(), "")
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
	EditorSession.leave_level()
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
	if result == OK and not EditorSession.in_pack():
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
	EditorSession.room_id = room.id
	data.give_ids()
	history.clear()
	link_from = {}
	_level.use_level_art(level.blocks, level.palettes)
	_level.load_room(room)
	_overlay.queue_redraw()
	changed.emit()


# --- Editing (also the API the tests use) --------------------------------------

func select_tool(new_tool: Tool) -> void:
	tool = new_tool
	picked = {}
	link_from = {}
	link_to = {}
	if tool != Tool.SELECT:
		pasting = false
		selection = Rect2i()
	_overlay.queue_redraw()
	changed.emit()


func select_block(id: StringName) -> void:
	block = id
	select_tool(Tool.BLOCKS)


func select_sprite(type: StringName) -> void:
	sprite_type = type
	sprite_extra = 0
	item = &""
	select_tool(Tool.SPRITES)


## An item (BlockIds.CONTENTS) to put in surprise and spinner blocks.
func select_item(content: StringName) -> void:
	item = content
	select_tool(Tool.SPRITES)


## Mirrors the brush (ramps, hill sides); painting over a placed one mirrors it.
## Box fill on or off (key B): drags fill a box instead of drawing a line.
func toggle_box_fill() -> void:
	box_fill = not box_fill
	changed.emit()


func toggle_flip() -> void:
	brush_flip = not brush_flip
	_overlay.queue_redraw()
	changed.emit()


func begin_stroke(erase: bool) -> void:
	_stroke = []
	_stroke_active = true
	_stroke_erase = erase or erasing
	picked = {}
	_unlinked = {}
	_last_cell = NO_CELL
	_pipe_from = NO_CELL
	_select_from = NO_CELL
	_move_from = NO_CELL


## Applies the current tool at `cell`; strokes fill the cells between two
## calls so fast drags leave no gaps. A pipe is dragged out from its mouth.
func stroke_to(cell: Vector2i) -> void:
	if not _stroke_active:
		return
	if tool == Tool.SELECT:
		_select_stroke(cell)
	elif _drawing_object():
		if _pipe_from == NO_CELL:
			_pipe_from = cell
			_pipe_to = cell
			_pipe_path = []
		_follow_drag(cell)
		_overlay.queue_redraw()
	elif tool == Tool.EXITS:
		if _last_cell == NO_CELL:
			_exit_click(cell)
	elif _last_cell == NO_CELL or tool == Tool.ENTRANCE:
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
	var pipe := object_preview()
	var box := box_preview() if box_fill and _drawing_object() and not block in BlockIds.OBJECTS else Rect2i()
	if tool == Tool.SELECT:
		_end_select_stroke()
	_stroke_active = false
	_pipe_from = NO_CELL
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			_apply_at(Vector2i(x, y))
	if not pipe.is_empty():
		var objects := room.objects.duplicate(true)
		if pipe.type == &"base:pipe":
			pipe.id = level.next_object_id()
		objects.append(pipe)
		_record({"kind": "objects", "before": room.objects.duplicate(true), "after": objects})
	history.push(_stroke)
	_stroke = []
	changed.emit()
	if _message_cell != NO_CELL:
		var cell := _message_cell
		_message_cell = NO_CELL
		message_requested.emit(cell)
	if _platform_cell != NO_CELL:
		var at := _platform_cell
		_platform_cell = NO_CELL
		platform_requested.emit(at)


## Paints (or erases) one cell as a whole stroke.
func paint(cell: Vector2i, erase := false) -> void:
	begin_stroke(erase)
	stroke_to(cell)
	end_stroke()


## Drags a pipe from `from` (its mouth) to `to` as one stroke.
func drag(from: Vector2i, to: Vector2i) -> void:
	begin_stroke(false)
	stroke_to(from)
	stroke_to(to)
	end_stroke()


## The object being dragged out (or {} when none). A pipe faces away from
## the drag and turns where the drag turns (bends); goal posts and the
## checkpoint grow upward from the pressed cell.
func object_preview() -> Dictionary:
	if not _stroke_active or _pipe_from == NO_CELL:
		return {}
	if not block in BlockIds.OBJECTS:
		return {}
	var object := {"type": block, "cell": _pipe_from, "dir": 0, "length": 2}
	if block in BlockIds.AREAS:
		var box := box_preview()
		object.cell = box.position
		object.width = box.size.x
		object.length = 1 if block == &"base:platform" else box.size.y
	elif block == &"base:pipe" and not _pipe_path.is_empty():
		var segments := _segments(_pipe_path)
		object.dir = (segments[0][0] + 2) % 4
		object.length = segments[0][1] + 1
		if segments.size() > 1:
			object.bends = segments.slice(1)
	elif block in DEFAULT_POSTS:
		var rise := _pipe_from.y - _pipe_to.y + 1
		var shortest: int = MIN_POSTS[block]
		object.length = rise if rise >= shortest else DEFAULT_POSTS[block]
		if block == &"base:goal" and sprite_extra > 0:
			object.exit = clampi(sprite_extra, 0, PackData.MAX_EXITS - 1)  # The extra row picks it.
	for cell: Vector2i in RoomData.object_cells(object):
		if cell.x < 0 or cell.y < 0 or cell.x >= room.width or cell.y >= room.height:
			return {}
	return object


## The box being dragged (area objects and box fill), or an empty rect.
func box_preview() -> Rect2i:
	if not _stroke_active or _pipe_from == NO_CELL:
		return Rect2i()
	var corner := Vector2i(mini(_pipe_from.x, _pipe_to.x), mini(_pipe_from.y, _pipe_to.y))
	return Rect2i(corner, (_pipe_from - _pipe_to).abs() + Vector2i.ONE)


## Moves the drag end to `cell` one step at a time: along the way it is going
## first, then across, so a diagonal move makes one turn. Going back undoes.
func _follow_drag(cell: Vector2i) -> void:
	while _pipe_to != cell:
		var delta := cell - _pipe_to
		var going: int = _pipe_path.back() if not _pipe_path.is_empty() else (2 if absi(delta.y) >= absi(delta.x) else 1)
		var vertical := going % 2 == 0
		var step := 0
		if (vertical and delta.y != 0) or (not vertical and delta.x == 0):
			step = 2 if delta.y > 0 else 0
		else:
			step = 1 if delta.x > 0 else 3
		_pipe_to += RoomData.STEPS[step]
		if not _pipe_path.is_empty() and _pipe_path.back() == (step + 2) % 4:
			_pipe_path.pop_back()
		else:
			_pipe_path.append(step)


## Unit steps -> [[dir, length], ...].
static func _segments(path: Array) -> Array:
	var segments: Array = []
	for step: int in path:
		if not segments.is_empty() and segments.back()[0] == step:
			segments.back()[1] += 1
		else:
			segments.append([step, 1])
	return segments


## Sets the properties of the platform at `cell` (one undo step); new
## platforms get them too.
func set_platform(cell: Vector2i, props: Dictionary) -> void:
	platform_props = MovingPlatform.clean_props(props)
	var index := room.sprite_index_at(cell)
	if index < 0 or room.sprites[index].type != &"base:platform" or room.sprites[index].get("props") == platform_props:
		return
	var sprites := room.sprites.duplicate(true)
	sprites[index].props = platform_props.duplicate()
	_stroke = []
	_record({"kind": "sprites", "before": room.sprites.duplicate(true), "after": sprites})
	history.push(_stroke)
	_stroke = []
	changed.emit()


## Sets the text of the message block at `cell` (one undo step).
func set_message(cell: Vector2i, text: String) -> void:
	var at := room.block_at(cell)
	if level.acts_like(at) != &"base:message" or room.prop(cell, "text", "") == text:
		return
	_stroke = []
	_record({"kind": "block", "cell": cell, "before": [at, room.props.get(cell, {})], "after": [at, {"text": text}]})
	history.push(_stroke)
	_stroke = []
	changed.emit()


func undo() -> void:
	_cancel_stroke()
	selection = Rect2i()
	_apply_step(history.take_undo(), false)


func redo() -> void:
	_cancel_stroke()
	selection = Rect2i()
	_apply_step(history.take_redo(), true)


func _cancel_stroke() -> void:
	if _stroke_active:
		_apply_step(_stroke, false)
		_stroke = []
		_stroke_active = false
		_pipe_from = NO_CELL
		_message_cell = NO_CELL
		_platform_cell = NO_CELL


# --- Rooms, exits, header and rules ----------------------------------------------
# These change the level as a whole: each change keeps the level before and
# after (LevelFormat dictionaries), so undo also brings back removed rooms.

## Shows another room of the level.
func show_room(id: String) -> void:
	if level.rooms.has(id) and id != room.id:
		_cancel_stroke()
		_show_room(id)


## Adds a blank room and shows it.
func add_room() -> void:
	if level.rooms.size() >= LevelFormat.MAX_ROOMS:
		notice.emit(&"EDITOR_TOO_MANY_ROOMS")
		return
	var id := level.new_room_id()
	_change_level(func() -> void: level.add_room(blank_room(id)), id)


## Removes the room shown (and the exits that lead to it); not the last one.
func remove_room() -> bool:
	if level.rooms.size() <= 1:
		return false
	var id := room.id
	_change_level(func() -> void: level.remove_room(id))
	return true


## The level starts in the room shown.
func set_start_room() -> void:
	var id := room.id
	if level.start_room != id:
		_change_level(func() -> void: level.start_room = id)


## The level's name and time.
func set_header(level_name: String, time: int) -> void:
	if level_name != level.name or time != level.time:
		_change_level(func() -> void:
			level.name = level_name
			level.time = time)


## Blocks editor: adds a drawn block (BlockArt) and returns its id, or "" when
## the level has as many as it can hold.
func add_drawn_block(block_name: String) -> StringName:
	if level.blocks.size() >= BlockArt.MAX_BLOCKS:
		return &""
	var id := level.next_block_id()
	_change_level(func() -> void: level.blocks[id] = BlockArt.new_block(block_name))
	return id


## Replaces a drawn block's art and settings (one undo step).
func set_drawn_block(id: StringName, art: Dictionary) -> void:
	if level.blocks.has(id) and level.blocks[id] != art:
		var copy := art.duplicate(true)
		_change_level(func() -> void: level.blocks[id] = copy)


## Removes a drawn block and every placed copy of it.
func remove_drawn_block(id: StringName) -> void:
	if not level.blocks.has(id):
		return
	_change_level(func() -> void:
		level.blocks.erase(id)
		for each: RoomData in level.rooms.values():
			for y in each.height:
				for x in each.width:
					if each.block_at(Vector2i(x, y)) == id:
						each.set_block(Vector2i(x, y), BlockIds.EMPTY)
						each.set_props(Vector2i(x, y), {}))
	if block == id:
		block = &"base:ground"


## Runs `edit` on the level as one undo step (palette colors, the level
## state, ...).
func edit_level(edit: Callable) -> void:
	_change_level(edit)


## Where a block's look is drawn from: [texture, region], or [] when it has
## none (hidden points).
func block_tile(id: StringName, props: Dictionary = {}) -> Array:
	var region := _level.drawn_region(id)
	if region.has_area():
		return [_level.drawn_texture(), region]
	var look := AsciiLevel.look_of(id, props)
	if id in BlockIds.OBJECTS:
		look = EditorPanel.object_look(id)
	if look == Vector2i(-1, -1):
		return []
	return [tile_texture(), Rect2(look * RoomData.TILE, Vector2.ONE * RoomData.TILE)]


## The size of the room shown, in cells.
func set_room_size(width: int, height: int) -> void:
	var id := room.id
	if width != room.width or height != room.height:
		_change_level(func() -> void: level.resize_room(id, width, height))


func set_option(key: String, value: bool) -> void:
	if GameRules.value(level.options, key) != value:
		_change_level(func() -> void: level.options[key] = value)


## Exits tool: press one pipe, then another (in any room; switch rooms in
## between); then confirm_link() says if the link is two-way. A pipe that is
## already linked must be unlinked first: the eraser (or right button) on a
## linked pipe unlinks it, a second time erases it.
func _exit_click(cell: Vector2i) -> void:
	var index := room.object_at(cell)
	if index >= 0 and room.objects[index].type != &"base:pipe" and not _stroke_erase:
		index = -1
	var object: Dictionary = room.objects[index] if index >= 0 else {}
	if _stroke_erase:
		link_from = {}
		link_to = {}
		if index >= 0:
			_erase_block(cell)
	elif index < 0:
		notice.emit(&"EDITOR_EXIT_PICK_PIPE")
	elif level.is_linked(room.id, object):
		notice.emit(&"EDITOR_PIPE_ALREADY_LINKED")
	elif link_from.is_empty():
		link_from = {"room": room.id, "pipe": object.id}
	elif link_from.room == room.id and link_from.pipe == object.id:
		link_from = {}
	else:
		link_to = {"room": room.id, "pipe": object.id}
		link_requested.emit()
	_overlay.queue_redraw()
	changed.emit()


## Links the two pipes picked with the exits tool (from link_from to link_to).
func confirm_link(two_way: bool) -> void:
	var from := link_from
	var to := link_to
	link_from = {}
	link_to = {}
	if from.is_empty() or to.is_empty():
		return
	_change_level(func() -> void: level.link_pipes(from.room, from.pipe, to.room, to.pipe, two_way))
	notice.emit(&"EDITOR_EXIT_LINKED")


func cancel_link() -> void:
	link_from = {}
	link_to = {}
	_overlay.queue_redraw()
	changed.emit()


func _unlink(pipe_id: int) -> void:
	var id := room.id
	_change_level(func() -> void: level.unlink_pipe(id, pipe_id))
	notice.emit(&"EDITOR_PIPE_UNLINKED")


## Runs `edit` on the level as one undo step, then shows `view` (or the same
## room, or the start room when that one is gone).
func _change_level(edit: Callable, view := "") -> void:
	var own_step := not _stroke_active
	if own_step:
		_stroke = []
	# Deep copies: the dictionaries share some values with the level.
	var before := LevelFormat.to_dict(level).duplicate(true)
	var shown := room.id
	edit.call()
	if view == "":
		view = shown if level.rooms.has(shown) else level.start_room
	_record({"kind": "level", "before": before, "after": LevelFormat.to_dict(level).duplicate(true), "view": [shown, view]})
	if own_step:
		history.push(_stroke)
		_stroke = []
		changed.emit()


func _apply_level(data: Dictionary, view: String) -> void:
	var errors: Array[String] = []
	var restored := LevelFormat.from_dict(data.duplicate(true), errors)
	if restored == null:
		return push_error("Level change did not apply: %s" % "; ".join(errors))
	var same_room := view == room.id
	if EditorSession.in_pack():
		EditorSession.pack.levels[EditorSession.pack_level] = restored  # The pack holds the edited level itself.
	level = restored
	EditorSession.level = restored
	room = null
	_show_room(view if restored.rooms.has(view) else restored.start_room, not same_room)


func _show_room(id: String, move_camera := true) -> void:
	room = level.room(id)
	EditorSession.room_id = id
	selection = Rect2i()
	pasting = false
	_level.use_level_art(level.blocks, level.palettes)
	_level.load_room(room)
	if move_camera:
		_camera.position = room.entrance - Vector2(0, 48)
	_clamp_camera()
	_overlay.queue_redraw()
	changed.emit()


# --- Select tool -----------------------------------------------------------------

## Press outside the selection: drag a new one. Press inside: drag it to move
## it. While pasting, the press places the clipboard. Right button or eraser:
## drop the selection.
func _select_stroke(cell: Vector2i) -> void:
	_select_to = cell
	if _last_cell != NO_CELL:
		_overlay.queue_redraw()
		return
	if _stroke_erase:
		pasting = false
		selection = Rect2i()
	elif pasting:
		_paste_at(cell)
	elif selection.has_area() and selection.has_point(cell):
		_move_from = cell
	else:
		_select_from = cell
		selection = Rect2i()
	_overlay.queue_redraw()


func _end_select_stroke() -> void:
	if _move_from != NO_CELL and _select_to != _move_from:
		_move_selection(_select_to - _move_from)
	elif _select_from != NO_CELL:
		selection = selection_preview()
		if _select_to == _select_from:
			PickedItem.pick_at(self, _select_from)  # A click picks a sprite or goal for the panel.
	_select_from = NO_CELL
	_move_from = NO_CELL
	_overlay.queue_redraw()


## The selection as it is being dragged out or moved.
func selection_preview() -> Rect2i:
	if _stroke_active and _select_from != NO_CELL:
		var rect := Rect2i(_select_from, Vector2i.ZERO).expand(_select_to)
		rect.size += Vector2i.ONE
		return rect.intersection(Rect2i(0, 0, room.width, room.height))
	if _stroke_active and _move_from != NO_CELL:
		return Rect2i(selection.position + _select_to - _move_from, selection.size)
	return selection


## Selects a rectangle of cells (the select tool's drag, for tests too).
func select_rect(rect: Rect2i) -> void:
	selection = rect.intersection(Rect2i(0, 0, room.width, room.height))
	pasting = false
	select_tool(Tool.SELECT)


func copy_selection() -> void:
	if selection.has_area():
		EditorSession.clipboard = EditSelection.capture(room, selection)
		changed.emit()


func cut_selection() -> void:
	copy_selection()
	delete_selection()


func delete_selection() -> void:
	if not selection.has_area():
		return
	_stroke = []
	_clear_region(selection)
	history.push(_stroke)
	_stroke = []
	changed.emit()


## The clipboard follows the pointer until a press places it.
func start_paste() -> void:
	if EditSelection.is_empty(EditorSession.clipboard):
		return
	pasting = true
	select_tool(Tool.SELECT)
	_overlay.queue_redraw()


## Places the clipboard with its top-left corner at `cell` (one undo step).
func paste_at(cell: Vector2i) -> void:
	start_paste()
	if pasting:
		_stroke = []
		_paste_at(cell)
		history.push(_stroke)
		_stroke = []
		changed.emit()


func _paste_at(cell: Vector2i) -> void:
	var clip: Dictionary = EditorSession.clipboard.duplicate(true)
	# Pasted pipes are new pipes: their own ids, no links.
	var next := level.next_object_id()
	for object: Dictionary in clip.objects:
		object.erase("link")
		object.erase("label")
		object.id = next
		next += 1
	_place_clip(clip, cell)
	selection = Rect2i(cell, clip.size).intersection(Rect2i(0, 0, room.width, room.height))
	pasting = false


func _move_selection(offset: Vector2i) -> void:
	var clip := EditSelection.capture(room, selection)
	_clear_region(selection)
	_place_clip(clip, selection.position + offset)
	selection = Rect2i(selection.position + offset, selection.size).intersection(Rect2i(0, 0, room.width, room.height))


func _clear_region(rect: Rect2i) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			if room.block_at(cell) != BlockIds.EMPTY:
				_set_block(cell, BlockIds.EMPTY, {})
	var objects := EditSelection.objects_outside(room, rect)
	if objects.size() != room.objects.size():
		_record({"kind": "objects", "before": room.objects.duplicate(true), "after": objects})
	var sprites := EditSelection.sprites_outside(room, rect)
	if sprites.size() != room.sprites.size():
		_record({"kind": "sprites", "before": room.sprites.duplicate(true), "after": sprites})


## Writes a clip's blocks (empty cells of the clip leave the room's as they
## are), objects and sprites with its top-left corner at `at`.
func _place_clip(clip: Dictionary, at: Vector2i) -> void:
	for entry: Array in clip.blocks:
		var cell: Vector2i = entry[0] + at
		if cell.x >= 0 and cell.y >= 0 and cell.x < room.width and cell.y < room.height:
			if room.block_at(cell) != entry[1] or room.props.get(cell, {}) != entry[2]:
				_set_block(cell, entry[1], entry[2])
	if not clip.objects.is_empty():
		_record({"kind": "objects", "before": room.objects.duplicate(true), "after": EditSelection.objects_with(room, clip, at)})
	if not clip.sprites.is_empty():
		_record({"kind": "sprites", "before": room.sprites.duplicate(true), "after": EditSelection.sprites_with(room, clip, at)})


## Dragging out an object, or a box of blocks (box_fill).
func _drawing_object() -> bool:
	return tool == Tool.BLOCKS and (block in BlockIds.OBJECTS or box_fill) and not _stroke_erase


func _apply_at(cell: Vector2i) -> void:
	if cell.x < 0 or cell.y < 0 or cell.x >= room.width or cell.y >= room.height:
		return
	match tool:
		Tool.BLOCKS:
			if _stroke_erase:
				_erase_block(cell)
			else:
				_paint_block(cell)
		Tool.SPRITES:
			if item != &"" and not _stroke_erase:
				_put_item(cell, item)
			elif not _stroke_erase and _is_form_item(sprite_type) and level.acts_like(room.block_at(cell)) in BlockIds.CONTAINERS:
				_put_item(cell, sprite_type)  # A drawn form item dropped in a block.
			else:
				_paint_sprite(cell)
		Tool.ENTRANCE:
			if not _stroke_erase:
				_record({"kind": "entrance", "before": room.entrance, "after": RoomData.feet_of(cell)})


func _paint_block(cell: Vector2i) -> void:
	var before := room.block_at(cell)
	var props := {}
	match level.acts_like(block):
		&"base:triangle", &"base:hill_side":
			if brush_flip:
				props = {"flip": true}
		&"base:surprise", &"base:spinner":
			if level.acts_like(before) in BlockIds.CONTAINERS:
				props = room.props.get(cell, {})  # Keeps what it holds.
		&"base:message":
			if before == block:
				_message_cell = cell  # Clicking a message block edits its text.
				return
			props = {"text": ""}
			_message_cell = cell
		&"base:hidden_point":
			if before == &"base:hidden_point":
				return
			var number := room.next_hidden_number()
			if number == 0:
				notice.emit(&"EDITOR_HIDDEN_POINTS_FULL")
				return
			props = {"number": number}
	if before == block and room.props.get(cell, {}) == props:
		return
	# A big coin is two cells: painting or erasing one half does both.
	if block == &"base:big_coin_top" and cell.y + 1 < room.height:
		_set_block(cell + Vector2i.DOWN, &"base:big_coin_bottom", {})
	_unpair_big_coin(cell, before)
	_set_block(cell, block, props)


func _erase_block(cell: Vector2i) -> void:
	var object := room.object_at(cell)
	# A linked pipe is unlinked first (erased by a later stroke).
	if object >= 0 and (level.is_linked(room.id, room.objects[object]) or _unlinked.has(room.objects[object].get("id", 0))):
		if not _unlinked.has(room.objects[object].get("id", 0)):
			_unlinked[room.objects[object].id] = true
			_unlink(room.objects[object].id)
		return
	if object >= 0:
		var objects := room.objects.duplicate(true)
		objects.remove_at(object)
		_record({"kind": "objects", "before": room.objects.duplicate(true), "after": objects})
		return
	var before := room.block_at(cell)
	if before == BlockIds.EMPTY:
		return
	_unpair_big_coin(cell, before)
	_set_block(cell, BlockIds.EMPTY, {})


func _unpair_big_coin(cell: Vector2i, before: StringName) -> void:
	if before == &"base:big_coin_top" and room.block_at(cell + Vector2i.DOWN) == &"base:big_coin_bottom":
		_set_block(cell + Vector2i.DOWN, BlockIds.EMPTY, {})
	elif before == &"base:big_coin_bottom" and room.block_at(cell + Vector2i.UP) == &"base:big_coin_top":
		_set_block(cell + Vector2i.UP, BlockIds.EMPTY, {})


func _set_block(cell: Vector2i, id: StringName, props: Dictionary) -> void:
	_record({"kind": "block", "cell": cell, "before": [room.block_at(cell), room.props.get(cell, {})], "after": [id, props]})


func _is_form_item(id: StringName) -> bool:
	return level.sprites.get(id, {}).get("model", &"") == &"base:form_item"


## Puts `content` (an item or a drawn form item) in the surprise or spinner
## block at `cell`.
func _put_item(cell: Vector2i, content: StringName) -> void:
	var at := room.block_at(cell)
	if not level.acts_like(at) in BlockIds.CONTAINERS:
		notice.emit(&"EDITOR_ITEM_NEEDS_BLOCK")
		return
	var props: Dictionary = room.props.get(cell, {}).duplicate()
	if props.get("content") == content:
		return
	props.content = content
	_set_block(cell, at, props)


func _paint_sprite(cell: Vector2i) -> void:
	var sprites := room.sprites.duplicate(true)
	var index := room.sprite_index_at(cell)
	if _stroke_erase:
		if index < 0:
			return
		sprites.remove_at(index)
	else:
		var sprite := {"type": sprite_type, "cell": cell, "extra": sprite_extra}
		if sprite_type == &"base:platform":
			if index >= 0 and room.sprites[index].type == sprite_type:
				_platform_cell = cell  # Clicking a platform edits it.
				return
			sprite.props = platform_props.duplicate()
			_platform_cell = cell
		if index >= 0 and room.sprites[index] == sprite:
			return
		if index >= 0:
			sprites.remove_at(index)
		sprites.append(sprite)
	_record({"kind": "sprites", "before": room.sprites.duplicate(true), "after": sprites})


func _record(change: Dictionary) -> void:
	if not change.has("room"):
		change.room = room.id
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
	if change.kind == "level":
		_apply_level(value, change.view[1 if forward else 0])
		return
	if change.room != room.id:
		_show_room(change.room)
	match change.kind:
		"block":
			room.set_block(change.cell, value[0])
			room.set_props(change.cell, value[1])
			_redraw_cells([change.cell])
		"objects":
			var cells: Array = []
			for object: Dictionary in change.before + change.after:
				cells.append_array(RoomData.object_cells(object).keys())
			room.objects.assign((value as Array).duplicate(true))
			_redraw_cells(cells)
		"sprites":
			room.sprites.assign((value as Array).duplicate(true))
		"entrance":
			room.entrance = value
	_overlay.queue_redraw()


## Draws `cells` again from the room: their blocks, then the objects on them.
func _redraw_cells(cells: Array) -> void:
	var wanted := {}
	for cell: Vector2i in cells:
		wanted[cell] = true
		_level.refresh_cell(cell, room.block_at(cell), room.props.get(cell, {}), false)
	for object in room.objects:
		var covered := RoomData.object_cells(object)
		for cell: Vector2i in covered:
			if wanted.has(cell):
				_level.refresh_object_cell(cell, covered[cell])
	_level.update_internals()


# --- Input ---------------------------------------------------------------------

func _process(_delta: float) -> void:
	var pan := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if pan != Vector2.ZERO and not _text_has_focus() and not covered:
		_camera.position += pan * PAN_SPEED / _camera.zoom.x
		_clamp_camera()


func _unhandled_input(event: InputEvent) -> void:
	if covered and not event is InputEventKey:
		return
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
			elif event.pressed and picking.is_valid():
				var pick := picking
				picking = Callable()
				pick.call(room.id, cell_at_screen(event.position))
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


## Moves the pointer highlight to the cell under `screen_point`.
func hover_at(screen_point: Vector2) -> void:
	var cell := cell_at_screen(screen_point)
	if cell != hover_cell:
		hover_cell = cell
		_overlay.queue_redraw()
		changed.emit()


func _mouse_motion(event: InputEventMouseMotion) -> void:
	hover_at(event.position)
	var cell := hover_cell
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
		KEY_4:
			select_tool(Tool.SELECT)
		KEY_5:
			select_tool(Tool.EXITS)
		KEY_C when ctrl:
			copy_selection()
		KEY_X when ctrl:
			cut_selection()
		KEY_V when ctrl:
			start_paste()
		KEY_DELETE, KEY_BACKSPACE:
			delete_selection()
		KEY_ESCAPE:
			link_from = {}
			link_to = {}
			pasting = false
			selection = Rect2i()
			_overlay.queue_redraw()
			changed.emit()
		KEY_E:
			erasing = not erasing
			changed.emit()
		KEY_R:
			toggle_flip()
		KEY_B:
			toggle_box_fill()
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
