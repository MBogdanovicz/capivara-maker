class_name AsciiLevel
extends TileMapLayer
## Builds a level from a text map. Used for the physics test room until the
## level editor (roadmap phase 3) exists.
##
## Legend:
##   `#`  solid ground
##   `B`  solid block (same collision, different color)
##   `=`  one-way platform (can be jumped through from below)
##   `S`  capybara spawn point
##   `E`  pill bug enemy spawn point
##   anything else is empty space

const TILE_SIZE := 16
const GROUND := Vector2i(0, 0)
const BLOCK := Vector2i(1, 0)
const ONE_WAY := Vector2i(2, 0)
const SOURCE_ID := 0

## Rows of the map, top to bottom. Overridden by tests with small maps.
@export var rows: PackedStringArray = []

var spawn_position := Vector2.ZERO
## Feet positions of enemies marked with `E`.
var enemy_spawns: Array[Vector2] = []
## Level bounds in pixels, used to clamp the camera.
var bounds := Rect2()


func _ready() -> void:
	if tile_set == null:
		tile_set = create_tile_set()
	if not rows.is_empty():
		build(rows)


func build(map_rows: PackedStringArray) -> void:
	clear()
	enemy_spawns.clear()
	var width := 0
	for y in map_rows.size():
		var row := map_rows[y]
		width = maxi(width, row.length())
		for x in row.length():
			match row[x]:
				"#":
					set_cell(Vector2i(x, y), SOURCE_ID, GROUND)
				"B":
					set_cell(Vector2i(x, y), SOURCE_ID, BLOCK)
				"=":
					set_cell(Vector2i(x, y), SOURCE_ID, ONE_WAY)
				"E":
					enemy_spawns.append(Vector2(x * TILE_SIZE + TILE_SIZE / 2.0, (y + 1) * TILE_SIZE))
				"S":
					# Feet at the bottom of the spawn cell.
					spawn_position = Vector2(x * TILE_SIZE + TILE_SIZE / 2.0, (y + 1) * TILE_SIZE)
	bounds = Rect2(Vector2.ZERO, Vector2(width, map_rows.size()) * TILE_SIZE)
	update_internals()


## Creates a placeholder tile set with flat colors and collision shapes.
static func create_tile_set() -> TileSet:
	var tiles := TileSet.new()
	tiles.tile_size = Vector2i(TILE_SIZE, TILE_SIZE)
	tiles.add_physics_layer()

	var image := Image.create_empty(TILE_SIZE * 3, TILE_SIZE, false, Image.FORMAT_RGBA8)
	_paint_tile(image, GROUND, Color("#6b4f2f"), Color("#5fae4e"))
	_paint_tile(image, BLOCK, Color("#c9853a"), Color("#e0a35e"))
	_paint_tile(image, ONE_WAY, Color(0, 0, 0, 0), Color("#d9c28a"))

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
	for coords: Vector2i in [GROUND, BLOCK, ONE_WAY]:
		source.create_tile(coords)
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
