class_name PillBug
extends CharacterBody2D
## "Tatuzinho" (pill bug): the basic walking enemy.
##
## It walks slowly, turns at walls and walks off ledges. Stomping it flips it
## onto its back (STUNNED) for about 8 seconds. While stunned, touching it
## kicks it (also when landing on it: no bounce), holding Run picks it up, and
## a spin jump destroys it. A kicked ball hops forward, stops after a few
## frames on the ground and kills enemies it hits while in the air. When the
## timer runs out it simply walks again, wherever it is: woken in the air it
## can be stomped again for an extra bounce (the classic "walker jump").
##
## Behavior follows the reference game's round walker (sprite $0F), checked in
## its ROM code; art and name are original. Units are the player's:
## subpixels per frame.
##
## This class is also the base of the other walking enemies (the jabuti and
## its shell): it owns the shared movement, the carry/kick rules and the
## enemy-to-enemy contact of the original (ROM $01:A40D).

## KICKED is the original's sliding-shell status ($0A); the pill bug only
## passes through it for one frame (see _kick_hold).
## It became another sprite in the same slot (the original changes the sprite
## number, `$01:A998`), so the level keeps tracking the new one.
signal replaced(by: PillBug)

enum Mode { WALK, STUNNED, CARRIED, DEAD, KICKED }

const SIZE := Vector2(12, 12)
## The original's top block point: 2 px into a 16 px tall box, so 14 px above
## the feet (ROM $01:90BA/$01:90F7, clipping set 0).
const TOP_POINT_DEPTH := 14.0
## Its side points: 6 px out from the center, 8 px above the feet.
const SIDE_POINT_X := 6.0
const SIDE_POINT_Y := 8.0
## Box used for contact with the capybara: 12x10, bottom 3 px above the feet.
## Same as the original walker's sprite clipping 0 (ROM $03:B56C-B620).
const CONTACT_RECT := Rect2(-6, -13, 12, 10)
## Stun timer set by a stomp, kick or bump (ROM $01:AA28, $01:AA0B).
const STUN_TIME := 255
## Y speed a stunned bug bounces with when it lands, indexed by its falling
## speed / 4 (ROM $01:97D5, table $01:97AF + $13 for this sprite).
const LANDING_BOUNCE: Array[int] = [0, 0, 0, 0, -2, -4, -8, -20, -20, -20, -24, -28, -32, -36, -40, -44, -48]
## Frames the capybara cannot touch it after a kick or release (ROM $01:AAA4, $01:A0A6).
const RELEASE_GRACE_FRAMES := 16
## Enemy-to-enemy contact: centers less than 16 px apart sideways and 12 px
## vertically (ROM $01:A450-A4A9, both with sprite clipping 0).
const SPRITE_CONTACT_X := 16.0
const SPRITE_CONTACT_Y := 12.0
## Speed of an enemy knocked out by another (ROM $01:A5EF-A5FD, $01:A685).
## Smushed by a stomp (status 3): shown flat for $20 frames (ROM $01:A9D3).
const SMUSH_FRAMES := 32
## Kicked by a blue shell-less jabuti: X speed (ROM $01:A6D7) and, for one
## that can't slide like a shell, the hop (ROM, just before $01:89B4).
const BLUE_KICK_SPEED := 48.0
const BLUE_KICK_HOP := 32.0
## A sprite falling off the screen (status 2) falls like any sprite.
const DEAD_GRAVITY := 3.0
const DEAD_MAX_FALL := 64.0
const KNOCK_OUT_X := 16.0
const KNOCK_OUT_Y := -48.0
## A bumped block throws what stands on it up at 64 and 8 sideways, away from
## the capybara (ROM $02:94A2-94BD, bounce blocks use $0E = 0).
const BUMP_HOP_SPEED := 64.0
const BUMP_SIDE_SPEED := 8.0

## Sprite slots handed out in turn, like the original's 12 sprite slots.
static var _next_slot: int = 0

## Walking speed (ROM $01:88EC: 8, slow walker).
@export var walk_speed: int = 8
## Sprite gravity and terminal speed (ROM $01:9030, $01:902E).
@export var gravity: int = 3
@export var max_fall_speed: int = 64
## Kick speed (ROM $01:9F6B).
@export var kick_speed: int = 46
## Upward speed when thrown up (ROM $01:A06C).
@export var throw_up_speed: int = 112

var mode: Mode = Mode.WALK
## Sprite slot; its parity picks the frames the capybara contact is checked.
var slot: int = 0
## Where it touches the capybara, from its feet (subclasses set their own;
## a drawn sprite's box replaces it, SpriteArt).
var contact_box := CONTACT_RECT
## A drawn sprite's properties (SpriteTweaks): name -> value.
var tweaks: Dictionary = {}
var direction: int = -1
var x_speed: float = 0.0
var y_speed: float = 0.0
## Counts down while stunned; it wakes up when it reaches 3 (see _tick_stun).
var stun_timer: int = 0

## Lying upside down (hit from below, ROM $15F6 bit 7). Only shells care.
var upside_down: bool = false

## Smushed flat by a stomp (a drawn sprite's stomp result).
var smushed: bool = false
var _grace: int = 0
## Frames with no contact with other enemies (ROM $1564).
var _no_sprite_contact: int = 0
## Physics frame it was spawned in by another sprite (-1: placed in the level).
## The original gives a new sprite the highest free slot and runs the slots
## from the highest down, so it usually does nothing (and touches nothing)
## until the next frame.
var _spawn_frame: int = -1
var _dead_frames: int = 0
var _puffed: bool = false
## Set by a kick: the next frame only restarts the stun timer (the kicked
## state lasts one frame for this sprite, ROM $01:991B -> $01:AA0B).
var _kick_hold: bool = false


func _ready() -> void:
	add_to_group(&"enemies")
	slot = _next_slot
	_next_slot = (_next_slot + 1) % 12
	collision_layer = 4
	collision_mask = AsciiLevel.SPRITE_MASK
	floor_snap_length = 2.0


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen() or _spawned_this_frame():
		return
	if _grace > 0:
		_grace -= 1
	if _no_sprite_contact > 0:
		_no_sprite_contact -= 1
	_process_mode()
	if mode != Mode.DEAD and not is_queued_for_deletion():
		_check_sprite_contacts()
	queue_redraw()


## One frame of the current mode.
func _process_mode() -> void:
	match mode:
		Mode.CARRIED:
			Carry.held_turn(self)
			_tick_stun()  # The timer keeps running in the hands (ROM $01:A002).
		Mode.DEAD:
			_process_dead()
		Mode.STUNNED:
			if _kick_hold:
				_kick_hold = false
				if stun_timer > 0:
					stun_timer = STUN_TIME
				return
			if _tick_stun():
				_process_walk()
			elif not _ceiling_hit_inside_block():
				_process_stunned()
		Mode.KICKED:
			_process_kicked()
		Mode.WALK:
			_process_walk()


## Normal walking (ROM $01:8AFC): the speed is only set while on the ground,
## so a bug that woke up in the air keeps its momentum until it lands.
func _process_walk() -> void:
	if is_on_floor():
		x_speed = walk_speed * direction
	_move()
	if is_on_wall() and signf(get_wall_normal().x) == -direction:
		direction = -direction


## Stunned (ROM $01:953C): on landing the X speed halves every frame and it
## bounces by its falling speed; a ceiling pushes it down at 16 and the block
## there is hit like from below (ROM $01:959D-95D6); a wall slows it to a
## quarter (_stunned_hits_wall).
func _process_stunned() -> void:
	# The top point is only checked while rising (ROM $01:92CB).
	var rising := y_speed < 0.0
	var moving_x := x_speed != 0.0
	var x_dir := signf(x_speed)
	var start := global_position
	var rise := y_speed
	_move()
	if rising and is_on_ceiling() and _passes_block_corner(start.y + rise / PlayerPhysics.SUBPIXELS_PER_PIXEL):
		# Only its edge touched the block: the original's top point (its
		# center) found nothing, so it rises on past the corner.
		global_position.y = start.y + rise / PlayerPhysics.SUBPIXELS_PER_PIXEL
		y_speed = minf(rise + gravity, max_fall_speed)
	elif is_on_floor():
		var landing_speed := maxi(int(y_speed), 0)
		var table := _landing_bounce()
		x_speed = signf(x_speed) * floorf(absf(x_speed) / 2.0)
		y_speed = table[mini(landing_speed >> 2, table.size() - 1)]
	elif is_on_ceiling():
		y_speed = 16.0
		# A side point in a wall cancels the hit (ROM $01:95A1). The body
		# counts as touching a wall a frame before the point is inside it,
		# which would cancel the hit for one hopping out of a 1-tile gap.
		if rising and not (moving_x and _side_point_in_wall(x_dir)):
			# Well inside the block: the body stops a hair below it.
			_hit_block_at(global_position + Vector2(0, -SIZE.y - 4.0))
	# The side points are only checked while it moves sideways (ROM
	# $01:9288): pushed out of a block standing still, it hits nothing.
	if is_on_wall() and moving_x:
		_stunned_hits_wall()


## True when a rising body that touched a ceiling did so only with its edge:
## the original checks blocks above with one point at the sprite's center,
## 2 px into its 16 px box (ROM $01:92C9, clipping set 0), so a block that is
## not over the center is not touched and the sprite rises past its corner.
## feet_y is where the full rise would have put the feet.
func _passes_block_corner(feet_y: float) -> bool:
	if tweaks.get(&"through_blocks", false):
		return false
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
	if level == null:
		return false
	return not level.is_solid(Vector2(global_position.x, feet_y - TOP_POINT_DEPTH)) \
			and not level.is_solid(Vector2(global_position.x, global_position.y - TOP_POINT_DEPTH))


## The original's side point on `side` (2 px in from its 16 px box's edge,
## 8 px above the feet: ROM SpriteObjClippingX/Y, clipping set 0) is inside
## a block.
func _side_point_in_wall(side: float) -> bool:
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
	return level != null and level.is_solid(global_position + Vector2(side * SIDE_POINT_X, -SIDE_POINT_Y))


## Landing bounce table of a stunned enemy, by falling speed / 4.
func _landing_bounce() -> Array[int]:
	return LANDING_BOUNCE


## The round walker (sprite number $0D or more) turns around, hits the block
## in front like a kicked shell, then keeps a quarter of the speed
## (ROM $01:95E0-95F0, $01:999E).
func _stunned_hits_wall() -> void:
	var side := -signf(get_wall_normal().x)
	_hit_block_at(global_position + Vector2(side * (SIZE.x / 2.0 + 2.0), -SIZE.y / 2.0))
	x_speed = floorf(floorf(-x_speed / 2.0) / 2.0)
	direction = -direction


## Sliding shell (status $0A). The pill bug never stays in it.
func _process_kicked() -> void:
	_process_stunned()


## A stunned or kicked enemy that runs into a surprise or spinner block hits
## it like the capybara's head would (ROM $00:F160 from $01:95D2, $01:99C9).
func _hit_block_at(point: Vector2) -> void:
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
	var player := get_tree().get_first_node_in_group(&"player") as Capybara
	if level == null or player == null:
		return
	level.hit_from_below(level.cell_at(point), player)


## Rising with its body inside a block (thrown up while held against the
## block's side): the original's point rules instead of the body, which would
## push it out (onto the block's top, say). ROM $01:9032 moves it first, then
## while rising $01:92C9 checks only the top point (8, 2 px into its 16 px
## box, clipping set 0 `$01:90BA`/`$01:90F7`), storing the tile ($1868): with
## nothing there it just keeps rising. With a block there `$01:959D` sets the
## Y speed to 16 and, unless a side point blocks it (only checked while it
## moves sideways, `$01:9288`), hits the block at (X + 8, Y & $F0) (`$01:95A6`
## -> `$00:F160`). That row is the sprite's top, not the point's: with its top
## 1-2 px above the block's the block is hit one tile higher, so a copy of
## the hit block appears above it (the "block duplication" glitch; the level
## rule `block_dupe` off hits the touched block instead). So, by height: top
## point above the block, it flies up; in the block's top 2 px, a copy; lower,
## the block is hit. Returns true when it ran this frame's move.
func _ceiling_hit_inside_block() -> bool:
	if y_speed >= 0.0 or tweaks.get(&"through_blocks", false):
		return false
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
	var player := get_tree().get_first_node_in_group(&"player") as Capybara
	if level == null or player == null or not _body_in_block(level):
		return false
	var moved := global_position + Vector2(x_speed, y_speed) / PlayerPhysics.SUBPIXELS_PER_PIXEL
	global_position = moved
	y_speed = minf(y_speed + gravity, max_fall_speed)
	var top := moved.y - 16.0
	var point := Vector2(moved.x, top + 2.0)
	if not level.is_solid(point):
		return true
	y_speed = 16.0
	var cell := level.cell_at(point)
	if not level.is_hittable(cell):
		return true
	if x_speed != 0.0 and level.is_solid(Vector2(moved.x + signf(x_speed) * 6.0, top + 8.0)):
		return true
	var row := floori(top / AsciiLevel.TILE_SIZE)
	if row != cell.y and player.physics.block_dupe:
		level.hit_copy(cell, Vector2i(cell.x, row), player)
	else:
		level.hit_from_below(cell, player)
	return true


## True when the body overlaps a block solid for sprites.
func _body_in_block(level: AsciiLevel) -> bool:
	var body := Rect2(global_position - Vector2(SIZE.x / 2.0, SIZE.y), SIZE).grow(-0.01)
	var first := level.cell_at(body.position)
	var last := level.cell_at(body.end)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var tile := level.solid_tile(Vector2i(x, y), false)
			if AsciiLevel.has_collision(tile) and tile not in AsciiLevel.ONE_WAY_TILES:
				return true
	return false


## Moves one frame, then applies gravity (ROM $01:9032).
func _move() -> void:
	if tweaks.get(&"through_blocks", false):
		# Flies through blocks like the original's bullets (no object contact).
		global_position += Vector2(x_speed, y_speed) / PlayerPhysics.SUBPIXELS_PER_PIXEL
		y_speed = minf(y_speed + gravity, max_fall_speed)
		return
	var move_y := y_speed
	if is_on_floor() and move_y == 0.0:
		move_y = gravity  # Keep floor contact.
	velocity = Vector2(PlayerPhysics.to_pixels_per_second(x_speed), PlayerPhysics.to_pixels_per_second(move_y))
	move_and_slide()
	y_speed = minf(y_speed + gravity, max_fall_speed)
	if mode == Mode.WALK and is_on_floor() and y_speed > 0.0:
		y_speed = 0.0
	if is_on_ceiling() and y_speed < 0.0:
		y_speed = 0.0


## Stun timer (ROM $01:80F3 and $01:965C-96D7): it drops by one every frame
## and goes back up by one on even frames, so it runs at half speed; at 3 the
## bug wakes up and walks again. Returns true on waking up.
func _tick_stun() -> bool:
	if stun_timer > 0:
		stun_timer -= 1
	if stun_timer == 3 or stun_timer == 1:
		stun_timer = 0
		mode = Mode.WALK
		collision_mask = AsciiLevel.SPRITE_MASK
		return true
	if stun_timer != 0 and Engine.get_physics_frames() % 2 == 0:
		stun_timer += 1
	return false


## Turns to face the given x (ROM $01:AD30: facing right when it is at or to
## the right of the bug).
func face_toward(x: float) -> void:
	direction = 1 if x >= global_position.x else -1


## Collision box in global coordinates (origin is at the feet).
func get_rect() -> Rect2:
	return Rect2(global_position - Vector2(SIZE.x / 2.0, SIZE.y), SIZE)


## Contact box against the capybara, in global coordinates.
func get_contact_rect() -> Rect2:
	return Rect2(global_position + contact_box.position, contact_box.size)


## Ignores the capybara for the given number of frames.
func block_player_contact(frames: int) -> void:
	_grace = maxi(_grace, frames)


## Ignores other enemies for the given number of frames (ROM $1564).
func block_sprite_contact(frames: int) -> void:
	_no_sprite_contact = maxi(_no_sprite_contact, frames)


func can_touch_player() -> bool:
	return mode != Mode.DEAD and _grace == 0 and not _spawned_this_frame()


## Marks it as spawned by another sprite during this frame.
func mark_spawned_now() -> void:
	_spawn_frame = Engine.get_physics_frames()


func _spawned_this_frame() -> bool:
	return _spawn_frame == Engine.get_physics_frames()


## Like the original, the player contact of a sprite is only checked every
## other frame, alternating by slot (ROM `$01:A7EB`: (slot xor frame) & 1; the
## every-frame tweaker bit, `$167A` bit 5, is clear for the walkers).
func player_contact_due() -> bool:
	return (slot ^ Engine.get_physics_frames()) & 1 == 0


## Stomped by a normal jump: flips onto its back. Its speed is kept, so it
## skids to a stop (ROM $01:AA14-AA2F).
func stomp() -> void:
	mode = Mode.STUNNED
	stun_timer = STUN_TIME


## Landed on by the capybara, as its stomp result says (a drawn sprite's
## property, ROM $01:A9BE-A9F2): the Model's own stomp, smushed flat
## ($1656 bit 5, status 3), or falling straight down off the screen ($1662
## bit 7, status 2, speeds 0).
func take_stomp() -> void:
	match int(tweaks.get(&"stomp_result", 0)):
		1:
			mode = Mode.DEAD
			smushed = true
			_dead_frames = 0
			x_speed = 0.0
			y_speed = 0.0
			collision_mask = 0
		2:
			knock_out(0)
			y_speed = 0.0
		_:
			stomp()


## Destroyed by a spin jump: vanishes in a puff.
func spin_kill() -> void:
	mode = Mode.DEAD
	_puffed = true
	_dead_frames = 0
	collision_mask = 0


## Hit by a thrown or carried enemy: flips over and falls off the screen at
## 16 sideways and -48 up (ROM $01:A685-A6D6).
func knock_out(x_dir: int) -> void:
	mode = Mode.DEAD
	_dead_frames = 0
	x_speed = KNOCK_OUT_X * x_dir
	y_speed = KNOCK_OUT_Y
	collision_mask = 0


## The block under it was hit from below (ROM $02:9404-94BD): it flips upside
## down, stunned, and hops at 64 and 8 away from the capybara. A walker or
## one with something inside gets a full stun timer; an empty shell stays empty.
## hop is the upward speed: 64 for a block hit, 80 for the kite spin and the
## dive quake (ROM $02:94A2).
func bump_from_below(player_x: float, hop: float = BUMP_HOP_SPEED) -> void:
	if mode == Mode.CARRIED or mode == Mode.DEAD or _grace > 0:
		return
	_grace = 8
	if mode == Mode.WALK or _occupant_timer() != 0:
		stun_timer = STUN_TIME
	mode = Mode.STUNNED
	upside_down = true
	_bump_hop(player_x, hop)


## The hop of a bumped enemy (ROM $02:94A2-94BD).
func _bump_hop(player_x: float, hop: float) -> void:
	var away := -1 if player_x >= global_position.x else 1
	y_speed = -hop
	x_speed = BUMP_SIDE_SPEED * away
	direction = away


## The original's $C2 for a stunned sprite: nonzero while something is inside
## (for the pill bug, while its stun timer runs).
func _occupant_timer() -> int:
	return stun_timer


## Hit by an ember: it turns into a coin that hops away (ROM $02:A124-A140).
func turn_into_coin(direction_hint: int) -> void:
	if mode == Mode.DEAD:
		return
	mode = Mode.DEAD
	var coin: PowerItem = PowerItem.new()
	coin.kind = PowerItem.Kind.COIN
	coin.position = position
	get_parent().add_child(coin)
	coin.reset_physics_interpolation()
	coin.pop_out(direction_hint)
	queue_free()


## Picked up. Its speeds are kept (only a release sets them), so a bug that
## wakes up in the hands moves on with the speed it was caught with
## (ROM $01:AA66 changes only the status).
func pick_up() -> void:
	mode = Mode.CARRIED
	collision_mask = 0


## Releases a carried bug (ROM $01:A015-A0B0). kind is &"kick", &"up" or
## &"drop". It stays stunned and keeps its timer, except that a kick restarts
## the timer. Let go on the ground it also gets a -20 hop.
func release(kind: StringName, facing: int, carrier_speed: float, carrier_on_floor: bool, carrier_x: float) -> void:
	collision_mask = AsciiLevel.SPRITE_MASK
	_grace = RELEASE_GRACE_FRAMES
	mode = Mode.STUNNED
	y_speed = _release_hop(carrier_on_floor)
	match kind:
		&"up":
			x_speed = floorf(carrier_speed / 2.0)
			y_speed = -throw_up_speed
		&"drop":
			# 4 forward plus the carrier's whole speed (ROM $01:A059-A062).
			global_position.x = carrier_x + 13.0 * facing
			x_speed = 4.0 * facing + floorf(carrier_speed)
			y_speed = 0.0
		_:
			x_speed = kick_speed * facing
			if carrier_speed * facing > 0.0:
				x_speed += floorf(carrier_speed / 2.0)
			_start_kick()


## Y speed when let go: only the round walker hops, and only when the carrier
## stands on the ground (ROM $01:A018-A026).
func _release_hop(carrier_on_floor: bool) -> float:
	return -20.0 if carrier_on_floor else 0.0


## A kick puts the sprite in the sliding status; the round walker leaves it
## the next frame with a fresh stun timer (ROM $01:991B -> $01:AA0B).
func _start_kick() -> void:
	_kick_hold = true


## Kicked by touching it while it is stunned (ROM $01:AA8A-AAB1): it hops at
## -16 and flies away from the capybara at the kick speed.
func kick(toward: int) -> void:
	collision_mask = AsciiLevel.SPRITE_MASK
	_grace = RELEASE_GRACE_FRAMES
	mode = Mode.STUNNED
	x_speed = kick_speed * toward
	y_speed = -16.0
	_kick_hold = true


## Kicked by a blue shell-less jabuti (ROM $01:8977-89B2): X speed 48 its
## way, the sliding status (a shell slides on keeping whatever is inside; the
## pill bug, $167A bit 4, lies still again the next frame with a fresh stun
## timer, $01:9913 -> $01:AA0B) and no enemy contact for 8 frames ($1564).
## One that can't be kicked like a shell also hops at -32 (just before $01:89B4).
func kick_by_walker(toward: int) -> void:
	x_speed = BLUE_KICK_SPEED * toward
	if _kick_hops():
		y_speed = -BLUE_KICK_HOP
	_start_kick()
	block_sprite_contact(8)


## The original's $167A bit 4 ("can't be kicked like a shell"): kicked, it
## lies still again at once instead of sliding.
func _kick_hops() -> bool:
	return true


## Like the original, each enemy checks the lower sprite slots on every
## other frame (ROM $01:A40D-A4B9); slot parity decides the frames.
func _check_sprite_contacts() -> void:
	if ignores_sprites() or _no_sprite_contact > 0 or (slot ^ Engine.get_physics_frames()) & 1 == 0:
		return
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var other := node as PillBug
		if other == null or other == self or other.slot >= slot or other.mode == Mode.DEAD or other.ignores_sprites() \
				or other._no_sprite_contact > 0 or other.is_queued_for_deletion():
			continue
		var d := global_position - other.global_position
		if d.x < -SPRITE_CONTACT_X or d.x >= SPRITE_CONTACT_X or d.y < -SPRITE_CONTACT_Y or d.y >= SPRITE_CONTACT_Y:
			continue
		_sprite_contact(other)
		if mode == Mode.DEAD:
			return


## Contact between this enemy (the higher slot) and a lower-slot one, by the
## original's status matrix (ROM $01:A4BA-A56D):
## - anything carried, or two thrown/sliding ones: both die ($01:A685);
## - a thrown or sliding one and a walker or a stunned one on the ground: the
##   one hit dies, flying off in the thrown one's direction ($01:A5C4,
##   $01:A625, $01:A642); a stunned round walker in the air dies with it
##   ($01:A4E9, $01:A561). (A literal reading of $01:A5C4 kills the lower
##   slot instead, but the original never lets a thrown shell lose, so that
##   reading was wrong.)
## - otherwise a shell-less jabuti may jump into an empty shell ($01:A6D9),
##   and the two turn away from each other ($01:A56D), each one only if its
##   `$1686` bit 4 is clear (faces_on_touch).
func _sprite_contact(other: PillBug) -> void:
	if mode == Mode.CARRIED or other.mode == Mode.CARRIED:
		_knock_out_both(other)
		return
	var mine := is_projectile()
	var theirs := other.is_projectile()
	if mine and theirs:
		_knock_out_both(other)
	elif mine or theirs:
		var thrown := self if mine else other
		var hit := other if mine else self
		if hit.catches_shell(thrown):
			return
		if thrown._dies_with_what_it_hits():
			_knock_out_both(other)
		else:
			hit.knock_out(1 if thrown.x_speed >= 0.0 else -1)
	elif turns_on_contact() and other.turns_on_contact():
		_try_enter_shell(other)
		other._try_enter_shell(self)
		if is_entering() or other.is_entering():
			return
		# Each turns away unless its $1686 bit 4 is set ("don't turn when
		# touched", e.g. the monkey): ROM $01:A56D-A5C3.
		var away := -1 if other.global_position.x >= global_position.x else 1
		if faces_on_touch():
			direction = away
		if other.faces_on_touch():
			other.direction = -away


## Both die and bounce apart (ROM $01:A685-A6D6): the lower slot goes against
## its own motion, this one the other way.
func _knock_out_both(other: PillBug) -> void:
	var back := 1 if other.x_speed < 0.0 else -1
	other.knock_out(back)
	knock_out(-back)


## Enemies with their own player contact routine (tweaker $167A bit 7)
## handle the touch in touch_capybara instead of the default rules.
func has_own_player_contact() -> bool:
	return false


func touch_capybara(_capybara: Capybara, _input: PlayerInput) -> void:
	pass


## Walkers that meet turn away from each other; fliers ignore them.
func turns_on_contact() -> bool:
	return true


## Turns to face the capybara when it hurts it, unless tweaker $1686 bit 4
## ("don't change direction if touched") is set (ROM $01:A903).
func _faces_on_touch() -> bool:
	return true


## False for enemies a plain stomp cannot hurt (tweaker $1656 bit 4 clear):
## landing on them hurts, a spin jump bounces off (ROM $01:A8C9-A8E3).
func _can_be_stomped() -> bool:
	return true


## No contact with other sprites at all (tweaker $1686 bit 3, checked for
## both sprites at ROM `$01:A421`).
func _ignores_sprites() -> bool:
	return false


## Let go with no direction held it drops instead of being kicked: the
## original's rule for sprites $15 and up (ROM `$01:A033-A046`).
func drops_without_direction() -> bool:
	return false


## True for enemies embers pass through (tweaker $166E bit 4, checked in the fireball loop FireRtLoopStart, bank $02).
func _ember_proof() -> bool:
	return false


## The Model's answers below, unless a drawn sprite's properties
## (SpriteTweaks, `tweaks`) change them.
func can_be_stomped() -> bool:
	return tweaks.get(&"stompable", _can_be_stomped())


func ember_proof() -> bool:
	return tweaks.get(&"ember_proof", _ember_proof())


func faces_on_touch() -> bool:
	return tweaks.get(&"faces_on_touch", _faces_on_touch())


func ignores_sprites() -> bool:
	return tweaks.get(&"ignores_sprites", _ignores_sprites())


## Run picks it up while it is stunned.
func is_carryable() -> bool:
	return tweaks.get(&"carryable", true)


## Whether the capybara touching it gets the Model's usual contact (stomp,
## hurt, grab...). A drawn sprite can turn it off and use its rules instead.
func has_player_contact() -> bool:
	return tweaks.get(&"player_contact", true)


## Kite spins, quakes and bumped blocks hit it (callers check this before
## bump_from_below; the key and the springboard ignore them anyway).
func is_bumpable() -> bool:
	return not tweaks.get(&"bump_proof", false)


## Thrown or sliding: a kicked shell, or a stunned enemy in the air.
func is_projectile() -> bool:
	return mode == Mode.KICKED or _kick_hold or (mode == Mode.STUNNED and not is_on_floor())


## The round walker, stunned in the air, dies with whatever it hits.
func _dies_with_what_it_hits() -> bool:
	return mode == Mode.STUNNED and not is_on_floor()


## The blue shell-less jabuti catches a sliding shell instead of dying
## (ROM $01:A77C). Returns true when it did.
func catches_shell(_thrown: PillBug) -> bool:
	return false


## Shell-less jabutis override this to jump into an empty shell.
func _try_enter_shell(_shell: PillBug) -> void:
	pass


## An empty shell resting on the ground that a shell-less jabuti can enter.
func is_enterable_shell() -> bool:
	return false


## True while a shell-less jabuti jumps into a shell or a shell takes one in
## (ROM $1558 of either sprite).
func is_entering() -> bool:
	return false


## Touching it kicks it away instead of the usual stomp or hurt (the
## shell-less jabuti while it slides or sits dazed).
func kicks_away_on_touch() -> bool:
	return false


## What the anteater's tongue does with it (`$1686`): &"eat" (default),
## &"mouth" (kept in the mouth, bit 1) or &"bonk" (inedible, bit 0).
func tongue_kind() -> StringName:
	return &"eat"


func _process_dead() -> void:
	_dead_frames += 1
	if _puffed:
		visible = (_dead_frames / 2) % 2 == 0
		if _dead_frames > 20:
			queue_free()
		return
	if smushed:
		if _dead_frames >= SMUSH_FRAMES:
			queue_free()
		return
	global_position += Vector2(x_speed, y_speed) / PlayerPhysics.SUBPIXELS_PER_PIXEL
	y_speed = minf(y_speed + DEAD_GRAVITY, DEAD_MAX_FALL)
	if _dead_frames > 180:
		queue_free()
	queue_redraw()


## Placeholder art: an original segmented bug, drawn with primitives.
func _draw() -> void:
	var shell := Color("#5b6b7a")
	var band := Color("#3f4b57")
	var legs := Color("#2a2f36")
	if _puffed:
		draw_circle(Vector2(0, -SIZE.y / 2.0), 3.0 + _dead_frames * 0.4, Color(1, 1, 1, 0.7))
		return
	if mode != Mode.WALK:
		# Curled into a ball; blink shortly before uncurling.
		if mode == Mode.STUNNED and stun_timer < 30 and (stun_timer / 2) % 2 == 0:
			shell = shell.lightened(0.3)
		draw_circle(Vector2(0, -6), 6.0, shell)
		draw_arc(Vector2(0, -6), 4.0, 0.0, TAU, 12, band, 1.0)
		return
	var base_y := -SIZE.y / 2.0
	# Body made of three bands, head on the walking side.
	draw_rect(Rect2(Vector2(-6, base_y - 4), Vector2(12, 8)), shell)
	draw_rect(Rect2(Vector2(-2, base_y - 4), Vector2(1, 8)), band)
	draw_rect(Rect2(Vector2(2, base_y - 4), Vector2(1, 8)), band)
	draw_rect(Rect2(Vector2(direction * 6.0 - 1.5, base_y - 1), Vector2(3, 4)), band)
	draw_rect(Rect2(Vector2(direction * 7.0 - 0.5, base_y - 1), Vector2(1, 1)), Color.WHITE)
	# Little legs.
	var step := 1.0 if (Engine.get_physics_frames() / 6) % 2 == 0 else 0.0
	for x in [-4.0, 0.0, 4.0]:
		draw_rect(Rect2(Vector2(x + step - 0.5, -2), Vector2(1, 2)), legs)
