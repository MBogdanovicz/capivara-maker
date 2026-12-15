class_name CharacterLook
extends Node2D
## A drawn character's art (CharacterArt) shown on the capybara: while it
## has something drawn for the form and state the capybara is in, the
## capybara's own drawing is hidden (self_modulate) and this child draws the
## frame instead, mirrored when facing left. With nothing drawn at all the
## capybara's own look stays.

var art: Dictionary = {}
## The level was cleared: shows the "level cleared" state, where drawn.
var won := false
## State key -> Array[ImageTexture].
var _frames := {}


## Puts the art on `capybara` (replacing an older look).
static func attach(capybara: Capybara, character: Dictionary) -> void:
	for child in capybara.get_children():
		if child is CharacterLook:
			capybara.remove_child(child)
			child.queue_free()
	capybara.self_modulate = Color.WHITE
	if character.is_empty():
		return
	var look := CharacterLook.new()
	look.art = character
	capybara.add_child(look)


## The art state the capybara is in (one of CharacterArt.STATES).
static func state_of(c: Capybara) -> StringName:
	var state: StringName = &"idle"
	if c.climb.active:
		state = &"climb"
	elif c.mount != null:
		state = &"ride"
	elif c.slide.is_sliding():
		state = &"slide"
	elif c.kite.is_flying():
		state = &"fly"
	elif c.is_spinning and not c.is_on_floor():
		state = &"spin"
	elif c.is_ducking:
		state = &"duck"
	elif c.carried != null:
		state = &"carry"
	elif c.state == Capybara.State.SKID:
		state = &"turn"
	elif not c.is_on_floor():
		state = &"jump" if c.y_speed < 0.0 else &"fall"
	elif c.state in [Capybara.State.RUN, Capybara.State.SPRINT]:
		state = &"run"
	elif c.state == Capybara.State.WALK:
		state = &"walk"
	elif c.last_input != null and c.last_input.up_held:
		state = &"look_up"
	return state


## The level was cleared (goal or keyhole): the character celebrates.
static func celebrate(capybara: Capybara) -> void:
	for child in capybara.get_children():
		if child is CharacterLook:
			child.won = true


## The form whose art shows now: during a form change it flickers between
## the old and the new one, like the capybara's own look.
static func form_of(c: Capybara) -> StringName:
	var form: StringName = c.forms.current if c.forms.current != &"" else CharacterArt.FORMS[c.power]
	if c._transform_timer > 0 and (c._transform_timer / 4) % 2 == 0:
		match c._transform_kind:
			&"grow":
				form = &"small"
			&"shrink":
				form = &"big"
			&"pepper", &"kite", &"form":
				form = &"big" if c.forms.is_big(c) else &"small"
	return form


func _ready() -> void:
	for state: StringName in art.states:
		var textures: Array[ImageTexture] = []
		for frame: PackedByteArray in art.states[state].frames:
			textures.append(ImageTexture.create_from_image(SpriteArt.render(art, frame)))
		_frames[state] = textures


func _physics_process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var c := get_parent() as Capybara
	if c == null:
		return
	var form := form_of(c)
	var model: StringName = CharacterArt.FORMS[c.power]
	var key := CharacterArt.pick(art, form, state_of(c), model)
	if won:
		var win := CharacterArt.pick(art, form, &"win", model)
		if String(win).ends_with("_win"):
			key = win
	var textures: Array = _frames.get(key, [])
	c.self_modulate = Color.WHITE if textures.is_empty() else Color(1, 1, 1, 0)
	if textures.is_empty():
		return
	var speed: int = art.states[key].speed
	var texture: ImageTexture = textures[(Engine.get_physics_frames() / maxi(1, speed)) % textures.size()]
	var angle := c.wall_run.draw_angle()
	# Running up a wall: turned so the feet touch it 8 px above the feet point.
	var offset := Vector2(0, -8) if angle != 0.0 else Vector2.ZERO
	if c.mount != null:
		offset.y -= c.mount.rider_draw_lift()  # Sitting on the saddle.
	var half := Vector2(art.width, art.height) / 2.0
	draw_set_transform(offset + Vector2(0, -half.y).rotated(angle), angle, Vector2(-1.0 if c.facing < 0 else 1.0, 1.0))
	var color := Color.WHITE
	if c._invulnerable > 0 and (c._invulnerable / 3) % 2 == 0:
		color.a = 0.4
	if c.moves.is_charged(c.physics) and (c._frame / 2) % 2 == 0:
		color = Color(2, 2, 2, color.a)  # A charged jump flashes.
	draw_texture(texture, -half, color)
