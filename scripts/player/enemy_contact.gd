class_name EnemyContact
extends RefCounted
## The capybara touching enemies, like the original's default contact routine
## (ROM `$01:A7E4-AAB1`). Riding the anteater counts as a spin jump for stomps
## (`$01:A8D3`, `$01:A91F`, `$01:AA45`) but bounces like a plain stomp
## (`BoostMarioSpeed`), and an enemy never hurts the rider (`$01:A8FE`): it hits
## the anteater instead (see Anteater).


## Stomp bounce: higher while a jump button is held.
static func bounce(c: Capybara, input: PlayerInput) -> void:
	var held := input.jump_held or input.spin_held
	c.y_speed = -(c.physics.stomp_bounce_held if held else c.physics.stomp_bounce)


## Stomp rule of the original (ROM $01:A897-A8C9): not moving up (unless it
## bounced off an enemy since it last landed), feet at the start of the frame
## at most 12 px below the enemy's box top, and not both on the ground. The rule
## reads the player's Y ($D3), which sits 16 px higher on the anteater.
static func is_stomping(c: Capybara, bug: PillBug, enemy_rect: Rect2) -> bool:
	if c.y_speed < 0.0 and c._bounce_chain == 0:
		return false
	if c.is_on_floor() and bug.is_on_floor():
		return false
	var feet := c._frame_start_y - (Anteater.RIDER_LIFT if c.mount != null else 0.0)
	# $D3 (feet - 32 in every form) vs the box top - 20 ($01:A897, $00:A2FB).
	return feet - Capybara.STOMP_FEET_DEPTH <= enemy_rect.position.y


static func check(c: Capybara, input: PlayerInput) -> void:
	check_hazards(c, input)
	var me := c.get_contact_rect()
	var riding := c.mount != null
	for node in c.get_tree().get_nodes_in_group(&"enemies"):
		var bug := node as PillBug
		if bug == null or bug == c.carried or bug == c.carried_too or not bug.can_touch_player() \
				or not bug.player_contact_due() or not bug.has_player_contact():
			continue
		var rect := bug.get_contact_rect()
		# Touching edges already count, like the original's overlap test.
		if not me.intersects(rect, true):
			continue
		if bug.has_own_player_contact():
			bug.touch_capybara(c, input)
			continue
		if bug.kicks_away_on_touch():
			# A shell-less jabuti sliding or dazed is kicked away by any touch
			# (ROM $01:8931, $01:B12A).
			(bug as BareJabuti).kick_away(c.global_position.x)
			continue
		bug.block_player_contact(Capybara.CONTACT_COOLDOWN_FRAMES)
		var spin := c.is_spinning or riding
		match bug.mode:
			PillBug.Mode.WALK, PillBug.Mode.KICKED:
				# A walker, or a sliding shell: a stomp stops the shell
				# (ROM $01:AA01-AA0B).
				if is_stomping(c, bug, rect) and (spin or bug.can_be_stomped()):
					if not bug.can_be_stomped():
						bounce(c, input)  # Spin jump off a spiky top (ROM $01:A8D8).
					elif spin:
						spin_kill(c, bug, input)
					else:
						bug.take_stomp()
						bounce(c, input)
						c._bounce_chain += 1
						c.stomped.emit()
				elif c.slide.hit_enemy(c, bug):
					pass
				elif riding:
					pass  # The rider is never hurt (ROM $01:A8FE).
				elif c._invulnerable == 0 and c._transform_timer == 0:
					# It turns to face the capybara as it hits, unless its
					# tweaker $1686 bit 4 is set (ROM $01:A903).
					if bug.faces_on_touch():
						bug.face_toward(c.global_position.x)
					c._get_hurt()
					return
			PillBug.Mode.STUNNED:
				# A stunned bug is never stomped: landing on it kicks it, and
				# only a falling spin jump destroys it (ROM $01:AA42). A rising
				# spin jump can grab it: the spin goes on (the flag stays set).
				if spin and c.y_speed >= 0.0:
					spin_kill(c, bug, input)
				elif input.run_held and c.physics.can_carry and not c.carry_flag and not riding and bug.is_carryable():
					c.grab(bug)
				else:
					bug.kick(-1 if c.global_position.x >= bug.global_position.x else 1)


## Hazard blocks. Spikes hurt the capybara when its body touches one (edges
## count, so standing on them hurts); a rider is safe on them. Lava kills once
## the feet are inside it. Simplified: the original's own hurt and lava tiles
## still need a ROM check (docs/EDITORS.md).
static func check_hazards(c: Capybara, input: PlayerInput = null) -> void:
	var level := c.get_tree().get_first_node_in_group(&"level") as AsciiLevel
	if level == null:
		return
	level.rules.check(c, input)
	level.rules.check_drawn_contacts(c)
	var size := c.body_size()
	var body := Rect2(c.global_position - Vector2(size.x / 2.0, size.y), size)
	if level.touches_tile(Rect2(c.global_position - Vector2(1, 2), Vector2(2, 1)), AsciiLevel.LAVA):
		c.died.emit()
	elif c.mount == null and level.touches_tile(body.grow(1.0), AsciiLevel.SPIKES):
		c._get_hurt()


## Spin jump on an enemy (ROM $01:A91C-A93C): it vanishes, small bounce. On
## the anteater the bounce is a plain stomp bounce.
static func spin_kill(c: Capybara, bug: PillBug, input: PlayerInput) -> void:
	bug.spin_kill()
	c.stomped.emit()
	if c.mount != null:
		bounce(c, input)
	else:
		c.y_speed = -c.physics.spin_kill_bounce
	c._bounce_chain += 1
