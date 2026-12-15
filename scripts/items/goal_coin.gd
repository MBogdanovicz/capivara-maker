class_name GoalCoin
extends Node2D
## What an enemy on screen turns into when the capybara crosses the goal
## (ROM TriggerGoalTape `$00:FA80`, status 6 handled by LvlEndSprCoins
## `$00:FBCB`):
## - every living sprite (status 8 and up) on screen whose `$1686` bit 5 is
##   clear becomes a puff of smoke for 16 frames that stays put on the screen;
## - then a coin rises from -48, slowing by 2 a frame, and once its speed gets
##   to 32 it is collected by itself (+1 coin) and disappears. Nothing falls.
## - living sprites off screen are erased, and so are embers, nuts and sparks
##   (extended sprites).
## Simplified: no points, and a sprite carried across the goal is not turned
## into a power-up (status $0C).

const SMOKE_FRAMES := 16
const RISE_SPEED := -48
const SLOW_DOWN := 2
const COLLECT_SPEED := 32

var timer: int = SMOKE_FRAMES
var y_speed: int = 0
var _camera_x := NAN
var _frame := 0


## Turns the living enemies and coin-able items on `view` into goal coins
## under `parent`, and erases the rest.
static func convert_all(tree: SceneTree, parent: Node, view: Rect2) -> int:
	var made := 0
	for node in tree.get_nodes_in_group(&"enemies") + tree.get_nodes_in_group(&"items"):
		var sprite := node as Node2D
		if sprite == null or sprite.is_queued_for_deletion() or not _is_living(sprite):
			continue
		if not _turns_into_coin(sprite):
			continue
		if view.has_point(sprite.global_position):
			var coin := GoalCoin.new()
			parent.add_child(coin)
			coin.global_position = sprite.global_position + Vector2(0, -8)
			coin.reset_physics_interpolation()
			made += 1
		sprite.queue_free()
	for group in [&"embers", &"sparks"]:
		for node in tree.get_nodes_in_group(group):
			node.queue_free()
	return made


## Status 8 and up: not dying, not held in a mouth, not carried.
static func _is_living(sprite: Node2D) -> bool:
	if sprite.process_mode == Node.PROCESS_MODE_DISABLED:
		return false
	var bug := sprite as PillBug
	return bug == null or bug.mode not in [PillBug.Mode.DEAD, PillBug.Mode.CARRIED]


## `$1686` bit 5 ("don't turn into a coin"): set for the key and the power-ups;
## the 1-up and loose coins do turn.
static func _turns_into_coin(sprite: Node2D) -> bool:
	if sprite is PillBug and (sprite as PillBug).tweaks.has(&"goal_coin"):
		return (sprite as PillBug).tweaks.goal_coin  # A drawn sprite's property.
	if sprite is GoldKey:
		return sprite is Springboard  # Its $1686 bit 5 is clear.
	var item := sprite as PowerItem
	if item != null:
		return item.kind in [PowerItem.Kind.ONE_UP, PowerItem.Kind.COIN]
	return true


func _physics_process(_delta: float) -> void:
	_frame += 1
	# The sprite keeps its place on the screen (X += layer 1 scroll).
	var camera := get_viewport().get_camera_2d()
	if camera != null:
		var cx := camera.get_screen_center_position().x
		if not is_nan(_camera_x):
			position.x += cx - _camera_x
		_camera_x = cx
	if timer > 0:
		timer -= 1
		if timer == 0:
			y_speed = RISE_SPEED
		queue_redraw()
		return
	position.y += y_speed / PlayerPhysics.SUBPIXELS_PER_PIXEL
	y_speed += SLOW_DOWN
	if y_speed >= COLLECT_SPEED:
		var player := get_tree().get_first_node_in_group(&"player") as Capybara
		if player != null:
			player.add_coin()
		queue_free()
	queue_redraw()


func _draw() -> void:
	if timer > 0:
		draw_circle(Vector2.ZERO, 2.0 + (SMOKE_FRAMES - timer) * 0.4, Color(1, 1, 1, 0.7))
		return
	var width: float = [6.0, 4.0, 2.0, 4.0][(_frame / 3) % 4]
	draw_rect(Rect2(Vector2(-width / 2.0, -6), Vector2(width, 12)), Color("#f4c542"))
