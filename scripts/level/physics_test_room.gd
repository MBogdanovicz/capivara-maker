extends Node2D
## Main scene for the prototype: a room built to exercise every movement
## mechanic (long runway for the P-meter, gaps, stairs, a low ceiling for corner
## correction, one-way platforms and a tall wall for jump height), plus surprise
## blocks, spinner blocks and coins near the start.

const PillBugScene := preload("res://scenes/enemies/pill_bug.tscn")
const JabutiScene := preload("res://scenes/enemies/jabuti.tscn")

## Text map of the room; see AsciiLevel for the legend.
var map_rows := PackedStringArray([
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
	"#.....?P?TTG..........o.o.o...............................................................................................BBBB.....#",
	"#.................................TTT....................................................................................BBBBB.....#",
	"#.................................TTT.............................................................=====.................BBBBBB.....#",
	"#.................................TTT.........................................................................BBBBBBB..BBBBBBB.....#",
	"#.S.....E...E.....E...........J...........J.......?.T.................J.............######..E...######......E.........BBBBBBBB.....#",
	"##########################################################......############....####################################################",
	"##########################################################......############....####################################################",
	"##########################################################......############....####################################################",
])

var _enemies: Node2D

@onready var _level: AsciiLevel = $Level
@onready var _player: Capybara = $Capybara
@onready var _camera: DeadzoneCamera = $Camera


func _ready() -> void:
	_level.build(map_rows)
	_enemies = Node2D.new()
	_enemies.name = "Enemies"
	add_child(_enemies)
	_camera.bounds = _level.bounds
	_camera.set_target(_player)
	_player.died.connect(_on_player_died)
	_reset_player()


func _physics_process(_delta: float) -> void:
	if _player.global_position.y > _level.bounds.end.y + 64.0:
		_on_player_died()
	elif Input.is_action_just_pressed(&"reset_player"):
		_reset_player()


func _on_player_died() -> void:
	_player.lives -= 1
	if _player.lives <= 0:
		# No game over screen yet: start over.
		_player.lives = Capybara.START_LIVES
		_player.coins = 0
	_reset_player()


## Puts the capybara back at the start and restores the blocks, coins and enemies.
func _reset_player() -> void:
	_level.build(map_rows)
	_player.reset_state()
	_player.global_position = _level.spawn_position
	_player.reset_physics_interpolation()
	_camera.snap_to_target()
	_spawn_enemies()


func _spawn_enemies() -> void:
	for child in _enemies.get_children():
		child.queue_free()
	for i in _level.enemy_spawns.size():
		var spawn := _level.enemy_spawns[i]
		var scene := JabutiScene if _level.enemy_kinds[i] == &"jabuti" else PillBugScene
		var bug: PillBug = scene.instantiate()
		_enemies.add_child(bug)
		bug.global_position = spawn
		bug.face_toward(_player.global_position.x)  # Spawns facing the player (ROM $01:8575).
