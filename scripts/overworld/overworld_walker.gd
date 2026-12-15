class_name OverworldWalker
extends RefCounted
## The capybara on the overworld: it walks along the paths from spot to
## spot, turning with the path, and stops at spots, crossings and dead ends.
## From a level spot not cleared yet it can only go back the way it came.

## Walking speed in 1/256 px per frame along the path (ROM $04:9414: $0D,
## shifted left 4 = $D0; $08 = $80 when climbing, not used yet).
const SPEED := 0xD0
const TILE := 16
const DIRECTIONS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var map: OverworldMap
var cell := Vector2i.ZERO
## Where it walks to (== cell while standing).
var target := Vector2i.ZERO
var direction := Vector2i.ZERO
## Distance walked toward the target in 1/256 px.
var progress := 0
## The way back out of an uncleared level spot (ZERO = any way).
var back_dir := Vector2i.ZERO
## Cells not revealed yet: no walking there.
var hidden: Dictionary = {}
## Tells whether a level spot is cleared: func(spot: Dictionary) -> bool.
var is_cleared: Callable = func(_spot: Dictionary) -> bool: return true


func moving() -> bool:
	return target != cell


## The capybara's position in map pixels (center of its cell).
func position() -> Vector2:
	var from := Vector2(cell) * TILE + Vector2(TILE, TILE) / 2.0
	return from + Vector2(direction) * (progress / 256.0) if moving() else from


## Starts walking in `dir` when standing and a path leads there.
func try_walk(dir: Vector2i) -> bool:
	if moving() or dir == Vector2i.ZERO or not _walkable(cell + dir):
		return false
	if back_dir != Vector2i.ZERO and dir != back_dir and _blocks(cell):
		return false
	direction = dir
	target = cell + dir
	progress = 0
	return true


## One frame of walking. Returns true on the frame it stops.
func step() -> bool:
	if not moving():
		return false
	progress += SPEED
	while progress >= TILE * 256 and moving():
		progress -= TILE * 256
		cell = target
		var next := _next_direction()
		if next == Vector2i.ZERO:
			progress = 0
			back_dir = -direction
			return true
		direction = next
		target = cell + next
	return false


## Where the path goes on from `cell`: the one way other than back, or
## ZERO to stop (a spot, a crossing or a dead end).
func _next_direction() -> Vector2i:
	if not map.spot_at(cell).is_empty():
		return Vector2i.ZERO
	var ways: Array[Vector2i] = []
	for dir in DIRECTIONS:
		if dir != -direction and _walkable(cell + dir):
			ways.append(dir)
	return ways[0] if ways.size() == 1 else Vector2i.ZERO


func _walkable(at: Vector2i) -> bool:
	return map.walkable(at) and not hidden.has(at)


## True when the spot at `at` holds the capybara until its level is cleared.
func _blocks(at: Vector2i) -> bool:
	var spot := map.spot_at(at)
	return not spot.is_empty() and StringName(spot.model) in OverworldMap.LEVEL_MODELS and not is_cleared.call(spot)
