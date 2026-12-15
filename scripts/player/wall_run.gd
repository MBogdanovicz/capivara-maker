class_name WallRun
extends RefCounted
## Running up a wall from a triangle at its foot, like the reference game
## (ROM `$13E3` WallrunningType; start at `$00:F005`, move at `$00:DC2D`,
## collision WallrunCollision at `$00:EAE9`, falling off at `$00:EB48`).
##
## - The triangle is a 45 degree ramp; the capybara stands on it at its center
##   point (ROM slope types $0E/$0F).
## - Standing on it, facing the wall, the center in the half next to the wall
##   and |X speed| at least 35 (not carrying or ducking): the run starts.
## - While running, the vertical move uses the X speed (up), the X move goes
##   on, gravity and blocks are not used. Up the ramp until the feet reach
##   the cell above it, then on the wall: X snaps next to the wall each frame.
## - On the wall, a solid block along the body (it lies away from the wall)
##   is hit and the capybara falls off; when the wall ends it goes on until
##   the feet are in the upper half of a cell and lands on top.
## - Too slow, a jump, carrying, ducking or getting hurt: it falls off, pushed
##   away from the wall at 32 and up at -32.
## - Riding the anteater, the same spot (facing the wall, center in the half
##   next to it, any speed) throws the anteater up like a spring board: Y
##   speed -128 and no landing (ROM `$00:F01A-F02D`).

## |X speed| (whole subpixels) needed to start and to keep running
## (ROM `$00:EAB9`: $DE/$23 on NTSC).
const MIN_SPEED := 35
const FALL_OFF_SPEED := 32
const FALL_OFF_Y_SPEED := -32.0
## Highest a capybara on the ramp's surface may be above it and still snap
## down to it while walking (keeps it on the ramp going down).
const SNAP_DOWN := 4.0
## Y speed of the anteater's spring off a triangle (ROM `$00:F020`: $80).
const MOUNT_SPRING := 128.0

## ROM `$13E3`: 0 not running; bit 0 set = wall on the right; 2/3 going up
## the ramp, 6/7 on the wall, 4/5 leaving at the top.
var type := 0
## Standing on a triangle this frame (counts as being on the floor).
var on_triangle := false
## Wall side of that triangle (1 right, -1 left), 0 when not on one.
var ramp_side := 0


func is_running() -> bool:
	return type != 0


func on_wall() -> bool:
	return type >= 6


## 1 when the wall is on the right, -1 on the left.
func wall_side() -> int:
	return 1 if type & 1 else -1


## One frame of running: the move ($00:DC2D) then the collision ($00:EAE9).
func step(c: Capybara, level: AsciiLevel) -> void:
	var whole := c.x_raw >> 8
	var up := whole if type & 1 == 0 else -whole
	c.global_position += Vector2(c.x_raw / 256.0, up) / PlayerPhysics.SUBPIXELS_PER_PIXEL
	_collide(c, level)


## After a normal move: lands on a triangle and maybe starts a run.
## `raw_before` is the X speed before the move (a wall touched in the move
## must not spoil the start check, the original checks the ramp first).
func after_move(c: Capybara, level: AsciiLevel, was_on_floor: bool, raw_before: int) -> void:
	var was_on_triangle := on_triangle
	on_triangle = false
	ramp_side = 0
	if level == null or c.y_speed < 0.0:
		return
	var feet := c.global_position
	for probe: Vector2 in [feet + Vector2(0, -0.5), feet + Vector2(0, SNAP_DOWN - 0.5)]:
		var cell := level.cell_at(probe)
		if level.triangle_side(probe) == 0:
			continue
		var surface := level.triangle_surface(cell, feet.x)
		var bottom := (cell.y + 1) * AsciiLevel.TILE_SIZE
		var landing := feet.y >= surface and feet.y <= bottom
		if landing or (was_on_floor and surface > feet.y and surface - feet.y <= SNAP_DOWN):
			c.global_position.y = surface
			if c.mount != null and _near_wall(c, level.triangle_side(probe)):
				c.y_speed = -MOUNT_SPRING  # No landing: the spin flag stays too.
				return
			c.y_speed = 0.0
			on_triangle = true
			ramp_side = level.triangle_side(probe)
			c.land_on_ramp(not was_on_triangle)
			_try_start(c, ramp_side, raw_before)
			return


## ROM `$00:F005`.
func _try_start(c: Capybara, side: int, raw_before: int) -> void:
	if c.carried != null or c.is_ducking or c.mount != null or not c.physics.can_wall_run or not _near_wall(c, side):
		return
	if (raw_before >> 8) * side < MIN_SPEED:
		return
	type = 3 if side > 0 else 2
	c.x_raw = raw_before


## Facing the wall with the center point in the half of the cell next to it.
func _near_wall(c: Capybara, side: int) -> bool:
	var in_block := int(floor(c.global_position.x)) & 15
	return c.facing == side and (15 - in_block if side > 0 else in_block) < 8


func _collide(c: Capybara, level: AsciiLevel) -> void:
	var side := wall_side()
	var whole := c.x_raw >> 8
	if whole * side < MIN_SPEED or c.y_speed < 0.0 or c.carried != null or c.is_ducking or level == null:
		fall_off(c)
		return
	var in_block := int(floor(c.global_position.y)) & 15
	if type < 6:
		if in_block < 8:
			return
		if type >= 4:
			type = 0
			on_triangle = false
			ramp_side = 0
			return
		type |= 4
		_snap(c)
		return
	# Points 8 px above the feet (ROM X/Y hitbox points $62-$6C): along the
	# body away from the wall (the second one only when big), then the wall.
	var row := c.global_position.y - 8.0
	var x := c.global_position.x
	var ahead: Array[float] = [x - 8.0 * side]
	if c.is_big():
		ahead.append(x - 24.0 * side)
	for ax in ahead:
		var point := Vector2(ax, row)
		for i in level.collect_coins(Rect2(point, Vector2(0.01, 0.01))):
			c.add_coin()
		if level.is_solid(point, true):
			level.hit_from_below(level.cell_at(point), c)
			fall_off(c)
			return
	var wall := Vector2(x - 1.0 if side < 0 else x, row)
	if level.is_block(wall, true):
		_snap(c)
	else:
		type -= 2


## Left edge to (left & $F0) | 8, as the original keeps it (ROM `$00:EB19`).
func _snap(c: Capybara) -> void:
	var left := c.global_position.x - 8.0
	c.global_position.x = floorf(left / 16.0) * 16.0 + 16.0


## ROM `$00:EB48`: pushed away from the wall and up, in the air.
func fall_off(c: Capybara) -> void:
	if type == 0:
		return
	var side := wall_side()
	c.x_raw = -side * FALL_OFF_SPEED * 256
	c.global_position += Vector2(-8.0 * side, 16.0 if c.is_big() else 8.0)
	c.y_speed = FALL_OFF_Y_SPEED
	type = 0
	on_triangle = false
	ramp_side = 0
	c.leave_floor()


## Rotation of the capybara's drawing: 45 degrees on the ramp, 90 on the wall.
func draw_angle() -> float:
	if type == 0:
		return 0.0
	return (PI / 2.0 if on_wall() else PI / 4.0) * -wall_side()
