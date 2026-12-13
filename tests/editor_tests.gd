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
	editor.select_block(&"base:surprise_grow")
	editor.paint(cell)
	var level: AsciiLevel = editor.get_node("Level")
	var painted: bool = editor.room.block_at(cell) == &"base:surprise_grow" and _tile(editor, cell) == AsciiLevel.SURPRISE
	t._check(painted and level.content_at(cell) == AsciiLevel.Content.GROW, "painting puts the block in the room and on screen")
	editor.undo()
	t._check(editor.room.block_at(cell) == BlockIds.EMPTY and _tile(editor, cell) == Vector2i(-1, -1), "undo takes it away")
	editor.redo()
	t._check(editor.room.block_at(cell) == &"base:surprise_grow" and level.content_at(cell) == AsciiLevel.Content.GROW, "redo puts it back")
	editor.paint(cell, true)
	t._check(editor.room.block_at(cell) == BlockIds.EMPTY and EditorSession.dirty, "erasing clears it and marks the level changed")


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
