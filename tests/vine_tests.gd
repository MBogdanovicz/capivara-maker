extends RefCounted
## Headless tests for the reference level's batch 5b: the vine block and
## climbing, hidden 1-up points, the hidden guava and message blocks. Run from
## physics_tests.gd, whose helpers they use.

const TILE := AsciiLevel.TILE_SIZE

var t: PhysicsTests
var _message := ""


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_vine_grows_up_to_ceiling()
	await test_climbing()
	await test_climbing_flips_facing()
	await test_hidden_points_in_order()
	await test_hidden_guava_pops_up()
	await test_placed_kite_rests()
	await test_message_block()


func _room(rows: Array) -> void:
	await t._setup(PackedStringArray(rows))


## ROM $01:C183: the vine rises 1 px per frame from the block and leaves a vine
## tile in every cell up to the one under the ceiling.
func test_vine_grows_up_to_ceiling() -> void:
	await _room(["############", "#..........#", "#..........#", "#..........#",
		"#....V.....#", "#..........#", "#..........#", "#S.........#", "############"])
	t._level.hit_from_below(Vector2i(5, 4), t._player)
	await t._frames(15)
	t._check(t._level.tile_at(Vector2i(5, 3)) != AsciiLevel.VINE, "no vine tile before the tip fills the cell")
	await t._frames(2)
	t._check(t._level.tile_at(Vector2i(5, 3)) == AsciiLevel.VINE, "the first vine tile after 16 frames")
	await t._frames(60)
	var cells := [Vector2i(5, 3), Vector2i(5, 2), Vector2i(5, 1)]
	var grown := cells.all(func(c: Vector2i) -> bool: return t._level.tile_at(c) == AsciiLevel.VINE)
	t._check(grown and t._level.tile_at(Vector2i(5, 0)) == AsciiLevel.GROUND, "it grows up to the ceiling")
	t._check(t._level.tile_at(Vector2i(5, 4)) == AsciiLevel.USED, "the block is used")


## ROM $00:CD39-DC2C: up holds onto the vine and climbs at 1 px per frame with
## no gravity; sideways at 16 until the body leaves the vine; a jump leaves it
## at -80.
func test_climbing() -> void:
	await _room(["#..........#", "#....w.....#", "#....w.....#", "#....w.....#",
		"#....w.....#", "#....w.....#", "#....w.....#", "#S...w.....#", "############"])
	var p := t._player
	p.global_position = Vector2(88, 128)
	await t._frames(3)
	t._input.up_held = true
	await t._frames(2)
	var y := p.global_position.y
	await t._frames(10)
	t._check(p.climb.active and is_equal_approx(y - p.global_position.y, 10.0), "up climbs 1 px per frame (%.1f)" % (y - p.global_position.y))
	t._input.up_held = false
	y = p.global_position.y
	await t._frames(10)
	t._check(p.climb.active and p.global_position.y == y, "letting go of up it hangs still, no gravity")
	t._input.direction = 1
	var x := p.global_position.x
	await t._frames(4)
	t._check(p.climb.active and is_equal_approx(p.global_position.x - x, 4.0), "sideways at 1 px per frame")
	await t._wait_for(func() -> bool: return not p.climb.active, 20)
	t._input.direction = 0
	t._check(not p.climb.active and p.global_position.x >= 96.0, "it lets go when its body leaves the vine")
	p.global_position = Vector2(88, 80)
	p.y_speed = 0.0
	t._input.up_held = true
	await t._wait_for(func() -> bool: return p.climb.active, 5)
	t._input.up_held = false
	t._input.spin_pressed = true
	await t._frames(1)
	t._input.spin_pressed = false
	await t._frames(1)
	t._check(p.climb.active and not p.is_spinning, "spin does not leave the vine")
	await t._press_jump()
	t._check(not p.climb.active and p.y_speed < -60.0, "a jump leaves the vine (y %.0f)" % p.y_speed)


## ROM $00:DC16: moving on the vine flips the facing every 8 frames; hanging
## still keeps it.
func test_climbing_flips_facing() -> void:
	await _room(["#..........#", "#....w.....#", "#....w.....#", "#....w.....#",
		"#....w.....#", "#....w.....#", "#....w.....#", "#S...w.....#", "############"])
	var p := t._player
	p.global_position = Vector2(88, 128)
	await t._frames(3)
	t._input.up_held = true
	await t._wait_for(func() -> bool: return p.climb.active, 5)
	var flips := 0
	var last := p.facing
	for i in 32:
		await t._frames(1)
		if p.facing != last:
			flips += 1
			last = p.facing
	t._check(flips == 4, "climbing up flips the facing every 8 frames (%d flips in 32)" % flips)
	t._input.up_held = false
	await t._frames(1)
	last = p.facing
	await t._frames(20)
	t._check(p.facing == last, "hanging still keeps the facing")
	t._input.up_held = false


func _one_ups() -> int:
	var n := 0
	for node in t.get_tree().get_nodes_in_group(&"items"):
		if (node as PowerItem).kind == PowerItem.Kind.ONE_UP:
			n += 1
	return n


## ROM $00:F28C: the four points in order pop out a 1-up; out of order, no.
func test_hidden_points_in_order() -> void:
	await _room(["#..............#", "#..............#", "#..............#",
		"#S....1234.....#", "################"])
	var p := t._player
	p._invulnerable = 999
	t._input.direction = 1
	await t._wait_for(func() -> bool: return p.global_position.x > 170.0, 120)
	t._input.direction = 0
	t._check(_one_ups() == 1, "walking through 1-2-3-4 pops out a 1-up (%d)" % _one_ups())
	await _room(["#..............#", "#..............#", "#..............#",
		"#.....1234....S#", "################"])
	p = t._player
	t._input.direction = -1
	await t._wait_for(func() -> bool: return p.global_position.x < 80.0, 120)
	t._input.direction = 0
	t._check(_one_ups() == 0, "in the wrong order, nothing")
	var lives := p.lives
	p.collect_item(PowerItem.Kind.ONE_UP)
	t._check(p.lives == lives + 1, "a 1-up gives a life")


## ROM $03:C30F: touching it pops a guava up at -64, not collectable at first.
func test_hidden_guava_pops_up() -> void:
	await _room(["#..........#", "#..........#", "#..........#", "#S.........#", "############"])
	var hidden := HiddenGuava.new()
	t._level.add_child(hidden)
	hidden.global_position = Vector2(80, 64)
	t._input.direction = 1
	await t._wait_for(func() -> bool: return not is_instance_valid(hidden), 120)
	t._input.direction = 0
	var item: PowerItem = null
	for node in t._level.get_children():
		if node is PowerItem:
			item = node
	t._check(item != null and item.kind == PowerItem.Kind.GUAVA and item.y_speed < 0.0 and not item.can_be_collected(),
		"a guava pops up out of nowhere and cannot be taken at once")


## ROM InitPowerUp/Feather $01:C6ED: a kite placed on the ground stays there;
## one with nothing around it swings down.
func test_placed_kite_rests() -> void:
	await _room(["#..........#", "#..........#", "#..........#", "#S.........#", "#_____######"])
	var kite := PowerItem.new()
	kite.kind = PowerItem.Kind.KITE
	t._level.add_child(kite)
	kite.rest_kite(Vector2(72, 64))
	var air := PowerItem.new()
	air.kind = PowerItem.Kind.KITE
	t._level.add_child(air)
	air.rest_kite(Vector2(120, 24))
	await t._frames(30)
	t._check(kite.global_position == Vector2(72, 64) and kite.can_be_collected(), "a kite on a ledge top stays put and can be taken")
	t._check(air.global_position.y > 24.0, "a kite in the air swings down")


func _on_message(text: String) -> void:
	_message = text


## A message block bumps like a block and then asks for its message.
func test_message_block() -> void:
	await _room(["#..........#", "#....I.....#", "#..........#", "#S.........#", "############"])
	_message = ""
	t._level.refresh_cell(Vector2i(5, 1), &"base:message", {"text": "Hi"})
	t._level.message_requested.connect(_on_message)
	t._level.hit_from_below(Vector2i(5, 1), t._player)
	await t._frames(AsciiLevel.BUMP_FRAMES + 1)
	t._check(_message == "Hi" and t._level.tile_at(Vector2i(5, 1)) == AsciiLevel.MESSAGE, "after its bump it shows its text and stays")
