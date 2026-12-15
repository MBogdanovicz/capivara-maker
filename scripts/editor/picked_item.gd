class_name PickedItem
extends RefCounted
## A placed sprite or goal the level editor's side panel edits: clicking one
## already placed with the same tool picks it (instead of placing another),
## and the panel's Exit / Extra row then changes it. LevelEditor.picked holds
## {room, cell, kind ("sprite" or "object")}.


## Picks the sprite at `index` of the editor's room when it is of the kind
## being placed (not platforms: clicking those opens their own window).
static func pick_sprite(editor: LevelEditor, index: int) -> bool:
	var room := editor.room
	if index < 0 or room.sprites[index].type != editor.sprite_type or editor.sprite_type == &"base:platform":
		return false
	editor.picked = {"room": room.id, "cell": room.sprites[index].cell, "kind": "sprite"}
	editor.sprite_extra = room.sprites[index].get("extra", 0)
	return true


## A click (no drag) with the goal on a goal already placed picks it.
static func pick_goal(editor: LevelEditor, object: Dictionary, clicked: bool) -> bool:
	if object.get("type") != &"base:goal" or not clicked:
		return false
	var index := goal_at(editor.room, object.cell)
	if index < 0:
		return false
	var goal: Dictionary = editor.room.objects[index]
	editor.picked = {"room": editor.room.id, "cell": goal.cell, "kind": "object"}
	editor.sprite_extra = goal.get("exit", PackPlay.EXIT_NORMAL)
	return true


static func goal_at(room: RoomData, cell: Vector2i) -> int:
	for i in room.objects.size():
		if room.objects[i].type == &"base:goal" and RoomData.object_cells(room.objects[i]).has(cell):
			return i
	return -1


## The picked sprite or goal in `room` (or {} when there is none any more).
static func find(editor: LevelEditor) -> Dictionary:
	var picked := editor.picked
	if picked.is_empty() or not editor.level.rooms.has(picked.room):
		return {}
	var room: RoomData = editor.level.rooms[picked.room]
	if picked.kind == "sprite":
		var index := room.sprite_index_at(picked.cell)
		return room.sprites[index] if index >= 0 else {}
	for object in room.objects:
		if object.type == &"base:goal" and object.cell == picked.cell:
			return object
	return {}


## Sets the picked item's extra (a goal's exit) as one undo step.
static func set_value(editor: LevelEditor, value: int) -> void:
	var item := find(editor)
	if item.is_empty():
		return
	var key := "extra" if editor.picked.kind == "sprite" else "exit"
	if item.get(key, 0) == value:
		return
	var picked := editor.picked
	editor.edit_level(func() -> void:
		var found := find(editor)
		if picked.kind == "object" and value == PackPlay.EXIT_NORMAL:
			found.erase(key)
		else:
			found[key] = value)
	editor.picked = picked
