class_name OverworldScreen
extends Node2D
## The overworld of the pack being played (PackPlay): the map, its paths and
## spots, and the capybara walking between them. Jump or spin on a level spot
## plays that level; the game comes back here when it ends.
##
## The map is drawn by OverworldDraw (level spots yellow with one exit, red
## with two or more).

const TILE := OverworldWalker.TILE
## Frames the "game over" line stays on.
const GAME_OVER_FRAMES := 180
## Frames each revealed cell takes: measured on the original (a video of
## Marcelo's, Dec 15: a new path tile every ~14 frames, each fading in over
## ~10 in steps of 3 frames). The ROM reading (ColorFadeTimer to $40 in 4
## frames, $04:EAC9/$00:AFA3) gave 6; the video wins.
const REVEAL_FRAMES := 14
const REVEAL_FADE_FRAMES := 10
## Frames between the last cell and the walk to the new spot (video: ~16).
const WALK_DELAY := 16
const NO_CELL := Vector2i(-1, -1)
## How long "game saved" shows in the title bar.
const NOTICE_FRAMES := 120

var walker := OverworldWalker.new()
var _camera: Camera2D
var _title: Label
var _info: Label
var _game_over_frames := 0
## Frames into the reveal of PackPlay.reveal_queue[0].
var _reveal_frame := 0
## Once the reveal ends, the capybara walks by itself to the first spot it
## showed (like the original after a new path opens); NO_CELL = no walk.
var _auto_target := NO_CELL
var _walk_delay := 0
var _notice := ""
var _notice_frames := 0


func _ready() -> void:
	if PackPlay.pack == null:
		return
	walker.map = PackPlay.current_map()
	walker.cell = PackPlay.cell
	walker.target = PackPlay.cell
	walker.back_dir = PackPlay.back_dir
	walker.hidden = PackPlay.hidden_cells()
	for cell in PackPlay.reveal_queue:
		if not walker.map.spot_at(cell).is_empty():
			_auto_target = cell
			break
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
	if event.is_action_pressed(&"toggle_editor") and PackPlay.editor_scene != "":
		var back := PackPlay.editor_scene
		PackPlay.stop()
		get_tree().change_scene_to_file.call_deferred(back)


func _physics_process(_delta: float) -> void:
	if PackPlay.pack == null:
		return
	if _game_over_frames > 0:
		_game_over_frames -= 1
	if _notice_frames > 0:
		_notice_frames -= 1
	if PackPlay.ask_continue:
		_offer_continue()
	elif not PackPlay.reveal_queue.is_empty():
		_reveal_step()
	elif PackPlay.save_offer != PackPlay.SaveOffer.NONE:
		_offer_save()
	elif walker.moving():
		walker.step()
	elif _auto_target != NO_CELL:
		_auto_walk()
	elif Input.is_action_just_pressed(&"jump") or Input.is_action_just_pressed(&"spin_jump"):
		_enter_spot()
	else:
		walker.try_walk(_held_direction())
	PackPlay.cell = walker.cell
	PackPlay.back_dir = walker.back_dir
	_update()


## A pack started with a save: continue it or start a new game.
func _offer_continue() -> void:
	PackPlay.ask_continue = false
	var choices: Array[String] = [tr(&"MAP_CONTINUE"), tr(&"MAP_NEW_GAME")]
	ChoicePrompt.ask(self, tr(&"MAP_CONTINUE_TITLE"), choices, func(index: int) -> void:
		if index == 0 and PackSave.load_into():
			get_tree().reload_current_scene())


## After the reveal of a beaten castle or palace the original asks to save;
## with the pack's "save always" option every beaten level saves at once.
func _offer_save() -> void:
	var offer := PackPlay.save_offer
	PackPlay.save_offer = PackPlay.SaveOffer.NONE
	if offer == PackPlay.SaveOffer.AUTO:
		_saved(PackSave.save())
		return
	var choices: Array[String] = [tr(&"MAP_SAVE_YES"), tr(&"MAP_SAVE_NO")]
	ChoicePrompt.ask(self, tr(&"MAP_SAVE_TITLE"), choices, func(index: int) -> void:
		if index == 0:
			_saved(PackSave.save()))


func _saved(result: Error) -> void:
	_notice = tr(&"MAP_SAVED") if result == OK else tr(&"MAP_SAVE_FAILED")
	_notice_frames = NOTICE_FRAMES
	_update()


## Shows the next cell of the reveal queue; the capybara waits meanwhile.
func _reveal_step() -> void:
	_reveal_frame += 1
	if _reveal_frame < REVEAL_FRAMES:
		return
	_reveal_frame = 0
	walker.hidden.erase(PackPlay.reveal_queue.pop_front())
	_walk_delay = WALK_DELAY


## One leg of the walk to _auto_target (the walker stops at every spot and
## crossing on the way).
func _auto_walk() -> void:
	if _walk_delay > 0:
		_walk_delay -= 1
		return
	var dir := _first_step(walker.cell, _auto_target)
	if dir == Vector2i.ZERO or not walker.try_walk(dir):
		_auto_target = NO_CELL


## The first step of the shortest walkable way from `from` to `to` (ZERO when
## there is none or they are the same cell).
func _first_step(from: Vector2i, to: Vector2i) -> Vector2i:
	var first := {from: Vector2i.ZERO}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if cell == to:
			return first[cell]
		for dir in OverworldWalker.DIRECTIONS:
			var next: Vector2i = cell + dir
			if not first.has(next) and walker.map.walkable(next) and not walker.hidden.has(next):
				first[next] = dir if cell == from else first[cell]
				queue.append(next)
	return Vector2i.ZERO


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
	if spot.get("target", "") != "" and PackPlay.pack.map(spot.target) != null:
		set_physics_process(false)
		ScreenTransition.run(get_tree(), func() -> void:
			PackPlay.travel(spot.target)
			get_tree().reload_current_scene(), true)
		return
	if spot.is_empty() or not StringName(spot.model) in OverworldMap.LEVEL_MODELS or not PackPlay.pack.levels.has(spot.get("level", "")):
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
	elif _notice_frames > 0:
		_title.text = _notice
	elif level != null:
		var level_name := level.name if level.name != "" else tr(&"EDITOR_UNTITLED")
		_title.text = "%s  %s" % [level_name, tr(&"MAP_EXITS") % [PackPlay.exits_found(spot.level), PackPlay.exits_total(level)]]
	else:
		_title.text = PackPlay.pack.name
	_info.text = tr(&"MAP_LIVES_INFINITE") if PackPlay.option(PackPlay.OPTION_INFINITE_LIVES) else tr(&"MAP_LIVES") % PackPlay.lives
	queue_redraw()


func _draw() -> void:
	OverworldDraw.draw_map(self, walker.map, PackPlay.pack, PackPlay.cleared, Engine.get_physics_frames(), walker.hidden)
	if not PackPlay.reveal_queue.is_empty() and _reveal_frame > 0:
		var amount := minf(float(_reveal_frame - _reveal_frame % 3 + 3) / REVEAL_FADE_FRAMES, 1.0)  # Steps of 3 frames.
		var cell: Vector2i = PackPlay.reveal_queue[0]
		OverworldDraw.draw_appearing(self, walker.map, cell, walker.hidden, PackPlay.pack, PackPlay.cleared, amount)
	OverworldDraw.draw_capybara(self, walker.position(), walker.direction.x)
