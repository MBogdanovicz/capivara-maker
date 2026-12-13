class_name EditorSession
extends RefCounted
## What survives switching between the level editor and a playtest: the
## level being edited, its file name and where the editor camera was.

const EDITOR_SCENE := "res://scenes/editor/level_editor.tscn"
const GAME_SCENE := "res://scenes/main.tscn"
const LEVELS_DIR := "user://levels"
## The game's own test room, which the editor can open as a copy.
const TEST_ROOM := "res://levels/test_room.json"

## The level in the editor (null before the editor first opens).
static var level: LevelData = null
## Name it was last saved or opened as ("" = never saved).
static var file_name := ""
## The room on screen in the editor.
static var room_id := ""
static var camera_position := Vector2.INF
static var zoom := 1.0
## True while the game plays the edited level.
static var playtesting := false
## Unsaved changes.
static var dirty := false
## What the select tool copied (EditSelection clip), kept across levels.
static var clipboard: Dictionary = {}


static func path_for(level_name: String) -> String:
	return "%s/%s.json" % [LEVELS_DIR, level_name]


## Names of the saved levels, sorted.
static func saved_levels() -> PackedStringArray:
	var names := PackedStringArray()
	var dir := DirAccess.open(LEVELS_DIR)
	if dir == null:
		return names
	for file in dir.get_files():
		if file.get_extension() == "json":
			names.append(file.get_basename())
	names.sort()
	return names


## A file name made safe: letters, digits, spaces, dashes and underscores.
static func clean_name(text: String) -> String:
	var out := ""
	for c in text.strip_edges():
		if c.is_valid_identifier() or c.is_valid_int() or c in " -_" or c.unicode_at(0) > 127:
			out += c
	return out.strip_edges().left(64)
