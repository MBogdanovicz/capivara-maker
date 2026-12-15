extends RefCounted
## Headless tests for importing Lunar Magic graphics (SnesGraphics,
## GraphicsImportWindow, credits). Run from physics_tests.gd, whose helpers they use.

const EditorScene := preload("res://scenes/editor/level_editor.tscn")
const ZIP_PATH := "user://test_lm_pack.zip"

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	test_decode_tile()
	test_palettes()
	test_cut_and_paste()
	test_credits()
	await test_import_into_character()


## One tile: pixel (0,0) uses plane 0 (index 1), pixel (7,1) plane 3 (8),
## pixel (1,0) planes 1 and 2 (6).
func _tile_bytes() -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(SnesGraphics.TILE_BYTES)
	data[0] = 0x80  # Row 0, plane 0.
	data[1] = 0x40  # Row 0, plane 1.
	data[16] = 0x40  # Row 0, plane 2.
	data[16 + 3] = 0x01  # Row 1, plane 3.
	return data


func test_decode_tile() -> void:
	var data := _tile_bytes()
	data.append_array(_tile_bytes())
	data.append(7)  # A partial tile is dropped.
	var tiles := SnesGraphics.decode_4bpp(data)
	t._check(tiles.size() == 2, "a .bin holds 32-byte tiles (%d)" % tiles.size())
	var tile: PackedByteArray = tiles[0]
	t._check(tile[0] == 1 and tile[1] == 6 and tile[15] == 8 and tile[2] == 0, "4 bits per pixel, planes 0-1 then 2-3 (%d %d %d)" % [tile[0], tile[1], tile[15]])


func test_palettes() -> void:
	var rgb := PackedByteArray()
	rgb.resize(768)
	rgb[3 * 17] = 255  # Color 17 (row 1, color 1): red.
	var colors := SnesGraphics.read_palette(rgb)
	t._check(colors.size() == 256 and colors[17] == Color8(255, 0, 0), "a 768-byte palette is 8-bit RGB")
	var snes := PackedByteArray([0, 0, 0x1F, 0x7C])  # Color 1: red 31, blue 31.
	snes.resize(32)
	colors = SnesGraphics.read_palette(snes)
	t._check(colors.size() == 256 and colors[1] == Color(1, 0, 1), "other palettes are SNES 15-bit colors (%s)" % colors[1])
	t._check(SnesGraphics.read_palette(PackedByteArray([1, 2, 3])).is_empty(), "anything else is not a palette")
	var row := SnesGraphics.row_colors(colors, 0)
	t._check(row.size() == 15 and row[0] == Color(1, 0, 1), "a row gives 15 colors (color 0 is transparent)")


func test_cut_and_paste() -> void:
	var tiles := SnesGraphics.decode_4bpp(_tile_bytes())
	var cut := SnesGraphics.cut(tiles, Rect2i(0, 0, 2, 1), false)
	t._check(cut.size() == 16 * 8 and cut[0] == 1 and cut[8] == 0, "a cut of 2 x 1 tiles (missing tiles are transparent)")
	var flipped := SnesGraphics.cut(tiles, Rect2i(0, 0, 1, 1), true)
	t._check(flipped[7] == 1 and flipped[8] == 8, "mirrored")
	var frame := PackedByteArray()
	frame.resize(16 * 16)
	frame.fill(3)
	var out := SnesGraphics.paste(frame, 16, 16, SnesGraphics.cut(tiles, Rect2i(0, 0, 1, 1), false), Vector2i(8, 8), Vector2i(12, 4))
	t._check(out[4 * 16 + 12] == 1 and out[4 * 16 + 14] == 3 and out[5 * 16 + 15] == 3,
		"pasting keeps what is under transparent pixels and drops what falls outside")


func test_credits() -> void:
	var art := SpriteArt.new_sprite("A")
	LevelFormat.add_credit(art, "  Someone, smwcentral  ")
	LevelFormat.add_credit(art, "Someone, smwcentral")
	t._check(art.credits == ["Someone, smwcentral"], "a credit is kept once (%s)" % [art.credits])
	var level := LevelEditor.blank_level()
	level.sprites[&"sprite:1"] = art
	var block := BlockArt.new_block("B")
	LevelFormat.add_credit(block, "Other")
	level.blocks[&"level:1"] = block
	var errors: Array[String] = []
	var back := LevelFormat.from_json(LevelFormat.to_json(level), errors)
	var ok: bool = back != null and back.sprites[&"sprite:1"].credits == ["Someone, smwcentral"] and back.blocks[&"level:1"].credits == ["Other"]
	t._check(ok, "credits are saved with sprites and blocks (%s)" % ", ".join(errors))


func _write_zip() -> void:
	var zip := ZIPPacker.new()
	zip.open(ZIP_PATH)
	zip.start_file("Pack/GFX32.bin")
	var sheet := PackedByteArray()
	for i in 4:
		sheet.append_array(_tile_bytes())
	zip.write_file(sheet)
	zip.close_file()
	zip.start_file("Pack/colors.pal")
	var pal := PackedByteArray()
	pal.resize(768)
	pal[3 * (8 * 16 + 1)] = 200  # Row 8, color 1.
	zip.write_file(pal)
	zip.close_file()
	zip.start_file("Credits.txt")
	zip.write_file("Made by Someone\n\nFree to use, just give credit\n".to_utf8_buffer())
	zip.close_file()
	zip.close()


func test_import_into_character() -> void:
	_write_zip()
	EditorSession.level = null
	var editor: LevelEditor = EditorScene.instantiate()
	t.add_child(editor)
	await t._frames(1)
	var characters: SpriteEditor = null
	for node in editor.find_children("*", "", true, false):
		if node is SpriteEditor and (node as SpriteEditor).for_character:
			characters = node
	characters.open()
	characters._add_sprite()
	var window: GraphicsImportWindow = characters._import_window
	window.open(Vector2i(16, 32))
	t._check(window.open_zip(ZIP_PATH), "a zip's .bin opens")
	t._check(window.credit() == "Made by Someone / Free to use, just give credit", "its credits text fills the credits (%s)" % window.credit())
	window._credit.text = ""
	window._show_status()
	t._check(window._paste.disabled, "no pasting without credits")
	window._credit.text = "Someone"
	window._show_status()
	window.select(Rect2i(0, 0, 2, 2))
	window._x.value = 4
	window._y.value = 16
	window._colors.button_pressed = true
	window.paste()
	var art: Dictionary = editor.level.characters.values()[0]
	var frame: PackedByteArray = art.states[&"small_idle"].frames[0]
	t._check(frame[16 * 16 + 4] == 1 and frame[16 * 16 + 12] == 1, "the tiles land in the shown frame at the spot")
	t._check(art.colors[0] == Color8(200, 0, 0) and art.credits == ["Someone"], "with the row's colors and the credit")
	window._x.value = 0
	window._y.value = 0
	window.select(Rect2i(0, 0, 1, 1))
	window.paste()
	frame = editor.level.characters.values()[0].states[&"small_idle"].frames[0]
	t._check(frame[0] == 1 and frame[16 * 16 + 4] == 0, "pasting again erases the frame first")
	window._keep.button_pressed = true
	window._x.value = 8
	window.paste()
	frame = editor.level.characters.values()[0].states[&"small_idle"].frames[0]
	t._check(frame[0] == 1 and frame[8] == 1, "unless Keep drawing is on")
	t._check(window.visible, "the window stays open after pasting")
	window.hide()
	editor.queue_free()
	EditorSession.level = null
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ZIP_PATH))
	await t._frames(1)
