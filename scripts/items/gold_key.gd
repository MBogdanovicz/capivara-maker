class_name GoldKey
extends PillBug
## A key (the reference game's sprite $80): a carryable object that never
## wakes up. Behavior follows its ROM code; the look is original.
##
## - It lies like a stunned walker (status 9 set at `$01:8435`, no timer, StunKey) and
##   falls and slides the same way.
## - Touching it with run held and empty hands picks it up. Otherwise it is
##   solid ($01:AAB7, checked every frame in its own turn, $167A bit 5): from above the
##   capybara stands on it (feet 15 px above its feet); from below it is
##   pushed down at 16; at the sides it is pushed out 1 px a frame and its
##   whole X speed is cleared.
## - Let go: up throws it, left/right kick it (it slides like a kicked walker,
##   $167A bit 4), no direction drops it beside the capybara
##   (ROM `$01:A033-A046`, sprites $15 and up). It does not hop when let go.
## - A keyhole opens when touched by the key in the capybara's hands.

## Sprite clipping 12 (ROM `$03:B56C-B620` + 12): 13 x 22, 2 px above its
## top.
const KEY_CONTACT := Rect2(-7, -18, 13, 22)
const STAND_HEIGHT := 15.0
const PUSH_DOWN_SPEED := 16.0
## Y speed when it lands, by falling speed / 4 (ROM `$01:97D5`, table
## `$01:97AF` with no offset: lower than the round walker's).
const KEY_LANDING_BOUNCE: Array[int] = [0, 0, 0, -8, -8, -8, -8, -8, -8, -9, -10, -11, -12, -13, -14, -24, -24, -24, -24]

## Side push of a sprite that must not get stuck in walls (`$190F` bit 7,
## ROM `$01:91BE`, table `$01:9284`).
const WALL_PUSH := 4.0
## Side points: 2 and 14 px into its 16 px cell, 8 px above its feet
## (SpriteObjClippingX/Y, set 0).
const SIDE_POINT := Vector2(6, -8)

## Inside a wall (let go there, e.g. spat by the anteater facing it): the
## original's point checks run instead of the physics body.
var in_wall := false
## Subpixels it sank into the floor when it last landed (0-15).
var _frac := 0.0


func _ready() -> void:
	super._ready()
	add_to_group(&"keys")
	# Always after the capybara, like the original's sprite pass.
	process_physics_priority = 1
	mode = Mode.STUNNED
	stun_timer = 0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = SIZE
	shape.shape = rect
	shape.position = Vector2(0, -SIZE.y / 2.0)
	add_child(shape)


## The key handles the capybara's contact in its own turn, after its move,
## like the original's sprite routine: so the capybara standing on a falling
## key falls with it (the "key jump"). The original's sprite pass sees the
## player before the move that uses this frame's speeds (that move runs at the
## start of the next frame there), so the capybara's box is taken at its frame
## start: a jump pressed together with run still grabs the key.
func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not WorldClock.is_frozen():
		_own_turn()


## The rest of its turn after the move: the capybara's contact.
func _own_turn() -> void:
	if mode != Mode.STUNNED or not can_touch_player():
		return
	var capybara := get_tree().get_first_node_in_group(&"player") as Capybara
	if capybara == null or capybara.pipe.is_active():
		return
	var their := capybara.get_contact_rect()
	their.position += capybara._frame_start_pos - capybara.global_position
	# The original compares whole pixels ($03:B72B, edges touching count).
	their.position = their.position.floor()
	if not get_contact_rect().intersects(their, true):
		return
	touch_capybara(capybara, capybara.scripted_input if capybara.scripted_input != null else PlayerInput.from_actions())


## Stunned movement plus the original's subpixel Y: it keeps the fraction it
## sank into the floor when it landed, so a small bounce can touch down a
## frame early, before the speed reaches the -8 bounce again. Without this
## the key would bounce at -8 forever.
func _process_stunned() -> void:
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
	if level != null and _update_in_wall(level):
		_wall_step(level)
		return
	var start_y := global_position.y
	var speed := y_speed
	super._process_stunned()
	if is_on_floor() and speed > 0.0:
		_frac = fmod((start_y + speed / PlayerPhysics.SUBPIXELS_PER_PIXEL - global_position.y) * 16.0, 16.0)
		return
	if level == null or is_on_floor() or y_speed <= 0.0 or _frac <= 0.0:
		return
	var bottom := global_position.y + _frac / 16.0
	if not level.is_block(Vector2(global_position.x, bottom)):
		return
	var top := float(level.cell_at(Vector2(global_position.x, bottom)).y * AsciiLevel.TILE_SIZE)
	global_position.y = top
	_frac = (bottom - top) * 16.0
	x_speed = signf(x_speed) * floorf(absf(x_speed) / 2.0)
	y_speed = KEY_LANDING_BOUNCE[mini(int(y_speed) >> 2, KEY_LANDING_BOUNCE.size() - 1)]


## Enters the wall mode when its middle is inside a solid block (the body
## would be thrown out of it), leaves it once neither side point is in one.
func _update_in_wall(level: AsciiLevel) -> bool:
	if not in_wall:
		in_wall = _solid(level, global_position + Vector2(0, SIDE_POINT.y))
	elif not _solid(level, global_position + SIDE_POINT) and not _solid(level, global_position + Vector2(-SIDE_POINT.x, SIDE_POINT.y)):
		in_wall = false
	collision_mask = 0 if in_wall else AsciiLevel.SPRITE_MASK
	return in_wall


## One frame by the original's sprite-block rules (ROM `$01:9140`): move and
## fall; the bottom point in a block lands it on that block's top; standing
## still, one side point is checked per frame (right on even frames, left on
## odd, `$01:9278`) and a block there pushes it 4 px the other way. Inside a
## wall both sides keep finding blocks, so it shakes from side to side.
func _wall_step(level: AsciiLevel) -> void:
	global_position += Vector2(x_speed, y_speed) / PlayerPhysics.SUBPIXELS_PER_PIXEL
	y_speed = minf(y_speed + gravity, max_fall_speed)
	if y_speed >= 0.0 and level.is_block(global_position):
		var landing := maxi(int(y_speed), 0)
		global_position.y = float(level.cell_at(global_position).y * AsciiLevel.TILE_SIZE)
		x_speed = signf(x_speed) * floorf(absf(x_speed) / 2.0)
		y_speed = KEY_LANDING_BOUNCE[mini(landing >> 2, KEY_LANDING_BOUNCE.size() - 1)]
	var right: bool
	if x_speed == 0.0:
		right = Engine.get_physics_frames() % 2 == 0
	else:
		right = x_speed > 0.0
	var point := global_position + Vector2(SIDE_POINT.x if right else -SIDE_POINT.x, SIDE_POINT.y)
	if _solid(level, point):
		global_position.x += -WALL_PUSH if right else WALL_PUSH
		if x_speed != 0.0:
			x_speed = floorf(floorf(-x_speed / 2.0) / 2.0)


func _solid(level: AsciiLevel, point: Vector2) -> bool:
	return level.is_solid(point)


func get_contact_rect() -> Rect2:
	return Rect2(global_position + KEY_CONTACT.position, KEY_CONTACT.size)


func player_contact_due() -> bool:
	return false  # See _physics_process.


func has_own_player_contact() -> bool:
	return true


func drops_without_direction() -> bool:
	return true


func _landing_bounce() -> Array[int]:
	return KEY_LANDING_BOUNCE


## $1686 bit 3: no contact with other sprites (ROM `$01:A421`).
func ignores_sprites() -> bool:
	return true


## Kept in the anteater's mouth ($1686 = 3A).
func tongue_kind() -> StringName:
	return &"mouth"


func _release_hop(_carrier_on_floor: bool) -> float:
	return 0.0


func touch_capybara(capybara: Capybara, input: PlayerInput) -> void:
	if mode != Mode.STUNNED:
		return
	if input.run_held and not capybara.carry_flag and not capybara.climb.active and capybara.mount == null:
		capybara.grab(self)
		return
	# ROM: (sprite Y - player Y + 8) with the player's Y 32 px above its feet.
	var diff := global_position.y - capybara._frame_start_pos.y + 24.0
	if diff < 0.0:
		capybara.y_speed = PUSH_DOWN_SPEED
	elif diff >= 32.0:
		if capybara.y_speed >= 0.0:
			capybara.stand_on(global_position.y - STAND_HEIGHT)
	else:
		capybara.x_raw &= 0xFF  # Only the whole byte is cleared.
		capybara.push_x(1.0 if capybara._frame_start_pos.x >= global_position.x else -1.0)


## Tweaker $166E bit 5: cape spins, quakes and bumped blocks skip the key
## (ROM `$02:93BE`, `$02:94DC`).
func bump_from_below(_hitter_x: float, _hop: float = 0.0) -> void:
	pass


## Placeholder art: an original golden key (round bow, notched blade).
func _draw() -> void:
	var gold := Color("#e3b23c")
	var dark := Color("#9c7420")
	draw_circle(Vector2(-3, -8), 4.0, gold)
	draw_circle(Vector2(-3, -8), 1.5, dark)
	draw_rect(Rect2(Vector2(0, -9), Vector2(7, 2)), gold)
	draw_rect(Rect2(Vector2(4, -7), Vector2(1, 3)), gold)
	draw_rect(Rect2(Vector2(6, -7), Vector2(1, 2)), gold)
