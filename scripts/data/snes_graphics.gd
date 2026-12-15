class_name SnesGraphics
extends RefCounted
## Reads graphics made for the original's level editor (Lunar Magic): GFX
## and ExGFX ".bin" files (uncompressed SNES 4 bits per pixel tiles, 8 x 8,
## 32 bytes each) and ".pal" palettes (256 colors, 16 rows of 16). Only
## pixels and colors are read: the creator places the tiles in a drawing by
## hand (LmImportWindow). Nothing in the files is run.

const TILE := 8
const TILE_BYTES := 32
## Tiles per row when a sheet is shown (like the original's editor).
const SHEET_COLUMNS := 16
const PALETTE_COLORS := 256
const ROW_COLORS := 16
## Larger files are not graphics sheets.
const MAX_BYTES := 1 << 20


## Each tile's 64 color indexes (0..15, 0 = transparent), row by row. A
## partial tile at the end is dropped.
static func decode_4bpp(data: PackedByteArray) -> Array[PackedByteArray]:
	var tiles: Array[PackedByteArray] = []
	if data.size() > MAX_BYTES:
		return tiles
	for start in range(0, data.size() - TILE_BYTES + 1, TILE_BYTES):
		var tile := PackedByteArray()
		tile.resize(TILE * TILE)
		for y in TILE:
			# Planes 0 and 1 in the first 16 bytes, 2 and 3 in the next 16.
			var p0 := data[start + y * 2]
			var p1 := data[start + y * 2 + 1]
			var p2 := data[start + 16 + y * 2]
			var p3 := data[start + 16 + y * 2 + 1]
			for x in TILE:
				var bit := 7 - x
				tile[y * TILE + x] = ((p0 >> bit) & 1) | (((p1 >> bit) & 1) << 1) | (((p2 >> bit) & 1) << 2) | (((p3 >> bit) & 1) << 3)
		tiles.append(tile)
	return tiles


## 256 colors from a palette file: 768 bytes of 8-bit red, green, blue (the
## level editor's export), or SNES 15-bit colors (2 bytes each, low byte
## first: 0bbbbbgg gggrrrrr), as many as the file holds. Empty when it is
## neither.
static func read_palette(data: PackedByteArray) -> PackedColorArray:
	var colors := PackedColorArray()
	if data.size() == PALETTE_COLORS * 3:
		for i in PALETTE_COLORS:
			colors.append(Color8(data[i * 3], data[i * 3 + 1], data[i * 3 + 2]))
	elif data.size() >= ROW_COLORS * 2 and data.size() % 2 == 0 and data.size() <= MAX_BYTES:
		for i in mini(PALETTE_COLORS, data.size() / 2):
			var word := data[i * 2] | (data[i * 2 + 1] << 8)
			colors.append(Color((word & 31) / 31.0, ((word >> 5) & 31) / 31.0, ((word >> 10) & 31) / 31.0))
	if not colors.is_empty():
		while colors.size() < PALETTE_COLORS:
			colors.append(Color.BLACK)
	return colors


## Grays for sheets opened without a palette.
static func gray_palette() -> PackedColorArray:
	var colors := PackedColorArray()
	for i in PALETTE_COLORS:
		var level := (i % ROW_COLORS) / float(ROW_COLORS - 1)
		colors.append(Color(level, level, level))
	return colors


## The 15 colors of palette row `row` (its color 0 is transparent).
static func row_colors(palette: PackedColorArray, row: int) -> PackedColorArray:
	return palette.slice(row * ROW_COLORS + 1, row * ROW_COLORS + ROW_COLORS)


## The sheet as an image, SHEET_COLUMNS tiles wide, in palette row `row`.
static func sheet_image(tiles: Array[PackedByteArray], palette: PackedColorArray, row: int) -> Image:
	var rows := maxi(1, ceili(tiles.size() / float(SHEET_COLUMNS)))
	var image := Image.create_empty(SHEET_COLUMNS * TILE, rows * TILE, false, Image.FORMAT_RGBA8)
	var colors := row_colors(palette, row)
	for t in tiles.size():
		var at := Vector2i(t % SHEET_COLUMNS, t / SHEET_COLUMNS) * TILE
		var tile: PackedByteArray = tiles[t]
		for i in tile.size():
			if tile[i] > 0:
				image.set_pixel(at.x + i % TILE, at.y + i / TILE, colors[tile[i] - 1])
	return image


## The pixels (color indexes) of a rectangle of whole tiles of the sheet,
## `cells` in tiles, row by row; mirrored when `flip`. Tiles past the end
## are transparent.
static func cut(tiles: Array[PackedByteArray], cells: Rect2i, flip: bool) -> PackedByteArray:
	var size := cells.size * TILE
	var out := PackedByteArray()
	out.resize(size.x * size.y)
	for y in size.y:
		for x in size.x:
			var cell := cells.position + Vector2i(x, y) / TILE
			var index := cell.y * SHEET_COLUMNS + cell.x
			if cell.x >= SHEET_COLUMNS or index >= tiles.size():
				continue
			var to_x := size.x - 1 - x if flip else x
			out[y * size.x + to_x] = tiles[index][(y % TILE) * TILE + x % TILE]
	return out


## `frame` (width x height) with the drawn pixels of `pixels` (size) laid
## over it at `offset`; what falls outside is dropped.
static func paste(frame: PackedByteArray, width: int, height: int, pixels: PackedByteArray, size: Vector2i, offset: Vector2i) -> PackedByteArray:
	var out := frame.duplicate()
	for y in size.y:
		for x in size.x:
			var index := pixels[y * size.x + x]
			var to := offset + Vector2i(x, y)
			if index > 0 and to.x >= 0 and to.y >= 0 and to.x < width and to.y < height:
				out[to.y * width + to.x] = index
	return out
