extends RefCounted
## Headless tests for the key and the keyhole (reference level batch 6). Run
## from physics_tests.gd, whose helpers they use.

const ROOM := [
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#S.................#",
	"####################",
]

var t: PhysicsTests
var _opened := 0


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_key_is_solid()
	await test_carry_and_let_go()
	await test_keyhole_opens()
	await test_key_ignores_enemies_and_bounces_low()
	await test_key_goes_through_pipe()
	await test_key_settles()
	await test_key_jump()
	await test_grab_with_jump()
	await test_spin_lands_on_key()
	await test_kite_spin_skips_key()
	await test_key_let_go_in_wall_shakes()


func _key_at(x: float) -> GoldKey:
	var key := GoldKey.new()
	t._level.add_child(key)
	key.global_position = Vector2(x, 5 * 16)
	return key


## ROM $01:AAB7: the key is solid; the capybara stands on it and never wakes
## it up.
func test_key_is_solid() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var key := _key_at(80)
	t._input.direction = 1
	await t._frames(60)
	t._check(p.global_position.x < key.global_position.x - 6.0 and key.mode == PillBug.Mode.STUNNED,
		"walking into the key: pushed back at its side (%.1f)" % p.global_position.x)
	t._input.direction = 0
	p.global_position = Vector2(80, 40)
	p.y_speed = 0.0
	await t._wait_for(func() -> bool: return p.y_speed == 0.0 and p.global_position.y > 60.0, 60)
	await t._frames(2)
	t._check(absf(p.global_position.y - (80.0 - GoldKey.STAND_HEIGHT)) < 1.0 and p.y_speed < 16.0, "it stands on the key (%.1f)" % p.global_position.y)
	await t._press_jump()
	t._check(p.y_speed < -40.0, "and can jump off it (%.0f)" % p.y_speed)
	await t._frames(600)
	t._check(key.mode == PillBug.Mode.STUNNED, "the key never wakes up")


## ROM $01:A033-A041: run picks it up; no direction drops it, a direction
## kicks it.
func test_carry_and_let_go() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var key := _key_at(60)
	t._input.run_held = true
	t._input.direction = 1
	await t._wait_for(func() -> bool: return p.carried == key, 60)
	t._check(p.carried == key, "run picks the key up")
	t._input.direction = 0
	await t._frames(30)
	t._input.run_held = false
	await t._frames(1)
	t._check(key.mode == PillBug.Mode.STUNNED and absf(key.x_speed) < 10.0, "let go with no direction: dropped (x %.0f)" % key.x_speed)
	await t._frames(20)
	p.global_position.x = key.global_position.x - 10.0
	t._input.run_held = true
	await t._wait_for(func() -> bool: return p.carried == key, 30)
	t._input.direction = 1
	t._input.run_held = false
	await t._frames(1)
	t._input.direction = 0
	t._check(key.x_speed > 30.0, "let go holding a direction: kicked (x %.0f)" % key.x_speed)


func _on_opened() -> void:
	_opened += 1


## ROM $01:E1C8: the key in the capybara's hands opens the keyhole.
func test_keyhole_opens() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	_opened = 0
	var hole := Keyhole.new()
	t._level.add_child(hole)
	hole.global_position = Vector2(200, 5 * 16)
	hole.opened.connect(_on_opened)
	var key := _key_at(60)
	t._input.run_held = true
	t._input.direction = 1
	await t._wait_for(func() -> bool: return p.carried == key, 60)
	await t._wait_for(func() -> bool: return _opened > 0, 200)
	t._input.direction = 0
	t._input.run_held = false
	t._check(_opened == 1 and hole.is_open, "carrying the key into the keyhole opens it")


## $1686 bit 3: a kicked key passes through enemies; it lands with the low
## bounce table ($01:97AF, no offset).
func test_key_ignores_enemies_and_bounces_low() -> void:
	await t._setup(PackedStringArray(ROOM))
	var bug := t._spawn_bug(Vector2(160, 5 * 16), -1)
	var key := _key_at(100)
	key.x_speed = 46.0
	await t._frames(40)
	t._check(key.mode == PillBug.Mode.STUNNED and bug.mode == PillBug.Mode.WALK, "a kicked key passes through a walker")
	key.global_position = Vector2(60, 16)
	key.x_speed = 0.0
	key.y_speed = 0.0
	var lowest := 0.0
	for i in 60:
		await t._frames(1)
		lowest = minf(lowest, key.y_speed)
	t._check(lowest >= -24.0 and lowest < 0.0, "falling, it bounces up at most 24 (%.0f)" % lowest)


## The carried key goes through a pipe with the capybara.
func test_key_goes_through_pipe() -> void:
	await t._setup(PackedStringArray(["#...........#", "#...........#", "#...........#",
		"#S...vv.....#", "#....pp.....#", "#############"]))
	var p := t._player
	var key := _key_at(96)
	key.global_position = Vector2(96, 48)
	p.global_position = Vector2(96, 48)
	t._input.run_held = true
	await t._wait_for(func() -> bool: return p.carried == key, 10)
	t._input.down_held = true
	await t._wait_for(func() -> bool: return p.pipe.is_active(), 5)
	t._input.down_held = false
	var offset := key.global_position - p.global_position
	await t._frames(20)
	t._check(p.carried == key and (key.global_position - p.global_position).is_equal_approx(offset),
		"the key moves down the pipe with the capybara")
	p.pipe.cancel(p)
	t._input.run_held = false


## The bounces die out (the original's subpixel Y): it stops within 2 s.
func test_key_settles() -> void:
	await t._setup(PackedStringArray(ROOM))
	var key := _key_at(100)
	key.global_position = Vector2(100, 16)
	await t._frames(120)
	var y := key.global_position.y
	var still := true
	for i in 30:
		await t._frames(1)
		still = still and key.global_position.y == y and key.y_speed >= 0.0
	t._check(still and is_equal_approx(y, 80.0), "a dropped key stops bouncing (y %.2f)" % y)


## Standing on a key thrown up, the capybara falls with it and can jump off
## it in the air.
func test_key_jump() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var key := _key_at(100)
	key.global_position = Vector2(100, 30)
	key.y_speed = -20.0
	p.global_position = Vector2(100, 30 - GoldKey.STAND_HEIGHT - 2.0)
	p.y_speed = 0.0
	var glued := 0
	for i in 12:
		await t._frames(1)
		if absf(p.global_position.y - (key.global_position.y - GoldKey.STAND_HEIGHT)) < 1.0:
			glued += 1
	t._check(glued >= 10, "standing on a key in the air, it moves with the key (%d/12)" % glued)
	await t._press_jump()
	t._check(p.y_speed < -40.0 and key.global_position.y < 80.0, "and jumps off it in mid-air (%.0f)" % p.y_speed)


## Run and jump pressed in the same frame on top of the key: the original's
## sprite pass still sees the capybara on it, so it jumps holding the key.
func test_grab_with_jump() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	var key := _key_at(80)
	p.global_position = Vector2(80, 40)
	p.y_speed = 0.0
	await t._wait_for(func() -> bool: return p.y_speed == 0.0 and p.global_position.y > 60.0, 60)
	await t._frames(2)
	t._input.run_held = true
	await t._press_jump()
	await t._frames(1)
	t._check(p.carried == key and p.y_speed < -40.0, "run + jump on the key: jumps holding it (%.0f)" % p.y_speed)
	t._input.run_held = false


## Landing on the key counts as landing on the ground (ROM $00:EE1D): a spin
## jump ends there.
func test_spin_lands_on_key() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	_key_at(80)
	p.global_position = Vector2(80, 40)
	p.y_speed = 0.0
	p.is_spinning = true
	await t._wait_for(func() -> bool: return p.y_speed == 0.0 and p.global_position.y > 60.0, 60)
	await t._frames(2)
	t._check(not p.is_spinning, "a spin jump ends on landing on the key")


## Tweaker $166E bit 5 (ROM $02:93BE): the kite spin does not hit the key.
func test_kite_spin_skips_key() -> void:
	await t._setup(PackedStringArray(ROOM))
	var p := t._player
	p.set_power(Capybara.Power.KITE)
	await t._frames(60)
	p.global_position.x = 100.0
	var key := _key_at(82.0)
	await t._frames(10)
	p.facing = 1
	t._input.run_held = true
	t._input.run_pressed = true
	await t._frames(1)
	t._input.run_pressed = false
	t._check(p.kite.is_spinning(), "kite spin started")
	var moved := 0.0
	for i in 18:
		await t._frames(1)
		moved = maxf(moved, absf(key.x_speed) + absf(key.y_speed))
	t._input.run_held = false
	t._check(moved < 1.0 and p.carried == null, "the kite spin leaves the key alone (%.0f)" % moved)


## ROM $01:91BE/$01:9278 ($190F bit 7): a key let go inside a wall checks one
## side point per frame and is pushed 4 px away from a block there, so deep in
## a wall it shakes from side to side and stays.
func test_key_let_go_in_wall_shakes() -> void:
	await t._setup(PackedStringArray(["#..............#", "#.......#####..#", "#.......#####..#", "#S......#####..#", "################"]))
	var key := GoldKey.new()
	t._level.add_child(key)
	key.global_position = Vector2(10.5 * 16, 3 * 16 - 4)  # Two blocks into the wall, in the air.
	var xs := {}
	for i in 40:
		await t._frames(1)
		xs[key.global_position.x] = true
	var inside := key.global_position.x > 8 * 16 and key.global_position.x < 13 * 16
	t._check(key.in_wall and inside and xs.size() >= 2, "it stays in the wall, shaking (%d x positions, x %.1f)" % [xs.size(), key.global_position.x])
	t._check(key.global_position.y == 3 * 16 or key.global_position.y == 2 * 16, "it rests on a block row inside the wall (y %.1f)" % key.global_position.y)
	key.queue_free()
