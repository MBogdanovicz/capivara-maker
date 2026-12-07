class_name HiddenGuava
extends Node2D
## An invisible spot that turns into a guava when the capybara touches it (the
## reference game's invisible mushroom, sprite $C7, ROM `$03:C30F`): the guava
## appears 15 px higher and pops up at -64, walking the way the capybara
## moves; it cannot be collected for 32 frames.

## Sprite clipping 0 (ROM `$03:B56C`): 12 x 10, 3 px above the feet.
const CONTACT_RECT := Rect2(-6, -13, 12, 10)
const RISE := 15.0


func _physics_process(_delta: float) -> void:
	if WorldClock.is_frozen():
		return
	var rect := Rect2(global_position + CONTACT_RECT.position, CONTACT_RECT.size)
	var player := get_tree().get_first_node_in_group(&"player") as Capybara
	if player == null or not rect.intersects(player.get_contact_rect(), true):
		return
	var item := PowerItem.new()
	item.kind = PowerItem.Kind.GUAVA
	get_parent().add_child(item)
	item.pop_up(global_position + Vector2(0, -RISE), -1 if player.x_speed < 0.0 else 1, PowerItem.HIDDEN_GUAVA_DELAY)
	queue_free()
