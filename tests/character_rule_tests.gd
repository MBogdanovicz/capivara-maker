extends RefCounted
## Headless tests for a drawn character's and form's rules (BlockRules
## CHARACTER_TRIGGERS). Run from physics_tests.gd, whose helpers they use.

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	test_round_trip()
	await test_button_rules()
	await test_form_rules_only_with_form()
	await test_jump_land_stomp_hurt()
	await test_every_n()
	test_editor_lists()


## A rule for `trigger` (value `value`) giving `coins` coins.
func _coin_rule(trigger: StringName, value := 0, coins := 1) -> Dictionary:
	var rule := BlockRules.new_rule()
	rule.trigger = trigger
	rule.value = value
	var action := BlockRules.new_action(&"coins")
	action.value = coins
	rule.actions = [action]
	return rule


## A flat room whose played character has `rules`, plus `forms`.
func _start(rules: Array, forms := {}) -> Capybara:
	await t._setup(t._flat_map(40))
	var character := CharacterArt.new_character("Hero")
	character.rules = rules
	t._level.rules.load_character(&"character:1", character, forms)
	var c := t._player
	c.forms.setup(c, forms, c.physics)
	c.global_position.x = 160.0
	c.reset_physics_interpolation()
	c.coins = 0
	return c


func test_round_trip() -> void:
	var level := LevelEditor.blank_level()
	var character := CharacterArt.new_character("Hero")
	character.rules = [_coin_rule(&"button_pressed", 2)]
	level.characters[&"character:1"] = character
	var form := FormArt.new_form("Fire")
	form.rules = [_coin_rule(&"stomps")]
	level.forms[&"form:1"] = form
	var errors: Array[String] = []
	var back := LevelFormat.from_json(LevelFormat.to_json(level), errors)
	t._check(back != null, "a level with character and form rules loads (%s)" % ", ".join(errors))
	if back == null:
		return
	var rule: Dictionary = back.characters[&"character:1"].rules[0]
	t._check(rule.trigger == &"button_pressed" and rule.value == 2, "a character keeps its rules")
	t._check(back.forms[&"form:1"].rules[0].trigger == &"stomps", "and a form its own")


func test_button_rules() -> void:
	var run := BlockRules.BUTTONS.find(&"run")
	var c := await _start([_coin_rule(&"button_pressed", run), _coin_rule(&"button_released", run, 10)])
	t._input.run_held = true
	t._input.run_pressed = true
	await t._frames(1)
	t._input.run_pressed = false
	await t._frames(5)
	t._check(c.coins == 1, "pressing a button runs its rule once (%d coins)" % c.coins)
	t._input.run_held = false
	await t._frames(1)
	t._check(c.coins == 11, "letting it go runs the release rule (%d coins)" % c.coins)


func test_form_rules_only_with_form() -> void:
	var form := FormArt.new_form("Fire")
	form.rules = [_coin_rule(&"jumps")]
	var c := await _start([], {&"form:1": form})
	await t._press_jump()
	await t._wait_for(func() -> bool: return c.is_on_floor(), 120)
	t._check(c.coins == 0, "a form's rules do not run without the form")
	c.forms.set_form(c, &"form:1")
	await t._press_jump()
	await t._wait_for(func() -> bool: return c.is_on_floor(), 120)
	t._check(c.coins == 1, "they run while the capybara has it (%d coins)" % c.coins)


func test_jump_land_stomp_hurt() -> void:
	var c := await _start([_coin_rule(&"jumps"), _coin_rule(&"lands", 0, 2), _coin_rule(&"stomps", 0, 10), _coin_rule(&"hurt", 0, 20)])
	await t._press_jump()
	t._check(c.coins == 1, "jumping runs the jump rule (%d)" % c.coins)
	await t._wait_for(func() -> bool: return c.is_on_floor(), 120)
	t._check(c.coins == 3, "landing runs the landing rule (%d)" % c.coins)
	c.coins = 0
	var bug := t._spawn_bug(c.global_position, 0)
	c.global_position.y -= 40.0
	c.y_speed = 32.0
	c.reset_physics_interpolation()
	await t._wait_for(func() -> bool: return c.coins >= 10, 60)
	t._check(c.coins >= 10 and c.coins < 20, "stomping an enemy runs the stomp rule (%d)" % c.coins)
	if is_instance_valid(bug):
		bug.queue_free()
	c.coins = 0
	c.set_power(Capybara.Power.BIG)
	c._get_hurt()
	t._check(c.coins == 20, "getting hurt runs the hurt rule (%d)" % c.coins)
	await t._frames(Capybara.SHRINK_FRAMES + 2)


func test_every_n() -> void:
	var c := await _start([_coin_rule(&"every_n", 10)])
	await t._frames(31)
	t._check(c.coins == 3, "a character's every-N-frames rule runs on the capybara (%d)" % c.coins)


func test_editor_lists() -> void:
	var window := RulesWindow.new()
	window.for_character = true
	t._check(&"button_pressed" in window._triggers() and not &"top" in window._triggers(), "the character rules offer character triggers")
	t._check(not &"sprite_kill" in window._actions() and not &"enter_pipe" in window._actions() and &"set_y" in window._actions(),
		"and the actions that work on the capybara")
	window.free()
