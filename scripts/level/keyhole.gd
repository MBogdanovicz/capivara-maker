class_name Keyhole
extends Node2D
## A keyhole (the reference game's sprite $0E, ROM `$01:E1C8`): when the key
## in the capybara's hands touches it, it opens and the level ends through
## its secret exit. A capybara riding the anteater with the key in its mouth
## opens it too, by touching it with the capybara's own box (`$01:E1DB-E1F1`).
## The original then shrinks a spotlight around it while
## everything is frozen; here the room just freezes and ends the level.

signal opened

## Sprite clipping 10 with the 8 px init shift ($01:E1B8): 1 x 2 px, 3 px
## right of its left edge and 7 px below its top.
const CONTACT_RECT := Rect2(3, -9, 1, 2)

var is_open := false
## The secret exit it opens (1-3, PackPlay); the placed sprite's extra + 1.
var exit := 1


func _physics_process(_delta: float) -> void:
	if is_open or WorldClock.is_frozen():
		return
	var rect := Rect2(global_position + CONTACT_RECT.position, CONTACT_RECT.size)
	var capybara := get_tree().get_first_node_in_group(&"player") as Capybara
	if capybara != null and capybara.mount != null and capybara.mount.tongue.has_key() \
			and rect.intersects(capybara.get_contact_rect(), true):
		_open()
		return
	for node in get_tree().get_nodes_in_group(&"keys"):
		var key := node as GoldKey
		if key != null and key.mode == PillBug.Mode.CARRIED and rect.intersects(key.get_contact_rect(), true):
			_open()
			return


func _open() -> void:
	is_open = true
	queue_redraw()
	opened.emit()


## Placeholder art: a dark keyhole 8 x 16 px (original drawing).
func _draw() -> void:
	var color := Color("#1c1a24") if not is_open else Color("#f2d64b")
	draw_circle(Vector2(4, -12), 3.5, color)
	draw_colored_polygon(PackedVector2Array([Vector2(2, -11), Vector2(6, -11), Vector2(7, 0), Vector2(1, 0)]), color)
