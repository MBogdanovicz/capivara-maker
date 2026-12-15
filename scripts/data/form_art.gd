class_name FormArt
extends RefCounted
## A form (power-up) made in the level: it behaves as one of the capybara's
## forms (its Model: small, big, pepper or kite) with its own size, the form
## it goes to when hurt and, optionally, its own physics (the PlayerPhysics
## values it changes, like CharacterArt). Its look comes from the character
## played (CharacterArt states "<form id>_<state>"; with none drawn, the
## Model's look). A sprite with Model "form item" gives it.
##
## {name: String, model: int (Capybara.Power), big: bool, damage_to:
## StringName (DAMAGE_SMALL, DAMAGE_BIG, DAMAGE_DIE or a form id), props:
## Dictionary, shot: Dictionary (empty: no own shot; else "sprite" = the
## drawn sprite whose art it shows, "" for the ember's, and the SHOT values
## that differ from the ember's), rules: Array (BlockRules with character
## triggers, run while the capybara has the form)}. Ids "form:N".

const PREFIX := "form:"
const MAX_FORMS := 8
const MODELS: Array[StringName] = [&"small", &"big", &"pepper", &"kite"]
## Hurt: back to the small capybara (the fixed small form).
const DAMAGE_SMALL := &"small"
## Hurt: to the big capybara.
const DAMAGE_BIG := &"big"
## Hurt: the capybara dies.
const DAMAGE_DIE := &"die"
## A form's shot (optional, any Model; without one a pepper Model spits the
## ember): name -> [kind, low, high] like SpriteTweaks.PROPS. Speeds in
## subpixels per frame; speed_x is toward the facing, speed_y down (negative:
## up). The ember's values are Ember.DEFAULT_SHOT.
const SHOT := {
	&"speed_x": ["int", -96, 96], &"speed_y": ["int", -96, 96], &"gravity": ["int", 0, 8], &"max_fall": ["int", 0, 96],
	&"bounce": ["int", 0, 96], &"max": ["int", 1, 8], &"life": ["int", 0, 600],
	&"through_walls": ["bool"], &"pierce": ["bool"], &"spin_shots": ["bool"],
	&"aim": ["enum", [&"none", &"up", &"up_diagonal", &"eight"]],
	&"effect": ["enum", [&"coin", &"knock", &"stun", &"none"]],
}
## Ready-made shots: name -> the values that differ from the ember's.
const SHOT_PRESETS := {
	&"ember": {},
	&"straight": {&"speed_x": 64, &"speed_y": 0, &"gravity": 0, &"bounce": 0},
	&"up": {&"speed_x": 0, &"speed_y": -64, &"gravity": 0, &"bounce": 0, &"through_walls": true},
	&"hammer": {&"speed_x": 16, &"speed_y": -72, &"gravity": 3, &"max_fall": 64, &"bounce": 0, &"through_walls": true, &"pierce": true, &"effect": 1},
	&"drop": {&"speed_x": 8, &"speed_y": 0, &"gravity": 4, &"max_fall": 64, &"bounce": 0, &"effect": 2},
}


static func is_custom(id: StringName) -> bool:
	return String(id).begins_with(PREFIX)


static func new_form(form_name: String) -> Dictionary:
	return {"name": form_name, "model": Capybara.Power.PEPPER, "big": true, "damage_to": DAMAGE_SMALL, "props": {}, "shot": {}, "rules": []}


static func to_data(form: Dictionary) -> Dictionary:
	return {
		"name": form.name, "model": String(MODELS[form.model]), "big": form.big,
		"damage_to": String(form.damage_to), "props": form.props, "shot": form.get("shot", {}),
		"rules": (form.get("rules", []) as Array).map(BlockRules.to_data),
	}


## A form from to_data(), or an empty dictionary when anything is wrong.
## The damage form is checked by the level (it must exist).
static func from_data(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	var d: Dictionary = data
	var form_name: Variant = d.get("name", "")
	var model := MODELS.find(StringName(str(d.get("model", ""))))
	var damage := StringName(str(d.get("damage_to", DAMAGE_SMALL)))
	var known_damage := damage in [DAMAGE_SMALL, DAMAGE_BIG, DAMAGE_DIE] or is_custom(damage)
	var rules: Variant = BlockRules.read_rules(d.get("rules", []))
	if not form_name is String or (form_name as String).length() > LevelFormat.MAX_NAME or model < 0 or not known_damage or rules == null:
		return {}
	return {
		"name": form_name, "model": model, "big": d.get("big", model != Capybara.Power.SMALL) == true,
		"damage_to": damage, "props": CharacterArt.clean_physics(d.get("props", {})),
		"shot": clean_shot(d.get("shot", {})), "rules": rules,
	}


## A shot with only known values, in range (an empty one stays empty: no shot).
static func clean_shot(data: Variant) -> Dictionary:
	if not data is Dictionary or (data as Dictionary).is_empty():
		return {}
	var sprite: Variant = data.get("sprite", "")
	var out := {"sprite": StringName(sprite) if sprite is String and SpriteArt.is_custom(sprite) else &""}
	for key: Variant in data:
		var name := StringName(str(key))
		if not SHOT.has(name):
			continue
		var spec: Array = SHOT[name]
		var value: Variant = data[key]
		if spec[0] == "bool" and value is bool:
			out[name] = value
		elif spec[0] == "enum" and (value is int or value is float):
			out[name] = clampi(int(value), 0, (spec[1] as Array).size() - 1)
		elif spec[0] == "int" and (value is int or value is float):
			out[name] = clampi(int(value), spec[1], spec[2])
	return out


## The shot's value `name`: its own, else the ember's.
static func shot_value(shot: Dictionary, name: StringName) -> Variant:
	return shot.get(name, Ember.DEFAULT_SHOT[name])
