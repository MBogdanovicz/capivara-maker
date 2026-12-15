extends RefCounted
## Headless tests for the pack's save (PackSave), when the map offers to save
## (PackPlay.save_offer), game over back to the save, infinite lives and the
## in-game choice prompt. Run from physics_tests.gd, whose helpers they use.

const PACK_NAME := "zz test save pack"

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	test_round_trip()
	test_bad_saves()
	test_save_offer()
	test_game_over_loads_save()
	test_infinite_lives()
	await test_prompt()
	await test_map_asks_to_save()
	DirAccess.remove_absolute(PackSave.path_for(_pack()))
	PackPlay.stop()


## Two levels: a level spot and a castle spot.
func _pack() -> PackData:
	var pack := PackData.new()
	pack.name = PACK_NAME
	for i in 2:
		pack.add_level(LevelEditor.blank_level())
	var map := pack.maps[0]
	map.spots.append({"x": 1, "y": 1, "model": "start"})
	map.spots.append({"x": 3, "y": 1, "model": "level", "level": "1"})
	map.spots.append({"x": 5, "y": 1, "model": "castle", "level": "2"})
	return pack


func test_round_trip() -> void:
	var pack := _pack()
	DirAccess.remove_absolute(PackSave.path_for(pack))
	PackPlay.start(pack)
	t._check(not PackPlay.ask_continue, "a pack without a save starts at once")
	PackPlay.found = {"1": [0, 2]}
	PackPlay.flags = {"Palace": true}
	PackPlay.cell = Vector2i(3, 1)
	PackPlay.lives = 9
	PackPlay.coins = 42
	PackPlay.power = Capybara.Power.KITE
	PackPlay.reserve = PowerItem.Kind.PEPPER
	t._check(PackSave.save() == OK, "the game saves")
	PackPlay.start(pack)
	t._check(PackPlay.ask_continue, "then starting the pack offers to continue")
	var loaded := PackSave.load_into()
	var same := PackPlay.found == {"1": [0, 2]} and PackPlay.flags == {"Palace": true} and PackPlay.cell == Vector2i(3, 1)
	t._check(loaded and same, "continuing loads the exits found, the flags and where the capybara stood")
	var carried := PackPlay.coins == 42 and PackPlay.power == Capybara.Power.KITE and PackPlay.reserve == PowerItem.Kind.PEPPER
	t._check(PackPlay.lives == 9 and carried, "lives, coins, form and reserve item are saved too (the original did not)")


func test_bad_saves() -> void:
	PackPlay.start(_pack())
	var good := PackSave.encode()
	var bad_map := good.duplicate()
	bad_map.map = "nowhere"
	var bad_found := good.duplicate()
	bad_found.found = {"1": "all"}
	var ok := not PackSave.apply("text") and not PackSave.apply(bad_map) and not PackSave.apply(bad_found)
	t._check(ok and PackSave.apply(JSON.parse_string(JSON.stringify(good))), "a save that does not fit is refused; a good one loads")
	var gone: Dictionary = JSON.parse_string(JSON.stringify(good))
	gone.found = {"9": [0.0], "1": [0.0, 7.0, 0.0]}
	t._check(PackSave.apply(gone) and PackPlay.found == {"1": [0]}, "levels the pack lost and bad exits are dropped")


func test_save_offer() -> void:
	PackPlay.start(_pack())
	PackPlay.cell = Vector2i(3, 1)
	PackPlay.enter("1")
	PackPlay.finish(PackPlay.EXIT_NORMAL)
	PackPlay.enter("1")
	PackPlay.finish(PackPlay.EXIT_NORMAL, {"Palace": false})
	t._check(PackPlay.save_offer == PackPlay.SaveOffer.NONE, "beating a plain level does not offer to save, even with a pack switch left off")
	PackPlay.cell = Vector2i(5, 1)
	PackPlay.enter("2")
	PackPlay.finish(PackPlay.EXIT_NORMAL)
	t._check(PackPlay.save_offer == PackPlay.SaveOffer.ASK, "beating a castle asks to save")
	PackPlay.save_offer = PackPlay.SaveOffer.NONE
	PackPlay.cell = Vector2i(3, 1)
	PackPlay.enter("1")
	PackPlay.finish(PackPlay.EXIT_NORMAL, {"Palace": true})
	t._check(PackPlay.save_offer == PackPlay.SaveOffer.ASK and PackPlay.flags.Palace, "so does a level that turned a pack flag on")
	PackPlay.pack.options[PackPlay.OPTION_SAVE_ALWAYS] = true
	PackPlay.save_offer = PackPlay.SaveOffer.NONE
	PackPlay.cell = Vector2i(3, 1)
	PackPlay.enter("1")
	PackPlay.finish(PackPlay.EXIT_NORMAL)
	t._check(PackPlay.save_offer == PackPlay.SaveOffer.AUTO, "with 'save always' any level saves")


func test_game_over_loads_save() -> void:
	var pack := _pack()
	PackPlay.start(pack)
	PackPlay.found = {"1": [0]}
	PackPlay.cell = Vector2i(3, 1)
	PackSave.save()
	PackPlay.found["2"] = [0]
	PackPlay.lives = 1
	PackPlay.coins = 50
	PackPlay.enter("2")
	PackPlay.died()
	var back := PackPlay.found == {"1": [0]} and PackPlay.cell == Vector2i(3, 1) and PackPlay.coins == 0
	t._check(PackPlay.game_over and back and PackPlay.lives == Capybara.START_LIVES, "a game over goes back to the last save")
	t._check(not PackPlay.ask_continue, "without asking to continue")


func test_infinite_lives() -> void:
	var pack := _pack()
	pack.options[PackPlay.OPTION_INFINITE_LIVES] = true
	PackPlay.start(pack)
	PackPlay.lives = 1
	t._check(not PackPlay.last_life(), "with infinite lives no life is the last")
	PackPlay.enter("1")
	PackPlay.died()
	t._check(PackPlay.lives == 1 and not PackPlay.game_over, "and dying costs none")


func test_prompt() -> void:
	var picked: Array[int] = []
	var choices: Array[String] = ["A", "B"]
	var prompt := ChoicePrompt.ask(t, "?", choices, func(index: int) -> void: picked.append(index))
	t._check(t.get_tree().paused, "a choice prompt pauses the game")
	prompt.pick(1)
	prompt.pick(0)
	await t._frames(1)
	t._check(picked == [1] and not t.get_tree().paused, "picking a choice closes it once and the game goes on")


func test_map_asks_to_save() -> void:
	var pack := _pack()
	pack.maps[0].spots[2].model = "palace"
	PackPlay.start(pack)
	PackPlay.ask_continue = false
	PackPlay.cell = Vector2i(5, 1)
	PackPlay.enter("2")
	PackPlay.finish(PackPlay.EXIT_NORMAL)
	var screen := OverworldScreen.new()
	t.add_child(screen)
	await t._frames(3)
	var prompts := screen.find_children("*", "ChoicePrompt", true, false)
	t._check(prompts.size() == 1, "back on the map after a palace, it asks to save")
	if not prompts.is_empty():
		(prompts[0] as ChoicePrompt).pick(1)
	screen.queue_free()
	await t._frames(1)
