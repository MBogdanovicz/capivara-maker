class_name GoalTape
extends Node2D
## The goal tape between the goal posts (the original's sprite $7B, ROM
## $01:C089 init, $01:C09E main). It slides up and down; walking past it ends
## the level, and breaking the tape on the way is the better finish.
##
## Positions follow the original's sprite coordinates: `sprite_position` is the
## top-left of the 16 x 16 cell the tape was placed in.

## The capybara crossed the goal line. `broke_tape` is true when it touched the
## moving tape while crossing.
signal reached(broke_tape: bool)

## Y speed: 16 subpixels per frame = 1 px (ROM table $01:C0A5: $10 down, $F0 up).
const SPEED := 1.0
## Frames before the tape turns around (ROM $01:C0AC, timer $1540 = $7C).
const TURN_FRAMES := 0x7C
## Contact box (sprite clipping $1E: $03:B58A, B5C6, B602, B63E): from 32 px
## left of and 8 px above the sprite position, 48 x 32.
const TOUCH_RECT := Rect2(-32, -8, 48, 32)
## The player's position is 32 px above its feet (ROM $00:E89C).
const PLAYER_FEET_OFFSET := 32.0

## Posts this tall (cells) give the original's travel; taller or shorter
## goal objects scale it, 16 frames (1 px each) per cell.
const POSTS_HEIGHT := 10

var sprite_position := Vector2.ZERO
## Frames before the tape turns around (its travel in pixels).
var turn_frames := TURN_FRAMES
var done := false
var _base_y := 0.0
var _timer := 0
var _turns := 0
var _broken := false


## Travel for goal posts `height` cells tall (TURN_FRAMES at POSTS_HEIGHT).
static func travel_for(height: int) -> int:
	return maxi(TURN_FRAMES + (height - POSTS_HEIGHT) * 16, 8)


## `feet` is the bottom center of the cell where the tape was placed.
func setup(feet: Vector2) -> void:
	sprite_position = feet - Vector2(8, 16)
	_base_y = sprite_position.y
	position = sprite_position


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen() or done:
		return
	# Timer first: at 0 it restarts and the direction flips, so the tape starts
	# going up (ROM $01:C0A7-C0B9).
	if _timer == 0:
		_timer = turn_frames
		_turns += 1
	_timer -= 1
	sprite_position.y += SPEED if _turns % 2 == 0 else -SPEED
	position = sprite_position
	for node in get_tree().get_nodes_in_group(&"player"):
		_check_player(node as Capybara)


## The goal counts when the player's position is in the tape's 16 px column
## (position - (x - 8) < 16, with the position 8 px left of the center) and the
## player is not below the tape's start height (ROM $01:C0C5-C0E2).
func _check_player(player: Capybara) -> void:
	if player == null:
		return
	var dx := player.global_position.x - sprite_position.x
	var player_y := player.global_position.y - PLAYER_FEET_OFFSET
	if dx < 0.0 or dx >= 16.0 or player_y > _base_y:
		return
	done = true
	var box := Rect2(sprite_position + TOUCH_RECT.position, TOUCH_RECT.size)
	_broken = box.intersects(player.get_contact_rect(), true)
	queue_redraw()
	reached.emit(_broken)


## Placeholder look: a striped band three 8 px tiles wide (ROM $01:C12D draws
## it from x - 8, 8 px below the sprite position).
func _draw() -> void:
	if _broken:
		return
	for i in 3:
		var color := Color("#f2f2f2") if i % 2 == 0 else Color("#e0533d")
		draw_rect(Rect2(Vector2(-8 + i * 8, 8), Vector2(8, 4)), color)
