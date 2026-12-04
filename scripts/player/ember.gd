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
##   - checks enemy contact every 4th frame and turns the enemy into a coin.

const SIZE := Vector2(8, 8)
const SPEED_X := 48
const START_Y_SPEED := 48
const GRAVITY := 4
const MAX_FALL_SPEED := 48
const BOUNCE_SPEED := 48
const MAX_ACTIVE := 2
## Put out once this far (px) from the capybara horizontally, like leaving the screen.
const MAX_DISTANCE := 256.0

var direction: int = 1
var y_speed: float = START_Y_SPEED
## Slot 0 or 1; staggers the every-4th-frame contact checks like the original.
var slot: int = 0
var shooter: Node2D = null

var _ground_frames: int = 0
var _frame: int = 0


func _ready() -> void:
	add_to_group(&"embers")
	collision_layer = 0
	collision_mask = 1
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = SIZE
	shape.shape = rect
	add_child(shape)


## Contact box in global coordinates (the origin is the ember's center).
func get_contact_rect() -> Rect2:
	return Rect2(global_position - SIZE / 2.0, SIZE)


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen():
		return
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
	if shooter != null and is_instance_valid(shooter) \
			and absf(global_position.x - shooter.global_position.x) > MAX_DISTANCE:
		queue_free()
	queue_redraw()


func put_out() -> void:
	queue_free()


func _hit_enemies() -> void:
	var rect := get_contact_rect()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var bug := node as PillBug
		if bug == null or bug.mode in [PillBug.Mode.DEAD, PillBug.Mode.CARRIED]:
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
