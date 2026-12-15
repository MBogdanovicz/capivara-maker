extends RefCounted
## Headless tests for the built-in palace switch (BlockPresets.PARTS, object
## base:palace_switch) in the game scene: pressing it, the pack flag, and
## the "yump" (a jump on the one frame after pressing it). Run from
## physics_tests.gd, whose helpers they use.

const MainScene := preload("res://scenes/main.tscn")
const SWITCH := Vector2i(10, LevelEditor.NEW_HEIGHT - 4)

var t: PhysicsTests
var _hidden: Array[Node] = []


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_press()
	await test_yump()


## The game on a blank level with the palace switch at SWITCH (top-left),
## the capybara falling onto its middle. Returns [game, capybara].
func _game() -> Array:
	var level := LevelEditor.blank_level()
	level.first_room().entrance = RoomData.feet_of(Vector2i(4, LevelEditor.NEW_HEIGHT - 3))
	level.first_room().objects.append({"type": &"base:palace_switch", "cell": SWITCH, "dir": 0, "length": 2})
	EditorSession.level = level
	EditorSession.playtesting = true
	# The runner's own test level would answer for "level" first.
	for other in t.get_tree().get_nodes_in_group(&"level"):
		other.remove_from_group(&"level")
		_hidden.append(other)
	var game: Node = MainScene.instantiate()
	t.add_child(game)
	await t._frames(2)
	var player: Capybara = game.get_node("Capybara")
	player.scripted_input = PlayerInput.new()
	player.global_position = Vector2((SWITCH.x + 1) * 16, (SWITCH.y - 3) * 16)
	player.y_speed = 0.0
	player.reset_physics_interpolation()
	return [game, player]


func _end(game: Node) -> void:
	game.queue_free()
	for other in _hidden:
		if is_instance_valid(other):
			other.add_to_group(&"level")
	_hidden.clear()
	EditorSession.level = null
	EditorSession.playtesting = false
	await t._frames(1)


func test_press() -> void:
	var made: Array = await _game()
	var game: Node = made[0]
	var player: Capybara = made[1]
	await t._wait_for(func() -> bool: return game.level_cleared, 60)
	var level: AsciiLevel = game.get_node("Level")
	var top_gone := level.drawn_id(SWITCH) == &"" and level.drawn_id(SWITCH + Vector2i.RIGHT) == &""
	var flat := level.drawn_id(SWITCH + Vector2i.DOWN) == &"base:palace_fl" and level.drawn_id(SWITCH + Vector2i.ONE) == &"base:palace_fr"
	t._check(game.level_cleared and top_gone and flat, "stepping on the palace switch presses it: the top row goes, the bottom lies flat")
	t._check(level.rules.state.pack_flags({}) == {"Palace": true}, "and turns the pack flag on (no level switch needed)")
	await t._frames(20)
	t._check(WorldClock.is_frozen(), "sprites lock after the press ($00:C948)")
	var still := not player.is_physics_processing() and absf(player.global_position.y - SWITCH.y * 16) < 0.01
	t._check(still, "the capybara on the ground stays where it is ($00:C915)")
	await _end(game)


## A jump pressed `offset` frames after the first frame on the switch (the
## press comes the frame after landing, like the original's block code on
## the landing frame: then the jump still sees the ground).
func _jumps_at(offset: int) -> bool:
	var made: Array = await _game()
	var game: Node = made[0]
	var player: Capybara = made[1]
	await t._wait_for(func() -> bool: return player.is_on_floor(), 60)
	for i in offset:
		await t._frames(1)
	var jump := PlayerInput.new()
	jump.jump_pressed = true
	jump.jump_held = true
	player.scripted_input = jump
	await t._frames(1)
	if player.scripted_input == jump:
		var held := PlayerInput.new()
		held.jump_held = true
		player.scripted_input = held
	var before := player.global_position.y
	await t._frames(4)
	var rose: bool = player.global_position.y < before and player.is_physics_processing() and game.level_cleared
	if rose:
		await t._frames(20)
		var y := player.global_position.y
		await t._frames(10)
		t._check(not player.is_physics_processing() and player.global_position.y == y and y < before,
			"after a yump the message box freezes the capybara in the air ($00:C95B)")
	await _end(game)
	return rose


func test_yump() -> void:
	var works: Array[int] = []
	for offset in 4:
		if await _jumps_at(offset):
			works.append(offset)
	t._check(works.size() == 1, "a yump works on exactly one frame after pressing the switch: %s" % str(works))
