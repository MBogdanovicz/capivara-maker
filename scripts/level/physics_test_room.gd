extends Node2D
## Main scene for the prototype: a room built to exercise every movement
## mechanic (long runway for the P-meter, gaps, stairs, a low ceiling for corner
## correction, one-way platforms and a tall wall for jump height), plus surprise
## blocks, spinner blocks and coins near the start.
##
## It also runs the level rules: time limit, midway checkpoint and goal. F4
## switches to the test-only reference level when its file exists (see
## dev/README.md).

## The game's own test room (a level file made from the old text map).
const TEST_ROOM_PATH := "res://levels/test_room.json"
## Frames in one second of level time: the counter restarts at $28 and the
## time drops when it goes below 0 (ROM $00:8E2D, $00:8D8A, $00:8E3D).
const FRAMES_PER_SECOND := 0x28 + 1
## Frames from crossing the goal until the level restarts. Simplified: the
## original walks the player to the right, counts the bonus and fades out
## (EndLevelTimer $1493 = $FF at $01:C0F1).
const GOAL_FRAMES := 0x100
## Frames from a switch palace press to its message box ($1493 = 8, one
## step every other frame, $00:C948).
const SWITCH_MESSAGE_FRAMES := 16

## Level time left in seconds; 0 = no limit. Read by the HUD.
var time_left := 0
## True after crossing the goal, until the restart.
var level_cleared := false

var _enemies: Node2D
var _goals: Node2D
var _spawner: SpriteSpawner
var _factory: SpriteFactory
var _missing_sprites: Dictionary = {}
## The level being played and the room the capybara is in.
var _level_data: LevelData
## The capybara's own settings; each level's options apply to a copy (GameRules).
var _base_physics: PlayerPhysics
var _room: RoomData
## True while the test-only reference level is loaded (F4).
var _playing_reference := false
var _time_frames := 0
var _midway_reached := false
var _midway_position := Vector2.ZERO
var _goal_timer := 0
## Frames since a switch palace switch ended the level (0: it did not; see
## _switch_end).
var _switch_frames := 0
## Where the capybara stood when it pressed the switch (INF: in the air).
var _switch_from := Vector2.INF
## The exit the level is ending through (PackPlay.EXIT_*).
var _exit := PackPlay.EXIT_NORMAL
var _message_box: MessageBox

@onready var _level: AsciiLevel = $Level
@onready var _player: Capybara = $Capybara
@onready var _camera: DeadzoneCamera = $Camera


func _ready() -> void:
	_enemies = Node2D.new()
	_enemies.name = "Enemies"
	add_child(_enemies)
	_goals = Node2D.new()
	_goals.name = "Goals"
	add_child(_goals)
	_spawner = SpriteSpawner.new()
	_spawner.name = "Spawner"
	_factory = SpriteFactory.new(_enemies, _player)
	_factory.on_keyhole = func(keyhole: Keyhole) -> void: keyhole.opened.connect(func() -> void: _end_level(keyhole.exit))
	_level.rules.factory = _factory
	_spawner.factory = _make_sprite
	add_child(_spawner)
	_camera.set_target(_player)
	_base_physics = _player.physics
	_player.died.connect(_on_player_died)
	_player.pipe.entered.connect(_on_pipe_entered)
	_player.pipe.leads_somewhere = _pipe_leads_somewhere
	_player.ground_pounded.connect(_camera.shake)
	_level.midway_reached.connect(_on_midway_reached)
	_level.message_requested.connect(_on_message_requested)
	_level.teleport_requested.connect(_on_teleport_requested)
	# Simplified like the keyhole until there is an overworld: both exits
	# end the level the same way.
	_level.end_requested.connect(_end_level)
	_message_box = MessageBox.new()
	add_child(_message_box)
	if PackPlay.playing():
		_level_data = PackPlay.level()
	else:
		_level_data = EditorSession.level if EditorSession.playtesting else _load_test_room()
	_restart_level()
	if PackPlay.playing():
		PackPlay.give_to(_player)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_F4:
		_toggle_reference_level()
	elif event.is_action_pressed(&"toggle_editor") and PackPlay.playing():
		# Leaves the level for the map, like Start+Select on a cleared level.
		PackPlay.take_from(_player)
		PackPlay.level_id = ""
		_to_map()
	elif event.is_action_pressed(&"toggle_editor"):
		# Back to the level editor (with the level being tested, if any).
		EditorSession.playtesting = false
		get_tree().change_scene_to_file.call_deferred(EditorSession.EDITOR_SCENE)


func _physics_process(_delta: float) -> void:
	if level_cleared:
		_goal_timer -= 1
		_switch_end()
		if _goal_timer <= 0 and PackPlay.playing():
			PackPlay.take_from(_player)
			PackPlay.flags.merge(_level.rules.state.pack_flags(_level_data.state), true)
			PackPlay.finish(_exit)
			_to_map()
		elif _goal_timer <= 0:
			_restart_level()
		return
	_keep_player_inside()
	_spawner.tick(_view_rect())
	_level.rules.view = _view_rect()
	if _player.global_position.y > _level.bounds.end.y + 64.0:
		_on_player_died()
	elif Input.is_action_just_pressed(&"reset_player"):
		_reset_player()
	else:
		_tick_time()


func _toggle_reference_level() -> void:
	var data: LevelData = null
	if _playing_reference:
		data = _load_test_room()
	elif ReferenceLevel.exists():
		data = ReferenceLevel.load_level()
	else:
		push_warning("No reference level file: see dev/README.md")
		return
	if data == null:
		return
	_playing_reference = not _playing_reference
	_level_data = data
	_restart_level()


func _load_test_room() -> LevelData:
	var errors: Array[String] = []
	var data := LevelFormat.load_file(TEST_ROOM_PATH, errors)
	if data == null:
		push_error("The test room does not load: %s" % "; ".join(errors))
	return data


## Starts the level from its beginning: no checkpoint, full time.
func _restart_level() -> void:
	_midway_reached = PackPlay.playing() and PackPlay.midway_level == PackPlay.level_id
	level_cleared = false
	_switch_frames = 0
	_player.scripted_input = null
	_player.set_physics_process(true)
	WorldClock.freeze_frames = 0
	_player.big_coins = 0
	# A drawn character plays with its own art and physics (CharacterArt).
	var character := _level_data.played_character()
	var physics := GameRules.physics_for(_level_data.options, _base_physics)
	physics = CharacterArt.apply_physics(physics, character.props) if not character.is_empty() else physics
	_player.forms.setup(_player, _level_data.forms, physics, _level_data.sprites)  # Drawn forms change it (Forms).
	CharacterLook.attach(_player, character)
	var bodies: Array = character.get("hitbox", CharacterArt.default_hitbox())
	_player.set_bodies(Vector2(bodies[0]), Vector2(bodies[1]))
	_reset_player()


## The level's sides are walls, like the screen edges of the original.
func _keep_player_inside() -> void:
	var half := _player.body_size().x / 2.0
	var x := clampf(_player.global_position.x, half, _level.bounds.end.x - half)
	if x != _player.global_position.x:
		_player.global_position.x = x
		_player.x_raw = 0


## Level time runs while the world is not frozen; at 0 the capybara dies
## (ROM $00:8E1A-8E6A).
func _tick_time() -> void:
	if time_left <= 0 or WorldClock.is_frozen():
		return
	_time_frames -= 1
	if _time_frames >= 0:
		return
	_time_frames = FRAMES_PER_SECOND - 1
	time_left -= 1
	if time_left <= 0:
		_on_player_died()


func _on_midway_reached() -> void:
	_midway_reached = true
	if PackPlay.playing():
		PackPlay.midway_level = PackPlay.level_id
	_player.reach_midway()


## The goal tape was crossed: the level ends through the goal's `exit`.
func _on_goal_reached(exit: int) -> void:
	if level_cleared:
		return
	level_cleared = true
	_exit = exit
	_goal_timer = GOAL_FRAMES
	GoalCoin.convert_all(get_tree(), _enemies, _view_rect())
	var walk := PlayerInput.new()
	walk.direction = 1
	_player.scripted_input = walk
	CharacterLook.celebrate(_player)


## The key went into the keyhole (or a rule ended the level): everything
## stops and the level ends through `exit` (simplified: no spotlight;
## outside a pack the level restarts).
func _end_level(exit: int, keep_moving := false) -> void:
	if level_cleared:
		return
	level_cleared = true
	_exit = exit
	_goal_timer = GOAL_FRAMES
	if keep_moving:
		# The switch palace switch: from the next frame on, see _switch_end.
		_switch_frames = 1
		_switch_from = _player.global_position if _player.is_on_floor() else Vector2.INF
		return
	WorldClock.freeze_frames = GOAL_FRAMES
	_player.set_physics_process(false)
	CharacterLook.celebrate(_player)


## The level end of a switch palace switch ($00:C915, run instead of the
## player routine while $1493 is set): the frame after the press the buttons
## stop (NoButtons) and sprites lock ($9D, $00:C948). The capybara only moves
## while in the air (as the press frame left it: a yump keeps rising) and
## stays where it is once on the ground. $1493 starts at 8 and drops every
## other frame; at 0 the message box opens ($00:C95B) and freezes it all.
func _switch_end() -> void:
	if _switch_frames == 0:
		return
	_switch_frames += 1
	if _switch_frames > SWITCH_MESSAGE_FRAMES:
		# The palace message opens and stops everything, in the air too.
		_player.set_physics_process(false)
		return
	_player.scripted_input = PlayerInput.new()
	WorldClock.freeze_frames = GOAL_FRAMES
	if _switch_from != Vector2.INF and _player.y_speed >= 0.0:
		# Pressed standing: the press frame's own step (which ran after the
		# rules here, unlike the ROM's block code) is undone.
		_player.global_position = _switch_from
		_player.y_speed = 0.0
		_player.set_physics_process(false)
	elif _player.is_on_floor():
		_player.set_physics_process(false)
	_switch_from = Vector2.INF


func _on_player_died() -> void:
	if ScreenTransition.running():
		return
	if PackPlay.playing():
		PackPlay.take_from(_player)
		if GameSettings.death_mode == GameSettings.DeathMode.MAP or PackPlay.last_life():
			_died_to_map()  # Always on the last life: game over.
		elif GameSettings.death_mode == GameSettings.DeathMode.PROMPT:
			var choices: Array[String] = [tr(&"DEATH_PROMPT_RETRY"), tr(&"DEATH_PROMPT_EXIT")]
			ChoicePrompt.ask(self, tr(&"DEATH_PROMPT_TITLE"), choices, func(index: int) -> void:
				if index == 0:
					_retry_in_pack()
				else:
					_died_to_map())
		else:
			_retry_in_pack()
		return
	ScreenTransition.run(get_tree(), _lose_life)


func _died_to_map() -> void:
	PackPlay.died()
	_to_map()


func _retry_in_pack() -> void:
	PackPlay.lose_life()
	PackPlay.power = Capybara.Power.SMALL
	ScreenTransition.run(get_tree(), _retry)


## Instant retry in a pack: the level starts again (from the midway point
## once reached), small, with what the capybara carried.
func _retry() -> void:
	_restart_level()
	PackPlay.give_to(_player)


## Outside a pack: one life less and back to the start or midway point.
func _lose_life() -> void:
	_player.lives -= 1
	if _player.lives <= 0:
		# No game over screen yet: start over.
		_player.lives = Capybara.START_LIVES
		_player.coins = 0
		_midway_reached = false
	_player.big_coins = 0
	_reset_player()


func _to_map() -> void:
	set_physics_process(false)
	ScreenTransition.run(get_tree(), func() -> void: get_tree().change_scene_to_file(PackPlay.OVERWORLD_SCENE), true)


## Puts the capybara back at the start (or the midway point) and restores the
## blocks, coins, enemies and time.
func _reset_player() -> void:
	_level.rules.reset_state(_level_data.state, PackPlay.flags if PackPlay.playing() else {})
	_enter_room(_level_data.first_room())
	time_left = _level_data.time
	_time_frames = FRAMES_PER_SECOND - 1
	_player.reset_state()
	_player.global_position = _start_position()
	_player.reset_physics_interpolation()
	_camera.snap_to_target()
	_spawner.load_screen(_view_rect())


## Builds `room` and its sprites (the capybara is placed by the caller).
func _enter_room(room: RoomData) -> void:
	_room = room
	if _level_data != null:
		_level.use_level_art(_level_data.blocks, _level_data.palettes)
		_factory.drawn = _level_data.sprites
		_level.rules.load_sprites(_level_data.sprites)
		_level.rules.load_character(_level_data.character, _level_data.played_character(), _level_data.forms)
	_level.load_room(room)
	_level.rules.room_loaded()
	_camera.bounds = _level.bounds
	if _midway_reached and room.id == _level_data.start_room:
		_level.erase_midway_tape()
	for child in _enemies.get_children():
		child.queue_free()
	_spawn_goals()
	var sprites: Array[Dictionary] = []
	for sprite in room.sprites:
		if sprite.type != &"base:goal_tape":
			sprites.append(sprite)
	_spawner.setup(sprites)


## Went into a pipe: a pipe linked in the editor leads out of the pipe it is
## linked to; otherwise the exit of the screen it is on (256 px wide, the
## original's screen exits) says where to go. The level's time keeps running.
func _on_pipe_entered(_action: int) -> void:
	ScreenTransition.run(get_tree(), _go_through_pipe)


## The room change at the end of a pipe (or door), behind the transition.
func _go_through_pipe() -> void:
	var target := _linked_exit(_player.pipe.door_cell)
	if target.is_empty():
		target = _room.exits.get(int(_player.global_position.x / 256.0), {})
	var room: RoomData = null
	if not target.is_empty():
		room = _level_data.room(target.room)
	if room == null:
		push_warning("This pipe leads nowhere yet")
		_player.visible = true
		return
	var feet: Vector2 = target.position
	var entrance_type: int = target.type
	if feet == Vector2.ZERO:
		feet = room.entrance
		entrance_type = room.entrance_type
	_move_to_room(room, feet)
	if entrance_type >= 1 and entrance_type <= 4:
		_player.pipe.start_exit(_player, entrance_type)


## A block rule's teleport: to `feet` in room `room_id` (this room when it is
## the same or ""), standing still. Unknown rooms are ignored.
func _on_teleport_requested(room_id: String, feet: Vector2) -> void:
	var room: RoomData = _room if room_id == "" or room_id == _room.id else _level_data.room(room_id)
	if room == null:
		return
	_player.x_raw = 0
	_player.y_speed = 0.0
	if room == _room:
		_player.global_position = feet
		_player.reset_physics_interpolation()
		_camera.snap_to_target()
		_spawner.load_screen(_view_rect())
	else:
		_move_to_room.call_deferred(room, feet)  # Not while the level runs its frame.


## Takes the capybara (and what it carries or rides) to `feet` in `room`.
func _move_to_room(room: RoomData, feet: Vector2) -> void:
	# What the capybara carries comes along (kept out of the sprites freed below).
	var held: Array[PillBug] = []
	var offsets: Array[Vector2] = []
	for thing: PillBug in [_player.carried, _player.carried_too]:
		if thing != null and is_instance_valid(thing):
			held.append(thing)
			offsets.append(thing.global_position - _player.global_position)
			_spawner.forget(thing)
			thing.get_parent().remove_child(thing)
	var mount := _player.mount
	if mount != null:
		mount.get_parent().remove_child(mount)
	_enter_room(room)
	_player.global_position = feet
	_player.reset_physics_interpolation()
	_player.visible = true
	_camera.snap_to_target()
	for i in held.size():
		_enemies.add_child(held[i])
		held[i].global_position = feet + offsets[i]
		held[i].reset_physics_interpolation()
	if mount != null:
		_level.add_effect(mount)
		mount.global_position = feet
		mount.reset_physics_interpolation()
	_spawner.load_screen(_view_rect())


## A pipe can be entered when it is linked to another pipe (not as the way
## out of a one-way link) or, if it was never linked, when its screen has an
## exit (converted levels).
func _pipe_leads_somewhere(door_cell: Vector2i, x: float) -> bool:
	if not _linked_exit(door_cell).is_empty():
		return true
	var index := _room.object_at(door_cell)
	if index >= 0 and _level_data.is_linked(_room.id, _room.objects[index]):
		return false
	return _room.exits.has(int(x / 256.0))


## Where the pipe at `door_cell` leads when it is linked to another pipe:
## {room, position, type} like a screen exit, or {}.
func _linked_exit(door_cell: Vector2i) -> Dictionary:
	var index := _room.object_at(door_cell)
	if index < 0:
		return {}
	var target := _level_data.pipe_target(_room.id, _room.objects[index])
	if target.is_empty():
		return {}
	var out := RoomData.pipe_exit(target.cell, target.dir)
	return {"room": _room.objects[index].link.room, "position": out.position, "type": out.type}


## The part of the level on screen.
func _view_rect() -> Rect2:
	var size := get_viewport_rect().size
	return Rect2(_camera.get_screen_center_position() - size / 2.0, size)


## Makes the node for a placed sprite, or null when the game does not have
## its type yet (listed once in the console).
func _make_sprite(entry: Dictionary) -> Node2D:
	var node := _factory.make(entry)
	if node == null and not _missing_sprites.has(entry.type):
		_missing_sprites[entry.type] = true
		print("Sprite %s is not in the game yet" % entry.type)
	return node


func _start_position() -> Vector2:
	if _midway_reached:
		if _room.midway != Vector2.ZERO:
			return _room.midway
		if _level.midway_position != Vector2.ZERO:
			return _level.midway_position
	return _room.entrance


func _on_message_requested(text: String) -> void:
	if text != "":
		_message_box.open(StringName(text))


func _spawn_goals() -> void:
	for child in _goals.get_children():
		child.queue_free()
	for sprite in _room.sprites:
		if sprite.type == &"base:goal_tape":
			var tape := GoalTape.new()
			_goals.add_child(tape)
			tape.setup(RoomData.feet_of(sprite.cell))
			var exit: int = clampi(sprite.get("extra", 0), 0, PackData.MAX_EXITS - 1)
			tape.reached.connect(func(_broke: bool) -> void: _on_goal_reached(exit))
	# Goal objects: the tape starts in the middle column one cell above the
	# bottom (as the reference level places it) and travels to the top.
	for object in _room.objects:
		if object.type == &"base:goal":
			var tape := GoalTape.new()
			_goals.add_child(tape)
			tape.turn_frames = GoalTape.travel_for(object.length)
			tape.setup(RoomData.feet_of(object.cell + Vector2i(1, -1)))
			var exit: int = object.get("exit", PackPlay.EXIT_NORMAL)
			tape.reached.connect(func(_broke: bool) -> void: _on_goal_reached(exit))
