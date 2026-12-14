class_name BlockOverlap
extends RefCounted
## The capybara inside a solid block (a spinner that stopped around it, a bumped
## block over it): the original has no body, only points (ROM `$00:EAA6`
## onwards), so it pushes the player out in its own way. The blocks around the
## body lose their collision here (AsciiLevel.set_ghosts) and these rules move
## it instead:
## - side points (6 px left or right of the middle, 6 px and 10/17 px above the
##   feet): the side checked is the one of the half of its cell the middle is
##   in; a block there pushes the capybara 1 px per frame the other way and
##   stops a speed into it, unless the middle sits at the resting spot
##   (`$00:EC4E`, `$00:EA0D`, tables `$00:E90A-E912`);
## - head point (16 px above the feet, 24 when big): in the air a block there
##   pushes the capybara down to just below it (`$00:ED28`); on the ground a
##   head less than 9 px into it pushes it left (`$00:ED17`); a spinner is hit
##   instead (`$00:ED0A`), and a rising speed stops;
## - feet (3 px left and right): falling with the feet less than 8 px into a
##   block lands on its top (`$00:EE11`); deeper, it keeps falling.
## With four spinners going, stopping one around the capybara this way is the
## original's "turn block zip".

const SIDE_X := 6.0
const SIDE_LOW_Y := 6.0
const SIDE_HIGH_Y_SMALL := 10.0
const SIDE_HIGH_Y_BIG := 17.0
const HEAD_Y_SMALL := 16.0
const HEAD_Y_BIG := 24.0
const FEET_X := 3.0
## Middle of the capybara within its cell where a side block does not push
## (ROM player X & 15 = 2 / 13, the middle being 8 px to the right).
const REST_RIGHT := 10
const REST_LEFT := 5


static func step(c: Capybara, level: AsciiLevel, on_floor: bool) -> void:
	if level == null:
		return
	var inside := cells_inside(c, level)
	level.set_ghosts(inside)
	if inside.is_empty():
		return
	var big := c.is_big() and not c.is_ducking
	# One sideways push per frame from the blocked sides (ROM `$00:EA0D`); the
	# head on the ground replaces the side ones with "blocked right".
	var push := _side_push(c, level, inside, big)
	push = _push_head(c, level, inside, big, on_floor, push)
	if push != 0:
		c.global_position.x += push
		if signi(c.x_raw) == -push:
			c.x_raw = 0
	_land_feet(c, level, inside)
	level.set_ghosts(cells_inside(c, level))


## Solid, not stand-on-top cells the body overlaps (by more than half a pixel).
static func cells_inside(c: Capybara, level: AsciiLevel) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if c.phasing or c.mount != null or c.wall_run.is_running() or c.wall_run.on_triangle:
		return cells
	# The body: a full-width box above a narrow feet box (Capybara._resize_shape).
	var size := c.body_size()
	var feet := Capybara.FEET_SIZE
	var feet_y := c.global_position.y
	for box: Rect2 in [
		Rect2(c.global_position.x - size.x / 2.0, feet_y - size.y, size.x, size.y - feet.y),
		Rect2(c.global_position.x - feet.x / 2.0, feet_y - feet.y, feet.x, feet.y),
	]:
		var inner := box.grow(-0.5)
		var first := level.cell_at(inner.position)
		var last := level.cell_at(inner.end)
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var tile := level.solid_tile(Vector2i(x, y))
				if AsciiLevel.has_collision(tile) and tile not in AsciiLevel.ONE_WAY_TILES and Vector2i(x, y) not in cells:
					cells.append(Vector2i(x, y))
	return cells


static func _in(level: AsciiLevel, inside: Array[Vector2i], point: Vector2) -> bool:
	return level.cell_at(point) in inside


static func _side_push(c: Capybara, level: AsciiLevel, inside: Array[Vector2i], big: bool) -> int:
	var feet := c.global_position
	var middle := int(floorf(feet.x)) & 15
	var right := middle >= 8
	var x := feet.x + (SIDE_X if right else -SIDE_X)
	var high := SIDE_HIGH_Y_BIG if big else SIDE_HIGH_Y_SMALL
	if not _in(level, inside, Vector2(x, feet.y - SIDE_LOW_Y)) and not _in(level, inside, Vector2(x, feet.y - high)):
		return 0
	if middle == (REST_RIGHT if right else REST_LEFT):
		return 0
	return -1 if right else 1


static func _push_head(c: Capybara, level: AsciiLevel, inside: Array[Vector2i], big: bool, on_floor: bool, push: int) -> int:
	var head := c.global_position - Vector2(0, HEAD_Y_BIG if big else HEAD_Y_SMALL)
	var cell := level.cell_at(head)
	if cell not in inside:
		return push
	if level.tile_at(cell) == AsciiLevel.SPINNER:
		level.hit_from_below(cell, c)
	else:
		var depth := int(floorf(head.y)) & 15
		if not on_floor:
			c.global_position.y += 15 - depth
		elif depth < 9:
			push = -1
			c.x_raw = 0
	if c.y_speed < 0:
		c.y_speed = 0.0
	return push


static func _land_feet(c: Capybara, level: AsciiLevel, inside: Array[Vector2i]) -> void:
	if c.y_speed < 0:
		return
	var feet := c.global_position
	for dx in [FEET_X, -FEET_X]:
		var cell := level.cell_at(Vector2(feet.x + dx, feet.y))
		if cell in inside and (int(floorf(feet.y)) & 15) < 8:
			c.global_position.y = cell.y * AsciiLevel.TILE_SIZE
			return
