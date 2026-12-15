class_name BlockPresets
extends RefCounted
## Built-in blocks made of the same pieces as a creator's drawn block: a look
## and a template's behavior (BlockTemplates). They are base blocks like any
## other (ids base:note_block, base:wall_jump): fixed in the editor's list,
## usable as a drawn block's acts-like, never stored in the level. AsciiLevel
## adds them to the drawn atlas (with_builtin()). Like every base block, a
## creator changes one by drawing a new block that acts like it (and the
## Template menu gives that block the same rules to edit).

const NAMES: Array[StringName] = [&"wall_jump", &"note_block"]
## Pieces of the palace switch object (2x2, RoomData.object_cells): built-in
## too, but placed only by their object (not in any list or Model menu).
## The top pieces are pressed from above (ROM: Map16 $EC-$FB, only the top
## two tiles react, $00:EE85); the top row then goes away and the bottom one
## turns into the flat switch (sprite $60, 32x16, solid).
const PARTS: Array[StringName] = [&"palace_tl", &"palace_tr", &"palace_bl", &"palace_br", &"palace_fl", &"palace_fr"]
## The level palette each look uses.
const PALETTE := {
	&"wall_jump": 3, &"note_block": 3, &"palace_tl": 4, &"palace_tr": 4, &"palace_bl": 4, &"palace_br": 4,
	&"palace_fl": 4, &"palace_fr": 4,
}
## Looks, 16 rows of 16: "." transparent, 1-9 and a-f a color of PALETTE.
const LOOKS := {
	# Light blue with a white star.
	&"wall_jump": [
		"6666666666666666", "6aaaaaaaaaaaaaa6", "6a99999999999995", "6a99999ff9999995",
		"6a99999ff9999995", "6a9999ffff999995", "6a9ffffffffff995", "6a99ffffffff9995",
		"6a999ffffff99995", "6a9999ffff999995", "6a999ffffff99995", "6a999fff9fff9995",
		"6a99ff99999ff995", "6a99999999999995", "6555555555555555", "6666666666666666",
	],
	# A cream block with a note.
	&"note_block": [
		"dddddddddddddddd", "d77777777777777c", "d77777777888777c", "d77777777878877c",
		"d77777777877877c", "d77777777877777c", "d77777777877777c", "d77777777877777c",
		"d77777777877777c", "d77777888877777c", "d77778888877777c", "d77778888777777c",
		"d77777887777777c", "d77777777777777c", "dccccccccccccccc", "cccccccccccccccc",
	],
	# The palace switch (placeholder art, a yellow button): top-left.
	&"palace_tl": [
		"................", "................", "................", "................",
		"................", "...........bbbbb", ".........bbbb111", "........bb777111",
		".......bb7777111", "......bb77777111", ".....bb177777111", ".....b1177777111",
		"....bb1111111111", "....b11111111111", "....b11111111111", "...bb11111111111",
	],
	# Top-right.
	&"palace_tr": [
		"................", "................", "................", "................",
		"................", "bbbbb...........", "111bbbb.........", "111111bb........",
		"1111222bb.......", "11112222bb......", "111112222bb.....", "1111112222b.....",
		"1111111222bb....", "11111112222b....", "11111111222b....", "11111111222bb...",
	],
	# Bottom-left.
	&"palace_bl": [
		"...bb11111111111", "...b111111111111", "bbbb111111111111", "b212222222222222",
		"b212222222222222", "b212222222222222", "b212222222222222", "b212222222222222",
		"b212222222222222", "b212222222222222", "b212222222222222", "b212222222222222",
		"b212222222222222", "b212222222222222", "b222222222222222", "bbbbbbbbbbbbbbbb",
	],
	# Bottom-right.
	&"palace_br": [
		"11111111122bb...", "111111111221b...", "111111111111bbbb", "222222222222222b",
		"222222222222222b", "222222222222222b", "222222222222222b", "222222222222222b",
		"222222222222222b", "222222222222222b", "222222222222222b", "222222222222222b",
		"222222222222222b", "222222222222222b", "222222222222222b", "bbbbbbbbbbbbbbbb",
	],
	# Pressed flat (the bottom row once pressed): left.
	&"palace_fl": [
		"...bbbbbbbbbbbbb", "...b117777771111", "...b111111111111", "...b111111111111",
		"...b111111111111", "bbbbbbbbbbbbbbbb", "b212222222222222", "b212222222222222",
		"b212222222222222", "b212222222222222", "b212222222222222", "b212222222222222",
		"b212222222222222", "b212222222222222", "b212222222222222", "bbbbbbbbbbbbbbbb",
	],
	# Pressed flat: right.
	&"palace_fr": [
		"bbbbbbbbbbbbb...", "111111111111b...", "111111111111b...", "111111111111b...",
		"111111111111b...", "bbbbbbbbbbbbbbbb", "222222222222222b", "222222222222222b",
		"222222222222222b", "222222222222222b", "222222222222222b", "222222222222222b",
		"222222222222222b", "222222222222222b", "222222222222222b", "bbbbbbbbbbbbbbbb",
	],
}


static func id_of(preset: StringName) -> StringName:
	return StringName("base:" + String(preset))


## The built-in a base id stands for, or &"".
static func of(id: StringName) -> StringName:
	var preset := StringName(String(id).trim_prefix("base:"))
	return preset if preset in NAMES and id == id_of(preset) else &""


static func is_builtin(id: StringName) -> bool:
	return of(id) != &""


## `blocks` (a level's drawn blocks) plus the built-ins. A drawn block that
## acts like a built-in gets its solidity and, when it has no rules of its
## own, its rules (the original block's behavior with another look).
static func with_builtin(blocks: Dictionary) -> Dictionary:
	var all := {}
	for preset in NAMES + PARTS:
		all[id_of(preset)] = art(preset)
	for id: StringName in blocks:
		var block: Dictionary = blocks[id]
		if is_builtin(block.acts_like):
			var base: Dictionary = all[block.acts_like]
			block = block.duplicate()
			block.acts_like = base.acts_like
			if (block.get("rules", []) as Array).is_empty():
				block.rules = base.rules
		all[id] = block
	return all


## The built-in's block: its look with its template's behavior.
static func art(preset: StringName) -> Dictionary:
	var level := LevelData.new()
	var block := BlockArt.new_block(TranslationServer.translate(StringName("BLOCK_" + String(preset).to_upper())))
	block.palette = PALETTE[preset]
	var frame := BlockArt.blank_frame()
	var rows: Array = LOOKS[preset]
	for y in BlockArt.SIZE:
		var row: String = rows[y]
		for x in BlockArt.SIZE:
			frame[y * BlockArt.SIZE + x] = 0 if row[x] == "." else row[x].hex_to_int()
	block.frames = [frame]
	level.blocks[&"level:1"] = block
	if preset in PARTS:
		block.acts_like = &"base:block"
		var left := preset == &"palace_tl"
		if left or preset == &"palace_tr":
			# Pressed: the top row goes, the bottom row lies flat.
			var x := 0 if left else -1
			var turns := {
				Vector2i(x, 0): BlockIds.EMPTY, Vector2i(x + 1, 0): BlockIds.EMPTY,
				Vector2i(x, 1): id_of(&"palace_fl"), Vector2i(x + 1, 1): id_of(&"palace_fr"),
			}
			block.rules = [BlockTemplates.palace_press(-1, turns)]
		return block
	BlockTemplates.apply(level, &"level:1", preset)
	return level.blocks[&"level:1"]
