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
	t._check(is_equal_approx(p.global_position.y, 80.0 - GoldKey.STAND_HEIGHT), "it stands on the key (%.1f)" % p.global_position.y)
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
