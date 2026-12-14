class_name NoteBounce
extends Node2D
## A block that bounces the capybara (BlockRules action `spring`), in one of
## two ways (the action's `mode`):
## - NOTE, like the original's note block (`BounceBlockSpr` $02:90DE, hit
##   from above): the block sinks and comes back while the capybara is held
##   on it (Y on its top, Y speed 0: $02:913E) for 8 frames, then it gets the
##   launch speed and 2 px up ($02:9168). Holding jump only lowers gravity,
##   which is what makes the bounce higher.
## - BOARD, like the original's springboard (`SpringBoard` $01:E623): the
##   board squashes under the capybara for 16 frames (depth table
##   DATA_01E61A, X speed 0 meanwhile), then launches it; holding jump or
##   spin launches it faster ($80 instead of $B0), spin also spins.
## `value` is the launch speed (note block 96 = $A0, springboard 80 = $B0),
## `limit` the launch while jump or spin is held (0: the same; springboard
## 128 = $80). The cell is an invisible block meanwhile, solid for sprites.

enum { NOTE, BOARD }

## NOTE: the sink speed starts at 64 ($40) and slows by 16 a frame ($02:90CE).
const NOTE_SPEED := 64
const SLOW := 16
const NOTE_FRAMES := 8
## BOARD: the timer set on landing ($1540 = $11), held while it runs.
const BOARD_FRAMES := 16
## BOARD: how deep the capybara stands by timer / 2 (30 - DATA_01E61A).
const BOARD_DEPTH: Array[int] = [0, 3, 6, 6, 6, 4, 2, 1, 0]
## Bounces playing now, by level and cell, so one landing starts one.
static var _active := {}
## The bounce holding each capybara (by instance id): a newer one takes it
## over, so running from one note block onto the next keeps it held there.
static var _holder := {}

var _level: AsciiLevel
var _cell := Vector2i.ZERO
var _capybara: Capybara
var _mode := NOTE
var _speed := NOTE_SPEED
var _frames := NOTE_FRAMES
var _launch := 96
var _high := 0
## How far the block's top is down, in 1/16 px.
var _sub := 0
var _look := Vector2i.ZERO
var _source := 0
var _alt := 0


static func start(level: AsciiLevel, cell: Vector2i, capybara: Capybara, action: Dictionary) -> void:
	var key := "%d %d %d" % [level.get_instance_id(), cell.x, cell.y]
	if _active.has(key) and is_instance_valid(_active[key]):
		return
	var bounce := NoteBounce.new()
	bounce._level = level
	bounce._cell = cell
	bounce._capybara = capybara
	bounce._mode = BOARD if action.get("mode", 0) == BOARD else NOTE
	bounce._frames = BOARD_FRAMES if bounce._mode == BOARD else NOTE_FRAMES
	bounce._launch = action.value
	bounce._high = action.get("limit", 0)
	_active[key] = bounce
	_holder[capybara.get_instance_id()] = bounce
	level.add_child(bounce)


func _ready() -> void:
	# The original runs bounce blocks before the player ($00:C585), so a jump
	# pressed while held works for that frame (pulled back the next one) and
	# one on the launch frame escapes it; a step onto the next block stands.
	# The springboard is a sprite: after the player.
	process_physics_priority = -1 if _mode == NOTE else 1
	position = Vector2(_cell * AsciiLevel.TILE_SIZE)
	reset_physics_interpolation()
	_source = _level.get_cell_source_id(_cell)
	_look = _level.get_cell_atlas_coords(_cell)
	_alt = _level.get_cell_alternative_tile(_cell)
	# Solid for sprites only: the capybara is held anyway, and the original
	# skips the invisible block's sides while a note block bounces ($00:EC6F).
	_level.set_cell(_cell, AsciiLevel.SOURCE_ID, AsciiLevel.HIDDEN_SOLID, AsciiLevel.SPRITE_SOLID_ALT)
	if _mode == NOTE:
		# Like every bounce block, it hits the sprites around it (SprBlkInteract
		# $02:86ED: knocks out what stands on it, quake for items).
		_level.bump_block(_cell, _capybara, false)
	_level.update_internals()


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen():
		return
	if _frames <= 0:
		_finish()  # A frame after the launch, once the capybara is out of the cell.
		return
	_frames -= 1
	if _mode == NOTE:
		_sub += _speed
		_speed -= SLOW
	else:
		_sub = BOARD_DEPTH[(_frames + 1) >> 1] * 16  # The original's timer runs 16..1.
	var top := global_position.y + floorf(_sub / 16.0)
	var c := _capybara
	var mine: bool = is_instance_valid(c) and _holder.get(c.get_instance_id()) == self
	if mine and not c.pipe.is_active():
		c.stand_on(top)
		if _mode == BOARD:
			c.x_raw &= 0xFF  # Only the whole byte ($01:E678).
		if _frames <= 0:
			_throw(c, top)
	if _frames <= 0 and _mode == NOTE:
		_sub = 0  # Back in place (the original puts the tile back now).
	queue_redraw()
	if _frames <= 0 and _mode == BOARD:
		_finish()


func _finish() -> void:
	if is_instance_valid(_capybara) and _holder.get(_capybara.get_instance_id()) == self:
		_holder.erase(_capybara.get_instance_id())
	if _level.get_cell_atlas_coords(_cell) == AsciiLevel.HIDDEN_SOLID:
		_level.set_cell(_cell, _source, _look, _alt)
		_level.update_internals()
	queue_free()


func _throw(c: Capybara, top: float) -> void:
	var spin := _level.rules.is_held(&"spin")
	var held := _high > 0 and (spin or _level.rules.is_held(&"jump"))
	c.y_speed = -(_high if held else _launch)
	c.global_position.y = top - (2.0 if _mode == NOTE else 0.0)
	c.leave_floor()
	if _mode == BOARD and spin:
		c.is_spinning = true


func _draw() -> void:
	var source := _level.tile_set.get_source(_source) as TileSetAtlasSource
	if source == null:
		return
	var size := float(AsciiLevel.TILE_SIZE)
	var down := floorf(_sub / 16.0)
	var region := Rect2(Vector2(_look) * size, Vector2.ONE * size)
	# The note block moves down whole; the board squashes.
	var rect := Rect2(0, down, size, size) if _mode == NOTE else Rect2(0, down, size, size - down)
	draw_texture_rect_region(source.texture, rect, region)
