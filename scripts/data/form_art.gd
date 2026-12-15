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
## Dictionary}. Ids "form:N".

const PREFIX := "form:"
const MAX_FORMS := 8
const MODELS: Array[StringName] = [&"small", &"big", &"pepper", &"kite"]
## Hurt: back to the small capybara (the fixed small form).
const DAMAGE_SMALL := &"small"
## Hurt: to the big capybara.
const DAMAGE_BIG := &"big"
## Hurt: the capybara dies.
const DAMAGE_DIE := &"die"


static func is_custom(id: StringName) -> bool:
	return String(id).begins_with(PREFIX)


static func new_form(form_name: String) -> Dictionary:
	return {"name": form_name, "model": Capybara.Power.PEPPER, "big": true, "damage_to": DAMAGE_SMALL, "props": {}}


static func to_data(form: Dictionary) -> Dictionary:
	return {
		"name": form.name, "model": String(MODELS[form.model]), "big": form.big,
		"damage_to": String(form.damage_to), "props": form.props,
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
	if not form_name is String or (form_name as String).length() > LevelFormat.MAX_NAME or model < 0 or not known_damage:
		return {}
	return {
		"name": form_name, "model": model, "big": d.get("big", model != Capybara.Power.SMALL) == true,
		"damage_to": damage, "props": CharacterArt.clean_physics(d.get("props", {})),
	}
