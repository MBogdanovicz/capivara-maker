class_name OverworldDraw
extends RefCounted
## Draws an overworld map (tiles, paths, spots) on a CanvasItem, for the map
## screen and the map editor. Ready-made terrain tiles are plain shapes until
## the tile art can be drawn (TILE_NAMES lists them; 0 = grass).

const TILE := 16
const TILE_NAMES: Array[StringName] = [
	&"MAP_TILE_GRASS", &"MAP_TILE_WATER", &"MAP_TILE_SAND", &"MAP_TILE_DIRT",
	&"MAP_TILE_ROCK", &"MAP_TILE_FOREST", &"MAP_TILE_SNOW", &"MAP_TILE_LAVA",
]
const TILE_COLORS: Array[Color] = [
	Color(0.36, 0.62, 0.3), Color(0.22, 0.42, 0.72), Color(0.86, 0.78, 0.52), Color(0.5, 0.36, 0.22),
	Color(0.48, 0.46, 0.44), Color(0.16, 0.42, 0.2), Color(0.92, 0.94, 0.98), Color(0.85, 0.3, 0.1),
]
## Ready-made tiles come first; drawn tiles (PackData.map_tiles) follow.
const READY_TILES := 8
const WATER := 1
const LAVA := 7
## Around the map (and behind a map smaller than the screen).
const SEA := Color(0.22, 0.42, 0.72)
const PATH := Color(0.86, 0.74, 0.48)
const SPOT_COLORS := {
	&"level": Color(0.98, 0.84, 0.2), &"castle": Color(0.6, 0.6, 0.66), &"palace": Color(0.55, 0.4, 0.85),
	&"star": Color(1, 1, 0.6), &"pipe": Color(0.2, 0.7, 0.3), &"start": Color(0.85, 0.45, 0.3),
}
const RED_SPOT := Color(0.9, 0.25, 0.2)
const MODEL_NAMES := {
	&"level": &"MAP_SPOT_LEVEL", &"castle": &"MAP_SPOT_CASTLE", &"palace": &"MAP_SPOT_PALACE",
	&"star": &"MAP_SPOT_STAR", &"pipe": &"MAP_SPOT_PIPE", &"start": &"MAP_SPOT_START",
}


## Textures of the drawn tiles (frames side by side), per pack, rebuilt when
## the pack's art_version changes.
static var _textures: Array[Texture2D] = []
static var _textures_of: PackData = null
static var _textures_version := -1


static func tile_count() -> int:
	return TILE_NAMES.size()


static func tile_textures(pack: PackData) -> Array[Texture2D]:
	if pack != _textures_of or pack.art_version != _textures_version:
		_textures.clear()
		for tile in pack.map_tiles:
			_textures.append(ImageTexture.create_from_image(BlockArt.render(tile, pack.map_palettes)))
		_textures_of = pack
		_textures_version = pack.art_version
	return _textures


## The whole map. `cleared` tells whether a level id was cleared (or null).
## `hidden` cells show their terrain only (no path, no spot).
static func draw_map(canvas: CanvasItem, map: OverworldMap, pack: PackData, cleared: Callable, frame: int, hidden := {}) -> void:
	canvas.draw_rect(Rect2(-1024, -1024, map.width * TILE + 2048, map.height * TILE + 2048), SEA)
	var textures := tile_textures(pack) if pack != null else ([] as Array[Texture2D])
	for y in map.height:
		for x in map.width:
			var index := map.cells[y * map.width + x]
			if index < READY_TILES:
				draw_tile(canvas, index, Vector2(x, y) * TILE, frame)
			elif index - READY_TILES < textures.size():
				draw_tile(canvas, 0, Vector2(x, y) * TILE, frame)
				var art: Dictionary = pack.map_tiles[index - READY_TILES]
				var shown := (frame / maxi(1, art.speed)) % (art.frames as Array).size()
				canvas.draw_texture_rect_region(textures[index - READY_TILES], Rect2(Vector2(x, y) * TILE, Vector2(TILE, TILE)), Rect2(shown * TILE, 0, TILE, TILE))
	var half := Vector2(TILE, TILE) / 2.0
	for y in map.height:
		for x in map.width:
			var cell := Vector2i(x, y)
			if map.walkable(cell) and not hidden.has(cell):
				draw_path(canvas, map, cell, hidden, [Vector2i.RIGHT, Vector2i.DOWN])
	for spot in map.spots:
		if not hidden.has(Vector2i(spot.x, spot.y)):
			draw_spot(canvas, spot, Vector2(spot.x, spot.y) * TILE + half, pack, cleared)


## The path dot of `cell` and its lines toward the walkable, shown neighbours
## in `dirs`.
static func draw_path(canvas: CanvasItem, map: OverworldMap, cell: Vector2i, hidden: Dictionary, dirs: Array) -> void:
	var center := Vector2(cell * TILE) + Vector2(TILE, TILE) / 2
	canvas.draw_circle(center, 3, PATH)
	for dir: Vector2i in dirs:
		if map.walkable(cell + dir) and not hidden.has(cell + dir):
			canvas.draw_line(center, center + Vector2(dir * TILE), PATH, 4)


## A cell appearing (an exit revealed it): path and spot grow from its
## center as `amount` goes from 0 to 1.
static func draw_appearing(canvas: CanvasItem, map: OverworldMap, cell: Vector2i, hidden: Dictionary, pack: PackData, cleared: Callable, amount: float) -> void:
	var center := Vector2(cell * TILE) + Vector2(TILE, TILE) / 2
	canvas.draw_set_transform(center * (1.0 - amount), 0, Vector2(amount, amount))
	draw_path(canvas, map, cell, hidden, OverworldWalker.DIRECTIONS)
	var spot := map.spot_at(cell)
	if not spot.is_empty():
		draw_spot(canvas, spot, center, pack, cleared)
	canvas.draw_set_transform(Vector2.ZERO)


## One terrain tile (water and lava ripple every 16 frames).
static func draw_tile(canvas: CanvasItem, tile: int, at: Vector2, frame: int) -> void:
	var color := TILE_COLORS[clampi(tile, 0, TILE_COLORS.size() - 1)]
	canvas.draw_rect(Rect2(at, Vector2(TILE, TILE)), color)
	match tile:
		WATER, LAVA:
			var shift := (frame / 16) % 4
			for row in [4, 11]:
				canvas.draw_line(at + Vector2(shift + 2, row), at + Vector2(shift + 7, row), color.lightened(0.3), 1)
		4:
			canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(2, 14), at + Vector2(8, 3), at + Vector2(14, 14)]), color.darkened(0.25))
		5:
			canvas.draw_circle(at + Vector2(8, 7), 5, color.lightened(0.15))


static func draw_spot(canvas: CanvasItem, spot: Dictionary, center: Vector2, pack: PackData, cleared: Callable) -> void:
	var model := StringName(spot.model)
	var color: Color = SPOT_COLORS.get(model, Color.WHITE)
	var level: LevelData = pack.levels.get(spot.get("level", "")) if pack != null else null
	var done: bool = cleared.is_valid() and level != null and cleared.call(spot.level)
	if model == &"level":
		if PackPlay.exits_total(level) >= 2:
			color = RED_SPOT
		canvas.draw_circle(center, 5, Color.BLACK)
		canvas.draw_circle(center, 4, color.darkened(0.35) if done else color)
	elif model == &"castle" and done:
		# A beaten castle lies in ruins.
		canvas.draw_rect(Rect2(center + Vector2(-6, 0), Vector2(12, 6)), Color.BLACK)
		canvas.draw_rect(Rect2(center + Vector2(-5, 1), Vector2(10, 4)), color.darkened(0.3))
	elif model == &"palace" and cleared.is_valid() and PackPlay.flags.get(spot.get("flag", ""), false):
		# Its flag is on: the switch inside is pressed flat.
		canvas.draw_rect(Rect2(center - Vector2(6, 6), Vector2(12, 12)), Color.BLACK)
		canvas.draw_rect(Rect2(center - Vector2(5, 5), Vector2(10, 10)), color.darkened(0.35))
		canvas.draw_rect(Rect2(center + Vector2(-4, 2), Vector2(8, 3)), color.lightened(0.4))
	else:
		canvas.draw_rect(Rect2(center - Vector2(6, 6), Vector2(12, 12)), Color.BLACK)
		canvas.draw_rect(Rect2(center - Vector2(5, 5), Vector2(10, 10)), color.darkened(0.35) if done else color)


## The capybara standing on the map.
static func draw_capybara(canvas: CanvasItem, at: Vector2, facing: int) -> void:
	canvas.draw_circle(at + Vector2(0, 2), 6, Color(0.45, 0.3, 0.18))
	canvas.draw_circle(at + Vector2(4 if facing >= 0 else -4, -2), 3.5, Color(0.55, 0.38, 0.22))
