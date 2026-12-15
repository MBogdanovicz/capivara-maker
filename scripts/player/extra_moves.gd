class_name ExtraMoves
extends RefCounted
## Moves a drawn character may have that the capybara does not (PlayerPhysics
## abilities, all off for the capybara): floating (hold jump while falling to
## stop the fall for a while, once per jump), jumps in the air, and the
## charged jump (duck on the ground until charged, then jump higher). Also
## turns the spin button into a normal jump when spinning is off.

## Frames of floating left in this jump.
var float_left := 0
## The float of this jump has started (releasing jump ends it for good).
var floating := false
## Jumps in the air left until landing.
var air_jumps_left := 0
## Frames spent ducking on the ground.
var charge := 0


## The input as the character's abilities read it: without spinning, the
## spin button is a jump button (a copy; `input` is not changed).
static func filter(physics: PlayerPhysics, input: PlayerInput) -> PlayerInput:
	if physics.can_spin or not (input.spin_pressed or input.spin_held):
		return input
	var out := PlayerInput.new()
	for name: StringName in [&"direction", &"up_held", &"down_held", &"run_held", &"run_pressed", &"reserve_pressed"]:
		out.set(name, input.get(name))
	out.jump_pressed = input.jump_pressed or input.spin_pressed
	out.jump_held = input.jump_held or input.spin_held
	return out


## The charge is full: the next jump from the ground is a charged one.
func is_charged(physics: PlayerPhysics) -> bool:
	return physics.charge_frames > 0 and charge >= physics.charge_frames


## Runs after the jump from the ground (`jumped`: it happened this frame).
func after_jump(c: Capybara, input: PlayerInput, on_floor: bool, jumped: bool) -> void:
	var physics := c.physics
	if on_floor and not jumped:
		float_left = physics.float_frames
		floating = false
		air_jumps_left = physics.air_jumps
		charge = charge + 1 if c.is_ducking else 0
		return
	if jumped:
		if is_charged(physics):
			c.y_speed = -physics.charge_jump_speed
		charge = 0
		float_left = physics.float_frames
		floating = false
		air_jumps_left = physics.air_jumps
		return
	charge = 0
	var pressed := input.jump_pressed or input.spin_pressed
	if pressed and air_jumps_left > 0 and c.mount == null and not c.kite.is_flying():
		air_jumps_left -= 1
		var spin := input.spin_pressed and not input.jump_pressed and c.carried == null
		c.is_spinning = spin
		c.y_speed = -physics.jump_speed_for(PlayerPhysics.whole_speed(c.x_raw), spin)
		float_left = physics.float_frames
		floating = false
		c.jumped.emit()


## Runs after gravity: a float holds the fall at 0 while jump is held.
func after_gravity(c: Capybara, input: PlayerInput, on_floor: bool) -> void:
	if on_floor or float_left <= 0 or c.y_speed < 0.0 or c.mount != null or c.power == Capybara.Power.KITE:
		return
	if not (input.jump_held or input.spin_held):
		if floating:
			float_left = 0  # Let go: no second float in this jump.
		return
	floating = true
	float_left -= 1
	c.y_speed = 0.0
