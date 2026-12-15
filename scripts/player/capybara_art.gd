class_name CapybaraArt
extends RefCounted
## Placeholder art for the capybara: an original, blocky capybara drawn with
## primitives. The big forms are taller; the pepper form wears a red scarf.


static func draw(c: Capybara) -> void:
	var angle := c.wall_run.draw_angle()
	# Running up a wall: turned so the feet touch it 8 px above the feet point.
	var offset := Vector2(0, -8) if angle != 0.0 else Vector2.ZERO
	if c.mount != null:
		offset.y -= c.mount.rider_draw_lift()  # Sitting on the saddle.
	c.draw_set_transform(offset, angle)
	var body_color := Color("#9a6a3f")
	var dark := Color("#6e4a2b")
	if c.is_p_speed():
		body_color = Color("#c98a4b")
	var f := float(c.facing)
	if c._face_screen_timer > 0 and c.carried != null or c.climb.active:
		f = 0.0  # Front (or back, climbing) pose: head centered.
	if c.moves.is_charged(c.physics) and (c._frame / 2) % 2 == 0:
		body_color = body_color.lightened(0.5)  # A charged jump flashes.
	if c._invulnerable > 0 and (c._invulnerable / 3) % 2 == 0:
		body_color.a = 0.4
	var size := Capybara.BIG_BODY_SIZE if c.is_big() else Capybara.BODY_SIZE
	var ducking := c.is_ducking and not c.is_spinning
	if ducking:
		# Crouched: lower and a little wider. The small form only changes its
		# look; its body stays the same (like the original).
		size = Vector2(14, 13 if c.is_big() else 10)
	if c.slide.is_sliding() and not c.wall_run.is_running():
		# Sliding: lying on the belly (long and flat) or sitting (low).
		size = Vector2(20, 8) if c.slide.is_belly() else Vector2(14, 10 if c.is_big() else 9)
	var pepper := c.power == Capybara.Power.PEPPER
	var has_kite := c.power == Capybara.Power.KITE
	if c._transform_timer > 0:
		# Flicker between the old and the new look while the world is frozen.
		var alternate := (c._transform_timer / 4) % 2 == 0
		match c._transform_kind:
			&"grow":
				size = Capybara.BIG_BODY_SIZE if alternate else Capybara.BODY_SIZE
			&"shrink":
				size = Capybara.BIG_BODY_SIZE if alternate else Capybara.BODY_SIZE
			&"pepper":
				pepper = alternate
			&"c.kite":
				has_kite = alternate
	var top := -size.y
	if has_kite:
		c.kite.draw(c, f if f != 0.0 else 1.0, top, not c.is_on_floor() and c.y_speed > 0.0, c._frame)
	# Body.
	var body_bottom := 0.0 if ducking else -2.0
	c.draw_rect(Rect2(Vector2(-size.x / 2.0, top + 3), Vector2(size.x, body_bottom - top - 3)), body_color)
	if pepper:
		c.draw_rect(Rect2(Vector2(-size.x / 2.0, top + 5), Vector2(size.x, 2)), Color("#d8382c"))
		c.draw_rect(Rect2(Vector2(-f * 5.0 - 1.0, top + 6), Vector2(2, 4)), Color("#d8382c"))
	# Head, snout, ear and eye on the c.facing side.
	c.draw_rect(Rect2(Vector2(f * 3.0 - 3.0, top - 1), Vector2(6, 7)), body_color)
	c.draw_rect(Rect2(Vector2(f * 6.0 - 1.5, top + 2), Vector2(3, 3)), dark)
	if c._shoot_pose > 0:
		c.draw_rect(Rect2(Vector2(f * 7.5 - 1.0, top + 4), Vector2(2, 1)), Color("#ff7a1a"))
	c.draw_rect(Rect2(Vector2(f * 1.0 - 1.0, top - 2), Vector2(2, 2)), dark)
	c.draw_rect(Rect2(Vector2(f * 4.0 - 0.5, top + 1), Vector2(1, 1)), Color.BLACK)
	if ducking:
		return  # Legs tucked under the body.
	if c.kite.is_flying():
		return  # Legs stretched back under the c.kite.
	# Legs.
	var walking := c.state in [Capybara.State.WALK, Capybara.State.RUN, Capybara.State.SPRINT]
	var lift := 1.0 if walking and (c._frame / 4) % 2 == 0 else 0.0
	c.draw_rect(Rect2(Vector2(-5, -2 - lift), Vector2(3, 2)), dark)
	c.draw_rect(Rect2(Vector2(2, -2 - (1.0 - lift if walking else 0.0)), Vector2(3, 2)), dark)

