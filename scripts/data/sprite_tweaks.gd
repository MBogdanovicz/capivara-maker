class_name SpriteTweaks
extends RefCounted
## Properties of a drawn sprite, like the original editor's Tweaker: each
## starts at its Model's value and can be changed (a drawn sprite stores only
## the ones it changes, SpriteArt "props"). In game they are PillBug.tweaks
## (the yes/no ones) and the movement values.

## name -> [kind, low, high] (kind "bool", "int" with its range, or "enum"
## with its choices, stored as the index).
const PROPS := {
	&"player_contact": ["bool"],
	&"stompable": ["bool"],
	&"stomp_result": ["enum", [&"model", &"smushed", &"falls"]],
	&"carryable": ["bool"],
	&"ember_proof": ["bool"],
	&"bump_proof": ["bool"],
	&"ignores_sprites": ["bool"],
	&"through_blocks": ["bool"],
	&"faces_on_touch": ["bool"],
	&"goal_coin": ["bool"],
	&"walk_speed": ["int", 0, 64],
	&"gravity": ["int", 0, 15],
	&"max_fall": ["int", 0, 127],
	## A form item: the drawn form (FormArt id) it gives, and how it moves.
	&"form": ["form"],
	&"item_moves": ["enum", [&"walk", &"still", &"rise"]],
}
## The properties each Model uses (the others would change nothing).
const WALKER := [&"player_contact", &"stompable", &"stomp_result", &"carryable", &"ember_proof", &"bump_proof", &"ignores_sprites", &"through_blocks",
	&"faces_on_touch",
	&"goal_coin", &"walk_speed", &"gravity", &"max_fall"]
const STILL := [&"player_contact", &"stompable", &"stomp_result", &"ember_proof", &"bump_proof", &"ignores_sprites", &"faces_on_touch", &"goal_coin"]
const OBJECT := [&"player_contact", &"carryable", &"ember_proof", &"ignores_sprites", &"goal_coin", &"gravity", &"max_fall"]
const USED := {
	&"base:pill_bug": WALKER, &"base:jabuti": WALKER, &"base:jabuti_winged": WALKER,
	&"base:quero_quero": STILL, &"base:bromeliad": STILL, &"base:fire_lily": STILL,
	&"base:macaco": [&"player_contact", &"ember_proof", &"bump_proof", &"ignores_sprites", &"faces_on_touch", &"goal_coin"],
	&"base:gold_key": OBJECT, &"base:springboard": OBJECT,
	&"base:none": WALKER,
	&"base:form_item": [&"form", &"item_moves"],
}

static var _defaults := {}


## The properties `model` uses, in the editor's order.
static func used(model: StringName) -> Array:
	return USED.get(model, [])


## The Model's own values (read from a node made for it once).
static func defaults(model: StringName) -> Dictionary:
	if _defaults.has(model):
		return _defaults[model]
	if model == &"base:form_item":
		return {&"form": &"", &"item_moves": 0}
	var bug := _make(model)
	var values := {}
	if bug != null:
		values = {
			&"stomp_result": int(bug.tweaks.get(&"stomp_result", 0)),
			&"player_contact": bug.has_player_contact(), &"stompable": bug.can_be_stomped(), &"carryable": bug.is_carryable(),
			&"ember_proof": bug.ember_proof(), &"bump_proof": model in [&"base:gold_key", &"base:springboard"] or not bug.is_bumpable(),
			&"ignores_sprites": bug.ignores_sprites(), &"through_blocks": false,
			&"faces_on_touch": bug.faces_on_touch(), &"goal_coin": GoalCoin._turns_into_coin(bug),
			&"walk_speed": bug.walk_speed, &"gravity": bug.gravity, &"max_fall": bug.max_fall_speed,
		}
		bug.free()
	_defaults[model] = values
	return values


## Only the properties `model` uses, with values of the right kind and range.
static func clean(model: StringName, props: Variant) -> Dictionary:
	var out := {}
	if not props is Dictionary:
		return out
	for key: Variant in props:
		var name := StringName(str(key))
		if not name in used(model):
			continue
		var value: Variant = props[key]
		var spec: Array = PROPS[name]
		if spec[0] == "bool" and value is bool:
			out[name] = value
		elif spec[0] == "enum" and (value is int or value is float):
			out[name] = clampi(int(value), 0, (spec[1] as Array).size() - 1)
		elif spec[0] == "int" and (value is int or value is float):
			out[name] = clampi(int(value), spec[1], spec[2])
		elif spec[0] == "form" and (value is String or value is StringName):
			out[name] = StringName(value) if FormArt.is_custom(StringName(value)) else &""
	return out


## Gives a node made for the Model the sprite's properties.
static func apply(node: Node, props: Dictionary) -> void:
	var item := node as PowerItem
	if item != null:
		item.kind = PowerItem.Kind.FORM
		item.form_id = props.get(&"form", &"")
		item.moves = props.get(&"item_moves", 0)
		return
	var bug := node as PillBug
	if bug == null:
		return
	for name: StringName in props:
		match name:
			&"walk_speed":
				bug.walk_speed = props[name]
			&"gravity":
				bug.gravity = props[name]
			&"max_fall":
				bug.max_fall_speed = props[name]
			_:
				bug.tweaks[name] = props[name]


static func _make(model: StringName) -> PillBug:
	var bug: PillBug = null
	match model:
		&"base:pill_bug":
			bug = SpriteFactory.PillBugScene.instantiate()
		&"base:jabuti", &"base:jabuti_winged":
			var jabuti: Jabuti = SpriteFactory.JabutiScene.instantiate()
			if model == &"base:jabuti_winged":
				jabuti.make_winged(0)
			bug = jabuti
		&"base:quero_quero":
			bug = QueroQuero.new()
		&"base:bromeliad":
			bug = JumpingBromeliad.new()
		&"base:fire_lily":
			bug = FireLily.new()
		&"base:macaco":
			bug = Macaco.new()
		&"base:gold_key":
			bug = GoldKey.new()
		&"base:springboard":
			bug = Springboard.new()
		&"base:none":
			bug = SpriteFactory.make_free()
	return bug
