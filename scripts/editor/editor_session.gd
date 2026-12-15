class_name EditorSession
extends RefCounted
## What survives switching between the level editor and a playtest: the
## level being edited, its file name and where the editor camera was.

const EDITOR_SCENE := "res://scenes/editor/level_editor.tscn"
const GAME_SCENE := "res://scenes/main.tscn"
const MAP_EDITOR_SCENE := "res://scenes/editor/map_editor.tscn"
const LEVELS_DIR := "user://levels"
const PACKS_DIR := "user://packs"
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
## The pack the edited level belongs to (null = a level on its own), its
## file name and the level's id in it. Saving such a level saves the pack.
static var pack: PackData = null
static var pack_file := ""
static var pack_level := ""
## Pack changes not saved yet (its list, or a level edited earlier).
static var pack_dirty := false
## What the select tool copied (EditSelection clip), kept across levels.
static var clipboard: Dictionary = {}


static func path_for(level_name: String) -> String:
	return "%s/%s.json" % [LEVELS_DIR, level_name]


static func pack_path(pack_name: String) -> String:
	return "%s/%s.json" % [PACKS_DIR, pack_name]


## True when the edited level is one of the open pack's levels.
static func in_pack() -> bool:
	return pack != null and pack.levels.has(pack_level)


## Saves the open pack under its name (ERR_INVALID_PARAMETER when it has
## none yet).
static func save_pack() -> Error:
	if pack == null:
		return ERR_DOES_NOT_EXIST
	var pack_name := clean_name(pack.name)
	if pack_name == "":
		return ERR_INVALID_PARAMETER
	DirAccess.make_dir_recursive_absolute(PACKS_DIR)
	var result := PackFormat.save_file(pack, pack_path(pack_name))
	if result == OK:
		pack_file = pack_name
		pack_dirty = false
		if in_pack():
			dirty = false
	return result


## The pack keeps the level being left (with its unsaved changes) in memory.
static func leave_level() -> void:
	if in_pack() and dirty:
		pack_dirty = true
	pack_level = ""


## Names of the saved levels (or packs), sorted.
static func saved_levels(folder := LEVELS_DIR) -> PackedStringArray:
	var names := PackedStringArray()
	var dir := DirAccess.open(folder)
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
