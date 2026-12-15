class_name AsciiLevel
extends TileMapLayer
## Builds a room from its data (RoomData, read from a level file by
## LevelFormat) and runs its interactive blocks. Tests still describe rooms as
## text maps; each character stands for a block id (BlockIds.LEGEND).
## Legend:
##   `#`  solid ground
##   `B`  solid block (same collision, different color)
##   `=`  one-way platform (can be jumped through from below)
##   `_`  top of raised ground: one-way like `=`, drawn as ground
##   `?`  surprise block with a coin
##   `G`  surprise block with a guava (grow item)
##   `P`  surprise block with a power item: a guava when the capybara is small,
##        a pepper otherwise (like the original's power-up blocks)
##   `K`  surprise block with a kite (the flying power): a guava when small
##   `A`  surprise block with an anteater egg (a 1-up if one is already out)
##   `T`  spinner block: spins (and lets things through) when hit from below,
##        breaks under a spin jump from a big capybara
##   `U`  used (empty) block
##   `o`  coin
##   `S`  capybara spawn point
##   `E`  pill bug enemy spawn point
##   `J`  jabuti (shelled walker) enemy spawn point
##   `p`  pipe (solid)
##   `v`  end of a vertical pipe that can be entered (down from above or up
##        from below, see PipeTravel)
##   `h`  mouth of a sideways pipe that can be entered
##   `V`  block that looks like a spinner and sprouts a vine when hit
##   `w`  vine: climbable, no collision
##   `I`  message block: solid, shows a message when hit from below
##   `/` `\\`  wall-run triangle: a 45 degree ramp at the foot of a wall on its
##        right (`/`) or left (`\\`); see WallRun
##   `1`-`4`  hidden points: touching all four in order pops out a 1-up
##   `t`  block that looks like a spinner but holds a coin: bumps once and is
##        used up (the original's turn blocks with an item, tiles $117-$11D)
##   `D`  big coin (top half; the bottom half is the cell below)
##   `M`  midway tape: checkpoint, and makes a small capybara big
##   `F`  goal tape spawn point (feet at the bottom of the cell)
##   `,`  `;`  `|`  `:`  `(`  `)`  decoration with no collision (ground fill in two shades, posts,
##        the dotted outline of a switch block that is not on, left and right
##        sides of a hill standing in front of another one)
##   anything else is empty space
##
## Block behavior follows the reference game's ROM (see docs/PHYSICS.md,
## "Blocks and items").

## The capybara touched the midway tape.
signal midway_reached
## A message block was hit (after its bump): show its text.
signal message_requested(text: String)
## A block rule sends the capybara to `feet` in room `room` (BlockRules).
signal teleport_requested(room: String, feet: Vector2)
## A block rule ends the level (through its secret exit when `secret`).
signal end_requested(secret: bool)

enum Content { NONE, COIN, GROW, POWER, KITE, VINE, EGG }

## What a block's `content` property (BlockIds.CONTENTS) puts in it.
const CONTENTS := {
	&"base:coin": Content.COIN, &"base:guava": Content.GROW, &"base:pepper": Content.POWER,
	&"base:kite": Content.KITE, &"base:egg": Content.EGG, &"base:vine": Content.VINE,
}

const TILE_SIZE := 16
const GROUND := Vector2i(0, 0)
const BLOCK := Vector2i(1, 0)
const ONE_WAY := Vector2i(2, 0)
const SURPRISE := Vector2i(3, 0)
const USED := Vector2i(4, 0)
const SPINNER := Vector2i(5, 0)
## A spinner while it spins: no collision.
const SPINNING := Vector2i(6, 0)
## Invisible but solid: stands in for a block while its bump animation plays.
const HIDDEN_SOLID := Vector2i(7, 0)
const COIN := Vector2i(8, 0)
const PIPE := Vector2i(9, 0)
const DIRT := Vector2i(10, 0)
const POST := Vector2i(11, 0)
const DOTTED := Vector2i(12, 0)
const BIG_COIN_TOP := Vector2i(13, 0)
const BIG_COIN_BOTTOM := Vector2i(14, 0)
const MIDWAY := Vector2i(15, 0)
## Looks like a spinner, holds an item, bumps like a surprise block.
const DISGUISED := Vector2i(16, 0)
## Top of raised ground: stands on top only, like the original's ledges.
const LEDGE := Vector2i(17, 0)
const HILL_LEFT := Vector2i(18, 0)
const HILL_RIGHT := Vector2i(19, 0)
const DIRT_FRONT := Vector2i(20, 0)
## Pipe ends that can be entered: vertical and sideways.
const PIPE_DOOR_V := Vector2i(21, 0)
const PIPE_DOOR_H := Vector2i(22, 0)
const VINE := Vector2i(23, 0)
const MESSAGE := Vector2i(24, 0)
## Wall-run triangles (ROM tiles $1B4/$1B5, slope types $0E/$0F): rising to
## the right and to the left. No physics shape: WallRun lands the capybara on
## the ramp at its center point, like the original's slope code.
const TRIANGLE_R := Vector2i(25, 0)
const TRIANGLE_L := Vector2i(26, 0)
## Mouths of pipes facing down and facing right (the rim on that side).
const PIPE_DOOR_DOWN := Vector2i(27, 0)
const PIPE_DOOR_RIGHT := Vector2i(28, 0)
## Solid earth under a ground top (terrain objects).
const SOIL := Vector2i(29, 0)
## Hazards: spikes are solid and hurt on touch, lava lets the capybara in and
## kills it (EnemyContact.check_hazards).
const SPIKES := Vector2i(30, 0)
const LAVA := Vector2i(31, 0)
const ATLAS_SIZE := 32
## Blocks drawn with one tile on this layer, and decoration blocks (Decor layer).
const BLOCK_LOOKS := {
	&"base:ground": GROUND, &"base:block": BLOCK, &"base:one_way": ONE_WAY, &"base:ledge": LEDGE,
	&"base:spinner": SPINNER, &"base:used": USED, &"base:coin": COIN, &"base:pipe": PIPE,
	&"base:pipe_door_v": PIPE_DOOR_V, &"base:pipe_door_h": PIPE_DOOR_H, &"base:vine": VINE,
	&"base:pipe_door_down": PIPE_DOOR_DOWN, &"base:pipe_door_right": PIPE_DOOR_RIGHT, &"base:soil": SOIL,
	&"base:spikes": SPIKES, &"base:lava": LAVA,
	&"base:triangle": TRIANGLE_R,
	&"base:big_coin_top": BIG_COIN_TOP, &"base:big_coin_bottom": BIG_COIN_BOTTOM, &"base:midway": MIDWAY,
}
const DECOR_TILES: Array[Vector2i] = [DIRT, POST, DOTTED, DIRT_FRONT, HILL_LEFT, HILL_RIGHT]
const DECOR_LOOKS := {
	&"base:dirt": DIRT, &"base:post": POST, &"base:dotted": DOTTED,
	&"base:dirt_front": DIRT_FRONT, &"base:hill_side": HILL_LEFT,
}
## Tiles that are solid from above only.
const ONE_WAY_TILES: Array[Vector2i] = [ONE_WAY, LEDGE]
## Tiles with no collision: touched (coins, big coins, the midway tape) or
## only drawn. Decoration goes on the Decor layer, the rest on this one.
const PASSABLE: Array[Vector2i] = [
	TRIANGLE_R, TRIANGLE_L, VINE, SPINNING, COIN, LAVA, BIG_COIN_TOP, BIG_COIN_BOTTOM, MIDWAY, DIRT, POST, DOTTED, HILL_LEFT, HILL_RIGHT, DIRT_FRONT
]
const SOURCE_ID := 0
## Collision bits. Tile physics layer 0 holds back everything (bit 1); a drawn
## block that is solid for only one kind of thing (BlockArt solid_player /
## solid_sprites) uses tile physics layer 1 (the capybara) or 2 (sprites).
const PLAYER_ONLY_BIT := 8
const SPRITE_ONLY_BIT := 16
## collision_mask of the capybara and of sprites that collide with blocks.
const PLAYER_MASK := 1 | PLAYER_ONLY_BIT
const SPRITE_MASK := 1 | SPRITE_ONLY_BIT
## Solidity kind -> the tile whose collision it has (see solid_tile()).
const SOLID_LOOKS := {&"solid": BLOCK, &"top": ONE_WAY, &"none": Vector2i(-1, -1)}
## Atlas of the blocks drawn in the level (BlockArt), one row per block.
const DRAWN_SOURCE_ID := 1
## Solid cells the capybara is inside of keep their look but lose their
## collision (this alternative tile) while the original's point rules push it
## out (BlockOverlap).
const GHOST_ALT := 1
## Drawn blocks: the mirrored look (a flipped ramp), and the look worn as
## another block's used block (solid).
const FLIP_ALT := 2
const USED_ALT := 3
const SPRITE_SOLID_ALT := 4  # Invisible block solid for sprites only (NoteBounce).
const BOUNCE_SLOTS := 4
const NO_SLOT := Vector2i(-9999, -9999)

## Frames a spinner block keeps spinning after a hit (ROM $02:8875, 0xFF).
const SPIN_FRAMES := 255
## Bump animation of a hit block (ROM $02:8869 and $02:873A): 8 frames,
## starting at -64 subpx/frame and slowing by 19 each frame ($02:9072).
const BUMP_FRAMES := 8
const QUAKE_FRAMES := 6
## The quake touches sprites while its timer is below 3 (ROM $02:93A3).
const QUAKE_ACTIVE_BELOW := 3
## Quake box: 24 x 24 from 4 px left of / above the block (ROM $02:9663 with
## the tables at $02:9656-9662, quake type 1).
const QUAKE_RECT := Rect2(-4, -4, 24, 24)
const BUMP_START_SPEED := -64
## A foot this far inside a stand-on-top tile still lands on it (ROM $00:EE11).
const LEDGE_LAND_DEPTH := 8.0
## The two foot points sit 3 px either side of the center (ROM $00:E830).
const FOOT_POINT_X := 3.0
const BUMP_DECEL := 19

const PowerItemScript := preload("res://scripts/items/power_item.gd")

## BlockArt.base_slots(), filled on first use.
static var _base_slots: Dictionary = {}

## Rows of the map, top to bottom. Overridden by tests with small maps.
@export var rows: PackedStringArray = []

var spawn_position := Vector2.ZERO
## Where the capybara restarts after touching the midway tape (feet under the
## tape cell), or Vector2.ZERO when the map has no tape.
var midway_position := Vector2.ZERO
## Level bounds in pixels, used to clamp the camera.
var bounds := Rect2()
## The drawn blocks' behavior rules.
var rules: BlockRules

## cell -> 1-4 for the hidden points, and the next one to touch (ROM $1421:
## 0-3; 4 when the 1-up was given).
var _hidden_points: Dictionary = {}
var _next_point := 0
## cell -> message index of the message blocks.
var _messages: Dictionary = {}

## cell -> Content of the surprise blocks that still hold something.
var _contents: Dictionary = {}
## cell -> frames left before a spinning spinner becomes solid again.
var _spin_timers: Dictionary = {}
## The original's four bounce sprite slots, shared by every hit block: a bump
## holds its slot for 8 frames and a spinner until it stops spinning. A hit
## with every slot taken reuses one, cycling through them (ROM `$02:87A4`
## with the index `$18CD`), and a spinner thrown out of its slot turns solid
## at once (`$02:87B6`): with four spinners going, a fifth stops the first
## (the "turn block zip"). A bump thrown out keeps its invisible solid tile.
var _slots: Array[Vector2i] = []
var _slot_index := 0
var _ghosts: Array[Vector2i] = []
## Block quakes that bump items on top of a hit or broken block: cell -> frames
## left (ROM quake sprite, timer $18F8 = 6 at $02:8731).
var _quakes: Dictionary = {}
## cell -> {frame, after} for blocks playing their bump animation.
var _bumps: Dictionary = {}
## Parent of the items, coin pops and debris the blocks spawn; cleared by build().
var _effects: Node2D
## Decoration tiles (no collision), drawn behind this layer.
var _decor: TileMapLayer
## Drawn blocks: id -> atlas coords, id -> acts-like block; cell -> {tile:
## the acts-like tile under the drawn look (what tile_at() answers), coords,
## alt} for cells placed with a drawn block.
var _drawn: Dictionary = {}
var _drawn_acts: Dictionary = {}
var _drawn_cells: Dictionary = {}
## Drawn block id -> atlas coords of the look it takes once used.
var _drawn_used: Dictionary = {}
## Drawn block id -> BlockArt.mask() for blocks with pixel_hitbox.
var _drawn_masks: Dictionary = {}
## Drawn block id -> [capybara tile, sprite tile] for solidity checks, when
## they differ from its acts-like tile.
var _drawn_solid: Dictionary = {}


func _init() -> void:
	rules = BlockRules.new(self)


func _ready() -> void:
	add_to_group(&"level")
	if tile_set == null:
		tile_set = create_tile_set()
	_ensure_effects()
	if not rows.is_empty():
		build(rows)


## Builds the room from a text map (legend in BlockIds). Tests use this.
func build(map_rows: PackedStringArray) -> void:
	load_room(RoomData.from_ascii(map_rows))


## Builds the playable room from its data: blocks and the capybara's entrance.
## Sprites are placed by whoever runs the level (SpriteSpawner).
func load_room(room: RoomData) -> void:
	clear()
	midway_position = Vector2.ZERO
	_contents.clear()
	_hidden_points.clear()
	_next_point = 0
	_messages.clear()
	_drawn_cells.clear()
	_spin_timers.clear()
	_bumps.clear()
	_ghosts.clear()
	_slots.clear()
	_slots.resize(BOUNCE_SLOTS)
	_slots.fill(NO_SLOT)
	_slot_index = 0
	_ensure_effects()
	for child in _effects.get_children():
		child.queue_free()
	_decor.tile_set = tile_set
	_decor.clear()
	spawn_position = room.entrance
	for y in room.height:
		for x in room.width:
			var block := room.block_at(Vector2i(x, y))
			if block != BlockIds.EMPTY:
				_place_block(Vector2i(x, y), block, room.props.get(Vector2i(x, y), {}))
	for object in room.objects:
		var cells := RoomData.object_cells(object)
		for cell: Vector2i in cells:
			refresh_object_cell(cell, cells[cell])
	bounds = Rect2(Vector2.ZERO, Vector2(room.width, room.height) * TILE_SIZE)
	update_internals()
	queue_redraw()


## Redraws one cell after an editor changed it to `block` with `props`
## (EMPTY clears it).
## The level's palettes and drawn blocks. The game's own tiles are recolored
## with the palettes (BlockArt.DEFAULT_COLORS says which color is which slot);
## blocks drawn in the level (LevelData.blocks) each get a tile in a second
## atlas, animated, with the collision of the block it acts like. Call before
## load_room().
func use_level_art(blocks: Dictionary, palettes: Array[PackedColorArray]) -> void:
	blocks = BlockPresets.with_builtin(blocks)  # Built-in blocks are drawn ones too.
	clear()
	if _decor != null:
		_decor.clear()
	_recolor(palettes)
	if tile_set.has_source(DRAWN_SOURCE_ID):
		tile_set.remove_source(DRAWN_SOURCE_ID)
	_drawn.clear()
	_drawn_acts.clear()
	_drawn_used.clear()
	_drawn_masks.clear()
	_drawn_solid.clear()
	rules.load(blocks)
	if blocks.is_empty():
		return
	var ids: Array = blocks.keys()
	var columns := 1
	for id: StringName in ids:
		columns = maxi(columns, (blocks[id].frames as Array).size())
	var image := Image.create_empty(TILE_SIZE * columns, TILE_SIZE * ids.size(), false, Image.FORMAT_RGBA8)
	for row in ids.size():
		var art := BlockArt.render(blocks[ids[row]], palettes)
		image.blit_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), Vector2i(0, row * TILE_SIZE))
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(image)
	source.texture_region_size = Vector2i(TILE_SIZE, TILE_SIZE)
	tile_set.add_source(source, DRAWN_SOURCE_ID)
	for row in ids.size():
		var block: Dictionary = blocks[ids[row]]
		var coords := Vector2i(0, row)
		source.create_tile(coords)
		var frames: int = (block.frames as Array).size()
		if frames > 1:
			source.set_tile_animation_frames_count(coords, frames)
			for f in frames:
				source.set_tile_animation_frame_duration(coords, f, block.speed / 60.0)
		var acts := look_of(block.acts_like)
		var player := _solid_look(block.get("solid_player", &"acts_like"), acts)
		var sprites := _solid_look(block.get("solid_sprites", &"acts_like"), acts)
		if player != acts or sprites != acts:
			_drawn_solid[ids[row]] = [player, sprites]
		source.create_alternative_tile(coords, GHOST_ALT)
		source.create_alternative_tile(coords, FLIP_ALT)
		source.get_tile_data(coords, FLIP_ALT).flip_h = true
		for alt: int in [0, FLIP_ALT]:
			if player == sprites:
				_set_up_collision(source, coords, player, alt)
			else:
				_set_up_collision(source, coords, player, alt, 1)
				_set_up_collision(source, coords, sprites, alt, 2)
		source.create_alternative_tile(coords, USED_ALT)
		_set_up_collision(source, coords, USED, USED_ALT)
		_drawn[ids[row]] = coords
		_drawn_acts[ids[row]] = block.acts_like
	for id: StringName in ids:
		if blocks[id].get("pixel_hitbox", false):
			_drawn_masks[id] = BlockArt.mask(blocks[id])
		if _drawn.has(blocks[id].get("used", &"")):
			_drawn_used[id] = _drawn[blocks[id].used]


## The drawn blocks' atlas (use_level_art()), or null.
func drawn_texture() -> Texture2D:
	if not tile_set.has_source(DRAWN_SOURCE_ID):
		return null
	return (tile_set.get_source(DRAWN_SOURCE_ID) as TileSetAtlasSource).texture


## A drawn block's first frame in drawn_texture(), or an empty rect.
func drawn_region(id: StringName) -> Rect2:
	if not _drawn.has(id):
		return Rect2()
	return Rect2(_drawn[id] * TILE_SIZE, Vector2.ONE * TILE_SIZE)


## Paints the game's own tiles with `palettes` (from the tile set's original
## image, kept as metadata by create_tile_set()).
func _recolor(palettes: Array[PackedColorArray]) -> void:
	if not tile_set.has_meta(&"base_image"):
		return
	if _base_slots.is_empty():
		_base_slots = BlockArt.base_slots()
	var image: Image = (tile_set.get_meta(&"base_image") as Image).duplicate()
	for y in image.get_height():
		for x in image.get_width():
			var color := image.get_pixel(x, y)
			if color.a == 1.0 and _base_slots.has(color):
				var slot: Vector2i = _base_slots[color]
				image.set_pixel(x, y, palettes[slot.x][slot.y])
	(tile_set.get_source(SOURCE_ID) as TileSetAtlasSource).texture = ImageTexture.create_from_image(image)


## Puts a drawn look over what _place_block() just placed at `cell`.
func _dress(cell: Vector2i, coords: Vector2i, alternative: int) -> void:
	if get_cell_source_id(cell) == SOURCE_ID:
		_drawn_cells[cell] = {"tile": get_cell_atlas_coords(cell), "coords": coords, "alt": alternative}
		set_cell(cell, DRAWN_SOURCE_ID, coords, alternative)
	elif _decor.get_cell_source_id(cell) == SOURCE_ID:
		_drawn_cells[cell] = {"tile": Vector2i(-1, -1), "coords": coords, "alt": alternative, "decor": true}
		_decor.set_cell(cell, DRAWN_SOURCE_ID, coords, alternative)


## The cells where drawn block `id` is placed (and still shows).
func cells_with(id: StringName) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in _drawn_cells:
		if _drawn_cells[cell].get("id", &"") == id:
			cells.append(cell)
	return cells


## The drawn block placed at `cell` while it still shows (not used up), or "".
func drawn_id(cell: Vector2i) -> StringName:
	return _drawn_cells.get(cell, {}).get("id", &"")


## Gives an item (BlockIds.CONTENTS) out of the block at `cell`, as a hit
## surprise block would.
func give_item(cell: Vector2i, item: StringName, hitter: Capybara) -> void:
	_contents[cell] = CONTENTS.get(item, Content.COIN)
	_release_content(cell, hitter)


## Draws one cell of an object (RoomData.object_cells: a block, or [block,
## properties]).
func refresh_object_cell(cell: Vector2i, value: Variant) -> void:
	if value is Array:
		refresh_cell(cell, value[0], value[1], false)
	else:
		refresh_cell(cell, value, {}, false)


func refresh_cell(cell: Vector2i, block: StringName, props: Dictionary = {}, update := true) -> void:
	erase_cell(cell)
	_decor.erase_cell(cell)
	_drawn_cells.erase(cell)
	_contents.erase(cell)
	_hidden_points.erase(cell)
	_messages.erase(cell)
	if block == BlockIds.EMPTY:
		_bumps.erase(cell)
	else:
		_place_block(cell, block, props)
		if _bumps.has(cell):  # Still bouncing: the new block shows once it lands.
			_bumps[cell].after = _drawn_cells[cell].tile if _drawn_cells.has(cell) else get_cell_atlas_coords(cell)
			set_cell(cell, SOURCE_ID, HIDDEN_SOLID)
	if update:
		update_internals()


## The tile a block with `props` is drawn with, or (-1, -1) for blocks with
## no look (hidden points). Editors use it for their palettes.
static func look_of(block: StringName, props: Dictionary = {}) -> Vector2i:
	var flip: bool = props.get("flip", false)
	match block:
		&"base:surprise":
			return SURPRISE
		&"base:spinner":
			return SPINNER
		&"base:message":
			return MESSAGE
		&"base:triangle":
			return TRIANGLE_L if flip else TRIANGLE_R
		&"base:hill_side":
			return HILL_RIGHT if flip else HILL_LEFT
	return BLOCK_LOOKS.get(block, DECOR_LOOKS.get(block, Vector2i(-1, -1)))


func _place_block(cell: Vector2i, block: StringName, props: Dictionary) -> void:
	if _drawn.has(block):
		_place_block(cell, _drawn_acts[block], props)
		_dress(cell, _drawn[block], FLIP_ALT if props.get("flip", false) else 0)
		if _drawn_cells.has(cell):
			_drawn_cells[cell].id = block
		if _drawn_cells.has(cell) and _drawn_used.has(block):
			_drawn_cells[cell].used = _drawn_used[block]
		if _drawn_cells.has(cell) and _drawn_masks.has(block):
			_drawn_cells[cell].mask = _drawn_masks[block]
		return
	var content: Content = CONTENTS.get(props.get("content", &""), Content.NONE)
	match block:
		&"base:surprise":
			_add_surprise(cell, content if content != Content.NONE else Content.COIN)
		&"base:spinner":
			# With an item it bumps like a surprise block (the original's
			# turn blocks with an item, tiles $117-$11D).
			set_cell(cell, SOURCE_ID, SPINNER if content == Content.NONE else DISGUISED)
			if content != Content.NONE:
				_contents[cell] = content
		&"base:message":
			set_cell(cell, SOURCE_ID, MESSAGE)
			_messages[cell] = props.get("text", "")
		&"base:hidden_point":
			_hidden_points[cell] = props.get("number", 1)
		_:
			var look := look_of(block, props)
			if look in DECOR_TILES:
				_decor.set_cell(cell, SOURCE_ID, look)
			elif look != Vector2i(-1, -1):
				set_cell(cell, SOURCE_ID, look)
				if block == &"base:midway":
					midway_position = RoomData.feet_of(cell)


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen():
		return
	rules.tick()
	for cell: Vector2i in _bumps.keys():
		var bump: Dictionary = _bumps[cell]
		bump.frame += 1
		if bump.frame >= BUMP_FRAMES:
			_bumps.erase(cell)
			_show(cell, bump.after)
			if bump.after == MESSAGE:
				message_requested.emit(_messages.get(cell, ""))
	for cell: Vector2i in _quakes.keys():
		_quakes[cell] -= 1
		if _quakes[cell] <= 0:
			_quakes.erase(cell)
		elif _quakes[cell] < QUAKE_ACTIVE_BELOW:
			_quake_items(cell)
	for cell: Vector2i in _spin_timers.keys():
		_spin_timers[cell] -= 1
		if _spin_timers[cell] <= 0:
			_spin_timers.erase(cell)
			_show(cell, SPINNER)
	for i in _slots.size():
		if not _bumps.has(_slots[i]) and not _spin_timers.has(_slots[i]):
			_slots[i] = NO_SLOT
	queue_redraw()  # Also on the frame the last bump ends, or its look lingers.


## Tile kind at a cell (atlas coordinates), or Vector2i(-1, -1) when empty.
func tile_at(cell: Vector2i) -> Vector2i:
	if get_cell_source_id(cell) == DRAWN_SOURCE_ID:
		return _drawn_cells[cell].tile if _drawn_cells.has(cell) else Vector2i(-1, -1)
	return get_cell_atlas_coords(cell)


## The tile whose collision holds back the capybara (`for_player`) or sprites
## at `cell`: tile_at(), or BLOCK / ONE_WAY / none for a drawn block solid in
## its own way for that kind of thing.
func solid_tile(cell: Vector2i, for_player := true) -> Vector2i:
	var tile := tile_at(cell)
	if for_player and get_cell_alternative_tile(cell) == SPRITE_SOLID_ALT:
		return Vector2i(-1, -1)  # A bouncing note block (NoteBounce).
	if get_cell_source_id(cell) != DRAWN_SOURCE_ID or not _drawn_cells.has(cell):
		return tile
	var looks: Array = _drawn_solid.get(_drawn_cells[cell].get("id", &""), [])
	if looks.is_empty() or _drawn_cells[cell].tile != tile:
		return tile
	return looks[0 if for_player else 1]


static func _solid_look(kind: StringName, acts: Vector2i) -> Vector2i:
	return SOLID_LOOKS.get(kind, acts)


## Shows `tile` at `cell` (GHOST_ALT: without collision), in the cell's drawn
## look while the tile is still the one the drawn block was placed as.
func _show(cell: Vector2i, tile: Vector2i, ghost := false) -> void:
	var drawn: Dictionary = _drawn_cells.get(cell, {})
	if not drawn.is_empty() and drawn.tile == tile:
		set_cell(cell, DRAWN_SOURCE_ID, drawn.coords, GHOST_ALT if ghost else drawn.alt)
	elif tile == USED and drawn.has("used"):
		# A hit block takes the look its drawn block was given for "used".
		_drawn_cells[cell] = {"tile": USED, "coords": drawn.used, "alt": USED_ALT}
		set_cell(cell, DRAWN_SOURCE_ID, drawn.used, GHOST_ALT if ghost else USED_ALT)
	else:
		set_cell(cell, SOURCE_ID, tile, GHOST_ALT if ghost else 0)


func cell_at(global_point: Vector2) -> Vector2i:
	return local_to_map(to_local(global_point))


## What a surprise block still holds.
func content_at(cell: Vector2i) -> Content:
	return _contents.get(cell, Content.NONE)


## True for the enterable end of a vertical (or sideways) pipe.
func is_pipe_door(cell: Vector2i, vertical: bool) -> bool:
	return tile_at(cell) in ([PIPE_DOOR_V, PIPE_DOOR_DOWN] if vertical else [PIPE_DOOR_H, PIPE_DOOR_RIGHT])


## True for tiles whose hit from below does something.
func is_hittable(cell: Vector2i) -> bool:
	return tile_at(cell) in [SURPRISE, SPINNER, DISGUISED, MESSAGE] and not _bumps.has(cell)


## True for tiles that block movement (fully or from above only).
static func has_collision(tile: Vector2i) -> bool:
	return tile != Vector2i(-1, -1) and tile not in PASSABLE


## The capybara's head hit the block at `cell` while rising. Returns true when
## the block reacted (bumped).
func hit_from_below(cell: Vector2i, hitter: Capybara) -> bool:
	rules.bump(cell, hitter)
	if not is_hittable(cell):
		return false
	match tile_at(cell):
		SURPRISE, DISGUISED:
			_start_bump(cell, USED)
			_release_content(cell, hitter)
		SPINNER:
			_start_bump(cell, SPINNING)
			_spin_timers[cell] = SPIN_FRAMES
		MESSAGE:
			_start_bump(cell, MESSAGE)
	_bump_things_on_top(cell, hitter)
	_quakes[cell] = QUAKE_FRAMES
	return true


## Breaks a spinner block (spin jump from a big capybara). Returns true if it
## broke. Like a hit from below it shakes what stands next to it (ROM $02:877C).
func break_block(cell: Vector2i) -> bool:
	if tile_at(cell) != SPINNER:
		return false
	shatter(cell)
	return true


## Shatters whatever block is at `cell`, like a broken spinner block (a
## block rule's action). Returns false for an empty cell.
func shatter(cell: Vector2i) -> bool:
	if tile_at(cell) == Vector2i(-1, -1) or _bumps.has(cell):
		return false
	_quakes[cell] = QUAKE_FRAMES
	_bump_enemies_on_top(cell, _player_x(cell))
	erase_cell(cell)
	_drawn_cells.erase(cell)
	update_internals()
	var debris := BlockDebris.new()
	_effects.add_child(debris)
	debris.position = _cell_center(cell)
	debris.reset_physics_interpolation()
	return true


## Plays the bump of a block hit from below at `cell` (a block rule's
## action): it bounces, then shows again; what stands on it is knocked.
func bump_block(cell: Vector2i, hitter: Capybara, animate := true) -> void:
	var tile := tile_at(cell)
	if tile == Vector2i(-1, -1) or _bumps.has(cell):
		return
	if animate:  # Else only the hit (a note block landed on, NoteBounce).
		_start_bump(cell, tile)
	_bump_things_on_top(cell, hitter)
	_quakes[cell] = QUAKE_FRAMES


## True for a cell inside the room with no block on the level layer.
func is_free_cell(cell: Vector2i) -> bool:
	var inside := bounds.has_point((Vector2(cell) + Vector2(0.5, 0.5)) * TILE_SIZE)
	return inside and tile_at(cell) == Vector2i(-1, -1)


## Removes every coin tile touching `rect` (global coordinates) and returns how many.
func collect_coins(rect: Rect2) -> int:
	var first := cell_at(rect.position)
	var last := cell_at(rect.end - Vector2(0.01, 0.01))
	var count := 0
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			if tile_at(cell) == COIN and _touches_pixels(rect, cell):
				erase_cell(cell)
				count += 1
	return count


## True when `rect` (global coordinates) overlaps a cell showing `tile`.
func touches_tile(rect: Rect2, tile: Vector2i) -> bool:
	var first := cell_at(rect.position)
	var last := cell_at(rect.end - Vector2(0.01, 0.01))
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			if tile_at(Vector2i(x, y)) == tile and _touches_pixels(rect, Vector2i(x, y)):
				return true
	return false


## False when the drawn block at `cell` limits its touch to its drawn pixels
## (BlockArt pixel_hitbox) and `rect` misses them all.
func _touches_pixels(rect: Rect2, cell: Vector2i) -> bool:
	var drawn: Dictionary = _drawn_cells.get(cell, {})
	if not drawn.has("mask") or get_cell_source_id(cell) != DRAWN_SOURCE_ID:
		return true
	var origin := Vector2(cell * TILE_SIZE)
	var area := rect.intersection(Rect2(origin, Vector2.ONE * TILE_SIZE))
	if not area.has_area() and not rect.intersects(Rect2(origin, Vector2.ONE * TILE_SIZE), true):
		return false
	var first := Vector2i((area.position - origin).floor()).clamp(Vector2i.ZERO, Vector2i.ONE * (TILE_SIZE - 1))
	var last := Vector2i((area.end - origin).ceil()).clamp(Vector2i.ONE, Vector2i.ONE * TILE_SIZE)
	var mask: PackedByteArray = drawn.mask
	var flip: bool = get_cell_alternative_tile(cell) == FLIP_ALT
	for y in range(first.y, maxi(last.y, first.y + 1)):
		for x in range(first.x, maxi(last.x, first.x + 1)):
			if mask[y * TILE_SIZE + (TILE_SIZE - 1 - x if flip else x)] == 1:
				return true
	return false


## Feet y after the original's landing rule for stand-on-top tiles: a foot
## point (3 px either side of the center, ROM $00:E830) less than 8 px inside
## one lands on its top (ROM $00:EDF7-EE3A). Returns `feet.y` otherwise.
func ledge_landing_y(feet: Vector2) -> float:
	var top := floorf((feet.y - 0.01) / TILE_SIZE) * TILE_SIZE
	var depth := feet.y - top
	if depth <= 0.0 or depth >= LEDGE_LAND_DEPTH:
		return feet.y
	for dx in [-FOOT_POINT_X, FOOT_POINT_X]:
		if solid_tile(cell_at(Vector2(feet.x + dx, feet.y - 0.01))) in ONE_WAY_TILES:
			return top
	return feet.y


## After the checkpoint the tape is gone for good (ROM $0D:ExtOBJMidwayTape
## skips it when the midway flag is set).
func erase_midway_tape() -> void:
	for cell in get_used_cells_by_id(SOURCE_ID, MIDWAY):
		erase_cell(cell)


## Removes the big coins touching `rect` (global coordinates) and returns how
## many; touching the midway tape removes it and emits midway_reached. Both
## are tiles in the original too (ROM $00:F2D8 tape $38, $00:F332 big coin
## $2D/$2E: both halves become air).
func collect_specials(rect: Rect2) -> int:
	var first := cell_at(rect.position)
	var last := cell_at(rect.end - Vector2(0.01, 0.01))
	var big_coins := 0
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			match tile_at(cell):
				BIG_COIN_TOP:
					erase_cell(cell)
					erase_cell(cell + Vector2i.DOWN)
					big_coins += 1
				BIG_COIN_BOTTOM:
					erase_cell(cell)
					erase_cell(cell + Vector2i.UP)
					big_coins += 1
				MIDWAY:
					erase_cell(cell)
					midway_reached.emit()
	return big_coins


## The capybara's center point touched `point` (ROM NormalCollision,
## only interaction point 0 runs the page 0 blocks, $00:F28C).
func touch_center_point(point: Vector2) -> void:
	var cell := cell_at(point)
	if _hidden_points.has(cell):
		_touch_hidden_point(_hidden_points[cell])


## Vertical offset of a block's bump animation in pixels (0 when not bumping).
func bump_offset(cell: Vector2i) -> float:
	if not _bumps.has(cell):
		return 0.0
	var frame: int = _bumps[cell].frame
	var offset := 0
	var speed := BUMP_START_SPEED
	for i in frame + 1:
		offset += speed
		speed += BUMP_DECEL
	return mini(offset, 0) / PlayerPhysics.SUBPIXELS_PER_PIXEL


func _add_surprise(cell: Vector2i, content: Content) -> void:
	set_cell(cell, SOURCE_ID, SURPRISE)
	_contents[cell] = content


func _start_bump(cell: Vector2i, after: Vector2i) -> void:
	_take_slot(cell)
	var drawn := get_cell_source_id(cell) == DRAWN_SOURCE_ID
	_bumps[cell] = {"frame": 0, "after": after, "look": get_cell_atlas_coords(cell), "source": DRAWN_SOURCE_ID if drawn else SOURCE_ID}
	# Every bouncing block is an invisible solid one until the bounce ends, a
	# spinner too (ROM `$02:9082` InvisSldFromBncSpr; it lets things through
	# from the last bounce frame, `$02:9090`).
	set_cell(cell, SOURCE_ID, HIDDEN_SOLID)
	update_internals()
	queue_redraw()


## Puts a new bump in a free bounce slot (the highest one, ROM `$02:87A4`),
## or else throws out the slot after the last one reused.
func _take_slot(cell: Vector2i) -> void:
	if _slots.size() != BOUNCE_SLOTS:
		_slots.resize(BOUNCE_SLOTS)
		_slots.fill(NO_SLOT)
	for i in range(BOUNCE_SLOTS - 1, -1, -1):
		if _slots[i] == NO_SLOT:
			_slots[i] = cell
			return
	_slot_index -= 1
	if _slot_index < 0:
		_slot_index = BOUNCE_SLOTS - 1
	var old := _slots[_slot_index]
	_bumps.erase(old)
	if _spin_timers.has(old):
		_spin_timers.erase(old)
		_show(old, SPINNER)
		update_internals()
	_slots[_slot_index] = cell


func _release_content(cell: Vector2i, hitter: Capybara) -> void:
	var content: Content = _contents.get(cell, Content.NONE)
	_contents.erase(cell)
	match content:
		Content.COIN:
			_give_coin(hitter, cell)
		Content.EGG:
			var egg := AnteaterEgg.new()
			_effects.add_child(egg)
			egg.launch(_cell_center(cell) + Vector2(0, TILE_SIZE / 2.0))
		Content.VINE:
			var vine := VineSprout.new()
			_effects.add_child(vine)
			vine.start(cell)
		Content.GROW, Content.POWER, Content.KITE:
			var kind: int = PowerItemScript.Kind.GUAVA
			if content != Content.GROW and hitter.power != Capybara.Power.SMALL:
				kind = PowerItemScript.Kind.KITE if content == Content.KITE else PowerItemScript.Kind.PEPPER
			var item: PowerItem = PowerItemScript.new()
			item.kind = kind
			_effects.add_child(item)
			var bottom := _cell_center(cell) + Vector2(0, TILE_SIZE / 2.0)
			if kind == PowerItemScript.Kind.KITE:
				item.launch_kite(bottom)
			else:
				item.emerge(bottom)


## Adds a moving object (such as a mount carried through a pipe) to the level.
func add_effect(node: Node2D) -> void:
	_effects.add_child(node)




## A growing vine left a vine tile here (ROM Map16TileGenerate 3).
func grow_vine(cell: Vector2i) -> void:
	if tile_at(cell) == Vector2i(-1, -1):
		set_cell(cell, SOURCE_ID, VINE)


func is_vine(point: Vector2) -> bool:
	return tile_at(cell_at(point)) == VINE


## Any block a sprite (or the capybara) can touch at `point`, one-way tops
## included.
func is_block(point: Vector2, for_player := false) -> bool:
	return has_collision(solid_tile(cell_at(point), for_player))


## The wall side of the triangle at `point`: 1 (wall on the right), -1 (on
## the left) or 0 (no triangle there).
func triangle_side(point: Vector2) -> int:
	match tile_at(cell_at(point)):
		TRIANGLE_R:
			return 1
		TRIANGLE_L:
			return -1
	return 0


## Y of the triangle's surface above the cell column at `x`, for the triangle
## in `cell` (ROM SlopeHeights types $0E/$0F: 15 - x and x in the block).
func triangle_surface(cell: Vector2i, x: float) -> float:
	var in_block := int(floor(x)) - cell.x * TILE_SIZE
	var height := TILE_SIZE - 1 - in_block if triangle_side(_cell_center(cell)) > 0 else in_block
	return cell.y * TILE_SIZE + height


## Turns off the collision of exactly these cells (see GHOST_ALT); cells that
## changed tile since keep their new one.
func set_ghosts(cells: Array[Vector2i]) -> void:
	if cells.is_empty() and _ghosts.is_empty():
		return
	for cell in _ghosts:
		if cell not in cells and get_cell_alternative_tile(cell) == GHOST_ALT:
			_show(cell, tile_at(cell))
	var changed := cells != _ghosts
	for cell in cells:
		if get_cell_alternative_tile(cell) != GHOST_ALT:
			_show(cell, tile_at(cell), true)
			changed = true
	_ghosts = cells.duplicate()
	if changed:
		update_internals()


func is_solid(point: Vector2, for_player := false) -> bool:
	var tile := solid_tile(cell_at(point), for_player)
	return has_collision(tile) and tile not in ONE_WAY_TILES


## Hidden 1-up points (ROM $00:F28C-F2BF): touching point n when n is the next
## one moves on; touching any other but the last one touched starts over. The
## fourth pops out a 1-up from the capybara (ROM $03:C2D9).
func _touch_hidden_point(n: int) -> void:
	var index := n - 1
	if index == _next_point:
		_next_point += 1
		if _next_point == 4:
			_pop_one_up()
	elif index + 1 != _next_point and _next_point < 4:
		_next_point = 0


func _pop_one_up() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Capybara
	if player == null:
		return
	var item: PowerItem = PowerItemScript.new()
	item.kind = PowerItemScript.Kind.ONE_UP
	_effects.add_child(item)
	# The 1-up takes the capybara's position ($94/$96: its 16 x 16 tile has its
	# bottom 16 px above the feet) and walks the way it moves.
	item.pop_up(player.global_position + Vector2(0, -16), -1 if player.x_speed < 0.0 else 1, PowerItem.ONE_UP_DELAY)


func _give_coin(hitter: Capybara, cell: Vector2i) -> void:
	hitter.add_coin()
	var pop := CoinPop.new()
	_effects.add_child(pop)
	pop.position = _cell_center(cell) + Vector2(0, -TILE_SIZE)
	pop.reset_physics_interpolation()


## A bumped block knocks out enemies on it and collects a coin right above it.
func _bump_things_on_top(cell: Vector2i, hitter: Capybara) -> void:
	var above := cell + Vector2i.UP
	if tile_at(above) == COIN:
		erase_cell(above)
		_give_coin(hitter, above)
	_bump_enemies_on_top(cell, hitter.global_position.x)


func _bump_enemies_on_top(cell: Vector2i, hitter_x: float) -> void:
	var center := _cell_center(cell)
	var top := center.y - TILE_SIZE / 2.0
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var bug := node as PillBug
		if bug == null or bug.mode in [PillBug.Mode.DEAD, PillBug.Mode.CARRIED]:
			continue
		var feet := bug.global_position
		var reach := (TILE_SIZE + PillBug.SIZE.x) / 2.0
		if absf(feet.y - top) <= 2.0 and absf(feet.x - center.x) < reach and bug.is_bumpable():
			bug.bump_from_below(hitter_x)


## Sprites touching the quake box are hit, items hop away (ROM $02:9404, $02:94A2).
func _quake_items(cell: Vector2i) -> void:
	var box := Rect2(map_to_local(cell) - Vector2(TILE_SIZE, TILE_SIZE) / 2.0 + QUAKE_RECT.position, QUAKE_RECT.size)
	box.position = to_global(box.position)
	var hitter_x := _player_x(cell)  # The capybara's position now (ROM $02:94B2).
	for node in get_tree().get_nodes_in_group(&"items"):
		var item := node as PowerItem
		if item != null and box.intersects(item.get_body_rect()):
			item.bump_from_block(hitter_x)
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var bug := node as PillBug  # Not for broken blocks:
		if bug != null and tile_at(cell) != Vector2i(-1, -1) and box.intersects(bug.get_rect()) and bug.is_bumpable():
			bug.bump_from_below(hitter_x)


func _player_x(cell: Vector2i) -> float:
	for node in get_tree().get_nodes_in_group(&"player"):
		return (node as Node2D).global_position.x
	return _cell_center(cell).x


func _cell_center(cell: Vector2i) -> Vector2:
	return to_global(map_to_local(cell))


func _ensure_effects() -> void:
	if _effects != null and is_instance_valid(_effects):
		return
	_effects = Node2D.new()
	_effects.name = "Effects"
	add_child(_effects)
	_decor = TileMapLayer.new()
	_decor.name = "Decor"
	_decor.tile_set = tile_set
	_decor.collision_enabled = false
	_decor.z_index = -1
	add_child(_decor)


## Draws the blocks that are playing their bump animation (their cell is hidden
## meanwhile).
func _draw() -> void:
	if tile_set == null:
		return
	for cell: Vector2i in _bumps:
		var look: Vector2i = _bumps[cell].look
		var source := tile_set.get_source(_bumps[cell].source) as TileSetAtlasSource
		var rect := Rect2(map_to_local(cell) - Vector2.ONE * TILE_SIZE / 2.0 + Vector2(0, bump_offset(cell)), Vector2.ONE * TILE_SIZE)
		draw_texture_rect_region(source.texture, rect, Rect2(look * TILE_SIZE, Vector2.ONE * TILE_SIZE))


## Creates a placeholder tile set with flat colors and collision shapes.
static func create_tile_set() -> TileSet:
	var tiles := TileSet.new()
	tiles.tile_size = Vector2i(TILE_SIZE, TILE_SIZE)
	tiles.add_physics_layer()
	tiles.add_physics_layer()
	tiles.set_physics_layer_collision_layer(1, PLAYER_ONLY_BIT)
	tiles.add_physics_layer()
	tiles.set_physics_layer_collision_layer(2, SPRITE_ONLY_BIT)
	for layer in 3:
		tiles.set_physics_layer_collision_mask(layer, 0)

	var image := Image.create_empty(TILE_SIZE * ATLAS_SIZE, TILE_SIZE, false, Image.FORMAT_RGBA8)
	_paint_tile(image, GROUND, Color("#6b4f2f"), Color("#5fae4e"))
	_paint_tile(image, BLOCK, Color("#c9853a"), Color("#e0a35e"))
	_paint_tile(image, ONE_WAY, Color(0, 0, 0, 0), Color("#d9c28a"))
	_paint_surprise(image)
	_paint_tile(image, USED, Color("#7d5a3c"), Color("#8f6a4a"))
	_paint_spinner(image, SPINNER, false)
	_paint_spinner(image, SPINNING, true)
	_paint_coin(image)
	_paint_tile(image, PIPE, Color("#3c9b4a"), Color("#6fd17a"))
	_paint_tile(image, DIRT, Color("#4a3826"), Color("#4a3826"))
	_paint_vine(image)
	for x in TILE_SIZE:
		var rise := TILE_SIZE - 1 - x
		image.fill_rect(Rect2i(TRIANGLE_R * TILE_SIZE + Vector2i(x, rise), Vector2i(1, TILE_SIZE - rise)), Color("#8a5fb0"))
		image.fill_rect(Rect2i(TRIANGLE_L * TILE_SIZE + Vector2i(x, x), Vector2i(1, TILE_SIZE - x)), Color("#8a5fb0"))
	_paint_tile(image, MESSAGE, Color("#3d6fb8"), Color("#6f9be0"))
	image.fill_rect(Rect2i(MESSAGE * TILE_SIZE + Vector2i(4, 6), Vector2i(8, 6)), Color("#f2efe4"))
	image.fill_rect(Rect2i(MESSAGE * TILE_SIZE + Vector2i(5, 12), Vector2i(2, 2)), Color("#f2efe4"))
	# Enterable pipe ends: a darker rim on the open side.
	_paint_tile(image, PIPE_DOOR_V, Color("#3c9b4a"), Color("#2d6e36"))
	_paint_tile(image, PIPE_DOOR_H, Color("#3c9b4a"), Color("#6fd17a"))
	image.fill_rect(Rect2i(PIPE_DOOR_H * TILE_SIZE, Vector2i(4, TILE_SIZE)), Color("#2d6e36"))
	_paint_tile(image, PIPE_DOOR_DOWN, Color("#3c9b4a"), Color("#6fd17a"))
	image.fill_rect(Rect2i(PIPE_DOOR_DOWN * TILE_SIZE + Vector2i(0, TILE_SIZE - 4), Vector2i(TILE_SIZE, 4)), Color("#2d6e36"))
	_paint_tile(image, PIPE_DOOR_RIGHT, Color("#3c9b4a"), Color("#6fd17a"))
	image.fill_rect(Rect2i(PIPE_DOOR_RIGHT * TILE_SIZE + Vector2i(TILE_SIZE - 4, 0), Vector2i(4, TILE_SIZE)), Color("#2d6e36"))
	for i in range(0, TILE_SIZE, 2):
		for edge: Vector2i in [Vector2i(i, 0), Vector2i(i, TILE_SIZE - 1), Vector2i(0, i), Vector2i(TILE_SIZE - 1, i)]:
			image.set_pixelv(DOTTED * TILE_SIZE + edge, Color("#e6d36a"))
	_paint_post(image)
	_paint_big_coin(image)
	_paint_tile(image, MIDWAY, Color(0, 0, 0, 0), Color(0, 0, 0, 0))
	image.fill_rect(Rect2i(MIDWAY * TILE_SIZE + Vector2i(0, 6), Vector2i(TILE_SIZE, 3)), Color("#e8e2d0"))
	_paint_spinner(image, DISGUISED, false)
	_paint_tile(image, LEDGE, Color("#4a3826"), Color("#5fae4e"))
	_paint_tile(image, DIRT_FRONT, Color("#5a4530"), Color("#5a4530"))
	_paint_tile(image, SOIL, Color("#6b4f2f"), Color("#6b4f2f"))
	_paint_hazards(image)
	# A hill in front of another: a lighter fill with an outlined side.
	for side: Vector2i in [HILL_LEFT, HILL_RIGHT]:
		var origin := side * TILE_SIZE
		image.fill_rect(Rect2i(origin, Vector2i(TILE_SIZE, TILE_SIZE)), Color("#4a3826"))
		var edge_x := 0 if side == HILL_LEFT else TILE_SIZE - 3
		image.fill_rect(Rect2i(origin + Vector2i(edge_x, 0), Vector2i(3, TILE_SIZE)), Color("#2e2218"))

	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(image)
	source.texture_region_size = Vector2i(TILE_SIZE, TILE_SIZE)
	tiles.add_source(source, SOURCE_ID)
	tiles.set_meta(&"base_image", image)

	for x in ATLAS_SIZE:
		var coords := Vector2i(x, 0)
		source.create_tile(coords)
		_set_up_collision(source, coords, coords)
		if has_collision(coords) and coords not in ONE_WAY_TILES:
			source.create_alternative_tile(coords, GHOST_ALT)  # Same look, no collision.
	source.create_alternative_tile(HIDDEN_SOLID, SPRITE_SOLID_ALT)
	_set_up_collision(source, HIDDEN_SOLID, HIDDEN_SOLID, SPRITE_SOLID_ALT, 2)
	return tiles


## Gives the tile at `coords` (its `alternative`) the collision of the game's
## tile `like`, on tile physics `layer` (see PLAYER_ONLY_BIT).
static func _set_up_collision(source: TileSetAtlasSource, coords: Vector2i, like: Vector2i, alternative := 0, layer := 0) -> void:
	if like in PASSABLE or like == Vector2i(-1, -1):
		return  # No collision.
	var half := TILE_SIZE / 2.0
	var full_square := PackedVector2Array([
		Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)
	])
	var top_slab := PackedVector2Array([
		Vector2(-half, -half), Vector2(half, -half), Vector2(half, -half + 4), Vector2(-half, -half + 4)
	])
	var data := source.get_tile_data(coords, alternative)
	data.add_collision_polygon(layer)
	data.set_collision_polygon_points(layer, 0, top_slab if like in ONE_WAY_TILES else full_square)
	if like in ONE_WAY_TILES:
		data.set_collision_polygon_one_way(layer, 0, true)


static func _paint_tile(image: Image, coords: Vector2i, fill: Color, top: Color) -> void:
	var origin := coords * TILE_SIZE
	image.fill_rect(Rect2i(origin, Vector2i(TILE_SIZE, TILE_SIZE)), fill)
	image.fill_rect(Rect2i(origin, Vector2i(TILE_SIZE, 4)), top)
	# Thin dark outline so individual tiles are readable.
	var edge := Color(0, 0, 0, 0.25) if fill.a > 0.0 else Color(0, 0, 0, 0)
	image.fill_rect(Rect2i(origin + Vector2i(TILE_SIZE - 1, 0), Vector2i(1, TILE_SIZE)), edge)
	image.fill_rect(Rect2i(origin + Vector2i(0, TILE_SIZE - 1), Vector2i(TILE_SIZE, 1)), edge)


## A leafy vine: a wavy stem with leaves on alternate sides.
static func _paint_vine(image: Image) -> void:
	var origin := VINE * TILE_SIZE
	for y in TILE_SIZE:
		var x := 7 + (1 if (y / 4) % 2 == 0 else 0)
		image.fill_rect(Rect2i(origin + Vector2i(x, y), Vector2i(2, 1)), Color("#3f8f3a"))
	image.fill_rect(Rect2i(origin + Vector2i(3, 3), Vector2i(4, 3)), Color("#6fbf4a"))
	image.fill_rect(Rect2i(origin + Vector2i(10, 10), Vector2i(4, 3)), Color("#6fbf4a"))


## Original look: a teal crate with a leaf mark (not a question mark).
static func _paint_surprise(image: Image) -> void:
	var origin := SURPRISE * TILE_SIZE
	image.fill_rect(Rect2i(origin, Vector2i(TILE_SIZE, TILE_SIZE)), Color("#2f8f83"))
	image.fill_rect(Rect2i(origin + Vector2i(1, 1), Vector2i(TILE_SIZE - 2, TILE_SIZE - 2)), Color("#3fb3a3"))
	var leaf := Color("#f2e8b0")
	for i in 6:
		image.fill_rect(Rect2i(origin + Vector2i(5 + i, 10 - i), Vector2i(2, 2)), leaf)
	image.fill_rect(Rect2i(origin + Vector2i(4, 5), Vector2i(4, 3)), leaf)
	image.fill_rect(Rect2i(origin + Vector2i(8, 9), Vector2i(3, 3)), leaf)
	for corner: Vector2i in [Vector2i(2, 2), Vector2i(13, 2), Vector2i(2, 13), Vector2i(13, 13)]:
		image.set_pixelv(origin + corner, Color("#1e5e56"))


static func _paint_spinner(image: Image, coords: Vector2i, spinning: bool) -> void:
	var origin := coords * TILE_SIZE
	var fill := Color("#d9a441")
	var dark := Color("#9c6f22")
	if spinning:
		# Seen edge-on while it spins.
		image.fill_rect(Rect2i(origin + Vector2i(0, 6), Vector2i(TILE_SIZE, 4)), fill)
		image.fill_rect(Rect2i(origin + Vector2i(0, 9), Vector2i(TILE_SIZE, 1)), dark)
		return
	image.fill_rect(Rect2i(origin, Vector2i(TILE_SIZE, TILE_SIZE)), fill)
	image.fill_rect(Rect2i(origin + Vector2i(0, TILE_SIZE - 1), Vector2i(TILE_SIZE, 1)), dark)
	image.fill_rect(Rect2i(origin + Vector2i(TILE_SIZE - 1, 0), Vector2i(1, TILE_SIZE)), dark)
	# Spiral-like swirl so it reads as "spins".
	image.fill_rect(Rect2i(origin + Vector2i(4, 4), Vector2i(8, 1)), dark)
	image.fill_rect(Rect2i(origin + Vector2i(11, 4), Vector2i(1, 7)), dark)
	image.fill_rect(Rect2i(origin + Vector2i(6, 10), Vector2i(6, 1)), dark)
	image.fill_rect(Rect2i(origin + Vector2i(6, 7), Vector2i(1, 4)), dark)


static func _paint_coin(image: Image) -> void:
	var origin := COIN * TILE_SIZE
	var gold := Color("#f4c542")
	var shade := Color("#c8961e")
	image.fill_rect(Rect2i(origin + Vector2i(5, 2), Vector2i(6, 12)), gold)
	image.fill_rect(Rect2i(origin + Vector2i(4, 4), Vector2i(8, 8)), gold)
	image.fill_rect(Rect2i(origin + Vector2i(7, 5), Vector2i(2, 6)), shade)


## Spikes: a dark base with four pale thorns. Lava: glowing red with a wavy
## yellow surface (original looks).
static func _paint_hazards(image: Image) -> void:
	var origin := SPIKES * TILE_SIZE
	image.fill_rect(Rect2i(origin + Vector2i(0, 12), Vector2i(TILE_SIZE, 4)), Color("#3b3540"))
	for i in 4:
		for row in 10:
			var half := (row + 1) / 4
			image.fill_rect(Rect2i(origin + Vector2i(i * 4 + 2 - half, 2 + row), Vector2i(half * 2 + 1, 1)), Color("#d8d4e0"))
	origin = LAVA * TILE_SIZE
	image.fill_rect(Rect2i(origin + Vector2i(0, 3), Vector2i(TILE_SIZE, TILE_SIZE - 3)), Color("#c8321e"))
	image.fill_rect(Rect2i(origin + Vector2i(0, 9), Vector2i(TILE_SIZE, TILE_SIZE - 9)), Color("#9a2216"))
	for x in TILE_SIZE:
		image.set_pixelv(origin + Vector2i(x, 3 - (1 if (x / 4) % 2 == 0 else 0)), Color("#f2b33a"))
		image.set_pixelv(origin + Vector2i(x, 4), Color("#f2b33a"))


static func _paint_post(image: Image) -> void:
	var origin := POST * TILE_SIZE
	image.fill_rect(Rect2i(origin + Vector2i(5, 0), Vector2i(6, TILE_SIZE)), Color("#8a8f99"))
	image.fill_rect(Rect2i(origin + Vector2i(5, 0), Vector2i(2, TILE_SIZE)), Color("#b9bec8"))


## Big coin: a 16 x 32 seed pod drawn over two cells (original design).
static func _paint_big_coin(image: Image) -> void:
	var gold := Color("#f4c542")
	var shade := Color("#c8961e")
	for half: Vector2i in [BIG_COIN_TOP, BIG_COIN_BOTTOM]:
		var origin := half * TILE_SIZE
		var top := half == BIG_COIN_TOP
		image.fill_rect(Rect2i(origin + Vector2i(3, 4 if top else 0), Vector2i(10, 12 if top else 10)), gold)
		image.fill_rect(Rect2i(origin + Vector2i(5, 2 if top else 10), Vector2i(6, 2)), gold)
		image.fill_rect(Rect2i(origin + Vector2i(7, 6 if top else 0), Vector2i(2, 10 if top else 8)), shade)
