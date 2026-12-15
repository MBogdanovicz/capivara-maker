class_name Shooting
extends RefCounted
## The capybara's shots: the pepper form's ember, or a drawn form's own shot
## (FormArt "shot", any Model) with its values and art. Moved out of
## capybara.gd.

const EmberScript := preload("res://scripts/player/ember.gd")


## The pepper form spits an ember when run is pressed, at most two at a time.
## While spin jumping it also spits one on its own every 16 frames, alternating
## sides (ROM `$00:D081-D0AA`): the counter starts at 0x0C facing right or 0x1C
## facing left (`$00:D5F0`), so the first ember goes forward 4 frames into the
## spin; whenever its low nibble wraps, bit 4 picks the side (set = right).
## A drawn form with a shot shoots it the same way, with its own limit, and
## spin shots only when it allows them.
static func try_shoot(c: Capybara, input: PlayerInput) -> void:
	var shot: Dictionary = c.forms.art().get("shot", {})
	# No embers while ducking (ROM $00:D085); a shot aimed all 8 ways is
	# shot ducking too: forward on the ground, aimed in the air.
	var eight: bool = not shot.is_empty() and FormArt.shot_value(shot, &"aim") == Ember.Aim.EIGHT
	if c.is_ducking and not eight:
		return
	if (shot.is_empty() and c.power != Capybara.Power.PEPPER) or c.carried != null or c.mount != null:
		return
	var ducked := c.is_ducking and c.is_on_floor()
	var direction := c.facing
	if not input.run_pressed:
		if not c.is_spinning or not FormArt.shot_value(shot, &"spin_shots"):
			return
		c._spin_shot_counter += 1
		if c._spin_shot_counter & 0x0F != 0:
			return
		direction = 1 if c._spin_shot_counter & 0x10 else -1
	var embers := c._my_embers()
	if embers.size() >= FormArt.shot_value(shot, &"max"):
		return
	var used_slots: Array[int] = []
	for ember in embers:
		used_slots.append(ember.slot)
	var ember: Ember = EmberScript.new()
	ember.shot = shot
	if input.run_pressed and not ducked:  # Aimed with the directional pad (spin shots never are).
		ember.aim(direction, input.up_held, input.down_held, input.direction)
	else:
		ember.aim(direction)
	while used_slots.has(ember.slot):
		ember.slot += 1
	ember.shooter = c
	_dress(ember, c.forms.level_sprites.get(shot.get("sprite", &""), {}))
	ember.position = c.global_position + Vector2(direction * 4.0, -8.0 if ducked else -20.0)
	c.get_parent().add_child(ember)
	ember.reset_physics_interpolation()
	ember.advance()  # Extended sprites run after the player in the same frame.
	c._shoot_pose = Capybara.SHOOT_POSE_FRAMES


## Gives a shot the art of drawn sprite `art` (the first state with anything
## drawn) and its contact box, centered on the shot.
static func _dress(ember: Ember, art: Dictionary) -> void:
	if art.is_empty():
		return
	var state: Dictionary = art.states.values()[0]
	for each: Dictionary in art.states.values():
		var first: PackedByteArray = each.frames[0]
		if first.count(0) < first.size():
			state = each
			break
	for frame: PackedByteArray in state.frames:
		ember.textures.append(ImageTexture.create_from_image(SpriteArt.render(art, frame)))
	ember.texture_speed = state.speed
	ember.box = SpriteArt.contact_rect(art)
	ember.box.position.y += art.height / 2.0
