class_name BlockPresets
extends RefCounted
## Built-in blocks made of the same pieces as a creator's drawn block: a look
## and a template's behavior (BlockTemplates). They are base blocks like any
## other (ids base:note_block, base:wall_jump): fixed in the editor's list,
## usable as a drawn block's acts-like, never stored in the level. AsciiLevel
## adds them to the drawn atlas (with_builtin()). A creator who wants to
## change one makes a copy, a new drawn block (copy_into()).

const NAMES: Array[StringName] = [&"wall_jump", &"note_block"]
## The level palette each look uses.
const PALETTE := {&"wall_jump": 3, &"note_block": 3}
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
	for preset in NAMES:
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


## A new drawn block copying built-in `id` (look and behavior), for the
## creator to change; &"" when the level is full.
static func copy_into(level: LevelData, id: StringName) -> StringName:
	if not is_builtin(id) or level.blocks.size() >= BlockArt.MAX_BLOCKS:
		return &""
	var copy := art(of(id))
	copy.name = (TranslationServer.translate(&"BLOCKS_COPY_OF") % copy.name).left(LevelFormat.MAX_NAME)
	var new_id := level.next_block_id()
	level.blocks[new_id] = copy
	return new_id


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
	BlockTemplates.apply(level, &"level:1", preset)
	return level.blocks[&"level:1"]
