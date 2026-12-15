class_name SpriteArt
extends RefCounted
## Sprites a creator draws: pixel art over a Model, a fixed sprite whose
## behavior they take (the original's sprites with new graphics, like custom
## sprites in ROM hacks). Plain data, kept in the level (LevelData.sprites);
## SpriteFactory builds the Model with a SpriteLook, LevelFormat stores them.
##
## A sprite: {name: String, model: StringName (one of MODELS), width, height
## (MIN_SIZE..MAX_SIZE px), colors: PackedColorArray (its own COLORS colors,
## so it can be shared), box: Rect2i (where it touches the capybara, in art
## pixels), states: {state: {frames: Array[PackedByteArray] (width * height
## pixels, row by row, 0 = transparent, 1..COLORS a color), speed: int}},
## props: the SpriteTweaks it changes from its Model, rules: its BlockRules
## rules (sprite triggers)}.
## Art is drawn facing right, its bottom middle on the sprite's feet; it is
## mirrored when the sprite faces left. States come from the Model (STATES);
## one with no frames of its own shows the first state. Ids: "sprite:N".

const PREFIX := "sprite:"
const MIN_SIZE := 8
const MAX_SIZE := 32
const COLORS := 15
const MAX_FRAMES := 8
const MAX_SPRITES := 256
const DEFAULT_SPEED := 8
const MAX_SPEED := 120
## Fixed sprites a drawn one can take its behavior from.
const MODELS: Array[StringName] = [
	&"base:pill_bug", &"base:jabuti", &"base:jabuti_winged", &"base:quero_quero", &"base:bromeliad",
	&"base:fire_lily", &"base:macaco", &"base:gold_key", &"base:springboard", &"base:none", &"base:form_item",
]
## The looks each Model shows (SpriteLook.state_of() picks one).
const STATES := {
	&"base:pill_bug": [&"walk", &"stunned"],
	&"base:jabuti": [&"walk", &"shell"],
	&"base:jabuti_winged": [&"fly", &"walk", &"shell"],
	&"base:quero_quero": [&"fly"],
	&"base:bromeliad": [&"idle"],
	&"base:fire_lily": [&"idle"],
	&"base:macaco": [&"walk"],
	&"base:gold_key": [&"idle"],
	&"base:springboard": [&"up", &"half", &"down"],
	&"base:none": [&"idle"],
	&"base:form_item": [&"idle"],
}
## Ready sizes (the editor's menu).
const SIZES: Array[Vector2i] = [Vector2i(16, 16), Vector2i(16, 24), Vector2i(16, 32), Vector2i(24, 24), Vector2i(32, 16), Vector2i(32, 32)]
## Where each Model touches the capybara, from its feet (their contact rects).
const MODEL_BOXES := {
	&"base:gold_key": GoldKey.KEY_CONTACT,
	&"base:macaco": Macaco.BIG_CONTACT_RECT,
	&"base:form_item": PowerItem.CONTACT_RECT,
}
## Starting colors (original).
const DEFAULT_COLORS := [
	"#1a1a1a", "#ffffff", "#c0c0c0", "#6e6e6e", "#d9412b", "#8a2a1e", "#f4c542", "#c8961e",
	"#5fae4e", "#2e6e36", "#3d6fb8", "#1d3f78", "#e8b89a", "#8a5a32", "#4a2e1a",
]


## The art states of `model` (a drawn character's are CharacterArt's).
static func states_of(model: StringName) -> Array:
	if model == CharacterArt.MODEL:
		return CharacterArt.state_keys()
	return STATES.get(model, [&"idle"])


static func is_custom(id: StringName) -> bool:
	return String(id).begins_with(PREFIX)


static func default_colors() -> PackedColorArray:
	var colors := PackedColorArray()
	for hex: String in DEFAULT_COLORS:
		colors.append(Color(hex))
	return colors


static func blank_frame(width: int, height: int) -> PackedByteArray:
	var frame := PackedByteArray()
	frame.resize(width * height)
	return frame


## A new sprite: 16 x 16, one blank frame per state of the Model.
static func new_sprite(sprite_name: String, model: StringName = &"base:pill_bug") -> Dictionary:
	var sprite := {"name": sprite_name, "model": model, "width": 16, "height": 16, "colors": default_colors(), "states": {}, "props": {},
		"rules": [], "credits": []}
	sprite.box = default_box(model, 16, 16)
	fit_states(sprite)
	return sprite


## The Model's own contact box in art pixels for a width x height art.
static func default_box(model: StringName, width: int, height: int) -> Rect2i:
	var rect: Rect2 = MODEL_BOXES.get(model, PillBug.CONTACT_RECT)
	var box := Rect2i(Vector2i(rect.position) + Vector2i(width / 2, height), Vector2i(rect.size))
	return clamp_box(box, width, height)


static func clamp_box(box: Rect2i, width: int, height: int) -> Rect2i:
	var size := box.size.clamp(Vector2i.ONE, Vector2i(width, height))
	var at := box.position.clamp(Vector2i.ZERO, Vector2i(width, height) - size)
	return Rect2i(at, size)


## The box around the sprite's feet, in level pixels (what it touches with).
static func contact_rect(sprite: Dictionary) -> Rect2:
	var box: Rect2i = sprite.box
	return Rect2(Vector2(box.position) - Vector2(sprite.width / 2, sprite.height), Vector2(box.size))


## Gives the sprite every state of its Model (each with at least one frame)
## and drops the states the Model does not have.
static func fit_states(sprite: Dictionary) -> void:
	var states: Dictionary = sprite.states
	var wanted: Array = states_of(sprite.model)
	for state: StringName in states.keys():
		# A character also keeps the art of the level's drawn forms (FormArt).
		if not state in wanted and not (sprite.model == CharacterArt.MODEL and FormArt.is_custom(state)):
			states.erase(state)
	for state: StringName in wanted:
		if not states.has(state):
			states[state] = {"frames": [blank_frame(sprite.width, sprite.height)], "speed": DEFAULT_SPEED}


## Changes the art size, keeping each frame's bottom middle in place.
static func resize(sprite: Dictionary, width: int, height: int) -> void:
	var old_w: int = sprite.width
	var old_h: int = sprite.height
	var dx := width / 2 - old_w / 2
	var dy := height - old_h
	for state: Dictionary in sprite.states.values():
		var frames: Array = state.frames
		for f in frames.size():
			var old: PackedByteArray = frames[f]
			var frame := blank_frame(width, height)
			for y in old_h:
				for x in old_w:
					var to := Vector2i(x + dx, y + dy)
					if to.x >= 0 and to.y >= 0 and to.x < width and to.y < height:
						frame[to.y * width + to.x] = old[y * old_w + x]
			frames[f] = frame
	sprite.width = width
	sprite.height = height
	sprite.box = clamp_box(Rect2i((sprite.box as Rect2i).position + Vector2i(dx, dy), (sprite.box as Rect2i).size), width, height)


## The first frame of the first state with anything drawn, as an image.
static func icon(sprite: Dictionary) -> Image:
	var states: Dictionary = sprite.states
	var frame: PackedByteArray = (states.values()[0].frames as Array)[0] if not states.is_empty() else PackedByteArray()
	for state: Dictionary in states.values():
		if (state.frames[0] as PackedByteArray).count(0) < (state.frames[0] as PackedByteArray).size():
			frame = state.frames[0]
			break
	return render(sprite, frame)


static func render(sprite: Dictionary, frame: PackedByteArray) -> Image:
	var width: int = sprite.width
	var image := Image.create_empty(width, sprite.height, false, Image.FORMAT_RGBA8)
	var colors: PackedColorArray = sprite.colors
	for i in frame.size():
		if frame[i] > 0:
			image.set_pixel(i % width, i / width, colors[frame[i] - 1])
	return image


## Pixels as a hex string, one digit per pixel (0 = transparent).
static func frame_to_hex(frame: PackedByteArray) -> String:
	var out := ""
	for index in frame:
		out += "%x" % index
	return out


## Pixels from frame_to_hex() of `count` pixels, or empty when the text is not one.
static func frame_from_hex(text: String, count: int) -> PackedByteArray:
	if text.length() != count:
		return PackedByteArray()
	var frame := PackedByteArray()
	frame.resize(count)
	for i in count:
		var index := "0123456789abcdef".find(text[i].to_lower())
		if index < 0:
			return PackedByteArray()
		frame[i] = index
	return frame


static func to_data(sprite: Dictionary) -> Dictionary:
	var states := {}
	for state: StringName in sprite.states:
		var entry: Dictionary = sprite.states[state]
		states[String(state)] = {"speed": entry.speed, "frames": (entry.frames as Array).map(frame_to_hex)}
	var box: Rect2i = sprite.box
	return {
		"name": sprite.name, "model": String(sprite.model), "width": sprite.width, "height": sprite.height,
		"colors": Array(sprite.colors).map(func(color: Color) -> String: return "#" + color.to_html(false)),
		"box": [box.position.x, box.position.y, box.size.x, box.size.y], "states": states,
		"props": sprite.get("props", {}),
		"rules": (sprite.get("rules", []) as Array).map(BlockRules.to_data),
		"credits": sprite.get("credits", []),
	}


## A sprite from to_data(), or an empty dictionary when anything is wrong.
## `character`: a drawn character's art (CharacterArt) instead.
static func from_data(data: Variant, character := false) -> Dictionary:
	if not data is Dictionary:
		return {}
	var d: Dictionary = data
	var model := StringName(str(d.get("model", "")))
	var width := _whole(d.get("width"))
	var height := _whole(d.get("height"))
	var sprite_name: Variant = d.get("name", "")
	var colors := _colors(d.get("colors"))
	var box_data: Variant = d.get("box")
	var known: bool = model == CharacterArt.MODEL if character else model in MODELS
	var ok: bool = known and width >= MIN_SIZE and width <= MAX_SIZE and height >= MIN_SIZE and height <= MAX_SIZE \
		and sprite_name is String and (sprite_name as String).length() <= LevelFormat.MAX_NAME \
		and colors.size() == COLORS and box_data is Array and (box_data as Array).size() == 4
	if not ok:
		return {}
	var b: Array = (box_data as Array).map(_whole)
	var sprite := {"name": sprite_name, "model": model, "width": width, "height": height, "colors": colors,
		"box": clamp_box(Rect2i(b[0], b[1], b[2], b[3]), width, height), "states": {},
		"props": SpriteTweaks.clean(model, d.get("props", {}))}
	var rules: Variant = BlockRules.read_rules(d.get("rules", []))
	if rules == null or not _read_states(sprite, d.get("states")):
		return {}
	sprite.rules = rules
	sprite.credits = LevelFormat.read_credits(d.get("credits", []))
	fit_states(sprite)
	return sprite


static func _whole(value: Variant) -> int:
	return int(value) if value is float or value is int else -1


static func _colors(hexes: Variant) -> PackedColorArray:
	var colors := PackedColorArray()
	if not hexes is Array or (hexes as Array).size() != COLORS:
		return colors
	for hex: Variant in hexes:
		if not hex is String or not Color.html_is_valid(hex):
			return PackedColorArray()
		colors.append(Color.html(hex))
	return colors


static func _read_states(sprite: Dictionary, states: Variant) -> bool:
	if not states is Dictionary:
		return false
	for key: Variant in states:
		var entry: Variant = states[key]
		if not entry is Dictionary or not (entry.get("frames") is Array):
			return false
		var frames: Array = entry.frames
		if frames.is_empty() or frames.size() > MAX_FRAMES:
			return false
		var pixels: Array[PackedByteArray] = []
		for text: Variant in frames:
			var frame := frame_from_hex(str(text), sprite.width * sprite.height)
			if frame.is_empty():
				return false
			pixels.append(frame)
		var speed := _whole(entry.get("speed", DEFAULT_SPEED))
		sprite.states[StringName(str(key))] = {"frames": pixels, "speed": clampi(speed, 1, MAX_SPEED)}
	return true
