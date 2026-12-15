class_name SpriteFactory
extends RefCounted
## Turns a placed sprite ({type, cell, extra, position}, see SpriteIds and
## SpriteSpawner) into its node under `parent`. Goal tapes are not made here:
## the level places them when the room starts.

const PillBugScene := preload("res://scenes/enemies/pill_bug.tscn")
const JabutiScene := preload("res://scenes/enemies/jabuti.tscn")

var parent: Node2D
var player: Capybara
## The level's drawn sprites (LevelData.sprites): id -> SpriteArt sprite.
var drawn: Dictionary = {}
## Called with each keyhole made, to hook up its `opened` signal.
var on_keyhole: Callable


func _init(sprite_parent: Node2D, capybara: Capybara) -> void:
	parent = sprite_parent
	player = capybara


## A form item (Model "form item", only drawn sprites use it): a power-up
## that gives a drawn form and moves like the guava, pepper or kite.
static func make_form_item(props: Dictionary) -> PowerItem:
	var item := PowerItem.new()
	SpriteTweaks.apply(item, props)
	return item


## The body of a sprite with no Model (only a drawn sprite uses it): it
## stands still and nothing touches it until its properties or rules say so.
static func make_free() -> PillBug:
	var bug: PillBug = PillBugScene.instantiate()
	bug.walk_speed = 0
	bug.tweaks = {
		&"player_contact": false, &"stompable": false, &"carryable": false, &"ember_proof": true, &"bump_proof": true,
		&"ignores_sprites": true, &"faces_on_touch": false,
	}
	return bug


## The node, or null for a type this factory does not make.
func make(entry: Dictionary) -> Node2D:
	if drawn.has(entry.type):
		# A drawn sprite: its Model with its art (SpriteLook).
		var art: Dictionary = drawn[entry.type]
		var model := entry.duplicate()
		model.type = art.model
		model.props = art.get("props", {})  # A form item moves as they say.
		var made := make(model)
		if made != null:
			SpriteLook.attach(made, art)
			made.set_meta(&"drawn_sprite", entry.type)
		return made
	var feet: Vector2 = entry.position
	var cell: Vector2i = entry.cell
	var node: Node2D = null
	match entry.type:
		&"base:pill_bug", &"base:jabuti":
			var bug: PillBug = (JabutiScene if entry.type == &"base:jabuti" else PillBugScene).instantiate()
			parent.add_child(bug)
			bug.global_position = feet
			bug.face_toward(player.global_position.x)  # Spawns facing the player (ROM $01:8575).
			node = bug
		&"base:jabuti_winged":
			var jabuti: Jabuti = JabutiScene.instantiate()
			jabuti.make_winged(cell.y)
			parent.add_child(jabuti)
			jabuti.global_position = feet
			jabuti.face_toward(player.global_position.x)
			node = jabuti
		&"base:quero_quero":
			var bird := QueroQuero.new()
			# The original's sprite numbers: $73 takes off, $71/$72 dive.
			bird.setup_from_sprite(0x73 if entry.extra == 1 else 0x71, cell.x)
			parent.add_child(bird)
			bird.global_position = feet
			bird.start(player.global_position.x)
			node = bird
		&"base:bromeliad":
			var plant := JumpingBromeliad.new()
			parent.add_child(plant)
			plant.place(feet)
			node = plant
		&"base:fire_lily":
			var lily := FireLily.new()
			parent.add_child(lily)
			lily.global_position = feet
			node = lily
		&"base:macaco":
			var monkey := Macaco.new()
			monkey.setup_pitcher(cell.x)
			parent.add_child(monkey)
			monkey.global_position = feet
			monkey.face_toward(player.global_position.x)
			node = monkey
		&"base:kite":
			var kite := PowerItem.new()
			kite.kind = PowerItem.Kind.KITE
			parent.add_child(kite)
			kite.rest_kite(feet)
			node = kite
		&"base:form_item":
			node = make_form_item(entry.get("props", {}))
			parent.add_child(node)
			var item := node as PowerItem
			match item.moves:
				PowerItem.Moves.RISE:
					item.rest_kite(feet)
				_:
					item.global_position = feet
					item.reset_physics_interpolation()
		&"base:none":
			var free := make_free()
			parent.add_child(free)
			free.global_position = feet
			free.face_toward(player.global_position.x)
			node = free
		&"base:gold_key":
			var key := GoldKey.new()
			parent.add_child(key)
			key.global_position = feet
			node = key
		&"base:springboard":
			var board := Springboard.new()
			parent.add_child(board)
			board.global_position = feet
			node = board
		&"base:keyhole":
			var keyhole := Keyhole.new()
			parent.add_child(keyhole)
			keyhole.global_position = feet
			keyhole.exit = 1 + clampi(entry.get("extra", 0), 0, PackData.MAX_EXITS - 2)
			if on_keyhole.is_valid():
				on_keyhole.call(keyhole)
			node = keyhole
		&"base:platform":
			var platform := MovingPlatform.new()
			platform.setup(entry.get("props", {}))
			parent.add_child(platform)
			platform.place(feet)
			node = platform
		&"base:hidden_guava":
			var hidden := HiddenGuava.new()
			parent.add_child(hidden)
			hidden.global_position = feet
			node = hidden
	if node != null:
		node.set_meta(&"sprite_type", entry.type)  # Block rules ask which sprite touched them.
	return node
