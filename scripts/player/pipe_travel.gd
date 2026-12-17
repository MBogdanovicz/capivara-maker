class_name PipeTravel
extends RefCounted
## Going into and coming out of pipes, like the reference game's pipe
## animations (ROM VertPipeAni / DoorPipeAni, $00:D19B-D278).
##
## Actions follow the original's $89: action & 3 is the direction (0 left,
## 1 right, 2 up, 3 down); 0-3 go into a pipe, 4-7 come out of one. While
## moving, the capybara ignores input and blocks, is drawn behind the level,
## and moves 0.5 px per frame sideways or 1 px per frame up or down
## (PipeSpeed $00:D17B). When the timer runs out, going in ends with
## `entered` (the level switches); coming out gives control back.

## Going in finished: the level should switch, by the screen the capybara is on.
signal entered(action: int)

const LEFT := 0
const RIGHT := 1
const UP := 2
const DOWN := 3
const EXIT := 4
## Speeds in subpixels per frame, by direction (ROM $00:D17B).
const SPEED_X: Array[float] = [-8.0, 8.0, 0.0, 0.0]
const SPEED_Y: Array[float] = [0.0, 0.0, -16.0, 16.0]
## Frames going into a vertical pipe (ROM $00:F406).
const ENTER_VERTICAL := 0x20
## Frames coming out (ROM $00:A740-A770): sideways 28, up 30, down 15 when
## small or 28 when big.
const EXIT_SIDEWAYS := 0x1C
const EXIT_UP := 0x1E
const EXIT_DOWN_SMALL := 0x0F
const EXIT_DOWN_BIG := 0x1C
## A vertical pipe takes the capybara when its center is between 5 px left and
## 4 px right of the pipe's middle ($00:F3EF: (x + 8) & 15 in 11-15 on the
## left tile or 0-4 on the right one).
const CENTER_MIN := -5.0
const CENTER_MAX := 4.0
## The side point that finds a sideways pipe: 7 px from the center, 6 px
## above the feet (the original's side points, $00:E830).
const SIDE_POINT := Vector2(7.0, -6.0)

## -1 when not in a pipe.
var action: int = -1
## The door tile the capybara went in at (to find which pipe it was).
var door_cell := Vector2i(-1, -1)
## Says if the pipe door at a cell (with the capybara at an x) leads anywhere;
## pipes that lead nowhere cannot be entered. Unset: every pipe can.
var leads_somewhere: Callable
var timer: int = 0
## Runs instead of `entered` once the capybara is in (a block rule's "enter
## like a pipe": the rest of its actions), then clears itself.
var then := Callable()


func is_active() -> bool:
	return action >= 0


func is_entering() -> bool:
	return action >= 0 and action < EXIT


## Checks the pipe ends the capybara touches (ROM $00:F3C4, $00:F3E9): down
## on top of a vertical pipe end, up under one (head against it), or toward a
## sideways mouth while standing next to it. `on_floor` is the frame's
## starting ground state, like the original's copy of $72 taken before the
## block pass (TempPlayerAir, `$00:E938`): standing on a solid sprite (a key)
## counts, so a mouth one tile up can be entered from on top of a key.
func try_enter(capybara: Capybara, input: PlayerInput, level: AsciiLevel, on_floor: bool) -> bool:
	if level == null:
		return false
	var feet := capybara.global_position
	if input.down_held and on_floor:
		var cell := level.cell_at(feet + Vector2(0, 1))
		if level.is_pipe_door(cell, true) and _centered(level, cell, feet.x) and _leads(cell, feet.x):
			door_cell = cell
			_start(capybara, DOWN, ENTER_VERTICAL)
			return true
	if input.up_held:
		var head := feet + Vector2(0, -capybara.body_size().y - 1.0)
		var cell := level.cell_at(head)
		if level.is_pipe_door(cell, true) and _centered(level, cell, feet.x) and _leads(cell, feet.x):
			door_cell = cell
			_start(capybara, UP, ENTER_VERTICAL)
			return true
	if input.direction != 0 and on_floor:
		var dir := input.direction
		var cell := level.cell_at(feet + Vector2(SIDE_POINT.x * dir, SIDE_POINT.y))
		if level.is_pipe_door(cell, false) and _leads(cell, feet.x):
			door_cell = cell
			# Frames: twice the distance to the next tile edge, plus 32
			# ($00:F3D3, with the left edge of the 16 px body).
			var left := int(floor(feet.x - 8.0))
			var into := (left if dir < 0 else -left) & 0x0F
			_start(capybara, LEFT if dir < 0 else RIGHT, into * 2 + 0x20)
			return true
	return false


func _leads(cell: Vector2i, x: float) -> bool:
	return not leads_somewhere.is_valid() or leads_somewhere.call(cell, x)


## Goes into the block at `cell` like into a pipe going `dir` (LEFT, RIGHT,
## UP, DOWN), wherever the capybara stands (a block rule's action).
func enter_block(capybara: Capybara, cell: Vector2i, dir: int) -> void:
	door_cell = cell
	_start(capybara, dir, ENTER_VERTICAL)


## Leaves the pipe at once (restart, death).
func cancel(capybara: Capybara) -> void:
	then = Callable()
	if is_entering():
		WorldClock.freeze_frames = 0
	action = -1
	capybara.z_index = 0
	capybara.visible = true


## Comes out of a pipe at `feet` (ROM $00:A740): `entrance_type` 1-4 as in the
## level header (1 left, 2 right, 3 up, 4 down).
func start_exit(capybara: Capybara, entrance_type: int) -> void:
	var exit_action := entrance_type + 3
	var frames := EXIT_SIDEWAYS
	if exit_action & 3 == UP:
		frames = EXIT_UP
	elif exit_action & 3 == DOWN:
		frames = EXIT_DOWN_BIG if capybara.is_big() else EXIT_DOWN_SMALL
	_start(capybara, exit_action, frames)


func _start(capybara: Capybara, new_action: int, frames: int) -> void:
	action = new_action
	timer = frames
	capybara.x_raw = 0
	capybara.y_speed = 0.0
	capybara.is_spinning = false
	capybara.z_index = -1  # Behind the level, inside the pipe.
	if new_action < EXIT:
		WorldClock.freeze_frames = frames + 1  # Sprites stop (ROM $9D at $00:F414).
	if new_action & 3 in [LEFT, RIGHT]:
		capybara.facing = 1 if new_action & 3 == RIGHT else -1


## One frame in the pipe (ROM $00:D235-D278): when the timer is already out it
## ends, otherwise it counts down and moves.
func step(capybara: Capybara) -> void:
	if timer == 0:
		var going_in := is_entering()
		var done := action
		action = -1
		capybara.z_index = 0
		if going_in:
			WorldClock.freeze_frames = 0
			capybara.visible = false
			if then.is_valid():
				var rest := then
				then = Callable()
				capybara.visible = true
				rest.call()
			else:
				entered.emit(done)
		else:
			_settle(capybara)
		return
	timer -= 1
	var dir := action & 3
	var move := Vector2(SPEED_X[dir], SPEED_Y[dir]) / PlayerPhysics.SUBPIXELS_PER_PIXEL
	capybara.global_position += move
	# What it carries goes through the pipe with it, like in the original.
	for held: PillBug in [capybara.carried, capybara.carried_too]:
		if held != null and is_instance_valid(held):
			held.global_position += move
			held.z_index = capybara.z_index
			held.visible = capybara.visible


## Out of a pipe with the feet a little inside a solid tile (the original's
## ground check lifts them onto it): stand on its top.
func _settle(capybara: Capybara) -> void:
	var level := capybara.get_tree().get_first_node_in_group(&"level") as AsciiLevel
	if level == null:
		return
	var cell := level.cell_at(capybara.global_position + Vector2(0, -0.5))
	if AsciiLevel.has_collision(level.solid_tile(cell)):
		capybara.global_position.y = cell.y * AsciiLevel.TILE_SIZE


static func _centered(level: AsciiLevel, cell: Vector2i, center_x: float) -> bool:
	# The middle is the edge between the two door tiles.
	var seam := (cell.x + 1) * AsciiLevel.TILE_SIZE
	if not level.is_pipe_door(cell + Vector2i.RIGHT, true):
		seam = cell.x * AsciiLevel.TILE_SIZE
	var offset := center_x - seam
	return offset >= CENTER_MIN and offset <= CENTER_MAX
