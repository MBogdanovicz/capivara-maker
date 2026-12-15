class_name AsciiTiles
extends RefCounted
## The placeholder tile set of AsciiLevel: flat-color tiles and their
## collision shapes (moved out of ascii_level.gd).

const TILE := AsciiLevel.TILE_SIZE


## Creates a placeholder tile set with flat colors and collision shapes.
static func create() -> TileSet:
	var tiles := TileSet.new()
	tiles.tile_size = Vector2i(TILE, TILE)
	tiles.add_physics_layer()
	tiles.add_physics_layer()
	tiles.set_physics_layer_collision_layer(1, AsciiLevel.PLAYER_ONLY_BIT)
	tiles.add_physics_layer()
	tiles.set_physics_layer_collision_layer(2, AsciiLevel.SPRITE_ONLY_BIT)
	for layer in 3:
		tiles.set_physics_layer_collision_mask(layer, 0)

	var image := Image.create_empty(TILE * AsciiLevel.ATLAS_SIZE, TILE, false, Image.FORMAT_RGBA8)
	paint_tile(image, AsciiLevel.GROUND, Color("#6b4f2f"), Color("#5fae4e"))
	paint_tile(image, AsciiLevel.BLOCK, Color("#c9853a"), Color("#e0a35e"))
	paint_tile(image, AsciiLevel.ONE_WAY, Color(0, 0, 0, 0), Color("#d9c28a"))
	paint_surprise(image)
	paint_tile(image, AsciiLevel.USED, Color("#7d5a3c"), Color("#8f6a4a"))
	paint_spinner(image, AsciiLevel.SPINNER, false)
	paint_spinner(image, AsciiLevel.SPINNING, true)
	paint_coin(image)
	paint_tile(image, AsciiLevel.PIPE, Color("#3c9b4a"), Color("#6fd17a"))
	paint_tile(image, AsciiLevel.DIRT, Color("#4a3826"), Color("#4a3826"))
	paint_vine(image)
	for x in TILE:
		var rise := TILE - 1 - x
		image.fill_rect(Rect2i(AsciiLevel.TRIANGLE_R * TILE + Vector2i(x, rise), Vector2i(1, TILE - rise)), Color("#8a5fb0"))
		image.fill_rect(Rect2i(AsciiLevel.TRIANGLE_L * TILE + Vector2i(x, x), Vector2i(1, TILE - x)), Color("#8a5fb0"))
	paint_tile(image, AsciiLevel.MESSAGE, Color("#3d6fb8"), Color("#6f9be0"))
	image.fill_rect(Rect2i(AsciiLevel.MESSAGE * TILE + Vector2i(4, 6), Vector2i(8, 6)), Color("#f2efe4"))
	image.fill_rect(Rect2i(AsciiLevel.MESSAGE * TILE + Vector2i(5, 12), Vector2i(2, 2)), Color("#f2efe4"))
	# Enterable pipe ends: a darker rim on the open side.
	paint_tile(image, AsciiLevel.PIPE_DOOR_V, Color("#3c9b4a"), Color("#2d6e36"))
	paint_tile(image, AsciiLevel.PIPE_DOOR_H, Color("#3c9b4a"), Color("#6fd17a"))
	image.fill_rect(Rect2i(AsciiLevel.PIPE_DOOR_H * TILE, Vector2i(4, TILE)), Color("#2d6e36"))
	paint_tile(image, AsciiLevel.PIPE_DOOR_DOWN, Color("#3c9b4a"), Color("#6fd17a"))
	image.fill_rect(Rect2i(AsciiLevel.PIPE_DOOR_DOWN * TILE + Vector2i(0, TILE - 4), Vector2i(TILE, 4)), Color("#2d6e36"))
	paint_tile(image, AsciiLevel.PIPE_DOOR_RIGHT, Color("#3c9b4a"), Color("#6fd17a"))
	image.fill_rect(Rect2i(AsciiLevel.PIPE_DOOR_RIGHT * TILE + Vector2i(TILE - 4, 0), Vector2i(4, TILE)), Color("#2d6e36"))
	for i in range(0, TILE, 2):
		for edge: Vector2i in [Vector2i(i, 0), Vector2i(i, TILE - 1), Vector2i(0, i), Vector2i(TILE - 1, i)]:
			image.set_pixelv(AsciiLevel.DOTTED * TILE + edge, Color("#e6d36a"))
	paint_post(image)
	paint_big_coin(image)
	paint_tile(image, AsciiLevel.MIDWAY, Color(0, 0, 0, 0), Color(0, 0, 0, 0))
	image.fill_rect(Rect2i(AsciiLevel.MIDWAY * TILE + Vector2i(0, 6), Vector2i(TILE, 3)), Color("#e8e2d0"))
	paint_spinner(image, AsciiLevel.DISGUISED, false)
	paint_tile(image, AsciiLevel.LEDGE, Color("#4a3826"), Color("#5fae4e"))
	paint_tile(image, AsciiLevel.DIRT_FRONT, Color("#5a4530"), Color("#5a4530"))
	paint_tile(image, AsciiLevel.SOIL, Color("#6b4f2f"), Color("#6b4f2f"))
	paint_hazards(image)
	# A hill in front of another: a lighter fill with an outlined side.
	for side: Vector2i in [AsciiLevel.HILL_LEFT, AsciiLevel.HILL_RIGHT]:
		var origin := side * TILE
		image.fill_rect(Rect2i(origin, Vector2i(TILE, TILE)), Color("#4a3826"))
		var edge_x := 0 if side == AsciiLevel.HILL_LEFT else TILE - 3
		image.fill_rect(Rect2i(origin + Vector2i(edge_x, 0), Vector2i(3, TILE)), Color("#2e2218"))

	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(image)
	source.texture_region_size = Vector2i(TILE, TILE)
	tiles.add_source(source, AsciiLevel.SOURCE_ID)
	tiles.set_meta(&"base_image", image)

	for x in AsciiLevel.ATLAS_SIZE:
		var coords := Vector2i(x, 0)
		source.create_tile(coords)
		set_up_collision(source, coords, coords)
		if AsciiLevel.has_collision(coords) and coords not in AsciiLevel.ONE_WAY_TILES:
			source.create_alternative_tile(coords, AsciiLevel.GHOST_ALT)  # Same look, no collision.
	source.create_alternative_tile(AsciiLevel.HIDDEN_SOLID, AsciiLevel.SPRITE_SOLID_ALT)
	set_up_collision(source, AsciiLevel.HIDDEN_SOLID, AsciiLevel.HIDDEN_SOLID, AsciiLevel.SPRITE_SOLID_ALT, 2)
	return tiles


## Gives the tile at `coords` (its `alternative`) the collision of the game's
## tile `like`, on tile physics `layer` (see AsciiLevel.PLAYER_ONLY_BIT).
static func set_up_collision(source: TileSetAtlasSource, coords: Vector2i, like: Vector2i, alternative := 0, layer := 0) -> void:
	if like in AsciiLevel.PASSABLE or like == Vector2i(-1, -1):
		return  # No collision.
	var half := TILE / 2.0
	var full_square := PackedVector2Array([
		Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)
	])
	var top_slab := PackedVector2Array([
		Vector2(-half, -half), Vector2(half, -half), Vector2(half, -half + 4), Vector2(-half, -half + 4)
	])
	var data := source.get_tile_data(coords, alternative)
	data.add_collision_polygon(layer)
	data.set_collision_polygon_points(layer, 0, top_slab if like in AsciiLevel.ONE_WAY_TILES else full_square)
	if like in AsciiLevel.ONE_WAY_TILES:
		data.set_collision_polygon_one_way(layer, 0, true)


static func paint_tile(image: Image, coords: Vector2i, fill: Color, top: Color) -> void:
	var origin := coords * TILE
	image.fill_rect(Rect2i(origin, Vector2i(TILE, TILE)), fill)
	image.fill_rect(Rect2i(origin, Vector2i(TILE, 4)), top)
	# Thin dark outline so individual tiles are readable.
	var edge := Color(0, 0, 0, 0.25) if fill.a > 0.0 else Color(0, 0, 0, 0)
	image.fill_rect(Rect2i(origin + Vector2i(TILE - 1, 0), Vector2i(1, TILE)), edge)
	image.fill_rect(Rect2i(origin + Vector2i(0, TILE - 1), Vector2i(TILE, 1)), edge)


## A leafy vine: a wavy stem with leaves on alternate sides.
static func paint_vine(image: Image) -> void:
	var origin := AsciiLevel.VINE * TILE
	for y in TILE:
		var x := 7 + (1 if (y / 4) % 2 == 0 else 0)
		image.fill_rect(Rect2i(origin + Vector2i(x, y), Vector2i(2, 1)), Color("#3f8f3a"))
	image.fill_rect(Rect2i(origin + Vector2i(3, 3), Vector2i(4, 3)), Color("#6fbf4a"))
	image.fill_rect(Rect2i(origin + Vector2i(10, 10), Vector2i(4, 3)), Color("#6fbf4a"))


## Original look: a teal crate with a leaf mark (not a question mark).
static func paint_surprise(image: Image) -> void:
	var origin := AsciiLevel.SURPRISE * TILE
	image.fill_rect(Rect2i(origin, Vector2i(TILE, TILE)), Color("#2f8f83"))
	image.fill_rect(Rect2i(origin + Vector2i(1, 1), Vector2i(TILE - 2, TILE - 2)), Color("#3fb3a3"))
	var leaf := Color("#f2e8b0")
	for i in 6:
		image.fill_rect(Rect2i(origin + Vector2i(5 + i, 10 - i), Vector2i(2, 2)), leaf)
	image.fill_rect(Rect2i(origin + Vector2i(4, 5), Vector2i(4, 3)), leaf)
	image.fill_rect(Rect2i(origin + Vector2i(8, 9), Vector2i(3, 3)), leaf)
	for corner: Vector2i in [Vector2i(2, 2), Vector2i(13, 2), Vector2i(2, 13), Vector2i(13, 13)]:
		image.set_pixelv(origin + corner, Color("#1e5e56"))


static func paint_spinner(image: Image, coords: Vector2i, spinning: bool) -> void:
	var origin := coords * TILE
	var fill := Color("#d9a441")
	var dark := Color("#9c6f22")
	if spinning:
		# Seen edge-on while it spins.
		image.fill_rect(Rect2i(origin + Vector2i(0, 6), Vector2i(TILE, 4)), fill)
		image.fill_rect(Rect2i(origin + Vector2i(0, 9), Vector2i(TILE, 1)), dark)
		return
	image.fill_rect(Rect2i(origin, Vector2i(TILE, TILE)), fill)
	image.fill_rect(Rect2i(origin + Vector2i(0, TILE - 1), Vector2i(TILE, 1)), dark)
	image.fill_rect(Rect2i(origin + Vector2i(TILE - 1, 0), Vector2i(1, TILE)), dark)
	# Spiral-like swirl so it reads as "spins".
	image.fill_rect(Rect2i(origin + Vector2i(4, 4), Vector2i(8, 1)), dark)
	image.fill_rect(Rect2i(origin + Vector2i(11, 4), Vector2i(1, 7)), dark)
	image.fill_rect(Rect2i(origin + Vector2i(6, 10), Vector2i(6, 1)), dark)
	image.fill_rect(Rect2i(origin + Vector2i(6, 7), Vector2i(1, 4)), dark)


static func paint_coin(image: Image) -> void:
	var origin := AsciiLevel.COIN * TILE
	var gold := Color("#f4c542")
	var shade := Color("#c8961e")
	image.fill_rect(Rect2i(origin + Vector2i(5, 2), Vector2i(6, 12)), gold)
	image.fill_rect(Rect2i(origin + Vector2i(4, 4), Vector2i(8, 8)), gold)
	image.fill_rect(Rect2i(origin + Vector2i(7, 5), Vector2i(2, 6)), shade)


## Spikes: a dark base with four pale thorns. Lava: glowing red with a wavy
## yellow surface (original looks).
static func paint_hazards(image: Image) -> void:
	var origin := AsciiLevel.SPIKES * TILE
	image.fill_rect(Rect2i(origin + Vector2i(0, 12), Vector2i(TILE, 4)), Color("#3b3540"))
	for i in 4:
		for row in 10:
			var half := (row + 1) / 4
			image.fill_rect(Rect2i(origin + Vector2i(i * 4 + 2 - half, 2 + row), Vector2i(half * 2 + 1, 1)), Color("#d8d4e0"))
	origin = AsciiLevel.LAVA * TILE
	image.fill_rect(Rect2i(origin + Vector2i(0, 3), Vector2i(TILE, TILE - 3)), Color("#c8321e"))
	image.fill_rect(Rect2i(origin + Vector2i(0, 9), Vector2i(TILE, TILE - 9)), Color("#9a2216"))
	for x in TILE:
		image.set_pixelv(origin + Vector2i(x, 3 - (1 if (x / 4) % 2 == 0 else 0)), Color("#f2b33a"))
		image.set_pixelv(origin + Vector2i(x, 4), Color("#f2b33a"))


static func paint_post(image: Image) -> void:
	var origin := AsciiLevel.POST * TILE
	image.fill_rect(Rect2i(origin + Vector2i(5, 0), Vector2i(6, TILE)), Color("#8a8f99"))
	image.fill_rect(Rect2i(origin + Vector2i(5, 0), Vector2i(2, TILE)), Color("#b9bec8"))


## Big coin: a 16 x 32 seed pod drawn over two cells (original design).
static func paint_big_coin(image: Image) -> void:
	var gold := Color("#f4c542")
	var shade := Color("#c8961e")
	for half: Vector2i in [AsciiLevel.BIG_COIN_TOP, AsciiLevel.BIG_COIN_BOTTOM]:
		var origin := half * TILE
		var top := half == AsciiLevel.BIG_COIN_TOP
		image.fill_rect(Rect2i(origin + Vector2i(3, 4 if top else 0), Vector2i(10, 12 if top else 10)), gold)
		image.fill_rect(Rect2i(origin + Vector2i(5, 2 if top else 10), Vector2i(6, 2)), gold)
		image.fill_rect(Rect2i(origin + Vector2i(7, 6 if top else 0), Vector2i(2, 10 if top else 8)), shade)
