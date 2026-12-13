class_name EditorOverlay
extends Node2D
## Draws what the editor shows over the room: the grid, screen borders,
## sprite markers, the entrance, what surprise blocks hold, the hidden points
## and the cell under the pointer.

const GRID := Color(1, 1, 1, 0.08)
const SCREEN_LINE := Color(1, 1, 1, 0.3)
const ROOM_EDGE := Color(1, 0.85, 0.2, 0.8)
const CURSOR := Color(1, 1, 1, 0.9)
const ERASE_CURSOR := Color(1, 0.3, 0.3, 0.9)
const ENTRANCE := Color("#a8743f")
const SELECTION := Color(0.3, 0.8, 1.0, 0.9)
const EXIT := Color("#58d0c8")
const SCREEN_CELLS := 16
const FONT_SIZE := 8
## Dot colors for what a surprise block (or a disguised spinner) holds.
const CONTENT_COLORS := {
	AsciiLevel.Content.COIN: Color("#f4c542"),
	AsciiLevel.Content.GROW: Color("#e8708a"),
	AsciiLevel.Content.POWER: Color("#d9412b"),
	AsciiLevel.Content.KITE: Color("#f2efe4"),
	AsciiLevel.Content.EGG: Color("#5fbf5a"),
	AsciiLevel.Content.VINE: Color("#2f8a3c"),
}
## Marker colors of the sprite types.
const SPRITE_COLORS := {
	&"base:pill_bug": Color("#8b6fb0"),
	&"base:jabuti": Color("#4f9a4a"),
	&"base:jabuti_winged": Color("#7cc46e"),
	&"base:quero_quero": Color("#c9c3b5"),
	&"base:bromeliad": Color("#d4506e"),
	&"base:fire_lily": Color("#e7843a"),
	&"base:macaco": Color("#8a5a32"),
	&"base:kite": Color("#f2efe4"),
	&"base:gold_key": Color("#f4c542"),
	&"base:keyhole": Color("#333333"),
	&"base:hidden_guava": Color("#e8708a", 0.5),
	&"base:goal_tape": Color("#d9412b"),
}

var editor: LevelEditor


func _ready() -> void:
	z_index = 10


func _draw() -> void:
	if editor == null or editor.room == null:
		return
	var room := editor.room
	var tile := RoomData.TILE
	var view := editor.view_rect()
	var first := Vector2i((view.position / tile).floor()).clamp(Vector2i.ZERO, Vector2i(room.width, room.height))
	var last := Vector2i((view.end / tile).ceil()).clamp(Vector2i.ZERO, Vector2i(room.width, room.height))
	var line := 1.0 / editor.current_zoom()
	for x in range(first.x, last.x + 1):
		draw_line(Vector2(x * tile, first.y * tile), Vector2(x * tile, last.y * tile), SCREEN_LINE if x % SCREEN_CELLS == 0 else GRID, line)
	for y in range(first.y, last.y + 1):
		draw_line(Vector2(first.x * tile, y * tile), Vector2(last.x * tile, y * tile), GRID, line)
	draw_rect(Rect2(Vector2.ZERO, Vector2(room.width, room.height) * tile), ROOM_EDGE, false, line * 2.0)
	_draw_block_marks(first, last)
	for sprite in room.sprites:
		_draw_sprite(sprite)
	_draw_entrance(room.entrance)
	_draw_exits(view)
	_draw_selection()
	_draw_cursor()


func _draw_block_marks(first: Vector2i, last: Vector2i) -> void:
	var font := ThemeDB.fallback_font
	var room := editor.room
	for cell: Vector2i in room.props:
		if cell.x < first.x or cell.y < first.y or cell.x >= last.x or cell.y >= last.y:
			continue
		var origin := Vector2(cell * RoomData.TILE)
		var block := room.block_at(cell)
		var content: StringName = room.prop(cell, "content", &"")
		if content != &"":
			draw_circle(origin + Vector2(12, 4), 2.5, content_color(content))
		elif block == &"base:hidden_point":
			draw_rect(Rect2(origin + Vector2(1, 1), Vector2(14, 14)), Color(1, 1, 1, 0.5), false, 1.0)
			draw_string(font, origin + Vector2(5, 12), str(room.prop(cell, "number", 1)), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
		elif block == &"base:message" and room.prop(cell, "text", "") == "":
			draw_string(font, origin + Vector2(5, 12), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.RED)
	for y in range(first.y, last.y):
		for x in range(first.x, last.x):
			var cell := Vector2i(x, y)
			if room.block_at(cell) == &"base:surprise" and not room.props.has(cell):
				draw_circle(Vector2(cell * RoomData.TILE) + Vector2(12, 4), 2.5, content_color(&"base:coin"))
	var pipe := editor.pipe_preview()
	if not pipe.is_empty():
		for cell: Vector2i in RoomData.object_cells(pipe):
			draw_rect(Rect2(Vector2(cell * RoomData.TILE), Vector2.ONE * RoomData.TILE), Color(0.3, 0.8, 0.4, 0.5))


## The dot color of an item in a block.
static func content_color(content: StringName) -> Color:
	return CONTENT_COLORS.get(AsciiLevel.CONTENTS.get(content, AsciiLevel.Content.NONE), Color.MAGENTA)


func _draw_sprite(sprite: Dictionary) -> void:
	var cell: Vector2i = sprite.cell
	var rect := Rect2(Vector2(cell * RoomData.TILE) + Vector2(1, 1), Vector2(14, 14))
	draw_rect(rect, SPRITE_COLORS.get(sprite.type, Color.MAGENTA))
	draw_rect(rect, Color.BLACK, false, 1.0)
	var label := tr(sprite_name_key(sprite.type)).left(2)
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(1, 10), label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.BLACK)
	if sprite.extra != 0:
		draw_string(ThemeDB.fallback_font, rect.position + Vector2(8, 15), str(sprite.extra), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color.BLACK)


func _draw_entrance(feet: Vector2) -> void:
	var body := Rect2(feet - Vector2(6, 14), Vector2(12, 14))
	draw_rect(body, ENTRANCE)
	draw_rect(body, Color.BLACK, false, 1.0)
	draw_circle(feet - Vector2(-3, 10), 1.5, Color.BLACK)


## Screens with an exit get a tag at the top and a dot on their pipe mouths;
## where exits of any room arrive in this one gets a marker. The screen of the
## pipe being linked is lit.
func _draw_exits(view: Rect2) -> void:
	var room := editor.room
	var font := ThemeDB.fallback_font
	var line := 1.0 / editor.current_zoom()
	var top := maxf(view.position.y + 18.0 / editor.current_zoom(), 0.0)  # Below the tool bar.
	if not editor.link_from.is_empty() and editor.link_from.room == room.id:
		var lit := Rect2(editor.link_from.screen * RoomData.SCREEN, 0, RoomData.SCREEN, room.height * RoomData.TILE)
		draw_rect(lit, Color(EXIT, 0.15))
	for screen: int in room.exits:
		var target: Dictionary = room.exits[screen]
		var tag := Rect2(screen * RoomData.SCREEN + 2.0, top + 2.0, 60, 10)
		draw_rect(tag, Color(0, 0, 0, 0.6))
		draw_string(font, tag.position + Vector2(2, 8), tr(&"EDITOR_EXIT_TAG") % target.room, HORIZONTAL_ALIGNMENT_LEFT, 58, FONT_SIZE, EXIT)
	for object in room.objects:
		if room.exits.has(RoomData.pipe_screen(object)):
			draw_circle(Vector2(object.cell * RoomData.TILE) + _mouth_center(object.dir), 3.0, EXIT)
	for other: RoomData in editor.level.rooms.values():
		for screen: int in other.exits:
			var target: Dictionary = other.exits[screen]
			if target.room == room.id and target.position != Vector2.ZERO:
				var mark := Rect2(target.position + _exit_walk(target.type) - Vector2(6, 14), Vector2(12, 14))
				draw_rect(mark, EXIT, false, line * 2.0)
				draw_string(font, mark.position + Vector2(0, -2), tr(&"EDITOR_ARRIVAL_TAG") % [other.id, screen], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, EXIT)


## How far the capybara moves coming out of a pipe (PipeTravel.start_exit).
static func _exit_walk(type: int) -> Vector2:
	return [Vector2.ZERO, Vector2(-14, 0), Vector2(14, 0), Vector2(0, -30), Vector2(0, 15)][clampi(type, 0, 4)]


static func _mouth_center(dir: int) -> Vector2:
	return [Vector2(16, 4), Vector2(12, 16), Vector2(16, 12), Vector2(4, 16)][dir]


func _draw_selection() -> void:
	var tile := RoomData.TILE
	var line := 1.0 / editor.current_zoom()
	var rect := editor.selection_preview()
	if rect.has_area():
		var area := Rect2(Vector2(rect.position * tile), Vector2(rect.size * tile))
		draw_rect(area, Color(0.3, 0.8, 1.0, 0.15))
		draw_rect(area, SELECTION, false, line * 2.0)
	if not editor.pasting or editor.hover_cell == LevelEditor.NO_CELL:
		return
	var clip: Dictionary = EditorSession.clipboard
	var at := editor.hover_cell
	for entry: Array in clip.blocks:
		var look := AsciiLevel.look_of(entry[1], entry[2])
		if look != Vector2i(-1, -1):
			var cell_rect := Rect2(Vector2((entry[0] + at) * tile), Vector2.ONE * tile)
			draw_texture_rect_region(editor.tile_texture(), cell_rect, Rect2(look * tile, Vector2.ONE * tile), Color(1, 1, 1, 0.5))
	for sprite: Dictionary in clip.sprites:
		draw_rect(Rect2(Vector2((sprite.cell + at) * tile) + Vector2(1, 1), Vector2(14, 14)), SPRITE_COLORS.get(sprite.type, Color.MAGENTA) * Color(1, 1, 1, 0.5))
	draw_rect(Rect2(Vector2(at * tile), Vector2(clip.size * tile)), SELECTION, false, line * 2.0)


func _draw_cursor() -> void:
	var cell := editor.hover_cell
	if cell.x < 0 or cell.y < 0 or cell.x >= editor.room.width or cell.y >= editor.room.height:
		return
	var rect := Rect2(Vector2(cell * RoomData.TILE), Vector2.ONE * RoomData.TILE)
	if editor.tool == LevelEditor.Tool.SELECT:
		return
	if editor.tool == LevelEditor.Tool.BLOCKS and not editor.erasing:
		var look := AsciiLevel.look_of(editor.block, {"flip": editor.brush_flip})
		if editor.block == &"base:pipe":
			look = AsciiLevel.PIPE_DOOR_V
		if look != Vector2i(-1, -1):
			draw_texture_rect_region(editor.tile_texture(), rect, Rect2(look * RoomData.TILE, Vector2.ONE * RoomData.TILE), Color(1, 1, 1, 0.5))
	draw_rect(rect, ERASE_CURSOR if editor.erasing else CURSOR, false, 1.0)


static func sprite_name_key(type: StringName) -> StringName:
	return StringName("SPRITE_" + String(type).trim_prefix("base:").to_upper())


static func block_name_key(block: StringName) -> StringName:
	return StringName("BLOCK_" + String(block).trim_prefix("base:").to_upper())


static func item_name_key(content: StringName) -> StringName:
	return StringName("CONTENT_" + String(content).trim_prefix("base:").to_upper())
