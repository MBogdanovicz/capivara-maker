class_name Ember
extends CharacterBody2D
## The bouncing ember the pepper capybara spits.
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
## Erased below the screen once its top is this far past the bottom edge
## (ROM: Y on screen >= 0xF0 on a 224-line screen).
const BELOW_SCREEN_MARGIN := 16.0

var direction: int = 1
var y_speed: float = START_Y_SPEED
## Slot 0 or 1; staggers the every-4th-frame contact checks like the original.
var slot: int = 0
var shooter: Node2D = null

var _ground_frames: int = 0
var _frame: int = 0
## Physics frame of the last `advance()`, so the spawn-frame move is not repeated.
var _last_advanced_frame: int = -1


func _ready() -> void:
	add_to_group(&"embers")
	collision_layer = 0
	collision_mask = AsciiLevel.SPRITE_MASK
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = SIZE
	shape.shape = rect
	add_child(shape)


## Contact box against enemies in global coordinates (the origin is the
## ember's center).
func get_contact_rect() -> Rect2:
	return Rect2(global_position + CONTACT_RECT.position, CONTACT_RECT.size)


func _physics_process(_delta: float) -> void:
	advance()


## Runs one frame of motion; called by the shooter in the spawn frame too.
func advance() -> void:
	if WorldClock.is_frozen() or _last_advanced_frame == Engine.get_physics_frames():
		return
	_last_advanced_frame = Engine.get_physics_frames()
	_frame += 1
	if y_speed < MAX_FALL_SPEED:
		y_speed = minf(y_speed + GRAVITY, MAX_FALL_SPEED)
	velocity = Vector2(PlayerPhysics.to_pixels_per_second(SPEED_X * direction), PlayerPhysics.to_pixels_per_second(y_speed))
	move_and_slide()
	if is_on_wall():
		put_out()
		return
	if is_on_floor():
		_ground_frames += 1
		if _ground_frames >= 2:
			put_out()  # Stuck on the ground.
			return
		y_speed = -BOUNCE_SPEED
	else:
		_ground_frames = 0
	if is_on_ceiling() and y_speed < 0.0:
		y_speed = 0.0
	if (Engine.get_physics_frames() + slot) % 4 == 0:
		_hit_enemies()
	if _is_off_screen():
		queue_free()
		return
	queue_redraw()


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
	var rect := get_contact_rect()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var bug := node as PillBug
		if bug == null or bug.mode in [PillBug.Mode.DEAD, PillBug.Mode.CARRIED] or bug.ember_proof():
			continue
		if rect.intersects(bug.get_contact_rect(), true):
			bug.turn_into_coin(direction)
			put_out()
			return


## Placeholder art: a small glowing ember.
func _draw() -> void:
	var flicker := 0.5 if (_frame / 2) % 2 == 0 else 0.0
	draw_circle(Vector2.ZERO, 4.0, Color("#ff7a1a"))
	draw_circle(Vector2.ZERO, 2.0 + flicker, Color("#ffe07a"))
