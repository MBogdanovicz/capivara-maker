class_name AsciiLevel
extends TileMapLayer
## Builds a level from a text map and runs its interactive blocks. Used for the
## physics test room until the level editor (roadmap phase 3) exists.
##
## Legend:
##   `#`  solid ground
##   `B`  solid block (same collision, different color)
##   `=`  one-way platform (can be jumped through from below)
##   `?`  surprise block with a coin
##   `G`  surprise block with a guava (grow item)
##   `P`  surprise block with a power item: a guava when the capybara is small,
##        a pepper otherwise (like the original's power-up blocks)
##   `K`  surprise block with a kite (the flying power): a guava when small
##   `T`  spinner block: spins (and lets things through) when hit from below,
##        breaks under a spin jump from a big capybara
##   `U`  used (empty) block
##   `o`  coin
##   `S`  capybara spawn point
##   `E`  pill bug enemy spawn point
##   `J`  jabuti (shelled walker) enemy spawn point
##   anything else is empty space
##
## Block behavior follows the reference game's ROM (see docs/PHYSICS.md,
## "Blocks and items").

enum Content { NONE, COIN, GROW, POWER, KITE }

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
const ATLAS_SIZE := 9
const SOURCE_ID := 0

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
const BUMP_DECEL := 19

const PowerItemScript := preload("res://scripts/items/power_item.gd")

## Rows of the map, top to bottom. Overridden by tests with small maps.
@export var rows: PackedStringArray = []

var spawn_position := Vector2.ZERO
## Feet positions of enemies marked with `E`.
var enemy_spawns: Array[Vector2] = []
## Kind of each enemy in enemy_spawns: &"pill_bug" or &"jabuti".
var enemy_kinds: Array[StringName] = []
## Level bounds in pixels, used to clamp the camera.
var bounds := Rect2()

## cell -> Content of the surprise blocks that still hold something.
var _contents: Dictionary = {}
## cell -> frames left before a spinning spinner becomes solid again.
var _spin_timers: Dictionary = {}
## Block quakes that bump items on top of a hit or broken block: cell -> frames
## left (ROM quake sprite, timer $18F8 = 6 at $02:8731).
var _quakes: Dictionary = {}
## cell -> {frame, after} for blocks playing their bump animation.
var _bumps: Dictionary = {}
## Parent of the items, coin pops and debris the blocks spawn; cleared by build().
var _effects: Node2D


func _ready() -> void:
	add_to_group(&"level")
	if tile_set == null:
		tile_set = create_tile_set()
	_ensure_effects()
	if not rows.is_empty():
		build(rows)


func build(map_rows: PackedStringArray) -> void:
	clear()
	enemy_spawns.clear()
	enemy_kinds.clear()
	_contents.clear()
	_spin_timers.clear()
	_bumps.clear()
	_ensure_effects()
	for child in _effects.get_children():
		child.queue_free()
	var width := 0
	for y in map_rows.size():
		var row := map_rows[y]
		width = maxi(width, row.length())
		for x in row.length():
			var cell := Vector2i(x, y)
			match row[x]:
				"#":
					set_cell(cell, SOURCE_ID, GROUND)
				"B":
					set_cell(cell, SOURCE_ID, BLOCK)
				"=":
					set_cell(cell, SOURCE_ID, ONE_WAY)
				"?":
					_add_surprise(cell, Content.COIN)
				"G":
					_add_surprise(cell, Content.GROW)
				"P":
					_add_surprise(cell, Content.POWER)
				"K":
					_add_surprise(cell, Content.KITE)
				"T":
					set_cell(cell, SOURCE_ID, SPINNER)
				"U":
					set_cell(cell, SOURCE_ID, USED)
				"o":
					set_cell(cell, SOURCE_ID, COIN)
				"E", "J":
					enemy_spawns.append(Vector2(x * TILE_SIZE + TILE_SIZE / 2.0, (y + 1) * TILE_SIZE))
					enemy_kinds.append(&"jabuti" if row[x] == "J" else &"pill_bug")
				"S":
					# Feet at the bottom of the spawn cell.
					spawn_position = Vector2(x * TILE_SIZE + TILE_SIZE / 2.0, (y + 1) * TILE_SIZE)
	bounds = Rect2(Vector2.ZERO, Vector2(width, map_rows.size()) * TILE_SIZE)
	update_internals()
	queue_redraw()


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen():
		return
	for cell: Vector2i in _bumps.keys():
		var bump: Dictionary = _bumps[cell]
		bump.frame += 1
		if bump.frame >= BUMP_FRAMES:
			_bumps.erase(cell)
			set_cell(cell, SOURCE_ID, bump.after)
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
			set_cell(cell, SOURCE_ID, SPINNER)
	if not _bumps.is_empty():
		queue_redraw()


## Tile kind at a cell (atlas coordinates), or Vector2i(-1, -1) when empty.
func tile_at(cell: Vector2i) -> Vector2i:
	return get_cell_atlas_coords(cell)


func cell_at(global_point: Vector2) -> Vector2i:
	return local_to_map(to_local(global_point))


## What a surprise block still holds.
func content_at(cell: Vector2i) -> Content:
	return _contents.get(cell, Content.NONE)


## True for tiles whose hit from below does something.
func is_hittable(cell: Vector2i) -> bool:
	return tile_at(cell) in [SURPRISE, SPINNER] and not _bumps.has(cell)


## The capybara's head hit the block at `cell` while rising. Returns true when
## the block reacted (bumped).
func hit_from_below(cell: Vector2i, hitter: Capybara) -> bool:
	if not is_hittable(cell):
		return false
	match tile_at(cell):
		SURPRISE:
			_start_bump(cell, USED)
			_release_content(cell, hitter)
		SPINNER:
			_start_bump(cell, SPINNING)
			_spin_timers[cell] = SPIN_FRAMES
	_bump_things_on_top(cell, hitter)
	_quakes[cell] = QUAKE_FRAMES
	return true


## Breaks a spinner block (spin jump from a big capybara). Returns true if it
## broke. Like a hit from below it shakes what stands next to it (ROM $02:877C).
func break_block(cell: Vector2i) -> bool:
	if tile_at(cell) != SPINNER:
		return false
	_quakes[cell] = QUAKE_FRAMES
	_bump_enemies_on_top(cell, _player_x(cell))
	erase_cell(cell)
	update_internals()
	var debris := BlockDebris.new()
	_effects.add_child(debris)
	debris.position = _cell_center(cell)
	return true


## Removes every coin tile touching `rect` (global coordinates) and returns how many.
func collect_coins(rect: Rect2) -> int:
	var first := cell_at(rect.position)
	var last := cell_at(rect.end - Vector2(0.01, 0.01))
	var count := 0
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			if tile_at(cell) == COIN:
				erase_cell(cell)
				count += 1
	return count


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
	_bumps[cell] = {"frame": 0, "after": after, "look": tile_at(cell)}
	if after == SPINNING:
		erase_cell(cell)  # A spinner lets things through as soon as it is hit.
	else:
		set_cell(cell, SOURCE_ID, HIDDEN_SOLID)
	update_internals()
	queue_redraw()


func _release_content(cell: Vector2i, hitter: Capybara) -> void:
	var content: Content = _contents.get(cell, Content.NONE)
	_contents.erase(cell)
	match content:
		Content.COIN:
			_give_coin(hitter, cell)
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


func _give_coin(hitter: Capybara, cell: Vector2i) -> void:
	hitter.add_coin()
	var pop := CoinPop.new()
	_effects.add_child(pop)
	pop.position = _cell_center(cell) + Vector2(0, -TILE_SIZE)


## A bumped block knocks out enemies standing on it and collects a coin sitting
## right above it, like the original's bounce blocks.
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
		if absf(feet.y - top) <= 2.0 and absf(feet.x - center.x) < reach:
			bug.bump_from_below(hitter_x)


## Items touching the quake box hop up and away from the capybara (ROM
## $02:9404 -> $02:94A2).
func _quake_items(cell: Vector2i) -> void:
	var box := Rect2(map_to_local(cell) - Vector2(TILE_SIZE, TILE_SIZE) / 2.0 + QUAKE_RECT.position, QUAKE_RECT.size)
	box.position = to_global(box.position)
	# The direction compares with the capybara's position now (ROM $02:94B2).
	var hitter_x := _player_x(cell)
	for node in get_tree().get_nodes_in_group(&"items"):
		var item := node as PowerItem
		if item != null and box.intersects(item.get_body_rect()):
			item.bump_from_block(hitter_x)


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


## Draws the blocks that are playing their bump animation (their cell is hidden
## meanwhile).
func _draw() -> void:
	if tile_set == null:
		return
	var source := tile_set.get_source(SOURCE_ID) as TileSetAtlasSource
	for cell: Vector2i in _bumps:
		var look: Vector2i = _bumps[cell].look
		var rect := Rect2(map_to_local(cell) - Vector2.ONE * TILE_SIZE / 2.0 + Vector2(0, bump_offset(cell)), Vector2.ONE * TILE_SIZE)
		draw_texture_rect_region(source.texture, rect, Rect2(look * TILE_SIZE, Vector2.ONE * TILE_SIZE))


## Creates a placeholder tile set with flat colors and collision shapes.
static func create_tile_set() -> TileSet:
	var tiles := TileSet.new()
	tiles.tile_size = Vector2i(TILE_SIZE, TILE_SIZE)
	tiles.add_physics_layer()

	var image := Image.create_empty(TILE_SIZE * ATLAS_SIZE, TILE_SIZE, false, Image.FORMAT_RGBA8)
	_paint_tile(image, GROUND, Color("#6b4f2f"), Color("#5fae4e"))
	_paint_tile(image, BLOCK, Color("#c9853a"), Color("#e0a35e"))
	_paint_tile(image, ONE_WAY, Color(0, 0, 0, 0), Color("#d9c28a"))
	_paint_surprise(image)
	_paint_tile(image, USED, Color("#7d5a3c"), Color("#8f6a4a"))
	_paint_spinner(image, SPINNER, false)
	_paint_spinner(image, SPINNING, true)
	_paint_coin(image)

	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(image)
	source.texture_region_size = Vector2i(TILE_SIZE, TILE_SIZE)
	tiles.add_source(source, SOURCE_ID)

	var half := TILE_SIZE / 2.0
	var full_square := PackedVector2Array([
		Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)
	])
	var top_slab := PackedVector2Array([
		Vector2(-half, -half), Vector2(half, -half), Vector2(half, -half + 4), Vector2(-half, -half + 4)
	])
	for x in ATLAS_SIZE:
		var coords := Vector2i(x, 0)
		source.create_tile(coords)
		if coords in [SPINNING, COIN]:
			continue  # No collision.
		var data := source.get_tile_data(coords, 0)
		data.add_collision_polygon(0)
		data.set_collision_polygon_points(0, 0, top_slab if coords == ONE_WAY else full_square)
		if coords == ONE_WAY:
			data.set_collision_polygon_one_way(0, 0, true)
	return tiles


static func _paint_tile(image: Image, coords: Vector2i, fill: Color, top: Color) -> void:
	var origin := coords * TILE_SIZE
	image.fill_rect(Rect2i(origin, Vector2i(TILE_SIZE, TILE_SIZE)), fill)
	image.fill_rect(Rect2i(origin, Vector2i(TILE_SIZE, 4)), top)
	# Thin dark outline so individual tiles are readable.
	var edge := Color(0, 0, 0, 0.25) if fill.a > 0.0 else Color(0, 0, 0, 0)
	image.fill_rect(Rect2i(origin + Vector2i(TILE_SIZE - 1, 0), Vector2i(1, TILE_SIZE)), edge)
	image.fill_rect(Rect2i(origin + Vector2i(0, TILE_SIZE - 1), Vector2i(TILE_SIZE, 1)), edge)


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
