class_name BlockPresets
extends RefCounted
## Ready blocks in the editor's block list: a drawn block with its own look
## and a template's behavior (BlockTemplates), added to the level the first
## time it is picked (marked with "preset" so it is found again). Creators
## can open it in the blocks editor and change anything.

const NAMES: Array[StringName] = [&"wall_jump", &"note_block", &"trampoline"]
## Palette ids for the list ("preset:wall_jump", ...).
const PREFIX := "preset:"
## Looks, 16 rows of 16: "." transparent, 1-9 and a-f a color of PALETTE.
const PALETTE := {&"wall_jump": 3, &"note_block": 3, &"trampoline": 2}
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
	# A pink pad on a gray coil.
	&"trampoline": [
		".99999999999999.", "9aaaaaaaaaaaaaa9", "9999999999999999", "...dddddddddd...",
		"....ee....ee....", ".....eeeeee.....", "....dd....dd....", "...dddddddddd...",
		"....ee....ee....", ".....eeeeee.....", "....dd....dd....", "...dddddddddd...",
		"....ee....ee....", ".cccccccccccccc.", "cccccccccccccccc", "cccccccccccccccc",
	],
}


static func palette_id(preset: StringName) -> StringName:
	return StringName(PREFIX + String(preset))


## The preset a palette id stands for, or &"".
static func of(id: StringName) -> StringName:
	var preset := StringName(String(id).trim_prefix(PREFIX))
	return preset if String(id).begins_with(PREFIX) and preset in NAMES else &""


## The level's block made from `preset`, or &"" when it has none yet.
static func find(level: LevelData, preset: StringName) -> StringName:
	for id: StringName in level.blocks:
		if level.blocks[id].get("preset", &"") == preset:
			return id
	return &""


## The level's block made from `preset`, added when missing; &"" when the
## level is full.
static func add(level: LevelData, preset: StringName) -> StringName:
	var id := find(level, preset)
	if id != &"" or not preset in NAMES or level.blocks.size() >= BlockArt.MAX_BLOCKS - 1:
		return id
	id = level.next_block_id()
	level.blocks[id] = art(preset)
	BlockTemplates.apply(level, id, preset)
	level.blocks[id].preset = preset
	return id


## A new block with the preset's look (no behavior yet).
static func art(preset: StringName) -> Dictionary:
	var block := BlockArt.new_block(TranslationServer.translate(StringName("PRESET_" + String(preset).to_upper())))
	block.palette = PALETTE[preset]
	var frame := BlockArt.blank_frame()
	var rows: Array = LOOKS[preset]
	for y in BlockArt.SIZE:
		var row: String = rows[y]
		for x in BlockArt.SIZE:
			frame[y * BlockArt.SIZE + x] = 0 if row[x] == "." else row[x].hex_to_int()
	block.frames = [frame]
	return block
