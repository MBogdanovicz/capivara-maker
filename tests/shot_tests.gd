extends RefCounted
## Headless tests for a drawn form's abilities: its own shot (FormArt
## "shot", Shooting, Ember) and editable flying and gliding (PlayerPhysics
## kite_* values). Run from physics_tests.gd, whose helpers they use.

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	test_clean_and_round_trip()
	await test_straight_shot()
	await test_limit_and_model()
	await test_drop_goes_out_on_ground()
	await test_through_walls()
	await test_knock_and_pierce()
	await test_aim_up()
	await test_art()
	await test_glide_only()
	await test_glide_fall_speed()


## A flat room; the capybara has drawn form "form:1" (Model `model`) with `shot`.
func _start(shot: Dictionary, model := Capybara.Power.BIG, rows := PackedStringArray()) -> Capybara:
	await t._setup(rows if not rows.is_empty() else t._flat_map(40))
	var form := FormArt.new_form("Shooter")
	form.model = model
	form.shot = shot
	var c := t._player
	c.forms.setup(c, {&"form:1": form}, c.physics)
	c.forms.set_form(c, &"form:1")
	c.global_position.x = 120.0
	c.reset_physics_interpolation()
	c.facing = 1
	return c


func _shoot() -> void:
	t._input.run_pressed = true
	await t._frames(1)
	t._input.run_pressed = false


func test_clean_and_round_trip() -> void:
	var shot := FormArt.clean_shot({"sprite": "sprite:2", "speed_x": 500, "effect": 9, "pierce": true, "junk": 1})
	var ok: bool = shot.sprite == &"sprite:2" and shot.speed_x == 96 and shot.effect == 3 and shot.pierce and not shot.has("junk")
	t._check(ok, "a shot keeps known values, in range (%s)" % shot)
	t._check(FormArt.clean_shot({}).is_empty(), "no shot stays no shot")
	var level := LevelEditor.blank_level()
	var form := FormArt.new_form("Shooter")
	form.shot = {"sprite": &"", &"speed_x": 64, &"gravity": 0}
	level.forms[&"form:1"] = form
	var errors: Array[String] = []
	var back := LevelFormat.from_json(LevelFormat.to_json(level), errors)
	t._check(back != null and back.forms[&"form:1"].shot.get(&"speed_x") == 64, "a form's shot is saved and loaded (%s)" % ", ".join(errors))


func test_straight_shot() -> void:
	var c := await _start(FormArt.SHOT_PRESETS[&"straight"])
	await _shoot()
	var embers := c._my_embers()
	t._check(embers.size() == 1, "a form with a shot shoots on a run press")
	if embers.is_empty():
		return
	var ember := embers[0]
	var y := ember.global_position.y
	var x := ember.global_position.x
	await t._frames(10)
	t._check(is_equal_approx(ember.global_position.y, y) and is_equal_approx(ember.global_position.x - x, 40.0),
		"a straight shot flies level at its speed (moved %s)" % (ember.global_position - Vector2(x, y)))


func test_limit_and_model() -> void:
	var c := await _start({&"max": 1, &"speed_x": 8, &"gravity": 0, &"speed_y": 0, &"bounce": 0})
	await _shoot()
	await t._frames(2)
	await _shoot()
	t._check(c._my_embers().size() == 1, "its limit on screen holds")
	await t._setup(t._flat_map(40))
	t._player.set_power(Capybara.Power.BIG)
	await _shoot()
	t._check(t._player._my_embers().is_empty(), "a big capybara without a shot does not shoot")


func test_drop_goes_out_on_ground() -> void:
	var c := await _start(FormArt.SHOT_PRESETS[&"drop"])
	await _shoot()
	t._check(c._my_embers().size() == 1, "the dropped shot comes out")
	await t._wait_for(func() -> bool: return c._my_embers().is_empty(), 60)
	t._check(c._my_embers().is_empty(), "with no bounce the ground puts it out")


func test_through_walls() -> void:
	var rows := PackedStringArray([
		"#....................#",
		"#....................#",
		"#............#.......#",
		"#............#.......#",
		"#S...........#.......#",
		"######################",
	])
	var c := await _start({&"speed_x": 48, &"speed_y": 0, &"gravity": 0, &"bounce": 0, &"through_walls": true}, Capybara.Power.BIG, rows)
	c.global_position.x = 100.0
	c.reset_physics_interpolation()
	await _shoot()
	var embers := c._my_embers()
	await t._frames(50)
	t._check(not embers.is_empty() and is_instance_valid(embers[0]) and embers[0].global_position.x > 13 * 16 + 16, "a shot through blocks passes walls")


func test_knock_and_pierce() -> void:
	var c := await _start({&"speed_x": 48, &"speed_y": 0, &"gravity": 0, &"bounce": 0, &"effect": Ember.Effect.KNOCK, &"pierce": true})
	var first := t._spawn_bug(Vector2(c.global_position.x + 40, c.global_position.y), 0)
	var second := t._spawn_bug(Vector2(c.global_position.x + 70, c.global_position.y), 0)
	var ids := [first.get_instance_id(), second.get_instance_id()]
	await _shoot()
	var embers := c._my_embers()
	t._check(not embers.is_empty() and embers[0].value(&"effect") == Ember.Effect.KNOCK, "the knocking shot comes out")
	await t._frames(30)
	var out := ids.all(func(id: int) -> bool:
		var bug := instance_from_id(id) as PillBug
		return bug == null or bug.mode == PillBug.Mode.DEAD)
	t._check(out, "a piercing shot knocks out every enemy on its way")


func test_aim_up() -> void:
	var c := await _start({&"speed_x": 64, &"speed_y": 0, &"gravity": 0, &"bounce": 0, &"aim": Ember.Aim.UP})
	t._input.up_held = true
	await _shoot()
	t._input.up_held = false
	var embers := c._my_embers()
	t._check(not embers.is_empty() and embers[0].x_speed == 0.0 and embers[0].y_speed == -64.0, "holding up aims it straight up")
	var ember := Ember.new()
	ember.shot = {&"speed_x": 64, &"speed_y": 0, &"aim": Ember.Aim.UP}
	ember.aim(1, true, false, 1)
	t._check(ember.x_speed == 0.0 and ember.y_speed == -64.0, "aiming up only: a side held still shoots straight up")
	ember.shot = {&"speed_x": 64, &"speed_y": 0, &"aim": Ember.Aim.UP_DIAGONAL}
	ember.aim(1, true, false, -1)
	var diagonal := ember.x_speed == -45.0 and ember.y_speed == -45.0 and ember.direction == -1
	t._check(diagonal, "up and a side aim it up that way, at the same speed (%s, %s)" % [ember.x_speed, ember.y_speed])
	ember.aim(1, false, true, 1)
	t._check(ember.x_speed == 64.0 and ember.y_speed == 0.0, "down does not aim when only up is allowed")
	ember.shot = {&"speed_x": 64, &"speed_y": 0, &"aim": Ember.Aim.EIGHT}
	ember.aim(1, false, true, 1)
	t._check(ember.x_speed == 45.0 and ember.y_speed == 45.0, "all 8 ways: down and a side aim it down diagonally")
	ember.aim(1, false, true, 0)
	t._check(ember.x_speed == 0.0 and ember.y_speed == 64.0, "and down alone straight down")
	ember.free()
	c.forms.level_forms[&"form:1"].shot = {&"speed_x": 64, &"speed_y": 0, &"gravity": 0, &"bounce": 0, &"aim": Ember.Aim.EIGHT}
	for old in c._my_embers():
		old.queue_free()
	await t._frames(1)
	t._input.down_held = true
	await t._frames(2)
	t._check(c.is_ducking, "down on the ground ducks")
	await _shoot()
	t._input.down_held = false
	embers = c._my_embers()
	var forward := not embers.is_empty() and embers[0].x_speed == 64.0 and embers[0].y_speed == 0.0
	t._check(forward, "all 8 ways: ducking on the ground shoots forward (%s)" % [[embers[0].x_speed, embers[0].y_speed] if not embers.is_empty() else "none"])


func test_art() -> void:
	var c := await _start({"sprite": &"sprite:1"})
	var art := SpriteArt.new_sprite("Star", &"base:none")
	art.width = 8
	art.height = 8
	art.box = Rect2i(1, 1, 6, 6)
	var frame := PackedByteArray()
	frame.resize(64)
	frame.fill(2)
	art.states = {&"idle": {"frames": [frame, frame], "speed": 4}}
	c.forms.level_sprites = {&"sprite:1": art}
	c.forms.level_forms[&"form:1"].shot = {"sprite": &"sprite:1"}
	await _shoot()
	var embers := c._my_embers()
	t._check(not embers.is_empty() and embers[0].textures.size() == 2, "a shot shows its drawn sprite's frames")
	if not embers.is_empty():
		var rect := embers[0].get_contact_rect()
		t._check(rect.size == Vector2(6, 6) and is_equal_approx(rect.get_center().y, embers[0].global_position.y), "and touches with its box (%s)" % rect)


func test_glide_only() -> void:
	var c := await _start({}, Capybara.Power.KITE)
	c.physics = CharacterArt.apply_physics(c.physics, {&"kite_takeoff_frames": 0})
	c.kite.takeoff_timer = 40
	t._check(not c.kite._can_take_off(c), "a kite form with no take-off time never flies")


func test_glide_fall_speed() -> void:
	var c := await _start({}, Capybara.Power.KITE)
	c.physics = CharacterArt.apply_physics(c.physics, {&"kite_float_fall_speed": 6})
	t._input.jump_held = true
	await t._press_jump()
	await t._wait_for(func() -> bool: return c.y_speed > 0.0, 80)
	await t._frames(20)
	t._check(c.y_speed == 6.0, "gliding falls at the form's speed (%.1f)" % c.y_speed)
	t._input.jump_held = false
	await t._wait_for(func() -> bool: return c.is_on_floor(), 120)
