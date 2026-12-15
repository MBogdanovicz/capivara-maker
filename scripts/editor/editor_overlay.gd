class_name EditorOverlay
extends Node2D
## Draws what the editor shows over the room: the grid, screen borders,
## sprite markers, the entrance, what surprise blocks hold, the hidden points
## and the cell under the pointer.

## Teleport spots of block rules.
const SPOT := Color(0.9, 0.5, 1.0)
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
	&"base:platform": Color("#9a6a3a"),
	&"base:springboard": Color("#b5793a"),
}

var editor: LevelEditor
## Drawn sprite id -> [art hash, ImageTexture of its icon].
var _drawn_icons := {}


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
	_draw_exits()
	_draw_teleport_spots()
	_draw_selection()
	_draw_picked()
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
		if editor.level.sprites.has(content):
			# A drawn form item: its art at half size in the corner.
			draw_texture_rect(_drawn_texture(content, editor.level.sprites[content]), Rect2(origin + Vector2(8, 0), Vector2(8, 8)), false)
		elif content != &"":
			draw_circle(origin + Vector2(12, 4), 2.5, content_color(content))
		elif block == &"base:hidden_point":
			draw_rect(Rect2(origin + Vector2(1, 1), Vector2(14, 14)), Color(1, 1, 1, 0.5), false, 1.0)
			draw_string(font, origin + Vector2(5, 12), str(room.prop(cell, "number", 1)), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
		elif editor.level.acts_like(block) == &"base:message" and room.prop(cell, "text", "") == "":
			draw_string(font, origin + Vector2(5, 12), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.RED)
	for y in range(first.y, last.y):
		for x in range(first.x, last.x):
			var cell := Vector2i(x, y)
			if room.block_at(cell) == &"base:surprise" and not room.props.has(cell):
				draw_circle(Vector2(cell * RoomData.TILE) + Vector2(12, 4), 2.5, content_color(&"base:coin"))
	var box := editor.box_preview()
	if editor.box_fill and not editor.block in BlockIds.OBJECTS and box.has_area():
		draw_rect(Rect2(Vector2(box.position * RoomData.TILE), Vector2(box.size * RoomData.TILE)), Color(1, 1, 1, 0.25))
	var pipe := editor.object_preview()
	if not pipe.is_empty():
		for cell: Vector2i in RoomData.object_cells(pipe):
			draw_rect(Rect2(Vector2(cell * RoomData.TILE), Vector2.ONE * RoomData.TILE), Color(0.3, 0.8, 0.4, 0.5))


## The dot color of an item in a block.
static func content_color(content: StringName) -> Color:
	return CONTENT_COLORS.get(AsciiLevel.CONTENTS.get(content, AsciiLevel.Content.NONE), Color.MAGENTA)


func _draw_sprite(sprite: Dictionary) -> void:
	var cell: Vector2i = sprite.cell
	var art: Dictionary = editor.level.sprites.get(sprite.type, {})
	if not art.is_empty():
		# A drawn sprite shows its own art, its bottom middle on the cell's.
		var texture := _drawn_texture(sprite.type, art)
		var feet := Vector2(cell * RoomData.TILE) + Vector2(RoomData.TILE / 2.0, RoomData.TILE)
		draw_texture(texture, feet - Vector2(art.width / 2.0, art.height))
		return
	var rect := Rect2(Vector2(cell * RoomData.TILE) + Vector2(1, 1), Vector2(14, 14))
	if sprite.type == &"base:platform":
		_draw_platform(sprite, rect)
	draw_rect(rect, SPRITE_COLORS.get(sprite.type, Color.MAGENTA))
	draw_rect(rect, Color.BLACK, false, 1.0)
	var label := tr(sprite_name_key(sprite.type)).left(2)
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(1, 10), label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.BLACK)
	if sprite.extra != 0:
		draw_string(ThemeDB.fallback_font, rect.position + Vector2(8, 15), str(sprite.extra), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color.BLACK)


func _drawn_texture(id: StringName, art: Dictionary) -> ImageTexture:
	var art_hash := art.hash()
	var cached: Array = _drawn_icons.get(id, [])
	if cached.is_empty() or cached[0] != art_hash:
		cached = [art_hash, ImageTexture.create_from_image(SpriteArt.icon(art))]
		_drawn_icons[id] = cached
	return cached[1]


## A sprite's name: its translated type name, or a drawn sprite's own.
static func sprite_label(level: LevelData, type: StringName) -> String:
	if level != null and level.sprites.has(type):
		return level.sprites[type].name
	return TranslationServer.translate(sprite_name_key(type))


func _draw_entrance(feet: Vector2) -> void:
	var body := Rect2(feet - Vector2(6, 14), Vector2(12, 14))
	draw_rect(body, ENTRANCE)
	draw_rect(body, Color.BLACK, false, 1.0)
	draw_circle(feet - Vector2(-3, 10), 1.5, Color.BLACK)


## Linked pipes show their pair's letter at the mouth: a filled tag leads to
## the other pipe, an outlined one is only the way out of a one-way link. The
## pipes being linked are lit.
func _draw_exits() -> void:
	var room := editor.room
	var font := ThemeDB.fallback_font
	for object in room.objects:
		var id: int = object.get("id", 0)
		var picked := [editor.link_from, editor.link_to].any(func(pick: Dictionary) -> bool: return pick.get("room") == room.id and pick.get("pipe") == id)
		if picked:
			for cell: Vector2i in RoomData.object_cells(object):
				draw_rect(Rect2(Vector2(cell * RoomData.TILE), Vector2.ONE * RoomData.TILE), Color(EXIT, 0.45))
		if not editor.level.is_linked(room.id, object):
			continue
		var leads: bool = object.link.enter
		var tag := Rect2(Vector2(object.cell * RoomData.TILE) + _mouth_center(object.dir) - Vector2(6, 5), Vector2(12, 10))
		draw_rect(tag, EXIT if leads else Color(0, 0, 0, 0.6))
		draw_rect(tag, Color.BLACK if leads else EXIT, false, 1.0)
		draw_string(font, tag.position + Vector2(0, 8), object.get("label", ""), HORIZONTAL_ALIGNMENT_CENTER, 12, FONT_SIZE, Color.BLACK if leads else EXIT)


static func _mouth_center(dir: int) -> Vector2:
	return [Vector2(16, 4), Vector2(12, 16), Vector2(16, 12), Vector2(4, 16)][dir]


## The placed sprite or goal the side panel edits.
func _draw_picked() -> void:
	var item := PickedItem.find(editor)
	if item.is_empty() or editor.picked.room != editor.room.id:
		return
	var cells: Dictionary = RoomData.object_cells(item) if editor.picked.kind == "object" else {item.cell: true}
	var line := 1.0 / editor.current_zoom()
	for cell: Vector2i in cells:
		draw_rect(Rect2(Vector2(cell * RoomData.TILE), Vector2.ONE * RoomData.TILE), SELECTION, false, line * 2.0)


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
		var look := editor.block_tile(entry[1], entry[2])
		if not look.is_empty():
			var cell_rect := Rect2(Vector2((entry[0] + at) * tile), Vector2.ONE * tile)
			draw_texture_rect_region(look[0], cell_rect, look[1], Color(1, 1, 1, 0.5))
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
		var look := editor.block_tile(editor.block, {"flip": editor.brush_flip})
		if not look.is_empty():
			draw_texture_rect_region(look[0], rect, look[1], Color(1, 1, 1, 0.5))
	draw_rect(rect, ERASE_CURSOR if editor.erasing else CURSOR, false, 1.0)


## Where the drawn blocks' teleport rules send the capybara in this room: a
## ring with the block's name.
func _draw_teleport_spots() -> void:
	var font := ThemeDB.fallback_font
	for id: StringName in editor.level.blocks:
		for rule: Dictionary in editor.level.blocks[id].get("rules", []):
			for action: Dictionary in rule.actions:
				if action.action != &"teleport" or action.room != editor.room.id:
					continue
				var feet := RoomData.feet_of(action.cell)
				draw_arc(feet - Vector2(0, 8), 7.0, 0.0, TAU, 16, SPOT, 1.5)
				draw_string(font, feet + Vector2(-8, 6), editor.level.blocks[id].name.left(6), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE / 2, SPOT)


## A platform's whole width, with an arrow for where it goes.
func _draw_platform(sprite: Dictionary, rect: Rect2) -> void:
	var props := MovingPlatform.clean_props(sprite.get("props"))
	var bar := Rect2(rect.position, Vector2(props.width * RoomData.TILE - 2, 14))
	draw_rect(bar, SPRITE_COLORS[&"base:platform"] * Color(1, 1, 1, 0.6))
	draw_rect(bar, Color.BLACK, false, 1.0)
	var way: Vector2 = Vector2(MovingPlatform.DIR_VECTORS[props.dir]) * (1 if props.speed >= 0 else -1)
	var center := bar.get_center()
	draw_line(center - way * 5, center + way * 5, Color.WHITE, 2.0)
	draw_line(center + way * 5, center + way * 1 + way.orthogonal() * 4, Color.WHITE, 2.0)
	draw_line(center + way * 5, center + way * 1 - way.orthogonal() * 4, Color.WHITE, 2.0)


static func sprite_name_key(type: StringName) -> StringName:
	return StringName("SPRITE_" + String(type).trim_prefix("base:").to_upper())


## A block's name for the player: its translated name, or the name a drawn
## block was given.
static func block_label(level: LevelData, id: StringName) -> String:
	if level != null and level.blocks.has(id):
		return level.blocks[id].name
	return TranslationServer.translate(block_name_key(id))


static func block_name_key(block: StringName) -> StringName:
	return StringName("BLOCK_" + String(block).trim_prefix("base:").to_upper())


static func item_name_key(content: StringName) -> StringName:
	return StringName("CONTENT_" + String(content).trim_prefix("base:").to_upper())
