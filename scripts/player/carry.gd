class_name Carry
extends RefCounted
## Carrying objects with the run button (moved out of capybara.gd).
##
## The original's carrying flag (`$1470`): a grab of a stunned sprite or a
## key sets it at once (INC after `$01:AA42`), and every carried sprite sets it
## again in its own turn (after `$01:A111`); at the start of each sprite pass it is
## reset to whether something was held in the last one (`$01:808C`). A grab
## needs it clear. The springboard's grab does not set it (`$01:E6D7`), so
## until the board's first carried turn another object can be grabbed too:
## the "double carry" glitch. Both are then held and let go together.

## Carried object X offsets from the capybara's center (ROM `$01:9F5B`, picked
## at `$01:A0B1`): normally 11 in front; during the front pose 4 on the old
## side for frames 8-5 of the timer, then 4 on the new side for frames 4-1;
## centered while the turning (skid) pose is set.
const OFFSET_X := 11.0
const FACE_SCREEN_OFFSET_X := 4.0
const FACE_SCREEN_SWITCH := 5


## The start of a frame: the flag is what the carried objects left set.
static func new_frame(c: Capybara) -> void:
	c.carry_flag = c.carried_seen
	c.carried_seen = false


## A carried object's own turn sets the flag.
static func held_turn(bug: PillBug) -> void:
	var c := bug.get_tree().get_first_node_in_group(&"player") as Capybara
	if c != null and (c.carried == bug or c.carried_too == bug):
		c.carried_seen = true
		c.carry_flag = true


static func grab(c: Capybara, bug: PillBug, sets_flag: bool) -> void:
	if c.carried == null or not is_instance_valid(c.carried):
		c.carried = bug
	elif c.carried_too == null or not is_instance_valid(c.carried_too):
		c.carried_too = bug
	else:
		return
	bug.pick_up()
	bug.global_position = position(c)
	if sets_flag:
		c.carry_flag = true


## Holds the carried objects in front, and lets them go when run is released:
## up + release throws upward, down + release drops, otherwise a kick.
static func update(c: Capybara, input: PlayerInput) -> void:
	c.carried = _update_one(c, c.carried, input)
	c.carried_too = _update_one(c, c.carried_too, input)
	if c.carried == null and c.carried_too != null:
		c.carried = c.carried_too
		c.carried_too = null


## Lets everything drop (the capybara was hurt or died).
static func drop_all(c: Capybara) -> void:
	for held: PillBug in [c.carried, c.carried_too]:
		if held != null and is_instance_valid(held):
			held.release(&"drop", c.facing, 0.0, c.is_on_floor(), c.global_position.x)
	c.carried = null
	c.carried_too = null


## The object still held, or null.
static func _update_one(c: Capybara, held: PillBug, input: PlayerInput) -> PillBug:
	if held == null or not is_instance_valid(held) or held.mode != PillBug.Mode.CARRIED:
		return null
	if input.run_held:
		held.global_position = position(c)
		held.reset_physics_interpolation()
		# Drawn in front of the capybara while centered (ROM $01:9F83).
		held.z_index = 1 if c._turning_pose or c._face_screen_timer > 0 else 0
		return held
	var kind := &"kick"
	if input.up_held:
		kind = &"up"
	elif input.down_held if not held.drops_without_direction() else input.direction == 0:
		kind = &"drop"
	# A kick or an upward throw leaves the object where it was last held
	# (ROM $01:A00D skips the carry position on the release frame); a drop
	# places it from the frame-start position (ROM $01:A047).
	held.z_index = 0
	held.release(kind, c.facing, c.x_speed, c.is_on_floor(), c._frame_start_pos.x)
	return null


## Feet of a carried object: 1 px above the capybara's feet when small or
## ducking, 3 px when big (ROM $01:A107-A11D: sprite Y = player Y + $0F / $0D). It follows
## the frame-start position (ROM $01:A0DA reads $D1/$D3).
static func position(c: Capybara) -> Vector2:
	# Held like the small form while ducking (ROM $01:A10B).
	var lift := -3.0 if c.is_big() and not c.is_ducking else -1.0
	return c._frame_start_pos + Vector2(_offset_x(c), lift)


static func _offset_x(c: Capybara) -> float:
	if c._turning_pose:
		return 0.0
	if c._face_screen_timer > 0:
		var old_side := c._face_screen_timer >= FACE_SCREEN_SWITCH
		return FACE_SCREEN_OFFSET_X * c.facing * (-1.0 if old_side else 1.0)
	return OFFSET_X * c.facing
