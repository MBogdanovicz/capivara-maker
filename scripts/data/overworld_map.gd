class_name OverworldMap
extends RefCounted
## One overworld map of a pack (the main map or a submap): a grid of 16x16
## tiles and the spots the player walks between. Tile art, paths and what each
## level exit reveals come in later steps; the format already keeps them.

const DEFAULT_SIZE := 32
const MIN_SIZE := 8
const MAX_SIZE := 128
## What a spot is (its Model). Levels are entered; the others act on the map.
const MODELS: Array[StringName] = [&"level", &"castle", &"palace", &"star", &"pipe", &"start"]
## Spots that open a level of the pack.
const LEVEL_MODELS: Array[StringName] = [&"level", &"castle", &"palace"]

var id := "main"
var name := ""
var width := DEFAULT_SIZE
var height := DEFAULT_SIZE
## Tile index per cell, row by row (0 = empty).
var cells := PackedInt32Array()
## {x, y, model, level, target}: level = pack level id for LEVEL_MODELS,
## target = map id for "star" and "pipe".
var spots: Array[Dictionary] = []
## Music of this map (used once the music editor exists).
var music := ""


func _init() -> void:
	resize(width, height)


func resize(new_width: int, new_height: int) -> void:
	var old := cells
	var old_width := width
	var old_height := height
	width = clampi(new_width, MIN_SIZE, MAX_SIZE)
	height = clampi(new_height, MIN_SIZE, MAX_SIZE)
	cells = PackedInt32Array()
	cells.resize(width * height)
	for y in mini(height, old_height):
		for x in mini(width, old_width):
			if y * old_width + x < old.size():
				cells[y * width + x] = old[y * old_width + x]
	spots = spots.filter(func(spot: Dictionary) -> bool: return has_cell(Vector2i(spot.x, spot.y)))


func has_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func spot_at(cell: Vector2i) -> Dictionary:
	for spot in spots:
		if spot.x == cell.x and spot.y == cell.y:
			return spot
	return {}
