class_name PlayerInput
extends RefCounted
## A snapshot of the player's input for one physics frame.
##
## The capybara never reads `Input` directly; it reads a PlayerInput. This keeps
## the movement code testable (tests feed scripted input) and makes it easy to
## add touch controls or input replays later.

## Analog values below this are ignored (digital-style movement).
const STICK_DEADZONE := 0.5

## Horizontal direction: -1, 0 or 1.
var direction: int = 0
## True while the up direction is held.
var up_held: bool = false
## True while the down direction is held.
var down_held: bool = false
## True only on the frame the jump button went down.
var jump_pressed: bool = false
## True while the jump button is held.
var jump_held: bool = false
## True only on the frame the spin jump button went down.
var spin_pressed: bool = false
## True while the spin jump button is held.
var spin_held: bool = false
## True while the run button is held (also used to carry objects).
var run_held: bool = false
## True only on the frame the run button went down (the pepper form spits an ember).
var run_pressed: bool = false
## True only on the frame the select button went down (drops the reserve item).
var reserve_pressed: bool = false


## Reads the current state of the input actions registered by GameSettings.
static func from_actions() -> PlayerInput:
	var input := PlayerInput.new()
	var axis := Input.get_axis(&"move_left", &"move_right")
	if absf(axis) >= STICK_DEADZONE:
		input.direction = int(signf(axis))
	input.up_held = Input.get_action_strength(&"move_up") >= STICK_DEADZONE
	input.down_held = Input.get_action_strength(&"move_down") >= STICK_DEADZONE
	input.jump_pressed = Input.is_action_just_pressed(&"jump")
	input.jump_held = Input.is_action_pressed(&"jump")
	input.spin_pressed = Input.is_action_just_pressed(&"spin_jump")
	input.spin_held = Input.is_action_pressed(&"spin_jump")
	# Two run buttons, like the original's Y and X: each one's press counts on
	# its own, so holding one to run and tapping the other spits an ember
	# (ROM `$00:86A8-86BF` merges the two new-press bits after computing them
	# per button).
	input.run_held = Input.is_action_pressed(&"run") or Input.is_action_pressed(&"run_alt")
	input.run_pressed = Input.is_action_just_pressed(&"run") or Input.is_action_just_pressed(&"run_alt")
	input.reserve_pressed = Input.is_action_just_pressed(&"reserve_item")
	return input
