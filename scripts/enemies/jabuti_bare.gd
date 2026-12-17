class_name BareJabuti
extends PillBug
## A jabuti out of its shell.
##
## Pushed out by a stomp it slides away from the capybara, slowing by 2 every
## frame on the ground, then sits dazed for about 2 seconds, turns to the
## capybara with a little hop and walks. While it slides or sits dazed,
## touching it kicks it away (it falls off the screen). Walking, a stomp
## squashes it and a spin jump destroys it. When it walks toward an empty shell
## lying on the ground it jumps into it, and the shell walks again; a shell
## lying upside down is first flipped over.
##
## Behavior follows the reference game's green shell-less walker (sprite $00),
## checked in its ROM code ($01:8904-8AD9); art is original. Tweakers:
## $1656=70 (can enter shells, squashed by a stomp), $1662=00, $167A=00.

## Slide friction per frame on the ground (ROM $01:89C5-89E1; 1 on slippery
## ground, which does not exist yet).
const SLIDE_FRICTION := 2.0
## Dazed timer set when the slide stops; at $80 it hops and walks
## (ROM $01:8A02, $01:8957-8968).
const DAZE_TIME := 255
const DAZE_END := 128
## Hop when it gets up, and when it jumps into a shell (ROM $01:8964, $01:A75D).
const HOP_SPEED := 32.0
## Kicked away by a touch while sliding or dazed (ROM $01:B12A-B14D).
const KICK_AWAY_X := 16.0
const KICK_AWAY_Y := -32.0
## Frames a jabuti that just slid out of its shell cannot be touched. The ROM
## sets $154C to 16 here ($01:9732) but its sliding touch check skips it, so a
## capybara that stomped deep while running the same way could kick it at
## once. That never happens in the original's gameplay (Marcelo, 30 years of
## play), so the timer is honored.
const FRESH_NO_TOUCH := 16
## Jumping into a shell: timer, and the minimum distance to start the jump
## (ROM $01:A6F6-A70E, $01:A766).
const ENTER_JUMP_TIME := 24
const ENTER_MIN_DISTANCE := 8.0
## Pause while it flips a shell lying upside down (ROM $01:A741-A759).
const FLIP_PAUSE := 32
## Frames a squashed jabuti stays visible (ROM $01:A9D8).
const SQUASH_FRAMES := 32

## Walking speed of the blue kind, and how long it ignores ledges after
## turning (ROM Spr0to13Prop $01:88F0: sprite $02 = fast + stays on ledges;
## Spr0to13SpeedX $01:88EC = 12; FlipSpriteDir turning timer $15AC = 8).
const BLUE_WALK_SPEED := 12
## Blue kind: waits this long in front of a shell before the kick (ROM $01:A70F).
const BLUE_KICK_WAIT := 0x20
## Blue kind: the shell must be less than 18 px away to be kicked (ROM $01:8977).
const BLUE_KICK_REACH := 18.0
## Blue kind: a caught shell sits 16 px in front (ROM $01:A778).
const CATCH_OFFSET := 16.0
const LEDGE_TURN_FRAMES := 8

## Blue kind (the reference game's sprite $02): walks faster, turns back at
## ledges and is stomped or hurts like any walker. It is what a stomped
## kite-carrying lapwing becomes (ROM $01:A971-A9BD). Instead of jumping
## into shells it kicks whatever lies still in front and stops sliding shells
## ($01:8952-89B4, $01:8A15).
var blue: bool = false
## Sliding out of its shell (ROM $1528).
var sliding: bool = false
## Dazed timer (ROM $163E): nonzero while it sits after the slide.
var daze_timer: int = 0

## Turned at a ledge during this time in the air (ROM $151C), and the
## turning timer (ROM $15AC).
var _ledge_turned: bool = false
var _turn_timer: int = 0
## Jump into a shell (ROM $1558): at 1 it checks whether it landed in it.
var _enter_jump: int = 0
## Standing still while flipping a shell (ROM $C2).
var _pause: int = 0
var _target_shell: Jabuti = null
var _squashed: bool = false
## Frames left of FRESH_NO_TOUCH.
var _fresh: int = 0
## Blue kind: frames until it kicks what lies in front (ROM $163E), that
## sprite ($160E), and the sliding shell it caught and whether it holds it
## ($1534).
var _kick_timer: int = 0
var _kick_target: PillBug = null
var _shell: Jabuti = null
var _holding: bool = false


## Turns it into the blue kind, already moving (keeps its speed and direction,
## starts in the air without turning: $151C = 1 at $01:A9BB).
func make_blue(dir: int, speed: float) -> void:
	blue = true
	walk_speed = BLUE_WALK_SPEED
	direction = dir
	x_speed = speed
	y_speed = 0.0
	_ledge_turned = true


func start_slide(speed: float) -> void:
	sliding = true
	x_speed = speed
	_fresh = FRESH_NO_TOUCH



func _process_mode() -> void:
	if _fresh > 0:
		_fresh -= 1
	if mode != Mode.WALK:
		super._process_mode()
		return
	# Timers that the original counts down before the sprite runs ($01:80F3).
	if daze_timer > 0:
		daze_timer -= 1
	if _enter_jump > 0:
		_enter_jump -= 1
	if _blue_busy():
		return
	if daze_timer > 0:
		if daze_timer == DAZE_END:
			daze_timer = 0
			face_toward(_player_x())
			y_speed = -HOP_SPEED
		_process_dazed()
		return
	if sliding:
		_process_slide()
		return
	if _pause > 0:
		_pause -= 1
		return
	if _enter_jump == 1:
		_land_in_shell()
		return
	if _turn_timer > 0:
		_turn_timer -= 1
	_process_walk()
	if blue:
		_stay_on_ledge()


## Blue kind: runs a frame of waiting to kick or of holding a caught shell.
## Returns true when that was the whole frame.
func _blue_busy() -> bool:
	if _kick_timer > 0:
		_kick_timer -= 1
		_process_kick_wait()
		return true
	return _holding and _process_holding()


## Blue kind waiting to kick (ROM $01:8952-89B2, $01:8908): it stands still;
## at the end the sprite is kicked if it still lies still ($14C8 = 09) within
## reach.
func _process_kick_wait() -> void:
	var target := _kick_target
	if _kick_timer == 1 and target != null and is_instance_valid(target) and not target.is_queued_for_deletion() \
			and target.mode == Mode.STUNNED and absf(global_position.x - target.global_position.x) < BLUE_KICK_REACH:
		target.kick_by_walker(direction)
	if _kick_timer <= 1:
		_kick_target = null
	_process_dazed()


## Blue kind holding a caught sliding shell (ROM $01:8A15-8A87): on the ground
## both slow down by 2 a frame and stop below 2, the shell lying still (its
## jabuti, if any, stays in for a full timer); a wall stops both. Returns true
## when the frame is done (false: it walks this frame as usual).
func _process_holding() -> bool:
	if not _shell_is_valid() or _shell.mode != Mode.KICKED:
		_holding = false
		_shell = null
		_move()
		return true
	_shell.caught = true
	if is_on_wall():
		x_speed = 0.0
		_shell.x_speed = 0.0
	if is_on_floor():
		var speed := _shell.x_speed
		if speed >= 0.0 and speed < SLIDE_FRICTION:
			x_speed = 0.0
			_shell.x_speed = 0.0
			# Lies still, like $01:AA0B. Its ground push-down speed is dropped
			# too: otherwise the landing bounce makes it hop, and a shell in
			# the air knocks out the jabuti that just stopped it, which never
			# happens in the original (checked by Marcelo).
			_shell.y_speed = 0.0
			_shell.stomp()
			if _shell.stun_timer > 0:
				_shell.stun_timer = STUN_TIME
			_holding = false
			_shell = null
			return false
		speed -= SLIDE_FRICTION * signf(speed)
		x_speed = speed
		_shell.x_speed = speed
	_move()
	return true


## Blue kind: a sliding shell coming at it from the front is caught and put
## 16 px ahead (ROM $01:A77C-A7C1); nobody dies.
func catches_shell(thrown: PillBug) -> bool:
	var shell := thrown as Jabuti
	if not blue or mode != Mode.WALK or shell == null or shell.mode != Mode.KICKED:
		return false
	# The shell's direction ($157C), not its speed sign: a held shell slowed
	# to 0 still faces the way it slid.
	if shell.direction == direction:
		return false
	if not _holding:
		_kick_timer = 0
		shell.global_position.x = global_position.x + CATCH_OFFSET * direction
		_shell = shell
		_holding = true
	return true


func _shell_is_valid() -> bool:
	return _shell != null and is_instance_valid(_shell) and not _shell.is_queued_for_deletion()


## The blue kind turns back once when it walks off a ledge: direction and speed
## flip in the air (ROM $01:8B95-8BAE, FlipSpriteDir $01:9098). The original
## stands on a point under its center, so it counts as off the ledge as soon
## as the center is past the edge, while this body's box still rests on it.
func _stay_on_ledge() -> void:
	if is_on_floor() and _center_supported():
		_ledge_turned = false
		return
	if _ledge_turned or _turn_timer > 0:
		return
	_ledge_turned = true
	_turn_timer = LEDGE_TURN_FRAMES
	direction = -direction
	x_speed = -x_speed


## Sliding (ROM $01:89B4-89E9): a wall stops it; on the ground it slows by 2
## each frame and, below 2, sits down dazed.
func _process_slide() -> void:
	if is_on_wall():
		x_speed = 0.0
	if is_on_floor():
		if absf(x_speed) < SLIDE_FRICTION:
			sliding = false
			daze_timer = DAZE_TIME
			_process_dazed()
			return
		x_speed -= SLIDE_FRICTION * signf(x_speed)
	_move()


## Sitting dazed (ROM $01:8908-892E): it does not move sideways.
func _process_dazed() -> void:
	x_speed = 0.0
	_move()


## The jump into a shell ends: if it overlaps the shell, which is not moving
## up, it disappears into it (ROM $01:8A9B-8AD9).
func _land_in_shell() -> void:
	var shell := _target_shell
	_target_shell = null
	if shell == null or not is_instance_valid(shell) or shell.mode == Mode.DEAD or shell.y_speed < 0.0:
		return
	if not get_contact_rect().intersects(shell.get_contact_rect(), true):
		return
	shell.take_in()
	mode = Mode.DEAD
	visible = false
	queue_free()


## Starts the jump into an empty shell it walks toward (ROM $01:A6D9-A777):
## both on the ground, at least 8 px apart and facing it.
func _try_enter_shell(other: PillBug) -> void:
	if blue:
		_try_kick(other)
		return
	var shell := other as Jabuti
	if shell == null or mode != Mode.WALK or not shell.is_enterable_shell():
		return
	if not is_on_floor() or is_entering() or shell.is_entering():
		return
	var dx := global_position.x - shell.global_position.x
	if dx > -ENTER_MIN_DISTANCE and dx < ENTER_MIN_DISTANCE:
		return
	if direction != (-1 if dx >= 0.0 else 1):
		return
	if shell.upside_down:
		shell.upside_down = false
		shell.y_speed = -HOP_SPEED
		shell.block_sprite_contact(FLIP_PAUSE)
		_pause = FLIP_PAUSE
		_enter_jump = FLIP_PAUSE
		return
	y_speed = -HOP_SPEED
	_enter_jump = ENTER_JUMP_TIME
	_target_shell = shell


## Blue kind (ROM $01:A6D9-A71D): both on the ground, at least 8 px apart
## and facing a sprite lying still, it stops and kicks it 32 frames later.
## Unlike the green one, which only jumps into shells (sprite numbers below
## $0F), the blue one takes any sprite lying still ($14C8 = 09) that touches
## sprites: a shell, a stunned pill bug, anything made from them.
func _try_kick(target: PillBug) -> void:
	if target == null or mode != Mode.WALK or target.mode != Mode.STUNNED or _holding:
		return
	if not is_on_floor() or not target.is_on_floor() or is_entering() or target.is_entering():
		return
	var dx := global_position.x - target.global_position.x
	if (dx > -ENTER_MIN_DISTANCE and dx < ENTER_MIN_DISTANCE) or direction != (-1 if dx >= 0.0 else 1):
		return
	_kick_timer = BLUE_KICK_WAIT
	_enter_jump = BLUE_KICK_WAIT
	_kick_target = target
	block_sprite_contact(0x23)


func is_entering() -> bool:
	return _enter_jump > 0


func kicks_away_on_touch() -> bool:
	# The blue one is touched like any walker (ROM $01:8931).
	return not blue and mode == Mode.WALK and (sliding or daze_timer > 0)


## The touch check ignores the usual cooldown while it slides or sits dazed
## (ROM $01:A832 returns before $01:A881).
func can_touch_player() -> bool:
	if _fresh > 0:
		return false
	return mode != Mode.DEAD and (_grace == 0 or kicks_away_on_touch()) and not _spawned_this_frame()


## Touched while sliding or dazed: kicked away from the capybara and falls off
## the screen (ROM $01:B12A-B14D).
func kick_away(player_x: float) -> void:
	mode = Mode.DEAD
	_dead_frames = 0
	x_speed = KICK_AWAY_X * (-1 if player_x >= global_position.x else 1)
	y_speed = KICK_AWAY_Y
	collision_mask = 0


## Stomped while walking: squashed flat, gone after 32 frames (ROM $01:A9D3-A9E1).
func stomp() -> void:
	mode = Mode.DEAD
	_squashed = true
	_dead_frames = 0
	x_speed = 0.0
	y_speed = 0.0


## Hit from below it is knocked out, like by a shell (ROM $02:9472-947E: no
## stunned state for this sprite).
## hop is the upward speed: 64 for a block hit, 80 for the kite spin and the
## dive quake (ROM $02:94A2).
func bump_from_below(player_x: float, hop: float = BUMP_HOP_SPEED) -> void:
	if mode == Mode.DEAD or _grace > 0:
		return
	_grace = 8
	mode = Mode.DEAD
	_dead_frames = 0
	collision_mask = 0
	_bump_hop(player_x, hop)


func _process_dead() -> void:
	if _squashed:
		_dead_frames += 1
		if _dead_frames >= SQUASH_FRAMES:
			queue_free()
		return
	super._process_dead()


func _center_supported() -> bool:
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
	if level == null:
		return true
	return level.is_block(global_position + Vector2(0, 1))


func _player_x() -> float:
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	return player.global_position.x if player != null else global_position.x


## Placeholder art: the jabuti without its shell, an orange-red, scaly little
## body with a cream belly.
func _draw() -> void:
	if _puffed:
		draw_circle(Vector2(0, -SIZE.y / 2.0), 3.0 + _dead_frames * 0.4, Color(1, 1, 1, 0.7))
		return
	var skin := Color("#3a6fd1") if blue else Color("#c9462a")
	var spots := Color("#3d3833")
	var belly := Color("#f1dfb8")
	var f := float(direction)
	if _squashed:
		draw_rect(Rect2(Vector2(-7, -3), Vector2(14, 3)), skin)
		draw_rect(Rect2(Vector2(-5, -2), Vector2(10, 1)), belly)
		return
	if mode == Mode.DEAD:
		draw_rect(Rect2(Vector2(-5, -9), Vector2(10, 7)), skin)
		draw_rect(Rect2(Vector2(-4, -8), Vector2(8, 3)), belly)
		return
	if sliding:
		# Lying on its belly.
		draw_rect(Rect2(Vector2(-6, -5), Vector2(12, 5)), skin)
		draw_rect(Rect2(Vector2(f * 6.0 - 1.0, -7), Vector2(4, 4)), skin)
		draw_rect(Rect2(Vector2(-4, -4), Vector2(2, 1)), spots)
		draw_rect(Rect2(Vector2(1, -4), Vector2(2, 1)), spots)
		return
	var step := 1.0 if (Engine.get_physics_frames() / 6) % 2 == 0 else 0.0
	if daze_timer > 0 or _pause > 0:
		step = 0.0
	# Body, belly, head, legs.
	draw_rect(Rect2(Vector2(-4, -10), Vector2(8, 8)), skin)
	draw_rect(Rect2(Vector2(-3, -8), Vector2(6, 5)), belly)
	var head_x := f * 3.0 - 2.0
	draw_rect(Rect2(Vector2(head_x, -14), Vector2(5, 5)), skin)
	draw_rect(Rect2(Vector2(head_x + (3.0 if f > 0.0 else 1.0), -13), Vector2(1, 1)), Color.WHITE)
	draw_rect(Rect2(Vector2(head_x + (1.0 if f > 0.0 else 3.0), -11), Vector2(1, 1)), spots)
	draw_rect(Rect2(Vector2(-4 + step, -2), Vector2(3, 2)), skin)
	draw_rect(Rect2(Vector2(1 - step, -2), Vector2(3, 2)), skin)
	if daze_timer > 0:
		# Dizzy dots circling the head.
		var a := Engine.get_physics_frames() * 0.3
		draw_rect(Rect2(Vector2(cos(a) * 5.0, -17 + sin(a)), Vector2(1, 1)), Color("#ffe066"))
