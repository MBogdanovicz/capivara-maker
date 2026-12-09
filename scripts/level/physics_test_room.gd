extends Node2D
## Main scene for the prototype: a room built to exercise every movement
## mechanic (long runway for the P-meter, gaps, stairs, a low ceiling for corner
## correction, one-way platforms and a tall wall for jump height), plus surprise
## blocks, spinner blocks and coins near the start.
##
## It also runs the level rules: time limit, midway checkpoint and goal. F4
## switches to the test-only reference level when its file exists (see
## dev/README.md).

const PillBugScene := preload("res://scenes/enemies/pill_bug.tscn")
const JabutiScene := preload("res://scenes/enemies/jabuti.tscn")

## Frames in one second of level time: the counter restarts at $28 and the
## time drops when it goes below 0 (ROM $00:8E2D, $00:8D8A, $00:8E3D).
const FRAMES_PER_SECOND := 0x28 + 1
## Frames from crossing the goal until the level restarts. Simplified: the
## original walks the player to the right, counts the bonus and fades out
## (EndLevelTimer $1493 = $FF at $01:C0F1).
const GOAL_FRAMES := 0x100
## The reference level's two messages (original text).
const MESSAGES: Array[StringName] = [&"MESSAGE_HINT_SECRET", &"MESSAGE_HINT_KITE"]

## Text map of the room; see AsciiLevel for the legend.
var map_rows := PackedStringArray([
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#..................................................................................................................................#",
	"#............................................................................................................======................#",
	"#..................................................................................................................................#",
	"#....................................................................................................======........................#",
	"#.......................................................BBBBBBBBBB.................................................................#",
	"#......oooo..................................................................................======................................#",
	"#............................................................................................................................B.....#",
	"#.................................ooo.......................................................................................BB.....#",
	"#....................................................BBB....BBB....BBB.....................................................BBB.....#",
	"#.....?PKTTG..........o.o.o...............................................................................................BBBB.....#",
	"#.................................TTT....................................................................................BBBBB.....#",
	"#.................................TTT.............................................................=====.................BBBBBB.....#",
	"#.................................TTT.........................................................................BBBBBBB..BBBBBBB.....#",
	"#.S.....E...E.....E...........J...........J.......?.T.................J.............######..E...######......E.........BBBBBBBB.....#",
	"##########################################################......############....####################################################",
	"##########################################################......############....####################################################",
	"##########################################################......############....####################################################",
])

## Level time left in seconds; 0 = no limit. Read by the HUD.
var time_left := 0
## True after crossing the goal, until the restart.
var level_cleared := false

var _enemies: Node2D
var _goals: Node2D
var _spawner: SpriteSpawner
var _missing_sprites: Dictionary = {}
var _reference: ReferenceLevel = null
## The reference level itself, while _reference may be one of its bonus rooms.
var _main_reference: ReferenceLevel = null
var _time_frames := 0
var _midway_reached := false
var _midway_position := Vector2.ZERO
var _goal_timer := 0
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
	_spawner.factory = _make_sprite
	add_child(_spawner)
	_camera.set_target(_player)
	_player.died.connect(_on_player_died)
	_player.pipe.entered.connect(_on_pipe_entered)
	_player.ground_pounded.connect(_camera.shake)
	_level.midway_reached.connect(_on_midway_reached)
	_level.message_requested.connect(_on_message_requested)
	_message_box = MessageBox.new()
	add_child(_message_box)
	_restart_level()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_F4:
		_toggle_reference_level()


func _physics_process(_delta: float) -> void:
	if level_cleared:
		_goal_timer -= 1
		if _goal_timer <= 0:
			_restart_level()
		return
	_keep_player_inside()
	_spawner.tick(_view_rect())
	if _player.global_position.y > _level.bounds.end.y + 64.0:
		_on_player_died()
	elif Input.is_action_just_pressed(&"reset_player"):
		_reset_player()
	else:
		_tick_time()


func _toggle_reference_level() -> void:
	if _reference != null:
		_reference = null
	elif ReferenceLevel.exists():
		_reference = ReferenceLevel.load_file()
	else:
		push_warning("No reference level file: see dev/README.md")
		return
	_main_reference = _reference
	_restart_level()


## Starts the level from its beginning: no checkpoint, full time.
func _restart_level() -> void:
	_midway_reached = false
	level_cleared = false
	_player.scripted_input = null
	_player.set_physics_process(true)
	WorldClock.freeze_frames = 0
	_player.big_coins = 0
	_reset_player()


func _current_rows() -> PackedStringArray:
	return _reference.rows if _reference != null else map_rows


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
	_player.reach_midway()


func _on_goal_reached(_broke_tape: bool) -> void:
	if level_cleared:
		return
	level_cleared = true
	_goal_timer = GOAL_FRAMES
	GoalCoin.convert_all(get_tree(), _enemies, _view_rect())
	var walk := PlayerInput.new()
	walk.direction = 1
	_player.scripted_input = walk


## The key went into the keyhole: everything stops and the level ends
## through its secret exit (simplified: no spotlight, the level restarts).
func _on_keyhole_opened() -> void:
	if level_cleared:
		return
	level_cleared = true
	_goal_timer = GOAL_FRAMES
	WorldClock.freeze_frames = GOAL_FRAMES
	_player.set_physics_process(false)


func _on_player_died() -> void:
	_player.lives -= 1
	if _player.lives <= 0:
		# No game over screen yet: start over.
		_player.lives = Capybara.START_LIVES
		_player.coins = 0
		_midway_reached = false
	_player.big_coins = 0
	_reset_player()


## Puts the capybara back at the start (or the midway point) and restores the
## blocks, coins, enemies and time.
func _reset_player() -> void:
	_reference = _main_reference
	_level.build(_current_rows())
	_place_message_blocks()
	_camera.bounds = _level.bounds
	if _midway_reached:
		_level.erase_midway_tape()
	time_left = _reference.time if _reference != null else 0
	_time_frames = FRAMES_PER_SECOND - 1
	_player.reset_state()
	_player.global_position = _start_position()
	_player.reset_physics_interpolation()
	_camera.snap_to_target()
	_spawn_enemies()
	_spawn_goals()
	var sprites: Array[Dictionary] = []
	if _reference != null:
		sprites = _reference.sprites
	_spawner.setup(sprites)
	_spawner.load_screen(_view_rect())


## Went into a pipe: the exit of the screen it is on (256 px wide, like the
## original's screen exits) says where to go; the level's time keeps running.
func _on_pipe_entered(_action: int) -> void:
	var target: Dictionary = {}
	if _reference != null:
		target = _reference.exits.get(int(_player.global_position.x / 256.0), {})
	var room: ReferenceLevel = null
	if not target.is_empty():
		var path := ReferenceLevel.path_for(target.level)
		room = _main_reference if path == ReferenceLevel.DEFAULT_PATH else ReferenceLevel.load_file(path)
	if room == null:
		push_warning("This pipe leads nowhere yet (no level file): see dev/README.md")
		_player.visible = true
		return
	var feet: Vector2 = target.position
	var entrance_type: int = target.type
	if feet == Vector2.ZERO:
		feet = room.entrance
		entrance_type = room.entrance_type
	_reference = room
	# What the capybara carries comes along (kept out of the sprites freed below).
	var held := _player.carried
	var held_offset := Vector2.ZERO
	if held != null and is_instance_valid(held):
		held_offset = held.global_position - _player.global_position
		_spawner.forget(held)
		held.get_parent().remove_child(held)
	var mount := _player.mount
	if mount != null:
		mount.get_parent().remove_child(mount)
	_level.build(room.rows)
	_place_message_blocks()
	_camera.bounds = _level.bounds
	if room == _main_reference and _midway_reached:
		_level.erase_midway_tape()
	_player.global_position = feet
	_player.reset_physics_interpolation()
	_player.visible = true
	_camera.snap_to_target()
	_spawn_enemies()
	if held != null and is_instance_valid(held):
		_enemies.add_child(held)
		held.global_position = feet + held_offset
		held.reset_physics_interpolation()
	if mount != null:
		_level.add_effect(mount)
		mount.global_position = feet
		mount.reset_physics_interpolation()
	_spawn_goals()
	_spawner.setup(room.sprites)
	_spawner.load_screen(_view_rect())
	if entrance_type >= 1 and entrance_type <= 4:
		_player.pipe.start_exit(_player, entrance_type)


## The part of the level on screen.
func _view_rect() -> Rect2:
	var size := get_viewport_rect().size
	return Rect2(_camera.get_screen_center_position() - size / 2.0, size)


## Makes the node for one of the reference level's sprites, or null when the
## game does not have it yet (listed once in the console).
func _make_sprite(number: int, feet: Vector2, tile_x: int) -> Node2D:
	var node: Node2D = null
	match number:
		0x71, 0x72, 0x73:
			var bird := QueroQuero.new()
			bird.setup_from_sprite(number, tile_x)
			_enemies.add_child(bird)
			bird.global_position = feet
			bird.start(_player.global_position.x)
			node = bird
		0x09:
			var jabuti: Jabuti = JabutiScene.instantiate()
			jabuti.make_winged(int(feet.y / AsciiLevel.TILE_SIZE) - 1)
			_enemies.add_child(jabuti)
			jabuti.global_position = feet
			jabuti.face_toward(_player.global_position.x)
			node = jabuti
		0x4F:
			var plant := JumpingBromeliad.new()
			_enemies.add_child(plant)
			plant.place(feet)
			node = plant
		0x99:
			var lily := FireLily.new()
			_enemies.add_child(lily)
			lily.global_position = feet
			node = lily
		0x98:
			var monkey := Macaco.new()
			monkey.setup_pitcher(tile_x)
			_enemies.add_child(monkey)
			monkey.global_position = feet
			monkey.face_toward(_player.global_position.x)
			node = monkey
		0x77:
			var kite := PowerItem.new()
			kite.kind = PowerItem.Kind.KITE
			_enemies.add_child(kite)
			kite.rest_kite(feet)
			node = kite
		0x80:
			var key := GoldKey.new()
			_enemies.add_child(key)
			key.global_position = feet
			node = key
		0x0E:
			var keyhole := Keyhole.new()
			_enemies.add_child(keyhole)
			keyhole.global_position = feet
			keyhole.opened.connect(_on_keyhole_opened)
			node = keyhole
		0xC7:
			var hidden := HiddenGuava.new()
			_enemies.add_child(hidden)
			hidden.global_position = feet
			node = hidden
		0x7B, 0xB9:
			pass  # Placed with the level (goal tape, message blocks).
		_:
			if not _missing_sprites.has(number):
				_missing_sprites[number] = true
				print("Reference level: sprite %02X is not in the game yet" % number)
	return node


func _start_position() -> Vector2:
	if _reference != null:
		return _reference.midway if _midway_reached else _reference.entrance
	if _midway_reached and _level.midway_position != Vector2.ZERO:
		return _level.midway_position
	return _level.spawn_position


## Message blocks are sprites in the original ($B9) but act as solid blocks,
## so they are placed with the level. The x position picks the message
## (ROM `$03:8D80`: x & $10).
func _place_message_blocks() -> void:
	if _reference == null:
		return
	for sprite in _reference.sprites:
		if sprite.number == 0xB9:
			var cell := _level.cell_at(sprite.position - Vector2(0, 1))
			_level.place_message_block(cell, (cell.x & 1) + 1)


func _on_message_requested(index: int) -> void:
	_message_box.open(MESSAGES[clampi(index, 1, MESSAGES.size()) - 1])


func _spawn_goals() -> void:
	for child in _goals.get_children():
		child.queue_free()
	var spots: Array[Vector2] = _level.goal_spawns.duplicate()
	if _reference != null:
		for sprite in _reference.sprites:
			if sprite.number == 0x7B:
				spots.append(sprite.position)
	for spot in spots:
		var tape := GoalTape.new()
		_goals.add_child(tape)
		tape.setup(spot)
		tape.reached.connect(_on_goal_reached)


func _spawn_enemies() -> void:
	for child in _enemies.get_children():
		child.queue_free()
	for i in _level.enemy_spawns.size():
		var spawn := _level.enemy_spawns[i]
		var scene := JabutiScene if _level.enemy_kinds[i] == &"jabuti" else PillBugScene
		var bug: PillBug = scene.instantiate()
		_enemies.add_child(bug)
		bug.global_position = spawn
		bug.reset_physics_interpolation()
		bug.face_toward(_player.global_position.x)  # Spawns facing the player (ROM $01:8575).
