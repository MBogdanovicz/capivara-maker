class_name Ember
extends CharacterBody2D
## The bouncing ember the pepper capybara spits, and any shot a drawn form
## has (`shot`: FormArt.SHOT values that differ from the ember's, `textures`:
## the drawn sprite's art and `box` its contact box).
##
## Values from the reference game's fireball (ROM `$00:FEB5-FF06`,
## `$02:9FAF-A042`, contact at `$02:A0AC-A143`):
##   - moves 3 px (48 subpx) per frame horizontally;
##   - starts moving down at 48, gains 4 per frame up to 48;
##   - bounces off flat ground at -48; touching a wall puts it out;
##   - at most 2 on screen;
##   - checks enemy contact every 4th frame and turns the enemy into a coin;
##   - spawns at the capybara's front half (X +0/+8 from the left edge of the
##     16 px sprite, Y +8 from its top, table `$00:FE96`/`$00:FEA2`) and,
##     since extended sprites run after the player (`$00:A2DF` player,
##     `$02:8AB1` extended sprites), moves 3 px in the frame it is spawned.
##     Its speed is fixed: at P-speed the capybara moves about as fast.

## What a shot does to an enemy it hits (FormArt.SHOT effect).
enum Effect { COIN, KNOCK, STUN, NONE }
## Aiming with the directional pad (FormArt.SHOT aim): never; straight up
## with up; also up-forward diagonally with up and a side; all 8 ways (down
## and the down diagonals too, in the air: on the ground down ducks).
enum Aim { NONE, UP, UP_DIAGONAL, EIGHT }

const SIZE := Vector2(8, 8)
## Box used against enemies, bigger than the 8x8 sprite: from 2 px left and
## 4 px above the sprite's top-left corner, 12 x 19 (ROM `$02:A547`).
const CONTACT_RECT := Rect2(-6, -8, 12, 19)
const SPEED_X := 48
const START_Y_SPEED := 48
const GRAVITY := 4
const MAX_FALL_SPEED := 48
const BOUNCE_SPEED := 48
const MAX_ACTIVE := 2
## The ember as a shot (FormArt.SHOT): what a drawn form's shot starts from.
const DEFAULT_SHOT := {
	&"speed_x": SPEED_X, &"speed_y": START_Y_SPEED, &"gravity": GRAVITY, &"max_fall": MAX_FALL_SPEED,
	&"bounce": BOUNCE_SPEED, &"max": MAX_ACTIVE, &"life": 0, &"through_walls": false, &"pierce": false,
	&"aim": 0, &"spin_shots": true, &"effect": 0,
}
## Erased below the screen once its top is this far past the bottom edge
## (ROM: Y on screen >= 0xF0 on a 224-line screen).
const BELOW_SCREEN_MARGIN := 16.0

var direction: int = 1
var y_speed: float = START_Y_SPEED
## Slot 0 or 1; staggers the every-4th-frame contact checks like the original.
var slot: int = 0
var shooter: Node2D = null
## A drawn form's shot values (empty: the ember).
var shot := {}
## Horizontal speed (subpixels per frame, signed); the ember's is SPEED_X
## toward `direction`.
var x_speed: float = SPEED_X
## The drawn art's frames (empty: the ember's look) and their speed.
var textures: Array = []
var texture_speed := 8
## Contact box around the origin when the art is drawn (else CONTACT_RECT).
var box := Rect2()
## Enemies already hit (a piercing shot hits each once).
var _hit := {}

var _ground_frames: int = 0
var _frame: int = 0
## Physics frame of the last `advance()`, so the spawn-frame move is not repeated.
var _last_advanced_frame: int = -1


func _ready() -> void:
	add_to_group(&"embers")
	collision_layer = 0
	collision_mask = 0 if value(&"through_walls") else AsciiLevel.SPRITE_MASK
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = SIZE
	shape.shape = rect
	add_child(shape)


## Contact box against enemies in global coordinates (the origin is the
## ember's center).
func get_contact_rect() -> Rect2:
	var rect := box if box.has_area() else CONTACT_RECT
	return Rect2(global_position + rect.position, rect.size)


## Shot value `name` (FormArt.SHOT): the form's own, else the ember's.
func value(name: StringName) -> Variant:
	return shot.get(name, DEFAULT_SHOT[name])


## Sets the starting speeds from the shot toward `dir`. Aimed with the
## directional pad (`side` -1/0/1, `up`, `down`) as far as the shot allows
## (Aim), it flies that way at its fastest speed.
func aim(dir: int, up := false, down := false, side := 0) -> void:
	direction = dir
	x_speed = value(&"speed_x") * dir
	y_speed = value(&"speed_y")
	var mode: Aim = value(&"aim")
	var vertical := -1 if up and mode >= Aim.UP else (1 if down and mode == Aim.EIGHT else 0)
	if vertical == 0:
		return
	var speed := maxi(absi(value(&"speed_x")), absi(value(&"speed_y")))
	if side != 0 and mode >= Aim.UP_DIAGONAL:
		var part := roundf(speed * sqrt(0.5))  # Same speed along the diagonal.
		x_speed = part * side
		y_speed = part * vertical
		direction = side
	else:
		x_speed = 0.0
		y_speed = speed * vertical


func _physics_process(_delta: float) -> void:
	advance()


## Runs one frame of motion; called by the shooter in the spawn frame too.
## The ember: gravity 4 up to 48, bounces at -48 on flat ground, a wall puts
## it out. A drawn form's shot uses its own values: no bounce = the ground
## puts it out, through walls = blocks never stop it, a life in frames.
func advance() -> void:
	if WorldClock.is_frozen() or _last_advanced_frame == Engine.get_physics_frames():
		return
	_last_advanced_frame = Engine.get_physics_frames()
	_frame += 1
	var life: int = value(&"life")
	if life > 0 and _frame > life:
		put_out()
		return
	var max_fall: int = value(&"max_fall")
	if y_speed < max_fall:
		y_speed = minf(y_speed + value(&"gravity"), max_fall)
	velocity = Vector2(PlayerPhysics.to_pixels_per_second(x_speed), PlayerPhysics.to_pixels_per_second(y_speed))
	move_and_slide()
	if collision_mask != 0 and _blocked():
		return
	if (Engine.get_physics_frames() + slot) % 4 == 0:
		_hit_enemies()
	if _is_off_screen():
		queue_free()
		return
	queue_redraw()


## Walls and ground: true when it went out.
func _blocked() -> bool:
	if is_on_wall():
		put_out()
		return true
	var bounce: int = value(&"bounce")
	if is_on_floor():
		_ground_frames += 1
		if _ground_frames >= 2 or bounce == 0:
			put_out()  # Stuck on the ground, or a shot that does not bounce.
			return true
		y_speed = -bounce
	else:
		_ground_frames = 0
	if is_on_ceiling() and y_speed < 0.0:
		y_speed = 0.0
	return false


## The original erases a fireball as soon as its tile leaves the screen
## (ROM $02:A1A7): left edge left of the screen or past its right edge, top
## above the screen or 16 px below the bottom.
func _is_off_screen() -> bool:
	var viewport := get_viewport()
	if viewport.get_camera_2d() == null:
		return false  # Headless tests without a camera.
	var top_left := global_position - SIZE / 2.0
	var on_screen := viewport.get_canvas_transform() * top_left
	var screen := viewport.get_visible_rect().size
	return on_screen.x < 0.0 or on_screen.x >= screen.x \
			or on_screen.y < 0.0 or on_screen.y >= screen.y + BELOW_SCREEN_MARGIN


func put_out() -> void:
	queue_free()


func _hit_enemies() -> void:
	var effect: Effect = value(&"effect")
	if effect == Effect.NONE:
		return
	var rect := get_contact_rect()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var bug := node as PillBug
		if bug == null or bug.mode in [PillBug.Mode.DEAD, PillBug.Mode.CARRIED] or bug.ember_proof() or _hit.has(bug.get_instance_id()):
			continue
		if rect.intersects(bug.get_contact_rect(), true):
			_hit[bug.get_instance_id()] = true
			var side := signi(int(x_speed)) if x_speed != 0.0 else direction
			match effect:
				Effect.COIN:
					bug.turn_into_coin(side)
				Effect.KNOCK:
					bug.knock_out(side)
				Effect.STUN:
					bug.bump_from_below(global_position.x)
			if not value(&"pierce"):
				put_out()
				return


## Placeholder art: a small glowing ember.
func _draw() -> void:
	if not textures.is_empty():
		var texture: Texture2D = textures[(_frame / maxi(1, texture_speed)) % textures.size()]
		var flip := x_speed < 0.0 or (x_speed == 0.0 and direction < 0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0 if flip else 1.0, 1.0))
		draw_texture(texture, -texture.get_size() / 2.0)
		return
	var flicker := 0.5 if (_frame / 2) % 2 == 0 else 0.0
	draw_circle(Vector2.ZERO, 4.0, Color("#ff7a1a"))
	draw_circle(Vector2.ZERO, 2.0 + flicker, Color("#ffe07a"))
