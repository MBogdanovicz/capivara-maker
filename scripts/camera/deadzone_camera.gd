class_name DeadzoneCamera
extends Camera2D
## Platformer camera with a dead zone, look-ahead and asymmetric scroll rates.
##
## - Horizontal: the camera only scrolls when the target leaves the dead zone.
##   The dead zone sits behind the screen center in the facing direction, so
##   more of the level ahead is visible. After turning around the dead zone
##   slides to the other side slowly (asymmetric behavior).
## - Vertical: the camera scrolls up only when the target stands on higher
##   ground (or goes far above the zone), and scrolls down quickly as soon as
##   the target falls below the zone. Jumping alone does not move it.
## All distances are in pixels, all rates in pixels per physics frame.

@export var target_path: NodePath
@export var deadzone_half_width: float = 12.0
@export var look_ahead: float = 24.0
@export var look_ahead_shift_per_frame: float = 1.0
@export var max_scroll_x_per_frame: float = 8.0
## Target is kept between (center.y + deadzone_top) and (center.y + deadzone_bottom).
@export var deadzone_top: float = -56.0
@export var deadzone_bottom: float = 24.0
@export var scroll_up_per_frame: float = 2.0
@export var scroll_down_per_frame: float = 6.0
## Where the camera tries to keep a grounded target, relative to the center.
@export var ground_rest_offset: float = 16.0

var bounds := Rect2()
var _target: Node2D
## Frames left of a ground shake (the kite dive quake).
var _shake_frames: int = 0
var _zone_offset_x: float = 0.0


func _ready() -> void:
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	position_smoothing_enabled = false
	_target = get_node_or_null(target_path) as Node2D


func set_target(target: Node2D) -> void:
	_target = target


## Shakes the view for a number of frames.
func shake(frames: int) -> void:
	_shake_frames = frames


## Jumps straight to the target, e.g. on spawn or reset.
func snap_to_target() -> void:
	if _target == null:
		return
	var facing := _facing()
	_zone_offset_x = -facing * look_ahead
	global_position = Vector2(
		_target.global_position.x - _zone_offset_x,
		_target.global_position.y - ground_rest_offset
	)
	_clamp_to_bounds()
	reset_physics_interpolation()


func _physics_process(_delta: float) -> void:
	if _target == null:
		return
	_update_horizontal()
	_update_vertical()
	_clamp_to_bounds()
	if _shake_frames > 0:
		_shake_frames -= 1
		# The screen jolts up and down every other frame.
		offset.y = 2.0 if (_shake_frames / 2) % 2 == 0 else -2.0
	else:
		offset.y = 0.0


## The side the target looks at. A target can offer `view_facing` to keep the
## camera still while it spins (its facing flips every few frames then).
func _facing() -> int:
	var value = _target.get(&"view_facing")
	if value is int:
		return value
	value = _target.get(&"facing")
	return value if value is int else 1


func _update_horizontal() -> void:
	var desired_offset := -_facing() * look_ahead
	_zone_offset_x = move_toward(_zone_offset_x, desired_offset, look_ahead_shift_per_frame)

	var target_x := _target.global_position.x
	var zone_center := global_position.x + _zone_offset_x
	var needed := 0.0
	if target_x > zone_center + deadzone_half_width:
		needed = target_x - (zone_center + deadzone_half_width)
	elif target_x < zone_center - deadzone_half_width:
		needed = target_x - (zone_center - deadzone_half_width)
	# When the dead zone itself slides, follow it smoothly as well.
	global_position.x += clampf(needed, -max_scroll_x_per_frame, max_scroll_x_per_frame)


func _update_vertical() -> void:
	var target_y := _target.global_position.y
	var on_floor: bool = _target.has_method(&"is_on_floor") and _target.call(&"is_on_floor")
	var top := global_position.y + deadzone_top
	var bottom := global_position.y + deadzone_bottom

	if target_y > bottom:
		global_position.y += minf(target_y - bottom, scroll_down_per_frame)
	elif target_y < top:
		global_position.y -= minf(top - target_y, scroll_up_per_frame * 2.0)
	elif on_floor:
		var rest := target_y - ground_rest_offset
		if rest < global_position.y:
			global_position.y -= minf(global_position.y - rest, scroll_up_per_frame)


func _clamp_to_bounds() -> void:
	if bounds.size == Vector2.ZERO:
		return
	var half := get_viewport_rect().size / zoom / 2.0
	var min_pos := bounds.position + half
	var max_pos := bounds.end - half
	global_position.x = clampf(global_position.x, min_pos.x, maxf(min_pos.x, max_pos.x))
	global_position.y = clampf(global_position.y, min_pos.y, maxf(min_pos.y, max_pos.y))
