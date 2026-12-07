extends RefCounted
## Headless tests for the reserve item box. Run from physics_tests.gd, whose
## helpers they use.

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_items_stored_by_form()
	await test_select_drops_falling_item()
	await test_hurt_drops_reserve_item()
	await test_dropped_kite_swings()


func _reserve_items() -> Array[PowerItem]:
	var found: Array[PowerItem] = []
	for node in t._player.get_tree().get_nodes_in_group(&"items"):
		var item := node as PowerItem
		if item != null and item._from_reserve and not item.is_queued_for_deletion():
			found.append(item)
	return found


func _setup() -> void:
	await t._setup(t._flat_map(20))
	for item in _reserve_items():
		item.queue_free()
	await t._frames(1)


func _press_select() -> void:
	t._input.reserve_pressed = true
	await t._frames(1)
	t._input.reserve_pressed = false


## ROM $01:C540 ItemBoxSprite: the stored item depends on the touched item
## and the form before the touch; a new item replaces the old one.
func test_items_stored_by_form() -> void:
	await _setup()
	var p := t._player
	var box := p.reserve
	box.on_collect(PowerItem.Kind.GUAVA, Capybara.Power.SMALL)
	t._check(box.item == ReserveBox.EMPTY, "a guava taken small is not stored")
	box.on_collect(PowerItem.Kind.GUAVA, Capybara.Power.BIG)
	t._check(box.item == PowerItem.Kind.GUAVA, "a guava taken big is stored")
	box.on_collect(PowerItem.Kind.PEPPER, Capybara.Power.KITE)
	t._check(box.item == PowerItem.Kind.KITE, "a pepper taken in kite form stores the kite (replacing the guava)")
	box.on_collect(PowerItem.Kind.KITE, Capybara.Power.PEPPER)
	t._check(box.item == PowerItem.Kind.PEPPER, "a kite taken in pepper form stores the pepper")
	box.on_collect(PowerItem.Kind.KITE, Capybara.Power.BIG)
	t._check(box.item == PowerItem.Kind.GUAVA, "a kite taken big stores a guava")
	box.on_collect(PowerItem.Kind.COIN, Capybara.Power.KITE)
	t._check(box.item == PowerItem.Kind.GUAVA, "a coin leaves the box alone")
	box.item = ReserveBox.EMPTY
	p.set_power(Capybara.Power.BIG)
	p.collect_item(PowerItem.Kind.GUAVA)
	t._check(box.item == PowerItem.Kind.GUAVA, "touching a guava while big fills the box")


## ROM $02:8008 + $01:C383: select drops the item, which falls 1 px per frame
## through the floor and can be caught.
func test_select_drops_falling_item() -> void:
	await _setup()
	var p := t._player
	p.reserve.item = PowerItem.Kind.GUAVA
	await _press_select()
	t._check(p.reserve.item == ReserveBox.EMPTY, "select empties the box")
	var items := _reserve_items()
	t._check(items.size() == 1, "select drops one item (got %d)" % items.size())
	if items.is_empty():
		return
	var item := items[0]
	t._check(absf(item.global_position.x - p.global_position.x) < 200.0, "the item drops near the screen center")
	var y0 := item.global_position.y
	await t._frames(16)
	t._check(absf(item.global_position.y - y0 - 16.0) < 0.01, "it falls 1 px per frame (moved %.2f)" % (item.global_position.y - y0))
	await _press_select()
	t._check(_reserve_items().size() == 1, "an empty box drops nothing")
	item.global_position = Vector2(p.global_position.x, p.global_position.y - 4.0)
	await t._frames(80)
	t._check(p.power == Capybara.Power.BIG, "catching the dropped guava makes the capybara big")
	t._check(p.reserve.item == ReserveBox.EMPTY, "a guava caught small is not stored again")


## ROM $00:F5F3 (PowerDown): a big form that gets hurt drops the reserve item.
func test_hurt_drops_reserve_item() -> void:
	await _setup()
	var p := t._player
	p.set_power(Capybara.Power.PEPPER)
	p.reserve.item = PowerItem.Kind.KITE
	p._invulnerable = 0
	p._get_hurt()
	t._check(p.reserve.item == ReserveBox.EMPTY and _reserve_items().size() == 1, "getting hurt drops the reserve item")


## The kite's routine ignores the reserve flag: it swings down as usual.
func test_dropped_kite_swings() -> void:
	await _setup()
	var p := t._player
	p.reserve.item = PowerItem.Kind.KITE
	await _press_select()
	var items := _reserve_items()
	t._check(items.size() == 1 and items[0].kind == PowerItem.Kind.KITE, "select drops the kite")
	if items.is_empty():
		return
	var kite := items[0]
	var start := kite.global_position
	await t._frames(20)
	t._check(kite.x_speed > 0.0 and kite.global_position.x > start.x, "the dropped kite swings right first")
	t._check(kite.global_position.y > start.y, "and drifts down")
