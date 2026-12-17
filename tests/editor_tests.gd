extends RefCounted
## Headless tests for the level editor: painting, strokes, undo/redo, sprites,
## the entrance, saving/opening and playtesting. Run from physics_tests.gd.

const EditorScene := preload("res://scenes/editor/level_editor.tscn")
const MainScene := preload("res://scenes/main.tscn")
const SAVE_NAME := "zz_editor_test"

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	var editor := await _open_editor()
	_test_paint_undo_redo(editor)
	_test_items_messages_flip(editor)
	_test_pipe_is_dragged_out(editor)
	_test_hidden_points_are_numbered(editor)
	_test_select_copy_move_delete(editor)
	_test_stroke_fills_gaps(editor)
	_test_big_coin_is_two_cells(editor)
	_test_sprites_and_entrance(editor)
	_test_save_and_open(editor)
	_test_rooms_and_exits(editor)
	_test_header_resizes_from_the_bottom(editor)
	_test_rules(editor)
	_test_pipe_bends(editor)
	_test_goal_and_checkpoint(editor)
	_test_box_objects_and_fill(editor)
	editor.queue_free()
	EditorSession.level = null
	await test_playtest_plays_the_edited_level()
	await test_pipe_exit_leads_to_the_linked_pipe()
	await test_goal_object_spawns_its_tape()


func _open_editor() -> LevelEditor:
	EditorSession.level = null
	var editor: LevelEditor = EditorScene.instantiate()
	t.add_child(editor)
	await t._frames(1)
	return editor


func _tile(editor: LevelEditor, cell: Vector2i) -> Vector2i:
	return (editor.get_node("Level") as AsciiLevel).tile_at(cell)


func _test_paint_undo_redo(editor: LevelEditor) -> void:
	var cell := Vector2i(5, 10)
	editor.select_block(&"base:surprise")
	editor.paint(cell)
	var level: AsciiLevel = editor.get_node("Level")
	var painted: bool = editor.room.block_at(cell) == &"base:surprise" and _tile(editor, cell) == AsciiLevel.SURPRISE
	t._check(painted and level.content_at(cell) == AsciiLevel.Content.COIN, "a surprise block holds a coin until given something else")
	editor.undo()
	t._check(editor.room.block_at(cell) == BlockIds.EMPTY and _tile(editor, cell) == Vector2i(-1, -1), "undo takes it away")
	editor.redo()
	t._check(editor.room.block_at(cell) == &"base:surprise" and _tile(editor, cell) == AsciiLevel.SURPRISE, "redo puts it back")
	editor.paint(cell, true)
	t._check(editor.room.block_at(cell) == BlockIds.EMPTY and EditorSession.dirty, "erasing clears it and marks the level changed")


func _test_items_messages_flip(editor: LevelEditor) -> void:
	var level: AsciiLevel = editor.get_node("Level")
	var cell := Vector2i(6, 10)
	editor.select_block(&"base:spinner")
	editor.paint(cell)
	editor.select_item(&"base:kite")
	editor.paint(cell)
	t._check(editor.room.prop(cell, "content") == &"base:kite" and level.content_at(cell) == AsciiLevel.Content.KITE, "an item dropped on a spinner goes inside")
	t._check(_tile(editor, cell) == AsciiLevel.DISGUISED, "and the spinner bumps like a surprise block")
	editor.select_item(&"base:guava")
	editor.paint(Vector2i(6, 11))
	t._check(editor.room.block_at(Vector2i(6, 11)) == BlockIds.EMPTY and editor.room.sprites.size() == 0, "an item needs a block to go in")
	editor.undo()
	t._check(level.content_at(cell) == AsciiLevel.Content.NONE and _tile(editor, cell) == AsciiLevel.SPINNER, "undo empties the spinner again")
	var asked: Array[Vector2i] = []
	editor.message_requested.connect(func(at: Vector2i) -> void: asked.append(at))
	editor.select_block(&"base:message")
	editor.paint(Vector2i(8, 10))
	t._check(asked == [Vector2i(8, 10)], "placing a message block asks for its text")
	editor.set_message(Vector2i(8, 10), "Olá!")
	t._check(editor.room.prop(Vector2i(8, 10), "text") == "Olá!", "the text is kept in the block")
	editor.paint(Vector2i(8, 10))
	t._check(asked.size() == 2 and editor.room.prop(Vector2i(8, 10), "text") == "Olá!", "clicking it again edits the same text")
	editor.select_block(&"base:triangle")
	editor.toggle_flip()
	editor.paint(Vector2i(9, 10))
	editor.toggle_flip()
	t._check(_tile(editor, Vector2i(9, 10)) == AsciiLevel.TRIANGLE_L, "a flipped ramp has its wall on the left")


func _test_pipe_is_dragged_out(editor: LevelEditor) -> void:
	editor.select_block(&"base:pipe")
	editor.drag(Vector2i(20, 10), Vector2i(20, 13))
	var pipe: Dictionary = editor.room.objects[-1] if not editor.room.objects.is_empty() else {}
	t._check(pipe.get("dir") == 0 and pipe.get("length") == 4, "dragging down from the mouth makes a pipe facing up (%s)" % pipe)
	var mouth := _tile(editor, Vector2i(21, 10)) == AsciiLevel.PIPE_DOOR_V
	t._check(mouth and _tile(editor, Vector2i(21, 13)) == AsciiLevel.PIPE, "two cells wide, the mouth enterable")
	editor.drag(Vector2i(30, 10), Vector2i(27, 10))
	t._check(editor.room.objects[-1].dir == 1 and _tile(editor, Vector2i(30, 11)) == AsciiLevel.PIPE_DOOR_RIGHT, "dragging left makes a pipe facing right")
	editor.drag(Vector2i(40, 14), Vector2i(40, 11))
	var level: AsciiLevel = editor.get_node("Level")
	var down: bool = _tile(editor, Vector2i(41, 14)) == AsciiLevel.PIPE_DOOR_DOWN and level.is_pipe_door(Vector2i(41, 14), true)
	t._check(down and level.is_pipe_door(Vector2i(30, 11), false), "pipes facing down or right have their rim on that side and stay enterable")
	editor.paint(Vector2i(40, 12), true)
	editor.paint(Vector2i(21, 12), true)
	t._check(editor.room.objects.size() == 1 and _tile(editor, Vector2i(20, 10)) == Vector2i(-1, -1), "erasing any part removes the pipe")
	editor.undo()
	t._check(editor.room.objects.size() == 2 and _tile(editor, Vector2i(20, 12)) == AsciiLevel.PIPE, "undo brings it back")


func _test_hidden_points_are_numbered(editor: LevelEditor) -> void:
	var notices: Array[StringName] = []
	editor.notice.connect(func(text: StringName) -> void: notices.append(text))
	editor.select_block(&"base:hidden_point")
	for x in 5:
		editor.paint(Vector2i(40 + x, 5))
	var numbers: Array = []
	for x in 5:
		numbers.append(editor.room.prop(Vector2i(40 + x, 5), "number", 0))
	t._check(numbers == [1, 2, 3, 4, 0] and notices.size() == 1, "hidden points are numbered 1 to 4 in order, no fifth (%s)" % [numbers])


func _test_select_copy_move_delete(editor: LevelEditor) -> void:
	editor.select_block(&"base:block")
	editor.begin_stroke(false)
	editor.stroke_to(Vector2i(50, 5))
	editor.stroke_to(Vector2i(52, 5))
	editor.end_stroke()
	editor.select_sprite(&"base:pill_bug")
	editor.paint(Vector2i(51, 6))
	editor.select_tool(LevelEditor.Tool.SELECT)
	editor.begin_stroke(false)
	editor.stroke_to(Vector2i(50, 5))
	editor.stroke_to(Vector2i(52, 6))
	editor.end_stroke()
	t._check(editor.selection == Rect2i(50, 5, 3, 2), "dragging with the select tool selects a box (%s)" % editor.selection)
	editor.copy_selection()
	editor.paste_at(Vector2i(60, 5))
	var pasted := editor.room.block_at(Vector2i(62, 5)) == &"base:block" and editor.room.sprite_index_at(Vector2i(61, 6)) >= 0
	t._check(pasted and editor.selection == Rect2i(60, 5, 3, 2), "paste puts blocks and sprites at the new spot and selects them")
	editor.undo()
	t._check(editor.room.block_at(Vector2i(62, 5)) == BlockIds.EMPTY and editor.room.sprite_index_at(Vector2i(61, 6)) < 0, "one undo takes the whole paste back")
	editor.select_rect(Rect2i(50, 5, 3, 2))
	editor.begin_stroke(false)
	editor.stroke_to(Vector2i(51, 5))
	editor.stroke_to(Vector2i(51, 8))
	editor.end_stroke()
	var moved := editor.room.block_at(Vector2i(50, 8)) == &"base:block" and editor.room.sprite_index_at(Vector2i(51, 9)) >= 0
	t._check(moved and editor.room.block_at(Vector2i(50, 5)) == BlockIds.EMPTY, "dragging the selection moves what is in it")
	editor.undo()
	t._check(editor.room.block_at(Vector2i(50, 5)) == &"base:block" and editor.room.block_at(Vector2i(50, 8)) == BlockIds.EMPTY, "undo puts it back")
	editor.select_rect(Rect2i(50, 5, 3, 2))
	editor.delete_selection()
	t._check(editor.room.block_at(Vector2i(52, 5)) == BlockIds.EMPTY and editor.room.sprite_index_at(Vector2i(51, 6)) < 0, "erase clears the whole selection")
	editor.undo()
	t._check(editor.room.block_at(Vector2i(52, 5)) == &"base:block", "and undo brings it back")
	editor.select_block(&"base:pipe")
	editor.drag(Vector2i(80, 10), Vector2i(80, 14))
	editor.select_rect(Rect2i(81, 13, 1, 1))
	editor.begin_stroke(false)
	editor.stroke_to(Vector2i(81, 13))
	editor.stroke_to(Vector2i(84, 13))
	editor.end_stroke()
	var pipe: Dictionary = editor.room.objects[-1]
	t._check(pipe.cell == Vector2i(83, 10) and pipe.length == 5, "selecting one cell of a pipe moves the whole pipe (%s)" % pipe)
	editor.select_tool(LevelEditor.Tool.BLOCKS)


func _test_stroke_fills_gaps(editor: LevelEditor) -> void:
	editor.select_block(&"base:block")
	editor.begin_stroke(false)
	editor.stroke_to(Vector2i(2, 5))
	editor.stroke_to(Vector2i(7, 5))
	editor.end_stroke()
	var filled := true
	for x in range(2, 8):
		filled = filled and editor.room.block_at(Vector2i(x, 5)) == &"base:block"
	t._check(filled, "a fast drag fills every cell between two points")
	editor.undo()
	t._check(editor.room.block_at(Vector2i(4, 5)) == BlockIds.EMPTY, "one undo takes back the whole stroke")


func _test_big_coin_is_two_cells(editor: LevelEditor) -> void:
	var cell := Vector2i(10, 4)
	editor.select_block(&"base:big_coin_top")
	editor.paint(cell)
	t._check(editor.room.block_at(cell + Vector2i.DOWN) == &"base:big_coin_bottom", "a big coin fills the cell below too")
	editor.paint(cell + Vector2i.DOWN, true)
	t._check(editor.room.block_at(cell) == BlockIds.EMPTY, "erasing its bottom half erases the top half")


func _test_sprites_and_entrance(editor: LevelEditor) -> void:
	var cell := Vector2i(8, 20)
	var before := editor.room.sprites.size()
	editor.select_sprite(&"base:quero_quero")
	editor.sprite_extra = 1
	editor.paint(cell)
	editor.select_sprite(&"base:pill_bug")
	editor.paint(cell)
	var index := editor.room.sprite_index_at(cell)
	var replaced: bool = editor.room.sprites.size() == before + 1 and index >= 0 and editor.room.sprites[index].type == &"base:pill_bug"
	t._check(replaced, "a sprite placed on another replaces it")
	editor.undo()
	index = editor.room.sprite_index_at(cell)
	t._check(index >= 0 and editor.room.sprites[index].extra == 1, "undo brings back the first one with its extra")
	editor.paint(cell, true)
	t._check(editor.room.sprite_index_at(cell) < 0, "erasing removes the sprite")
	editor.select_tool(LevelEditor.Tool.ENTRANCE)
	editor.paint(Vector2i(4, 20))
	t._check(editor.room.entrance == RoomData.feet_of(Vector2i(4, 20)), "the start tool moves the entrance")


func _test_save_and_open(editor: LevelEditor) -> void:
	editor.select_block(&"base:coin")
	editor.paint(Vector2i(3, 3))
	t._check(editor.save_level(SAVE_NAME) == OK and not EditorSession.dirty, "the level saves")
	editor.new_level()
	var errors := editor.open_level(SAVE_NAME)
	t._check(errors.is_empty() and editor.room.block_at(Vector2i(3, 3)) == &"base:coin", "and opens again with its blocks")
	t._check(SAVE_NAME in EditorSession.saved_levels(), "saved levels are listed")
	DirAccess.remove_absolute(EditorSession.path_for(SAVE_NAME))
	errors = editor.open_level("")
	t._check(errors.is_empty() and editor.room.width == 132, "the test room opens as a copy")


func _test_rooms_and_exits(editor: LevelEditor) -> void:
	editor.new_level()
	editor.select_block(&"base:pipe")
	editor.drag(Vector2i(10, 22), Vector2i(10, 24))
	editor.drag(Vector2i(14, 22), Vector2i(14, 24))
	editor.add_room()
	t._check(editor.room.id == "2" and editor.level.rooms.size() == 2, "a new room is added and shown")
	editor.drag(Vector2i(20, 22), Vector2i(20, 24))
	var level := editor.level
	var ids: Array = [level.room("main").objects[0].id, level.room("main").objects[1].id, level.room("2").objects[0].id]
	t._check(ids[0] != ids[1] and ids[1] != ids[2] and ids[2] > 0, "every pipe gets its own id")
	var asked := [0]
	editor.link_requested.connect(func() -> void: asked[0] += 1)
	editor.show_room("main")
	editor.select_tool(LevelEditor.Tool.EXITS)
	editor.paint(Vector2i(11, 23))
	t._check(editor.link_from.get("pipe", 0) == ids[0], "pressing any part of a pipe picks it")
	editor.show_room("2")
	editor.paint(Vector2i(21, 22))
	t._check(asked[0] == 1 and editor.link_to.get("pipe", 0) == ids[2], "picking the second pipe asks how they link")
	editor.confirm_link(false)
	level = editor.level
	var a := level.pipe("main", ids[0])
	var b := level.pipe("2", ids[2])
	var one_way: bool = level.pipe_target("main", a) == b and level.pipe_target("2", b).is_empty()
	t._check(one_way and a.label == "A" and b.label == "A", "a one-way link: the first pipe leads to the second, both show A")
	t._check(level.pipe_target("main", level.pipe("main", ids[1])).is_empty(), "the other pipe on that screen stays free")
	editor.paint(Vector2i(20, 23))
	t._check(editor.link_from.is_empty(), "a linked pipe cannot be picked again")
	editor.show_room("main")
	editor.paint(Vector2i(14, 22))
	editor.show_room("2")
	editor.paint(Vector2i(20, 22))
	t._check(asked[0] == 1, "nor linked to another pipe")
	editor.undo()
	t._check(not editor.level.is_linked("main", editor.level.pipe("main", ids[0])), "undo unlinks")
	editor.redo()
	editor.cancel_link()
	editor.paint(Vector2i(20, 23), true)
	level = editor.level
	t._check(not level.is_linked("2", level.pipe("2", ids[2])) and editor.room.objects.size() == 1, "the eraser on a linked pipe unlinks it and keeps it")
	editor.paint(Vector2i(20, 23), true)
	t._check(editor.room.objects.is_empty(), "the eraser again erases it")
	editor.undo()
	editor.undo()
	editor.remove_room()
	t._check(editor.level.rooms.size() == 1 and not editor.level.room("main").objects[0].has("link"), "removing a room removes the links to it")
	t._check(editor.room.id == "main", "and shows another room")
	editor.undo()
	t._check(editor.level.rooms.has("2") and editor.level.is_linked("main", editor.level.pipe("main", ids[0])), "undo brings the room and its links back")
	editor.show_room("main")
	editor.paint(Vector2i(11, 22), true)
	editor.paint(Vector2i(11, 22))
	editor.paint(Vector2i(14, 22))
	editor.confirm_link(true)
	level = editor.level
	var two_way: bool = level.pipe_target("main", level.pipe("main", ids[0])) == level.pipe("main", ids[1])
	two_way = two_way and level.pipe_target("main", level.pipe("main", ids[1])) == level.pipe("main", ids[0])
	t._check(two_way and level.pipe("main", ids[0]).label == "A", "after unlinking, a pipe links again, here two-way")
	editor.show_room("2")
	editor.set_start_room()
	t._check(editor.level.start_room == "2", "the level can start in another room")
	editor.undo()
	t._check(editor.level.start_room == "main", "undo moves the start back")


func _test_header_resizes_from_the_bottom(editor: LevelEditor) -> void:
	editor.new_level()
	editor.select_block(&"base:coin")
	editor.paint(Vector2i(3, 20))
	var entrance := editor.room.entrance
	editor.set_room_size(320, 30)
	var room := editor.room
	var grown: bool = room.height == 30 and room.block_at(Vector2i(3, 23)) == &"base:coin" and room.block_at(Vector2i(0, 29)) == &"base:ground"
	t._check(grown and room.entrance == entrance + Vector2(0, 48), "a taller room grows upward and keeps its contents on the ground")
	editor.set_header("Hills", 200)
	t._check(editor.level.name == "Hills" and editor.level.time == 200, "the level settings set the name and time")
	editor.undo()
	editor.undo()
	t._check(editor.room.height == 27 and editor.room.block_at(Vector2i(3, 20)) == &"base:coin", "undo restores the size")
	editor.set_room_size(160, 27)
	t._check(editor.room.width == 160, "a room can be made narrower")


func _test_rules(editor: LevelEditor) -> void:
	editor.set_option("consistent_p_speed_jump", true)
	var physics := GameRules.physics_for(editor.level.options, PlayerPhysics.new())
	t._check(physics.consistent_p_speed_jump and physics.kite_consistent_float, "a level's rules change only what it sets")
	editor.undo()
	t._check(not editor.level.options.get("consistent_p_speed_jump", false), "undo turns a rule back")


## The game plays the level from the editor, starting at its entrance.
func test_playtest_plays_the_edited_level() -> void:
	var level := LevelEditor.blank_level()
	level.first_room().entrance = RoomData.feet_of(Vector2i(6, LevelEditor.NEW_HEIGHT - 3))
	EditorSession.level = level
	EditorSession.playtesting = true
	var game := MainScene.instantiate()
	t.add_child(game)
	await t._frames(2)
	var player: Capybara = game.get_node("Capybara")
	t._check(absf(player.global_position.x - level.first_room().entrance.x) < 2.0, "the playtest starts at the edited entrance")
	game.queue_free()
	EditorSession.level = null
	EditorSession.playtesting = false
	await t._frames(1)


## A linked pipe takes the capybara to the other room and out of that pipe's
## mouth, standing on top of it.
func test_pipe_exit_leads_to_the_linked_pipe() -> void:
	var level := LevelEditor.blank_level()
	level.first_room().objects.append({"type": &"base:pipe", "cell": Vector2i(5, 22), "dir": 0, "length": 3, "id": 1})
	var other := LevelEditor.blank_room("2")
	other.objects.append({"type": &"base:pipe", "cell": Vector2i(20, 22), "dir": 0, "length": 3, "id": 2})
	level.add_room(other)
	level.link_pipes("main", 1, "2", 2, false)
	EditorSession.level = level
	EditorSession.playtesting = true
	var game := MainScene.instantiate()
	t.add_child(game)
	await t._frames(2)
	var player: Capybara = game.get_node("Capybara")
	player.visible = false
	player.pipe.door_cell = Vector2i(5, 22)
	game.call("_on_pipe_entered", PipeTravel.DOWN)
	await t._frames(45)
	var on_top := absf(player.global_position.x - 21 * 16) < 1.0 and absf(player.global_position.y - 22 * 16) < 1.0
	t._check(on_top and player.is_on_floor() and not player.pipe.is_active(), "the capybara comes out of the linked pipe onto its top")
	var can_go_back: bool = game.call("_pipe_leads_somewhere", Vector2i(20, 22), 21 * 16.0)
	player.pipe.try_enter(player, _press_down(), game.get_node("Level"), true)
	t._check(not can_go_back and not player.pipe.is_active(), "the way out of a one-way link cannot be entered")
	game.queue_free()
	EditorSession.level = null
	EditorSession.playtesting = false
	await t._frames(1)


static func _press_down() -> PlayerInput:
	var input := PlayerInput.new()
	input.down_held = true
	return input


func _test_pipe_bends(editor: LevelEditor) -> void:
	editor.new_level()
	editor.select_block(&"base:pipe")
	editor.begin_stroke(false)
	editor.stroke_to(Vector2i(10, 15))
	editor.stroke_to(Vector2i(10, 19))
	editor.stroke_to(Vector2i(14, 19))
	editor.end_stroke()
	var pipe: Dictionary = editor.room.objects[0]
	t._check(pipe.dir == 0 and pipe.length == 5 and pipe.get("bends") == [[1, 4]], "a drag that turns makes a pipe with a bend (%s)" % [pipe])
	var cells := RoomData.object_cells(pipe)
	var wide: bool = cells.has(Vector2i(15, 18)) and cells.has(Vector2i(15, 19)) and not cells.has(Vector2i(16, 19))
	t._check(wide and cells.get(Vector2i(10, 15)) == &"base:pipe_door_v" and cells.size() == 18, "the bend stays two cells wide (%d cells)" % cells.size())
	editor.begin_stroke(false)
	editor.stroke_to(Vector2i(30, 15))
	editor.stroke_to(Vector2i(30, 18))
	editor.stroke_to(Vector2i(33, 18))
	editor.stroke_to(Vector2i(30, 18))
	editor.end_stroke()
	t._check(not editor.room.objects[1].has("bends") and editor.room.objects[1].length == 4, "dragging back takes the bend away")
	var errors: Array[String] = []
	var back := LevelFormat.from_json(LevelFormat.to_json(editor.level), errors)
	t._check(back != null and back.first_room().objects[0].get("bends") == [[1, 4]], "bends are saved (%s)" % "; ".join(errors))


func _test_goal_and_checkpoint(editor: LevelEditor) -> void:
	editor.new_level()
	editor.select_block(&"base:goal")
	editor.paint(Vector2i(40, 24))
	var goal: Dictionary = editor.room.objects[0]
	t._check(goal.type == &"base:goal" and goal.length == GoalTape.POSTS_HEIGHT, "a click places goal posts of the usual height")
	editor.select_tool(LevelEditor.Tool.SELECT)
	editor.paint(Vector2i(40, 22))
	t._check(editor.picked.get("kind") == "object", "a click with the select tool picks the goal")
	PickedItem.set_value(editor, 2)
	t._check(editor.room.objects[0].get("exit") == 2 and editor.picked.get("kind") == "object", "the panel then changes its exit")
	editor.undo()
	t._check(not editor.room.objects[0].has("exit"), "as one undo step")
	editor.select_sprite(&"base:keyhole")
	editor.paint(Vector2i(10, 24))
	editor.select_tool(LevelEditor.Tool.SELECT)
	editor.paint(Vector2i(10, 24))
	PickedItem.set_value(editor, 1)
	t._check(editor.room.sprites.size() == 1 and editor.room.sprites[0].extra == 1, "a placed keyhole is picked and changed the same way")
	editor.paint(Vector2i(30, 10))
	t._check(editor.picked.is_empty(), "a click on nothing picks nothing")
	editor.select_sprite(&"base:keyhole")
	editor.paint(Vector2i(10, 24), true)
	editor.select_block(&"base:goal")
	goal = editor.room.objects[0]
	var room := editor.room
	var post: bool = RoomData.object_cells(goal).get(Vector2i(42, 20)) == &"base:post"
	t._check(room.block_at(Vector2i(40, 24)) == BlockIds.EMPTY and post, "the posts are part of the object, not loose blocks")
	editor.select_block(&"base:checkpoint")
	editor.drag(Vector2i(20, 24), Vector2i(20, 21))
	var checkpoint: Dictionary = editor.room.objects[1]
	var level: AsciiLevel = editor.get_node("Level")
	var tape_at := RoomData.feet_of(Vector2i(21, 23))
	t._check(checkpoint.length == 4 and level.midway_position == tape_at, "the checkpoint grows upward with its tape one cell above the ground")
	editor.paint(Vector2i(22, 22), true)
	t._check(editor.room.objects.size() == 1, "the eraser takes the whole checkpoint")
	var blocks := EditorPanel._palette_blocks()
	t._check(not &"base:post" in blocks and not &"base:midway" in blocks and &"base:goal" in blocks, "loose posts and tape are not in the palette")
	t._check(not &"base:goal_tape" in EditorPanel._palette_sprites(), "nor the loose goal tape")


## Goal posts made in the editor bring their tape, which travels their height.
func test_goal_object_spawns_its_tape() -> void:
	var level := LevelEditor.blank_level()
	level.first_room().objects.append({"type": &"base:goal", "cell": Vector2i(20, 24), "dir": 0, "length": 6})
	EditorSession.level = level
	EditorSession.playtesting = true
	var game := MainScene.instantiate()
	t.add_child(game)
	await t._frames(2)
	var tapes := game.get_node("Goals").get_children()
	var tape: GoalTape = tapes[0] if tapes.size() == 1 else null
	var placed := tape != null and tape.sprite_position.x == 21 * 16 and absf(tape.sprite_position.y - 23 * 16) <= 4.0
	var travel := tape != null and tape.turn_frames == GoalTape.TURN_FRAMES - 64
	t._check(placed and travel, "the tape starts in the middle, one cell up, and travels 4 cells less")
	game.queue_free()
	EditorSession.level = null
	EditorSession.playtesting = false
	await t._frames(1)


func _test_box_objects_and_fill(editor: LevelEditor) -> void:
	editor.new_level()
	var level: AsciiLevel = editor.get_node("Level")
	editor.select_block(&"base:terrain")
	editor.drag(Vector2i(14, 20), Vector2i(10, 24))
	var terrain: Dictionary = editor.room.objects[0]
	var placed: bool = terrain.cell == Vector2i(10, 20) and terrain.width == 5 and terrain.length == 5
	placed = placed and _tile(editor, Vector2i(12, 20)) == AsciiLevel.GROUND and _tile(editor, Vector2i(12, 22)) == AsciiLevel.SOIL
	t._check(placed, "terrain is a box: ground on top, solid earth below")
	t._check(AsciiLevel.has_collision(level.tile_at(Vector2i(12, 22))), "solid earth is solid")
	editor.select_block(&"base:hill")
	editor.drag(Vector2i(20, 18), Vector2i(23, 24))
	var cells := RoomData.object_cells(editor.room.objects[1])
	var hill: bool = cells[Vector2i(21, 18)] == &"base:ledge" and cells[Vector2i(20, 20)] == &"base:hill_side"
	hill = hill and cells[Vector2i(23, 20)] == [&"base:hill_side", {"flip": true}] and cells[Vector2i(21, 20)] == &"base:dirt_front"
	t._check(hill, "a hill has a one-way top, its two sides and a fill")
	t._check(_tile(editor, Vector2i(21, 18)) == AsciiLevel.LEDGE, "the hill top lands like the reference level's ledges")
	editor.select_block(&"base:platform")
	editor.drag(Vector2i(30, 15), Vector2i(34, 18))
	var platform: Dictionary = editor.room.objects[2]
	t._check(platform.width == 5 and platform.length == 1 and _tile(editor, Vector2i(34, 15)) == AsciiLevel.ONE_WAY, "a platform stretches sideways only")
	var errors: Array[String] = []
	var back := LevelFormat.from_json(LevelFormat.to_json(editor.level), errors)
	t._check(back != null and back.first_room().objects == editor.room.objects, "box objects are saved (%s)" % "; ".join(errors))
	editor.paint(Vector2i(31, 15), true)
	t._check(editor.room.objects.size() == 2, "the eraser takes a whole box object")
	editor.select_block(&"base:coin")
	editor.toggle_box_fill()
	editor.drag(Vector2i(40, 10), Vector2i(42, 11))
	var coins := 0
	for y in range(10, 12):
		for x in range(40, 43):
			coins += 1 if editor.room.block_at(Vector2i(x, y)) == &"base:coin" else 0
	t._check(coins == 6 and editor.room.block_at(Vector2i(43, 10)) == BlockIds.EMPTY, "box fill paints a box of blocks")
	editor.undo()
	t._check(editor.room.block_at(Vector2i(41, 11)) == BlockIds.EMPTY, "and undoes as one step")
	editor.toggle_box_fill()
