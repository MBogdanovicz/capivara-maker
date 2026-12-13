extends RefCounted
## Headless tests for the lapwing (diving / taking-off flier), the blue
## shell-less jabuti it can turn into, and the sprite spawner. Run from
## physics_tests.gd, whose helpers they use.

const TILE := AsciiLevel.TILE_SIZE
const PillBugScene := preload("res://scenes/enemies/pill_bug.tscn")

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_diver_settles_climbing()
	await test_take_off_runs_hops_and_levels_out()
	await test_stomped_plain_flier_falls()
	await test_stomped_kite_carrier_drops_kite_and_turns_blue()
	await test_blue_jabuti_turns_back_at_ledge()
	await test_spawner_loads_at_screen_edge()
	await test_spawner_keeps_defeated_sprites_gone()
	await test_spawner_follows_replaced_sprite()


func _bird(number: int, feet: Vector2, tile_x: int) -> QueroQuero:
	var bird := QueroQuero.new()
	bird.setup_from_sprite(number, tile_x)
	t._level.add_child(bird)
	bird.global_position = feet
	bird.start(feet.x + 100.0)  # Faces right.
	return bird


## ROM $02:EB5E-EB7B: X speed 24, Y from 40 down by 1 every other frame to -17.
func test_diver_settles_climbing() -> void:
	await t._setup(t._flat_map(40))
	var bird := _bird(0x72, Vector2(200, 20), 12)
	await t._frames(4)
	t._check(bird.x_speed == 24.0 and bird.y_speed > 30.0, "a diver flies at 24 and starts diving (y %.0f)" % bird.y_speed)
	await t._frames(140)
	t._check(bird.y_speed == -17.0, "it settles climbing at -17 (y %.0f)" % bird.y_speed)
	bird.queue_free()


## ROM $02:EB8D-EBF6: run 48 frames (speed +1 a frame to 24), hop at -48,
## +2 a frame to 20, then level out by 1 a frame.
func test_take_off_runs_hops_and_levels_out() -> void:
	await t._setup(t._flat_map(60))
	var bird := _bird(0x73, Vector2(200, 5 * TILE), 13)
	t._check(not bird.carries_kite, "one on an odd column carries no kite")
	await t._frames(30)
	t._check(bird.x_speed == 24.0 and bird.y_speed == 0.0, "it runs, up to 24 (x %.0f)" % bird.x_speed)
	var start_y := bird.global_position.y
	await t._wait_for(func() -> bool: return bird.y_speed < 0.0, 40)
	t._check(bird.y_speed == -48.0, "after 48 frames it hops at -48 (y %.0f)" % bird.y_speed)
	await t._frames(80)
	t._check(bird.y_speed == 0.0 and bird.global_position.y < start_y, "then it levels out above the ground (y speed %.0f)" % bird.y_speed)
	bird.queue_free()


func test_stomped_plain_flier_falls() -> void:
	await t._setup(t._flat_map(40))
	var bird := _bird(0x72, Vector2(200, 20), 12)
	await t._frames(2)
	bird.stomp()
	t._check(bird.mode == PillBug.Mode.DEAD and bird.x_speed == 0.0 and bird.y_speed == 0.0, "a stomped flier without a kite falls straight down")
	var items := t._level.get_tree().get_nodes_in_group(&"items").size()
	t._check(items == 0, "and drops nothing")
	bird.queue_free()
	var carrier := _bird(0x73, Vector2(200, 5 * TILE), 12)
	await t._frames(2)
	carrier.bump_from_below(150.0, 80.0)
	var dead := carrier.mode == PillBug.Mode.DEAD and carrier.y_speed == -80.0 and carrier.x_speed == 8.0
	await t._frames(2)
	items = t._level.get_tree().get_nodes_in_group(&"items").size()
	t._check(dead and items == 0, "the kite spin kills a flier at once, hopping away; no kite comes out")
	carrier.queue_free()


func test_stomped_kite_carrier_drops_kite_and_turns_blue() -> void:
	await t._setup(t._flat_map(60))
	var bird := _bird(0x73, Vector2(200, 5 * TILE), 12)
	t._check(bird.carries_kite, "one on an even column carries a kite")
	await t._frames(30)
	bird.stomp()
	await t._frames(1)
	var kite: PowerItem = null
	for node in t._level.get_tree().get_nodes_in_group(&"items"):
		kite = node as PowerItem
	t._check(kite != null and kite.kind == PowerItem.Kind.KITE, "the kite pops out")
	if kite != null:
		t._check(not kite.can_be_collected(), "it cannot be caught while it rises ($154C)")
		await t._frames(PowerItem.KITE_COLLECT_DELAY + 1)
		t._check(not kite.can_be_collected(), "still not after the block kite's short delay")
		await t._frames(QueroQuero.KITE_POP_DELAY - PowerItem.KITE_COLLECT_DELAY)
		t._check(kite.can_be_collected(), "it can be caught once it starts to swing")
	var blue: BareJabuti = null
	for node in t._level.get_tree().get_nodes_in_group(&"enemies"):
		if node is BareJabuti and is_instance_valid(node):
			blue = node
	t._check(blue != null and blue.blue and blue.direction == 1, "the flier becomes a blue shell-less jabuti going the same way")
	if blue == null:
		return
	await t._wait_for(func() -> bool: return blue.is_on_floor(), 60)
	await t._frames(2)
	t._check(blue.x_speed == 12.0, "it walks at 12 (x %.0f)" % blue.x_speed)
	blue.queue_free()
	if kite != null:
		kite.queue_free()


## Stays on ledges (ROM $01:8B95): it walks off, turns once in the air and
## comes back.
func test_blue_jabuti_turns_back_at_ledge() -> void:
	var air := "#..................#"
	var rows := PackedStringArray([air, air, air, "#S...#####........#", air, "####################"])
	await t._setup(rows)
	var blue: BareJabuti = load("res://scenes/enemies/jabuti_bare.tscn").instantiate()
	t._level.add_child(blue)
	blue.global_position = Vector2(7.5 * TILE, 3 * TILE)
	blue.make_blue(1, 12.0)
	await t._frames(90)
	t._check(blue.global_position.y <= 3 * TILE + 0.5 and blue.direction == -1, "the blue jabuti turns back at the ledge (y %.1f)" % blue.global_position.y)
	blue.queue_free()


func test_spawner_loads_at_screen_edge() -> void:
	await t._setup(t._flat_map(40))
	var made: Array[int] = []
	var spawner := SpriteSpawner.new()
	t._level.add_child(spawner)
	spawner.factory = func(entry: Dictionary) -> Node2D:
		made.append(entry.extra)
		var node := Node2D.new()
		t._level.add_child(node)
		node.global_position = entry.position
		return node
	var list: Array[Dictionary] = [
		{"type": &"base:pill_bug", "cell": Vector2i(5, 4), "extra": 1},
		{"type": &"base:pill_bug", "cell": Vector2i(30, 4), "extra": 2},
	]
	spawner.setup(list)
	var view := Rect2(0, 0, 256, 224)
	spawner.load_screen(view)
	t._check(made == [1], "only the sprite on screen is there at the start")
	# Scroll right until the load column (right edge + 32) reaches tile 30.
	for i in 200:
		view.position.x += 1.0
		spawner.tick(view)
		await t._frames(1)
		if made.size() == 2:
			break
	t._check(made == [1, 2] and int((view.end.x + 32.0) / TILE) == 30, "the next one appears when its column is 32 px past the right edge")
	# A defeated sprite (freed by its own code) is skipped, never reloaded.
	for child in t._level.get_children():
		if child is Node2D and child.get_script() == null and not child is TileMapLayer and child != spawner:
			child.free()
	spawner.tick(view)
	await t._frames(2)
	spawner.tick(view)
	t._check(made == [1, 2], "freed sprites are skipped by the spawner")
	spawner.queue_free()


## ROM $01:AC80: a sprite erased off screen while alive (status 8 and up) can
## load again; one that is dying (below 8) never does, and one in a mouth is
## not erased.
func test_spawner_keeps_defeated_sprites_gone() -> void:
	await t._setup(t._flat_map(60))
	var made: Array[PillBug] = []
	var spawner := SpriteSpawner.new()
	t._level.add_child(spawner)
	spawner.factory = func(entry: Dictionary) -> Node2D:
		var bug: PillBug = PillBugScene.instantiate()
		t._level.add_child(bug)
		bug.global_position = entry.position
		bug.process_mode = Node.PROCESS_MODE_DISABLED  # Stays put.
		made.append(bug)
		return bug
	var list: Array[Dictionary] = [{"type": &"base:pill_bug", "cell": Vector2i(10, 4), "extra": 0}]
	spawner.setup(list)
	var view := Rect2(0, 0, 256, 224)
	spawner.load_screen(view)
	# In a mouth (disabled): never erased, however far the screen goes.
	view.position.x = 600.0
	spawner.tick(view)
	t._check(is_instance_valid(made[0]) and not made[0].is_queued_for_deletion(), "a sprite held in a mouth is not erased")
	made[0].process_mode = Node.PROCESS_MODE_INHERIT
	made[0].set_physics_process(false)
	spawner.tick(view)
	await t._frames(1)
	await _scroll_to_load_column(spawner, view)
	t._check(made.size() == 2, "a living sprite erased off screen loads again (%d made)" % made.size())
	made[1].set_physics_process(false)
	made[1].mode = PillBug.Mode.DEAD
	view.position.x = 600.0
	spawner.tick(view)
	await t._frames(1)
	await _scroll_to_load_column(spawner, view)
	t._check(made.size() == 2, "a defeated sprite erased off screen never comes back (%d made)" % made.size())
	spawner.queue_free()


## Scrolls right until the load column (right edge + 32) is tile 10.
func _scroll_to_load_column(spawner: SpriteSpawner, view: Rect2) -> void:
	view.position.x = 160.0 - 32.0 - view.size.x - 4.0
	for i in 6:
		view.position.x += 1.0
		spawner.tick(view)
		await t._frames(1)


## ROM $01:A998: a stomped kite carrier becomes the blue walker in the same
## slot, so once that one is erased off screen alive, the carrier loads again.
func test_spawner_follows_replaced_sprite() -> void:
	await t._setup(t._flat_map(60))
	var made: Array[PillBug] = []
	var spawner := SpriteSpawner.new()
	t._level.add_child(spawner)
	spawner.factory = func(entry: Dictionary) -> Node2D:
		var bug: PillBug = PillBugScene.instantiate()
		t._level.add_child(bug)
		bug.global_position = entry.position
		bug.set_physics_process(false)
		made.append(bug)
		return bug
	var list: Array[Dictionary] = [{"type": &"base:quero_quero", "cell": Vector2i(10, 4), "extra": 1}]
	spawner.setup(list)
	var view := Rect2(0, 0, 256, 224)
	spawner.load_screen(view)
	var walker: PillBug = PillBugScene.instantiate()
	t._level.add_child(walker)
	walker.global_position = made[0].global_position
	walker.set_physics_process(false)
	made[0].replaced.emit(walker)
	made[0].queue_free()
	await t._frames(1)
	view.position.x = 600.0
	spawner.tick(view)
	await t._frames(1)
	t._check(not is_instance_valid(walker), "the walker it became is erased off screen")
	await _scroll_to_load_column(spawner, view)
	t._check(made.size() == 2, "and the original loads again (%d made)" % made.size())
	spawner.queue_free()
