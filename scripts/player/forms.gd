class_name Forms
extends RefCounted
## The capybara's form changes: items, getting hurt, the frozen change
## animation, and the forms made in the level (FormArt): a drawn form plays
## as its Model (Capybara.power) with its own size, damage form and physics.
## Moved out of capybara.gd (which keeps thin wrappers).

## Forms made in the level: id -> FormArt form.
var level_forms := {}
## The level's drawn sprites (a form's shot shows one's art).
var level_sprites := {}
## The drawn form the capybara has now ("" = a fixed one, its power).
var current: StringName = &""
## The physics without a form's changes (the character's); null: the
## capybara's physics when the first form came.
var base_physics: PlayerPhysics = null


## The level's forms and the physics they change.
func setup(c: Capybara, forms: Dictionary, physics: PlayerPhysics, sprites := {}) -> void:
	level_forms = forms
	level_sprites = sprites
	base_physics = physics
	current = &""
	c.physics = physics


## The drawn form the capybara has now (FormArt), or empty.
func art() -> Dictionary:
	return level_forms.get(current, {})


## Big body: a drawn form's size, else any form but small.
func is_big(c: Capybara) -> bool:
	var form := art()
	return form.big if not form.is_empty() else c.power != Capybara.Power.SMALL


## Gives a drawn form at once (no animation).
func set_form(c: Capybara, id: StringName) -> void:
	var form: Dictionary = level_forms.get(id, {})
	if form.is_empty():
		return
	if base_physics == null:
		base_physics = c.physics
	current = id
	c.physics = CharacterArt.apply_physics(base_physics, form.props)
	c.power = form.model
	c._apply_body_size()
	c.power_changed.emit(c.power)


## A fixed form came (set_power): the drawn form and its physics go.
func clear(c: Capybara) -> void:
	if current == &"":
		return
	current = &""
	if base_physics != null:
		c.physics = base_physics


## Touching an item (PowerItem). The reserve box may keep it first. The guava
## makes a small capybara big; the pepper and kite give their form from any
## form; a form item gives its drawn form.
static func collect_item(c: Capybara, kind: PowerItem.Kind, form_id := &"") -> void:
	c.reserve.on_collect(kind, c.power)
	match kind:
		PowerItem.Kind.GUAVA:
			if c.power == Capybara.Power.SMALL and c.forms.current == &"":
				start_transform(c, &"grow", Capybara.GROW_FRAMES)
		PowerItem.Kind.PEPPER:
			if c.power != Capybara.Power.PEPPER or c.forms.current != &"":
				c.set_power(Capybara.Power.PEPPER)
				start_transform(c, &"pepper", Capybara.PEPPER_FRAMES)
		PowerItem.Kind.KITE:
			# From any other form, straight to the kite (ROM $01:C598).
			if c.power != Capybara.Power.KITE or c.forms.current != &"":
				c.set_power(Capybara.Power.KITE)
				start_transform(c, &"kite", Capybara.KITE_FRAMES)
		PowerItem.Kind.FORM:
			if c.forms.current != form_id and c.forms.level_forms.has(form_id):
				c.forms.set_form(c, form_id)
				start_transform(c, &"form", Capybara.PEPPER_FRAMES)
		PowerItem.Kind.COIN:
			c.add_coin()
		PowerItem.Kind.ONE_UP:
			c.lives += 1


static func start_transform(c: Capybara, kind: StringName, frames: int) -> void:
	c._transform_kind = kind
	c._transform_timer = frames
	WorldClock.freeze_frames = frames
	c.queue_redraw()


## One frame of the form-change animation: nothing moves until it ends.
static func update_transform(c: Capybara) -> void:
	c._transform_timer -= 1
	WorldClock.freeze_frames = c._transform_timer
	if c._transform_timer == 0:
		match c._transform_kind:
			&"grow":
				c.set_power(Capybara.Power.BIG)
			&"shrink":
				c._invulnerable = Capybara.HURT_INVULNERABLE_FRAMES
		c._transform_kind = &""
	c.queue_redraw()


## Hit by an enemy (ROM $00:F5B7): any big form goes straight back to small
## with a frozen shrink animation, then 127 frames of invulnerability; a small
## capybara dies. A drawn form goes to its damage form instead.
static func get_hurt(c: Capybara) -> void:
	if c._invulnerable > 0 or c._transform_timer > 0:
		return
	if c.power == Capybara.Power.KITE and c.kite.is_flying():
		# Hit while flying: the flight breaks into a spin, the kite stays
		# (ROM $00:F5C9-F5D7).
		c.kite.phase = 0
		c.is_spinning = true
		c._invulnerable = KiteCape.FLIGHT_HIT_FRAMES
		return
	c.wall_run.fall_off(c)  # ROM HurtMario first ends a wall run.
	c.hurt.emit()
	var to: StringName = c.forms.art().get("damage_to", FormArt.DAMAGE_SMALL)
	if to == FormArt.DAMAGE_DIE or (c.forms.current == &"" and c.power == Capybara.Power.SMALL):
		c._invulnerable = Capybara.INVULNERABLE_FRAMES
		c.died.emit()
		return
	c.drop_reserve()
	if FormArt.is_custom(to) and c.forms.level_forms.has(to):
		var was_big := c.forms.is_big(c)
		c.forms.set_form(c, to)
		if was_big and not c.forms.is_big(c):
			start_transform(c, &"shrink", Capybara.SHRINK_FRAMES)
		else:
			c._invulnerable = Capybara.HURT_INVULNERABLE_FRAMES
		return
	if to == FormArt.DAMAGE_BIG:
		c.set_power(Capybara.Power.BIG)
		c._invulnerable = Capybara.HURT_INVULNERABLE_FRAMES
		return
	var shrinks := c.forms.is_big(c)
	c.set_power(Capybara.Power.SMALL)
	if shrinks:
		start_transform(c, &"shrink", Capybara.SHRINK_FRAMES)
	else:
		c._invulnerable = Capybara.HURT_INVULNERABLE_FRAMES
