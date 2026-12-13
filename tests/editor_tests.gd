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
	editor.queue_free()
	EditorSession.level = null
	await test_playtest_plays_the_edited_level()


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
	t._check(editor.room.objects[-1].dir == 1 and _tile(editor, Vector2i(30, 11)) == AsciiLevel.PIPE_DOOR_H, "dragging left makes a pipe facing right")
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
	var pasted := editor.room.block_at(Vector2i(62, 5)) == &"base:block" and editor.sprite_index_at(Vector2i(61, 6)) >= 0
	t._check(pasted and editor.selection == Rect2i(60, 5, 3, 2), "paste puts blocks and sprites at the new spot and selects them")
	editor.undo()
	t._check(editor.room.block_at(Vector2i(62, 5)) == BlockIds.EMPTY and editor.sprite_index_at(Vector2i(61, 6)) < 0, "one undo takes the whole paste back")
	editor.select_rect(Rect2i(50, 5, 3, 2))
	editor.begin_stroke(false)
	editor.stroke_to(Vector2i(51, 5))
	editor.stroke_to(Vector2i(51, 8))
	editor.end_stroke()
	var moved := editor.room.block_at(Vector2i(50, 8)) == &"base:block" and editor.sprite_index_at(Vector2i(51, 9)) >= 0
	t._check(moved and editor.room.block_at(Vector2i(50, 5)) == BlockIds.EMPTY, "dragging the selection moves what is in it")
	editor.undo()
	t._check(editor.room.block_at(Vector2i(50, 5)) == &"base:block" and editor.room.block_at(Vector2i(50, 8)) == BlockIds.EMPTY, "undo puts it back")
	editor.select_rect(Rect2i(50, 5, 3, 2))
	editor.delete_selection()
	t._check(editor.room.block_at(Vector2i(52, 5)) == BlockIds.EMPTY and editor.sprite_index_at(Vector2i(51, 6)) < 0, "erase clears the whole selection")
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
	var index := editor.sprite_index_at(cell)
	var replaced: bool = editor.room.sprites.size() == before + 1 and index >= 0 and editor.room.sprites[index].type == &"base:pill_bug"
	t._check(replaced, "a sprite placed on another replaces it")
	editor.undo()
	index = editor.sprite_index_at(cell)
	t._check(index >= 0 and editor.room.sprites[index].extra == 1, "undo brings back the first one with its extra")
	editor.paint(cell, true)
	t._check(editor.sprite_index_at(cell) < 0, "erasing removes the sprite")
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
