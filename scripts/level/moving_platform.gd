class_name MovingPlatform
extends Node2D
## A platform sprite the capybara stands on, whose movement the level's
## creator sets with properties (`props`, see `default_props`). The preset
## "falling" is the reference game's gray falling platform (sprite $C4, ROM
## `GreyFallingPlat` $03:845B): 4 tiles wide, still until stood on, then it
## sinks at 3 for 24 frames and speeds up by 2 a frame up to 64 (units of
## 1/16 px a frame, like the original's speeds).
##
## Solid like the original's platform sprites (ROM `InvisBlkMainRt`,
## `$01:B457`), checked in its own turn after it moved, with the capybara's
## frame-start position (the original's sprite pass sees the player before
## that frame's move):
## - from above (player Y + 24 above its top, the player's Y being 32 px
##   above the feet, 48 on the mount) and not moving up: the capybara stands
##   on it with its feet 1 px below its top and Y speed 16 (so it can lag
##   behind a platform falling faster than that), and is carried by its X
##   move;
## - the original's platform is passable from below ($190F bit 0, $C4 = $41:
##   `$01:B4B4` returns before the bonk and side code). With `solid_below`
##   on, a rising head gets Y speed 16 when the player Y (+ 8 when small or
##   ducking, + 8 on the mount) is at or below its top, and the sides push
##   the capybara out to the nearest outer edge, its whole X speed byte
##   cleared.
##
## It goes through blocks. The spawner erases it off the sides of the screen
## like any sprite; it erases itself once it leaves the room above or below.

## When it starts moving: at once, when first stood on, only while stood on
## (stops and starts over when left), or when left after being stood on.
const STARTS: Array[StringName] = [&"stood_on", &"always", &"while_on", &"left"]
const DIRS: Array[StringName] = [&"down", &"up", &"left", &"right"]
const DIR_VECTORS := {&"down": Vector2i.DOWN, &"up": Vector2i.UP, &"left": Vector2i.LEFT, &"right": Vector2i.RIGHT}
const MAX_WIDTH := 16
## Limits of the speed properties (1/16 px a frame) and of the delay (frames).
const MAX_SPEED := 127
const MAX_ACCEL := 16
const MAX_DELAY := 600
const MAX_DIP := 8
## Ready-made property sets the editor offers.
const PRESETS := {
	&"falling": {
		"width": 4,
		"start": &"stood_on",
		"dir": &"down",
		"speed": 3,
		"accel": 2,
		"max_speed": 64,
		"delay": 24,
		"solid_below": false,
		"home": false,
		"dip": 0,
		"rearm": false,
	},
	# Upward falling platform (community megapack, used as a behavior
	# reference only): stood on, it starts at 32 down and loses 1 a frame
	# down to -32, so it sinks 31 px, then rises until it is gone.
	&"sink_rise": {
		"width": 4,
		"start": &"stood_on",
		"dir": &"down",
		"speed": 32,
		"accel": -1,
		"max_speed": 32,
		"delay": 0,
		"solid_below": false,
		"home": false,
		"dip": 0,
		"rearm": false,
	},
	&"rise_on_leave": {
		"width": 3,
		"start": &"left",
		"dir": &"up",
		"speed": 4,
		"accel": 1,
		"max_speed": 32,
		"delay": 0,
		"solid_below": false,
		"home": false,
		"dip": 0,
		"rearm": false,
	},
	# Boost platform (community sprite, used as a behavior reference only):
	# dips 2 px when stood on; left, it goes up at 40 for 20 frames, then
	# +2 a frame (max 48 down) until it is back in place. Its speed changes
	# after its move, so the delay here is one frame longer.
	&"boost": {
		"width": 3,
		"start": &"left",
		"dir": &"up",
		"speed": 40,
		"accel": -2,
		"max_speed": 48,
		"delay": 21,
		"solid_below": false,
		"home": true,
		"dip": 2,
		"rearm": false,
	},
	# The gold one jumps again whenever it is left, even in the air.
	&"boost_gold": {
		"width": 3,
		"start": &"left",
		"dir": &"up",
		"speed": 40,
		"accel": -2,
		"max_speed": 48,
		"delay": 21,
		"solid_below": false,
		"home": true,
		"dip": 2,
		"rearm": true,
	},
	&"carrier": {
		"width": 3,
		"start": &"while_on",
		"dir": &"right",
		"speed": 16,
		"accel": 0,
		"max_speed": 16,
		"delay": 0,
		"solid_below": false,
		"home": false,
		"dip": 0,
		"rearm": false,
	},
}
const TILE := 16
## Sprite clipping $33 (ROM `$03:B56C` tables): from 2 px above its top, 18 px tall.
const CLIP_TOP := -2.0
const CLIP_HEIGHT := 18.0
## How far outside the room it may go before it erases itself.
const ROOM_MARGIN := 64.0

var width := 4
var start: StringName = &"stood_on"
var dir: StringName = &"down"
## Speed along `dir` (negative goes the other way), 1/16 px a frame.
var speed := 3
var accel := 2
var max_speed := 64
var delay := 24
var solid_below := false
## Comes back to where it was placed: once it gets back there (pulled by a
## negative acceleration) it stops, ready to start again.
var home := false
## Pixels it sinks when landed on while resting (it rests that much higher
## than where it was placed).
var dip := 0
## Starts again whenever its start happens, even while moving.
var rearm := false
## Moving now.
var moving := false
## The capybara stood on it this frame.
var stood := false

var _start_speed := 3
## Position in 1/16 px (the original keeps a 4-bit fraction, `$14EC`).
var _sub := Vector2i.ZERO
## Frames before the speed changes (the original's `$1540`).
var _timer := 0
var _was_stood := false
var _home_sub := Vector2i.ZERO
var _dipped := false


static func default_props() -> Dictionary:
	return PRESETS[&"falling"].duplicate()


## `data` with every property present and in range (unknown keys dropped).
static func clean_props(data: Variant) -> Dictionary:
	var props := default_props()
	if not data is Dictionary:
		return props
	var d: Dictionary = data
	props.width = clampi(_int(d.get("width"), props.width), 1, MAX_WIDTH)
	var start_name := StringName(str(d.get("start", props.start)))
	props.start = start_name if start_name in STARTS else props.start
	var dir_name := StringName(str(d.get("dir", props.dir)))
	props.dir = dir_name if dir_name in DIRS else props.dir
	props.speed = clampi(_int(d.get("speed"), props.speed), -MAX_SPEED, MAX_SPEED)
	props.accel = clampi(_int(d.get("accel"), props.accel), -MAX_ACCEL, MAX_ACCEL)
	props.max_speed = clampi(_int(d.get("max_speed"), props.max_speed), 0, MAX_SPEED)
	props.delay = clampi(_int(d.get("delay"), props.delay), 0, MAX_DELAY)
	props.solid_below = d.get("solid_below", props.solid_below) == true
	props.home = d.get("home", props.home) == true
	props.dip = clampi(_int(d.get("dip"), props.dip), 0, MAX_DIP)
	props.rearm = d.get("rearm", props.rearm) == true
	return props


static func _int(value: Variant, fallback: int) -> int:
	return int(value) if value is float or value is int else fallback


func _ready() -> void:
	add_to_group(&"platforms")
	process_physics_priority = 1  # After the capybara, like the original's sprite pass.


func setup(props: Dictionary) -> void:
	var p := clean_props(props)
	width = p.width
	start = p.start
	dir = p.dir
	_start_speed = p.speed
	speed = p.speed
	accel = p.accel
	max_speed = p.max_speed
	delay = p.delay
	solid_below = p.solid_below
	home = p.home
	dip = p.dip
	rearm = p.rearm
	moving = false
	if start == &"always":
		_begin()


## Puts it with its left tile's bottom center at `feet` (where the editor
## placed it): its top is that cell's top.
func place(feet: Vector2) -> void:
	_sub = Vector2i(roundi(feet.x - TILE / 2.0), roundi(feet.y - TILE) - dip) * 16
	_home_sub = _sub
	global_position = Vector2(_sub / 16)
	reset_physics_interpolation()


func get_rect() -> Rect2:
	return Rect2(global_position, Vector2(width * TILE, TILE))


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen():
		return
	step(get_tree().get_first_node_in_group(&"player") as Capybara)


## One frame, in the original's order: timer, speed, move, then the contact.
func step(capybara: Capybara) -> void:
	if _timer > 0:
		_timer -= 1
	var dx := 0.0
	if moving:
		if _timer == 0:
			if accel > 0 and speed < max_speed or accel < 0 and speed > -max_speed:
				speed += accel
		var before := global_position
		var way: Vector2i = DIR_VECTORS[dir]
		_sub += way * speed
		# Coming back (speed turned against its start) and back in place: it
		# rests there until started again.
		var start_sign := signi(_start_speed)
		if home and signi(speed) == -start_sign and _away_from_home(way) * start_sign <= 0:
			_sub = _home_sub
			moving = false
			_dipped = false
			speed = 0
		global_position = Vector2(floori(_sub.x / 16.0), floori(_sub.y / 16.0))
		dx = global_position.x - before.x
	stood = capybara != null and _touch(capybara, dx)
	if stood and dip > 0 and not moving and not _dipped:
		_dipped = true
		_sub.y += dip * 16
		global_position.y += dip
	match start:
		&"stood_on":
			# A platform that comes back starts again only on a new landing.
			if stood and (not moving or rearm) and not (home and _was_stood):
				_begin()
		&"while_on":
			if stood and not moving:
				_begin()
			elif not stood:
				moving = false
		&"left":
			if _was_stood and not stood and (not moving or rearm):
				_begin()
	_was_stood = stood
	_leave_room()


func _away_from_home(way: Vector2i) -> int:
	var d := _sub - _home_sub
	return d.x * way.x + d.y * way.y


func _begin() -> void:
	moving = true
	_dipped = false
	speed = _start_speed
	_timer = delay


func _leave_room() -> void:
	var level := get_parent()
	while level != null and not level is AsciiLevel:
		level = level.get_parent()
	if level == null:
		return
	var bounds: Rect2 = (level as AsciiLevel).bounds
	if global_position.y > bounds.end.y + ROOM_MARGIN or global_position.y + TILE < bounds.position.y - ROOM_MARGIN:
		queue_free()


## The original's solid sprite contact; true when the capybara stands on it.
func _touch(c: Capybara, dx: float) -> bool:
	if c.pipe.is_active():
		return false
	# The overlap uses the player's position after its move (`$94`/`$96`,
	# GetMarioClipping); the side checks its screen Y from before it.
	var theirs := c.get_contact_rect()
	var top := global_position.y
	if not theirs.intersects(Rect2(global_position.x, top + CLIP_TOP, width * TILE, CLIP_HEIGHT)):
		return false
	var player_y := c._frame_start_pos.y - (48.0 if c.mount != null else 32.0)
	if player_y + 24.0 < top:
		if c.y_speed < 0.0 or c.is_on_ceiling():
			return false
		c.stand_on(top + 1.0)
		c.y_speed = 16.0  # The original keeps it falling at 16 (`$7D`).
		if not c.is_on_wall():
			c.global_position.x += dx
		return true
	if solid_below:
		_block_below(c, player_y, top)
	return false


## Bonk (`$01:B4B4`) or side push, for a platform solid from below.
func _block_below(c: Capybara, player_y: float, top: float) -> void:
	var low := 8.0 if c.is_ducking or not c.is_big() else 0.0
	if c.mount != null:
		low += 8.0
	if player_y + low >= top:
		if c.y_speed < 0.0:
			c.y_speed = 16.0
		return
	var right_of := c._frame_start_pos.x - 8.0 >= global_position.x
	c.global_position.x = global_position.x + (width * TILE + 6.0 if right_of else -7.0)
	c.x_raw &= 0xFF  # Only the whole byte is cleared.


## Placeholder art (original): a raft of logs bound with rope.
func _draw() -> void:
	var wood := Color("#9a6a3a")
	var dark := Color("#5e3d1f")
	var rope := Color("#d9c38a")
	for i in width:
		var x := float(i * TILE)
		draw_rect(Rect2(x, 0, TILE, 13), wood)
		draw_line(Vector2(x, 12), Vector2(x + TILE, 12), dark)
		draw_circle(Vector2(x + 3, 6), 2.0, dark)
		draw_rect(Rect2(x + 10, 1, 2, 11), rope)
	draw_rect(Rect2(0, 0, width * TILE, 13), dark, false)
