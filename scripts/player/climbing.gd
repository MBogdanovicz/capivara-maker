class_name Climbing
extends RefCounted
## Climbing vines, like the reference game (ROM `$00:CD39-CD78` to start,
## `$00:DB17-DC2C` while climbing).
##
## The original marks which of the player's block points touch a vine tile.
## Here: `body` is the point in the middle of the body (it also counts for the
## side points, ROM `$00:F2FC`), `head` the top of the head and `below` the
## tile under the feet.
## - Start: not carrying anything, body and head on the vine, up or down held;
##   on the ground only up, or down with vine under the feet.
## - Climbing: no gravity, speeds cleared each frame, spin ends. A new jump
##   press jumps off at -80; spin does nothing (only the jump button's new
##   press is read, byetudlrFrame bit 7). Sideways at 16 while the body is on the
##   vine (else it lets go); up at 16 while the head is on the vine; down at
##   16 while the body is (else it lets go). Up wins over down.
## - Standing on the ground (not moving up) ends it ($00:EF60).
## - While it moves on the vine the facing flips every 8 frames, though the
##   climbing pose shows the back: the animation timer ($1496, which drops by 1
##   every frame at $00:C508) gets bit 3 set, and when its low 3 bits are 0 the
##   direction flips ($00:DC16-DC2C). It shows when the capybara jumps off.

const SPEED := 16.0
const JUMP_OFF := -80.0

var active := false
## The animation timer ($1496) as climbing uses it.
var _anim_timer := 0


## Runs instead of the normal speed, jump and gravity code while climbing.
## Returns true when it did (the capybara then only moves and collides).
func update(capybara: Capybara, input: PlayerInput, on_floor: bool, level: AsciiLevel) -> bool:
	if _anim_timer > 0:
		_anim_timer -= 1
	if level == null:
		active = false
		return false
	if active and on_floor and capybara.y_speed >= 0.0:
		active = false
	var feet := capybara.global_position
	var body := level.is_vine(feet + Vector2(0, -8))
	var head := level.is_vine(feet + Vector2(0, -capybara.body_size().y))
	if not active:
		active = capybara.mount == null and _can_start(capybara, input, on_floor, body and head, level.is_vine(feet + Vector2(0, 1)))
		if not active:
			return false
	capybara.x_raw = 0
	capybara.y_speed = 0.0
	capybara.is_spinning = false
	if input.jump_pressed:
		active = false
		capybara.y_speed = JUMP_OFF
	else:
		_climb(capybara, input, body, head)
		if active and (capybara.x_raw != 0 or capybara.y_speed != 0.0):
			_anim_timer |= 8
			if _anim_timer & 7 == 0:
				capybara.facing = -capybara.facing
	return true


func _can_start(capybara: Capybara, input: PlayerInput, on_floor: bool, on_vine: bool, vine_below: bool) -> bool:
	if capybara.carried != null or not capybara.physics.can_climb or not on_vine or not (input.up_held or input.down_held):
		return false
	return not on_floor or input.up_held or vine_below


func _climb(capybara: Capybara, input: PlayerInput, body: bool, head: bool) -> void:
	if input.direction != 0:
		if not body:
			active = false
			return
		capybara.x_raw = int(SPEED * 256.0) * input.direction
	if input.up_held:
		if head:
			capybara.x_raw = 0
			capybara.y_speed = -SPEED
	elif input.down_held:
		if not body:
			active = false
			return
		capybara.x_raw = 0
		capybara.y_speed = SPEED
