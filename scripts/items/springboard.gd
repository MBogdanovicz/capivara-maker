class_name Springboard
extends GoldKey
## A carryable springboard (the reference game's sprite $2F, `SpringBoard`
## $01:E623). It moves, falls, slides and is carried and let go like the key
## (same landing table and wall bounce, drops when let go with no direction:
## sprite $15 and up). The look is original.
##
## Contact (its own routine, $167A bit 7, checked every frame): with
## d = sprite Y - player Y + 4 (ROM positions):
## - d < 28 (the sides): run held with empty hands and no mount picks it up;
##   either way the capybara is pushed 1 px out and the whole byte of its X
##   speed is cleared (`$01:AB31`).
## - d >= 28 (above): landing (Y speed >= 0) starts the squash timer
##   ($1540 = $11).
## - otherwise (below): a rising capybara stops (Y speed 0).
## While the timer runs the capybara is held on the board, deeper as it
## squashes (DATA_01E61A, 18 px higher when riding), on the ground, X speed
## whole byte cleared; in the last 6 frames it gets the launch speed: 80
## ($B0), 128 ($80) with jump held, 128 and a spin with spin held.
##
## Tweakers: $166E = 3A (embers, kite spins, quakes and bumped blocks pass
## it), $1686 = 0A (kept in the mount's mouth, no contact with sprites; bit 5
## clear, so the goal turns it into a coin), $190F = C4.

## $1540 set on landing.
const SQUASH_FRAMES := 17
## Player Y above the board's Y by timer / 2 (DATA_01E61A).
const SQUASH_HEIGHT: Array[int] = [30, 27, 24, 24, 24, 26, 28, 29, 30]
## The board's look by timer / 2 (DATA_01E611: 0 up, 1 half, 2 down).
const SQUASH_LOOK: Array[int] = [0, 1, 2, 2, 2, 1, 1, 0, 0]
## Extra height of a rider ($01:E668: + $12).
const RIDER_EXTRA := 18
## The launch starts below this timer value ($01:E683).
const LAUNCH_BELOW := 7
const LAUNCH := 80
const LAUNCH_HIGH := 128
## d at and above this is a landing from above ($01:E6C2).
const TOP_FROM := 28

## Frames it rests after being let go, neither moving nor touching: the
## release frame, then one in the stunned status that turns it back to
## normal ($01:9554); after a kick one more in the kicked status
## ($01:9913 -> $01:AA0B: $167A bit 4), which is PillBug's kick hold. Then
## its routine touches the capybara at once: it never checks the no-contact
## timer $154C.
const STILL_AFTER_RELEASE := 2

## Frames of the squash left (the original's $1540).
var squash_timer := 0
## SQUASH_LOOK of this frame.
var look := 0
var _still := 0


func _ready() -> void:
	super._ready()
	remove_from_group(&"keys")  # Opens no keyhole.


func _physics_process(delta: float) -> void:
	if _still > 0 and mode == Mode.STUNNED:
		if not WorldClock.is_frozen():
			_still -= 1
		return
	super._physics_process(delta)


func release(kind: StringName, facing: int, carrier_speed: float, carrier_on_floor: bool, carrier_x: float) -> void:
	super.release(kind, facing, carrier_speed, carrier_on_floor, carrier_x)
	_grace = 0
	_still = STILL_AFTER_RELEASE


## The original's sprite timers count down before the sprite's routine runs.
func _own_turn() -> void:
	if squash_timer > 0:
		squash_timer -= 1
	if squash_timer > 0 and mode == Mode.STUNNED:
		_hold()
		return
	look = 0
	super._own_turn()


func _hold() -> void:
	var capybara := get_tree().get_first_node_in_group(&"player") as Capybara
	var step := squash_timer >> 1
	look = SQUASH_LOOK[step]
	queue_redraw()
	if capybara == null or capybara.pipe.is_active():
		return
	var height := SQUASH_HEIGHT[step] + (RIDER_EXTRA if capybara.mount != null else 0)
	# Player Y = sprite Y - height; feet are 32 below it, the board's 16.
	capybara.stand_on(global_position.y + 16.0 - float(height))
	capybara.x_raw &= 0xFF  # Only the whole byte is cleared ($01:E678).
	if squash_timer >= LAUNCH_BELOW:
		return
	var input := capybara.scripted_input if capybara.scripted_input != null else PlayerInput.from_actions()
	capybara.y_speed = -LAUNCH
	if input.spin_held:
		capybara.is_spinning = true
		capybara.y_speed = -LAUNCH_HIGH
	elif input.jump_held:
		capybara.y_speed = -LAUNCH_HIGH
	capybara.leave_floor()


func touch_capybara(capybara: Capybara, input: PlayerInput) -> void:
	if mode != Mode.STUNNED:
		return
	# ROM: sprite Y - player Y + 4, with the player's Y 32 px above its feet
	# and the board's 16 above its own.
	var d := global_position.y - capybara._frame_start_pos.y + 20.0
	if d >= 0.0 and d < TOP_FROM:
		if input.run_held and not capybara.carry_flag and not capybara.climb.active and capybara.mount == null:
			capybara.grab(self, false)  # Leaves the carrying flag clear: the double carry.
		capybara.x_raw &= 0xFF
		capybara.push_x(1.0 if capybara._frame_start_pos.x >= global_position.x else -1.0)
	elif d >= TOP_FROM:
		if capybara.y_speed >= 0.0:
			squash_timer = SQUASH_FRAMES
	elif capybara.y_speed < 0.0:
		capybara.y_speed = 0.0


## Tweaker $166E bit 4.
func ember_proof() -> bool:
	return true


func get_contact_rect() -> Rect2:
	return Rect2(global_position + CONTACT_RECT.position, CONTACT_RECT.size)


## Placeholder art: an original wooden board over a coiled spring, lower as it
## squashes.
func _draw() -> void:
	var wood := Color("#b5793a")
	var dark := Color("#6e4520")
	var coil := Color("#c9ced6")
	var top := -14.0 + float(look) * 3.0
	draw_rect(Rect2(Vector2(-7, -2), Vector2(14, 2)), dark)
	var turns := 3
	var span := -2.0 - (top + 2.0)
	for i in turns:
		var y0 := -2.0 - span * float(i) / float(turns)
		var y1 := -2.0 - span * float(i + 1) / float(turns)
		draw_line(Vector2(-4, y0), Vector2(4, (y0 + y1) / 2.0), coil, 1.0)
		draw_line(Vector2(4, (y0 + y1) / 2.0), Vector2(-4, y1), coil, 1.0)
	draw_rect(Rect2(Vector2(-8, top), Vector2(16, 2)), wood)
	draw_rect(Rect2(Vector2(-8, top + 2.0), Vector2(16, 1)), dark)
