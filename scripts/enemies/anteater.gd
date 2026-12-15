class_name Anteater
extends CharacterBody2D
## The anteater: an original mount (a giant anteater) that plays the role of
## the reference game's rideable dinosaur, sprite $35 (ROM bank 01,
## `$01:EBCA-F74B`). Its tongue is an AnteaterTongue.
##
## - It hatches from an egg (AnteaterEgg) 16 px above the egg's top and grows
##   for 64 frames while everything stands still (`$01:A2B5`, `$01:EC14`).
## - Alone it hops in place: on the ground its Y speed becomes -16 every frame
##   (`$01:ECEC-ECFC`); hit, it runs away at 24 subpx/frame, turning at walls.
## - The capybara mounts it by falling onto its saddle: an 8x8 box 4 px in from
##   its left and 19 px below its top must touch the capybara's box, with the
##   capybara in the air, falling, not carrying anything (`$01:ED10-ED40`). The
##   capybara stops, sits 16 px higher, and the anteater ignores enemies for
##   32 frames (`$163E`).
## - Ridden, it sits 2 px ahead of the capybara and 16 px below it
##   (`$01:EB48`). Holding the other direction turns it: a 16-frame timer, and
##   it flips at 8 (`$01:ED78`, `$01:EE6C`); the capybara faces where it faces.
## - The spin button throws the rider off (`$01:ED9E`): -96 in the air, or -64
##   and 16 subpx/frame away from it on the ground, where the press also makes
##   it a spin jump (`$00:D656`). The anteater keeps the rider's X speed.
## - Ridden, an enemy that touches its body (clipping 9: 20x30 from 2 px left
##   and 8 px down of its top) with its own box top at most 13 px below the
##   anteater's box top hits it (`$01:F622-F74B`): a sliding shell only when it
##   moves toward the anteater; stunned bugs never. The rider is thrown up at
##   -64 with no X speed and 48 frames of invulnerability, and the anteater
##   runs away from it. Projectiles do the same (`$02:A46E`).

enum State { GROWING, IDLE, RIDDEN, RUNAWAY }

## Rider lift: the player's Y is 16 px above the anteater's ($01:EB66).
const RIDER_LIFT := 16.0
const RIDER_OFFSET_X := 2.0
## Rider body and boxes, measured from the feet of both (they share the
## anteater's feet). ROM $00:E89E points +$30 (head 29 px up small, 32 big) and
## $03:B65C/B660 entries 2-3 (24 px small, 32 big). The body is 1 px shorter
## than the head point: the point only hits a block once it is inside it, so
## a big rider fits under a block 32 px above the floor.
const RIDER_BODY := Vector2(12, 28)
const RIDER_BIG_BODY := Vector2(12, 31)
const RIDER_CONTACT := Vector2(12, 24)
const RIDER_BIG_CONTACT := Vector2(12, 32)
const SIZE := Vector2(14, 28)
const SADDLE := Rect2(-4, -13, 8, 8)
const BODY_CLIP := Rect2(-10, -24, 20, 30)
## Enemies whose box top is this far below the body box top miss it.
const HIT_DEPTH := 13.0
const HOP_SPEED := 16
const RUN_SPEED := 24
const GROW_FRAMES := 64
const TURN_FRAMES := 16
const MOUNT_GRACE := 32
const HIT_GRACE := 16
const DISMOUNT_AIR := 96.0
const DISMOUNT_GROUND := 64.0
const DISMOUNT_X := 16
const THROWN_SPEED := 64.0
const RIDER_INVULNERABLE := 48
## Rider's feet after a dismount: 4 px above the anteater's ($01:EDCC).
const DISMOUNT_DROP := 4.0
const GRAVITY := 3
const MAX_FALL_SPEED := 64

var state := State.GROWING
var facing := 1
var x_speed := 0.0
var y_speed := 0.0
var rider: Capybara = null
var tongue := AnteaterTongue.new(self)
var _timer := 0
var _turn := 0
var _grace := 0
var _frame := 0


## Center interaction point, above the feet (ROM $00:E89C point 0: 8 / 14 px
## on foot, 19 / 22 px on the anteater).
static func center_point(big: bool, riding: bool) -> float:
	if riding:
		return 22.0 if big else 19.0
	return 14.0 if big else 8.0


func _ready() -> void:
	add_to_group(&"mounts")
	process_physics_priority = 1  # After the capybara, like a sprite.
	collision_layer = 0
	collision_mask = AsciiLevel.SPRITE_MASK
	floor_snap_length = 2.0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = SIZE
	shape.shape = rect
	shape.position = Vector2(0, -SIZE.y / 2.0)
	add_child(shape)


## Hatching: grows while the world and the capybara stand still.
func hatch(capybara: Capybara) -> void:
	state = State.GROWING
	_timer = GROW_FRAMES
	if capybara != null:
		Forms.start_transform(capybara, &"hatch", GROW_FRAMES)


func is_ridden() -> bool:
	return state == State.RIDDEN


func rider_draw_lift() -> float:
	return RIDER_LIFT - 2.0


func _physics_process(_delta: float) -> void:
	_frame += 1
	if state == State.GROWING:
		_timer -= 1
		if _timer <= 0:
			state = State.IDLE
		queue_redraw()
		return
	if WorldClock.is_frozen() and state != State.RIDDEN:
		return
	if _grace > 0:
		_grace -= 1
	if state == State.RIDDEN:
		_ride()
	else:
		_move()
		if not WorldClock.is_frozen():
			tongue.step(null, _frame)
		_try_mount()
	queue_redraw()


func _move() -> void:
	if state == State.RUNAWAY:
		x_speed = RUN_SPEED * facing
	velocity = Vector2(PlayerPhysics.to_pixels_per_second(x_speed), PlayerPhysics.to_pixels_per_second(y_speed))
	move_and_slide()
	var on_floor := is_on_floor() or _land_on_triangle()
	y_speed = minf(y_speed + GRAVITY, MAX_FALL_SPEED)
	if on_floor and y_speed > 0.0:
		if state == State.RUNAWAY:
			y_speed = 0.0
		else:
			# Alone it keeps a dismount's X speed only until it lands ($01:ECEF).
			x_speed = 0.0
			y_speed = -HOP_SPEED
	if is_on_ceiling() and y_speed < 0.0:
		y_speed = 0.0
	if x_speed != 0.0:
		facing = 1 if x_speed > 0.0 else -1  # UpdateDirection.
	if is_on_wall() and signf(get_wall_normal().x) == -facing:
		facing = -facing
		x_speed = -x_speed  # $01:90A2.


## Wall-run triangles have no collision shape: like the original's slope
## code, the bottom center point stands on the ramp's surface (object
## clipping 5, ROM `$01:9134`, slope heights as in AsciiLevel.triangle_surface).
func _land_on_triangle() -> bool:
	if y_speed < 0.0:
		return false
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
	if level == null:
		return false
	var feet := global_position
	for probe: Vector2 in [feet + Vector2(0, -0.5), feet + Vector2(0, 1.5)]:
		if level.triangle_side(probe) == 0:
			continue
		var cell := level.cell_at(probe)
		var surface := level.triangle_surface(cell, feet.x)
		if feet.y >= surface - 2.0 and feet.y <= (cell.y + 1) * AsciiLevel.TILE_SIZE:
			global_position.y = surface
			return true
	return false


func _try_mount() -> void:
	var c := get_tree().get_first_node_in_group(&"player") as Capybara
	if c == null or not c.physics.can_ride or c.mount != null or c.carried != null or c.is_on_floor() or c.y_speed < 0.0 \
			or c.pipe.is_active() or c.climb.active:
		return
	var saddle := Rect2(global_position + SADDLE.position, SADDLE.size)
	if not saddle.intersects(c.get_contact_rect(), true):
		return
	rider = c
	c.mount = self
	c.x_raw = 0
	c.y_speed = 0.0
	# The spin flag stays ($01:ED40 clears only the speeds): landing with it on
	# a spinner block breaks the block.
	c.global_position.y = global_position.y
	c._apply_body_size()
	state = State.RIDDEN
	_grace = MOUNT_GRACE
	_turn = 0
	_follow()


func _ride() -> void:
	if not is_instance_valid(rider) or rider.mount != self:
		_drop_rider()
		return
	var input := rider.scripted_input if rider.scripted_input != null else PlayerInput.from_actions()
	if input.spin_pressed and not WorldClock.is_frozen():
		_dismount(input)
		return
	if _turn > 0:
		_turn -= 1
		if _turn == TURN_FRAMES / 2:
			facing = -facing
	elif input.direction != 0 and input.direction != facing and not rider.is_ducking and not tongue.is_out():
		_turn = TURN_FRAMES
	_follow()
	if not WorldClock.is_frozen():
		tongue.step(input, _frame)
	if _grace == 0 and not WorldClock.is_frozen():
		_check_enemies()


## Stays under the rider, who faces where the anteater faces.
func _follow() -> void:
	global_position = rider.global_position + Vector2(RIDER_OFFSET_X * facing, 0)
	reset_physics_interpolation()
	rider.facing = facing
	rider.view_facing = facing
	rider.queue_redraw()


func _dismount(_input: PlayerInput) -> void:
	var c := rider
	x_speed = c.x_speed
	y_speed = 0.0
	var in_air := not c.is_on_floor()
	c.y_speed = -(DISMOUNT_AIR if in_air else DISMOUNT_GROUND)
	if not in_air:
		var away := 1 if c.global_position.x >= global_position.x else -1
		c.x_raw = DISMOUNT_X * away * 256
		c.is_spinning = true  # The press was a spin jump ($00:D656).
	_release_rider(c)
	state = State.IDLE


## Hit while ridden (an enemy, or a projectile on the rider).
func hit() -> void:
	if state != State.RIDDEN or not is_instance_valid(rider):
		return
	var c := rider
	if c.is_invulnerable() or c._transform_timer > 0:
		return
	c.y_speed = -THROWN_SPEED
	c.x_raw = 0
	c._invulnerable = RIDER_INVULNERABLE
	var away := -1 if c.global_position.x >= global_position.x else 1
	_release_rider(c)
	state = State.RUNAWAY
	facing = away
	_grace = HIT_GRACE


func _release_rider(c: Capybara) -> void:
	c.mount = null
	c.global_position.y = global_position.y - DISMOUNT_DROP
	c._apply_body_size()
	c.queue_redraw()
	rider = null


func _drop_rider() -> void:
	rider = null
	state = State.IDLE


func _check_enemies() -> void:
	var body := Rect2(global_position + BODY_CLIP.position, BODY_CLIP.size)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var bug := node as PillBug
		if bug == null or bug.mode in [PillBug.Mode.DEAD, PillBug.Mode.CARRIED, PillBug.Mode.STUNNED] \
				or bug.ignores_sprites():
			continue
		# Each enemy is checked every other frame (ROM $01:F62E).
		if (bug.get_index() + _frame) % 2 != 0:
			continue
		var rect := bug.get_contact_rect()
		if not body.intersects(rect, true) or rect.position.y > body.position.y + HIT_DEPTH:
			continue
		if bug.mode == PillBug.Mode.KICKED and signf(bug.x_speed) != signf(global_position.x - bug.global_position.x):
			continue
		hit()
		return


## Placeholder art: an original giant anteater (long snout, bushy tail, the
## black and white shoulder stripe).
func _draw() -> void:
	var grow := 1.0
	if state == State.GROWING:
		grow = 0.5 + 0.5 * float(GROW_FRAMES - _timer) / GROW_FRAMES
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(facing * grow, grow))
	var fur := Color("#7d6650")
	var dark := Color("#3b2f26")
	# Bushy tail, behind.
	draw_colored_polygon(PackedVector2Array([Vector2(-6, -16), Vector2(-17, -22), Vector2(-15, -8), Vector2(-6, -9)]), Color("#5e4b3a"))
	# Body.
	draw_rect(Rect2(-8, -20, 16, 11), fur)
	# Legs.
	draw_rect(Rect2(-7, -9, 4, 9), dark)
	draw_rect(Rect2(3, -9, 4, 9), dark)
	# Shoulder stripe: black edged with white.
	draw_colored_polygon(PackedVector2Array([Vector2(1, -20), Vector2(4, -20), Vector2(0, -11), Vector2(-3, -11)]), Color.BLACK)
	draw_line(Vector2(4, -20), Vector2(0, -11), Color("#e8e2d0"), 1.0)
	# Neck and long snout, slightly down.
	draw_rect(Rect2(6, -24, 5, 8), fur)
	draw_colored_polygon(PackedVector2Array([Vector2(10, -23), Vector2(19, -18), Vector2(19, -16), Vector2(10, -18)]), fur)
	draw_circle(Vector2(8.5, -22), 1.0, Color.BLACK)
	# Saddle.
	draw_rect(Rect2(-5, -22, 9, 3), Color("#b8433a"))
	if tongue.mouth != null:
		draw_circle(Vector2(15, -17), 2.5, fur)  # Full cheeks.
	if tongue.is_out():
		var y := -9.0 if tongue.is_low() else -20.0
		draw_line(Vector2(18, -18), Vector2(20 + tongue.length, y), Color("#d96a8a"), 2.0)
