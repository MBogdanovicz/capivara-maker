class_name OverworldScreen
extends Node2D
## The overworld of the pack being played (PackPlay): the map, its paths and
## spots, and the capybara walking between them. Jump or spin on a level spot
## plays that level; the game comes back here when it ends.
##
## Placeholder look until the map editor draws tiles: plain colors, path
## lines, round level spots (yellow: one exit, red: two or more).

const TILE := OverworldWalker.TILE
const GROUND := Color(0.36, 0.62, 0.3)
## Around the map (and behind a map smaller than the screen).
const SEA := Color(0.22, 0.42, 0.72)
const PATH := Color(0.86, 0.74, 0.48)
const SPOT_COLORS := {
	&"level": Color(0.98, 0.84, 0.2), &"castle": Color(0.6, 0.6, 0.66), &"palace": Color(0.55, 0.4, 0.85),
	&"star": Color(1, 1, 0.6), &"pipe": Color(0.2, 0.7, 0.3), &"start": Color(0.85, 0.45, 0.3),
}
const RED_SPOT := Color(0.9, 0.25, 0.2)
## Frames the "game over" line stays on.
const GAME_OVER_FRAMES := 180

var walker := OverworldWalker.new()
var _camera: Camera2D
var _title: Label
var _info: Label
var _game_over_frames := 0


func _ready() -> void:
	if PackPlay.pack == null:
		return
	walker.map = PackPlay.current_map()
	walker.cell = PackPlay.cell
	walker.target = PackPlay.cell
	walker.back_dir = PackPlay.back_dir
	walker.is_cleared = func(spot: Dictionary) -> bool: return PackPlay.cleared(spot.get("level", ""))
	_camera = Camera2D.new()
	_camera.position_smoothing_enabled = false
	_camera.limit_left = 0
	_camera.limit_top = -24
	_camera.limit_right = walker.map.width * TILE
	_camera.limit_bottom = walker.map.height * TILE
	add_child(_camera)
	var hud := CanvasLayer.new()
	add_child(hud)
	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	hud.add_child(bar)
	var row := HBoxContainer.new()
	bar.add_child(row)
	_title = Label.new()
	_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_title)
	_info = Label.new()
	_info.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row.add_child(_info)
	if PackPlay.game_over:
		PackPlay.game_over = false
		_game_over_frames = GAME_OVER_FRAMES
	_update()
	# In place now: the screen transition pauses the game while it brightens.
	_camera.reset_physics_interpolation()
	_camera.force_update_scroll()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_editor") and PackPlay.from_editor:
		PackPlay.stop()
		get_tree().change_scene_to_file.call_deferred(EditorSession.EDITOR_SCENE)


func _physics_process(_delta: float) -> void:
	if PackPlay.pack == null:
		return
	if _game_over_frames > 0:
		_game_over_frames -= 1
	if walker.moving():
		walker.step()
	elif Input.is_action_just_pressed(&"jump") or Input.is_action_just_pressed(&"spin_jump"):
		_enter_spot()
	else:
		walker.try_walk(_held_direction())
	PackPlay.cell = walker.cell
	PackPlay.back_dir = walker.back_dir
	_update()


static func _held_direction() -> Vector2i:
	var x := Input.get_axis(&"move_left", &"move_right")
	var y := Input.get_axis(&"move_up", &"move_down")
	if absf(x) >= absf(y) and absf(x) >= PlayerInput.STICK_DEADZONE:
		return Vector2i(int(signf(x)), 0)
	if absf(y) >= PlayerInput.STICK_DEADZONE:
		return Vector2i(0, int(signf(y)))
	return Vector2i.ZERO


func _enter_spot() -> void:
	var spot := walker.map.spot_at(walker.cell)
	if spot.is_empty() or not StringName(spot.model) in OverworldMap.LEVEL_MODELS:
		return
	PackPlay.enter(spot.level)
	set_physics_process(false)
	ScreenTransition.run(get_tree(), func() -> void: get_tree().change_scene_to_file(EditorSession.GAME_SCENE))


func _update() -> void:
	_camera.position = walker.position()
	var spot := walker.map.spot_at(walker.cell) if not walker.moving() else {}
	var level: LevelData = PackPlay.pack.levels.get(spot.get("level", ""))
	if _game_over_frames > 0:
		_title.text = tr(&"MAP_GAME_OVER")
	elif level != null:
		var level_name := level.name if level.name != "" else tr(&"EDITOR_UNTITLED")
		_title.text = "%s  %s" % [level_name, tr(&"MAP_EXITS") % [PackPlay.exits_found(spot.level), PackPlay.exits_total(level)]]
	else:
		_title.text = PackPlay.pack.name
	_info.text = tr(&"MAP_LIVES") % PackPlay.lives
	queue_redraw()


func _draw() -> void:
	var map := walker.map
	draw_rect(Rect2(-1024, -1024, map.width * TILE + 2048, map.height * TILE + 2048), SEA)
	draw_rect(Rect2(0, 0, map.width * TILE, map.height * TILE), GROUND)
	var half := Vector2(TILE, TILE) / 2.0
	for y in map.height:
		for x in map.width:
			var cell := Vector2i(x, y)
			if not map.walkable(cell):
				continue
			var center := Vector2(cell * TILE) + half
			draw_circle(center, 3, PATH)
			for dir: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				if map.walkable(cell + dir):
					draw_line(center, center + Vector2(dir * TILE), PATH, 4)
	for spot in map.spots:
		_draw_spot(spot, Vector2(spot.x, spot.y) * TILE + half)
	var at := walker.position()
	draw_circle(at + Vector2(0, 2), 6, Color(0.45, 0.3, 0.18))
	draw_circle(at + Vector2(4 if walker.direction.x >= 0 else -4, -2), 3.5, Color(0.55, 0.38, 0.22))


func _draw_spot(spot: Dictionary, center: Vector2) -> void:
	var model := StringName(spot.model)
	var color: Color = SPOT_COLORS.get(model, Color.WHITE)
	if model == &"level":
		var level: LevelData = PackPlay.pack.levels.get(spot.get("level", ""))
		if PackPlay.exits_total(level) >= 2:
			color = RED_SPOT
		draw_circle(center, 5, Color.BLACK)
		draw_circle(center, 4, color.darkened(0.35) if PackPlay.cleared(spot.level) else color)
	else:
		draw_rect(Rect2(center - Vector2(6, 6), Vector2(12, 12)), Color.BLACK)
		draw_rect(Rect2(center - Vector2(5, 5), Vector2(10, 10)), color)
