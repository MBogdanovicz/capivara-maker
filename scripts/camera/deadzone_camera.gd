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
##
## With `rom_horizontal_scroll` (the default) the horizontal part is the
## reference game's instead (UpdateScreenPosition `$00:F6DB`, `$00:F8AB`,
## player side `$00:CE4C`), measured on its 256 px screen and centered on this
## wider one:
## - a scroll point ($142A, $80 at the start) with a 24 px box around it (12
##   px each side); the camera only moves when the capybara's 16 px cell
##   pushes past the box, and then by exactly that much, so turning around
##   inside it moves nothing;
## - while the camera scrolls the way the capybara faces, the point slides 2
##   px a frame against the motion (the camera gains 1 px a frame on top) until
##   it passes $60 facing right (rests at $5E) or reaches $90 facing left, so
##   more of the level ahead shows. It never moves past $20 or $D0.

const SCROLL_POINT_START := 0x80
const SCROLL_BOX := 12
## The point settles at these, facing left / right (DATA_00F6B3).
const SCROLL_POINT_LEFT := 0x90
const SCROLL_POINT_RIGHT := 0x60
## It never slides past these (DATA_00F6CB / F6CF).
const SCROLL_POINT_MIN := 0x20
const SCROLL_POINT_MAX := 0xD0
const ROM_SCREEN_WIDTH := 256
## Player X in the original is the left of its 16 px cell.
const CELL_HALF := 8.0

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

## The reference game's horizontal scroll (see above); off = the dead zone
## with look-ahead.
@export var rom_horizontal_scroll: bool = true

var bounds := Rect2()
## Scroll point ($142A) in the reference game's screen pixels (0-255).
var scroll_point: int = SCROLL_POINT_START
## Which way the last scroll pushed the point ($1400 CameraProperMove): 0
## none, -1 (point slides left, facing right) or 1.
var _point_move: int = 0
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
	if rom_horizontal_scroll:
		scroll_point = SCROLL_POINT_START
		_point_move = 0
		var left := floorf(_target.global_position.x - CELL_HALF) - _screen_point()
		global_position.x = left + _view_width() / 2.0
	_clamp_to_bounds()
	reset_physics_interpolation()
	# The view moves now, also while the game is paused (screen transitions).
	force_update_scroll()


func _physics_process(_delta: float) -> void:
	if _target == null:
		return
	if rom_horizontal_scroll:
		_update_rom_horizontal()
	else:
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


func _update_rom_horizontal() -> void:
	# Player side first ($00:CE4C): the point slides after a scroll that went
	# the way the capybara faced.
	var facing_right := _raw_facing() > 0
	if _point_move != 0:
		var stop := SCROLL_POINT_MIN if _point_move < 0 else SCROLL_POINT_MAX
		if scroll_point != stop:
			scroll_point += 2 * _point_move
		_point_move = 0
	# Then the screen ($00:F6DB): push the box.
	var view_w := _view_width()
	var left := global_position.x - view_w / 2.0
	var shift := _screen_point() - scroll_point
	var s := floorf(_target.global_position.x - CELL_HALF) - left - shift
	var delta := 0.0
	if s >= scroll_point:
		delta = maxf(0.0, s - (scroll_point + SCROLL_BOX))
	else:
		delta = minf(0.0, s - (scroll_point - SCROLL_BOX))
	if delta == 0.0:
		return
	# $00:F8AB: scrolling the way it faces, the point has room to slide.
	var settle := SCROLL_POINT_RIGHT if facing_right else SCROLL_POINT_LEFT
	var slide := -1 if scroll_point >= settle else 1
	if (slide < 0) == (delta > 0) and facing_right == (delta > 0):
		delta += 1.0 if slide < 0 else -1.0
		_point_move = slide
	global_position.x += delta


## The scroll point on this screen: the original's 256 px screen is centered.
func _screen_point() -> float:
	return scroll_point + (_view_width() - ROM_SCREEN_WIDTH) / 2.0


func _view_width() -> float:
	return get_viewport_rect().size.x / zoom.x


## The facing itself, flips of a spin included (the original reads $76).
func _raw_facing() -> int:
	var value = _target.get(&"facing")
	return value if value is int else 1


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
