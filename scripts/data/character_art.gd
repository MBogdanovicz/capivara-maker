class_name CharacterArt
extends RefCounted
## A playable character drawn in the level, played instead of the capybara
## (LevelData.character). It starts as an exact copy of the capybara: the
## original's physics and abilities; the creator draws its art (one look
## per state and form) and may change its physics (PlayerPhysics values).
##
## Stored like a drawn sprite (SpriteArt: name, width, height, colors, box,
## states) with model CharacterArt.MODEL, states named "<form>_<state>" and
## props = the PlayerPhysics values it changes. Ids: "character:N".

const PREFIX := "character:"
const MODEL := &"base:capybara"
const MAX_CHARACTERS := 16
## Capybara.Power, in order.
const FORMS: Array[StringName] = [&"small", &"big", &"pepper", &"kite"]
const STATES: Array[StringName] = [
	&"idle", &"walk", &"run", &"jump", &"fall", &"duck", &"look_up", &"turn", &"spin",
	&"climb", &"carry", &"ride", &"slide", &"fly", &"win",
]
## PlayerPhysics values a character may change: name -> [low, high]. The
## jump tables take 8 values each.
const PHYSICS := {
	&"walk_cap": [0, 127], &"run_cap": [0, 127], &"sprint_cap": [0, 127],
	&"ground_accel": [0, 4096], &"turn_decel_walk": [0, 4096], &"turn_decel_run": [0, 4096],
	&"ground_friction": [0, 4096], &"air_accel": [0, 4096], &"air_friction": [0, 4096],
	&"jump_speeds": [0, 127], &"spin_jump_speeds": [0, 127],
	&"gravity_held": [0, 15], &"gravity_released": [0, 15], &"max_fall_speed": [1, 127],
	&"stomp_bounce": [0, 127], &"stomp_bounce_held": [0, 127], &"spin_kill_bounce": [0, 127],
	&"p_meter_max": [1, 255], &"p_meter_gain": [0, 16], &"p_meter_drain": [0, 16], &"p_meter_speed_threshold": [0, 127],
}
## The values the editor shows first (the rest are under "Advanced").
const BASIC: Array[StringName] = [&"walk_cap", &"run_cap", &"sprint_cap", &"ground_accel", &"gravity_held", &"gravity_released", &"max_fall_speed"]
const TABLES: Array[StringName] = [&"jump_speeds", &"spin_jump_speeds"]
const TABLE_SIZE := 8
## Ready-made physics: name -> the values it changes from the capybara's.
const PRESETS := {
	&"capybara": {},
	&"fast": {&"walk_cap": 26, &"run_cap": 44, &"sprint_cap": 60, &"ground_accel": 512},
	&"high_jump": {
		&"jump_speeds": [96, 98, 101, 103, 106, 108, 111, 113], &"spin_jump_speeds": [90, 92, 94, 96, 98, 101, 103, 106],
	},
	&"floaty": {&"gravity_held": 2, &"gravity_released": 4, &"max_fall_speed": 40},
	&"heavy": {
		&"gravity_held": 4, &"gravity_released": 8, &"max_fall_speed": 80, &"walk_cap": 16, &"run_cap": 30, &"sprint_cap": 40,
	},
}


static func is_custom(id: StringName) -> bool:
	return String(id).begins_with(PREFIX)


## Every art state of a character: "<form>_<state>".
static func state_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	for form in FORMS:
		for state in STATES:
			keys.append(StringName("%s_%s" % [form, state]))
	return keys


static func new_character(character_name: String) -> Dictionary:
	var art := SpriteArt.new_sprite(character_name, MODEL)
	SpriteArt.resize(art, 16, 32)
	art.box = Rect2i(0, 0, 16, 32)
	return art


static func from_data(data: Variant) -> Dictionary:
	var art := SpriteArt.from_data(data, true)
	if not art.is_empty():
		art.props = clean_physics(data.get("props", {}) if data is Dictionary else {})
		art.rules = []
	return art


## Only known physics values, in range (tables: 8 whole numbers each).
static func clean_physics(props: Variant) -> Dictionary:
	var out := {}
	if not props is Dictionary:
		return out
	for key: Variant in props:
		var name := StringName(str(key))
		if not PHYSICS.has(name):
			continue
		var span: Array = PHYSICS[name]
		var value: Variant = props[key]
		if name in TABLES:
			if (value is Array or value is PackedInt32Array) and Array(value).size() == TABLE_SIZE:
				out[name] = Array(value).map(func(v: Variant) -> int: return clampi(int(v) if (v is int or v is float) else 0, span[0], span[1]))
		elif value is int or value is float:
			out[name] = clampi(int(value), span[0], span[1])
	return out


## `physics` with the character's values in (a copy is changed).
static func apply_physics(physics: PlayerPhysics, props: Dictionary) -> PlayerPhysics:
	var out := physics.duplicate() as PlayerPhysics
	for name: StringName in props:
		if name in TABLES:
			out.set(name, PackedInt32Array(props[name]))
		else:
			out.set(name, props[name])
	return out


## The art state to show for `form` and `state`: that one, else the same
## state of the small or big form, else the form's idle, else small idle.
## Empty when nothing of the chain is drawn.
static func pick(art: Dictionary, form: StringName, state: StringName) -> StringName:
	var base := &"small" if form == &"small" else &"big"
	for key: String in ["%s_%s" % [form, state], "%s_%s" % [base, state], "%s_idle" % form, "%s_idle" % base, "small_%s" % state, "small_idle"]:
		if _drawn(art, StringName(key)):
			return StringName(key)
	return &""


static func _drawn(art: Dictionary, key: StringName) -> bool:
	var entry: Variant = art.states.get(key)
	if entry == null:
		return false
	for frame: PackedByteArray in entry.frames:
		if frame.count(0) < frame.size():
			return true
	return false
