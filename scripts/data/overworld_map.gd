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
## 1 where a path runs, row by row. Spots are always walkable.
var paths := PackedByteArray()
## {x, y, model, level, target, reveals}: level = pack level id for
## LEVEL_MODELS, target = map id for "star" and "pipe", reveals = exit (0-3)
## -> the cells of this map whose path and spot stay hidden until that exit
## of the level is found, in the order they appear; a palace's "flag" = the
## pack flag (pack switch name) it shows pressed once on.
var spots: Array[Dictionary] = []
## Music of this map (used once the music editor exists).
var music := ""


func _init() -> void:
	resize(width, height)


func resize(new_width: int, new_height: int) -> void:
	var old := cells
	var old_paths := paths
	var old_width := width
	var old_height := height
	width = clampi(new_width, MIN_SIZE, MAX_SIZE)
	height = clampi(new_height, MIN_SIZE, MAX_SIZE)
	cells = PackedInt32Array()
	cells.resize(width * height)
	paths = PackedByteArray()
	paths.resize(width * height)
	for y in mini(height, old_height):
		for x in mini(width, old_width):
			if y * old_width + x < old.size():
				cells[y * width + x] = old[y * old_width + x]
				paths[y * width + x] = old_paths[y * old_width + x]
	spots = spots.filter(func(spot: Dictionary) -> bool: return has_cell(Vector2i(spot.x, spot.y)))
	for spot in spots:
		for exit: int in spot.get("reveals", {}):
			spot.reveals[exit] = (spot.reveals[exit] as Array).filter(has_cell)


func has_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func spot_at(cell: Vector2i) -> Dictionary:
	for spot in spots:
		if spot.x == cell.x and spot.y == cell.y:
			return spot
	return {}


## Cells some exit reveals: hidden until then.
func hidden_cells() -> Dictionary:
	var cells := {}
	for spot in spots:
		for exit: int in spot.get("reveals", {}):
			for cell: Vector2i in spot.reveals[exit]:
				cells[cell] = true
	return cells


## The cells revealed once `found(level_id, exit)` holds, in reveal order.
func revealed_cells(found: Callable) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for spot in spots:
		for exit: int in spot.get("reveals", {}):
			if found.call(spot.get("level", ""), exit):
				for cell: Vector2i in spot.reveals[exit]:
					if not cell in cells:
						cells.append(cell)
	return cells


func set_path(cell: Vector2i, on: bool) -> void:
	if has_cell(cell):
		paths[cell.y * width + cell.x] = 1 if on else 0


## True where the player can walk: a path or a spot.
func walkable(cell: Vector2i) -> bool:
	return has_cell(cell) and (paths[cell.y * width + cell.x] == 1 or not spot_at(cell).is_empty())


## The paths leaving the spot at `from`, one per direction: {cells, end}
## where cells run from the spot until the next spot (end, not included), a
## crossing or a dead end (end = Vector2i(-1, -1)).
func branches(from: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var cells: Array[Vector2i] = []
		var prev := from
		var cell := from + dir
		var end := Vector2i(-1, -1)
		while walkable(cell) and cells.size() < width * height:
			if not spot_at(cell).is_empty():
				end = cell
				break
			cells.append(cell)
			var ways: Array[Vector2i] = []
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if cell + step != prev and walkable(cell + step):
					ways.append(cell + step)
			if ways.size() != 1:
				break
			prev = cell
			cell = ways[0]
		if not cells.is_empty() or end != Vector2i(-1, -1):
			out.append({"cells": cells, "end": end})
	return out


## A simple map for a pack whose main map has no spots yet: the start house
## and then every level in list order along one path, left to right, in
## rows that snake down.
static func auto_layout(level_ids: Array) -> OverworldMap:
	var map := OverworldMap.new()
	const STEP := 3
	const PER_ROW := 8
	var rows := maxi(1, ceili((level_ids.size() + 1) / float(PER_ROW)))
	map.resize(STEP * PER_ROW + 4, rows * STEP + 4)
	var cells: Array[Vector2i] = []
	for i in level_ids.size() + 1:
		var row := i / PER_ROW
		var column := i % PER_ROW
		if row % 2 == 1:
			column = PER_ROW - 1 - column
		cells.append(Vector2i(2 + column * STEP, 2 + row * STEP))
	map.spots.append({"x": cells[0].x, "y": cells[0].y, "model": "start"})
	for i in level_ids.size():
		var cell := cells[i + 1]
		map.spots.append({"x": cell.x, "y": cell.y, "model": "level", "level": level_ids[i]})
	for i in cells.size() - 1:
		var at := cells[i]
		while at != cells[i + 1]:
			at += Vector2i(signi(cells[i + 1].x - at.x), 0) if at.x != cells[i + 1].x else Vector2i(0, signi(cells[i + 1].y - at.y))
			map.set_path(at, true)
	return map
