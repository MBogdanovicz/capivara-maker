class_name BlockArt
extends RefCounted
## Blocks a creator draws (the original's Map16 tiles with their own graphics):
## 16 x 16 pixel art in indexed colors, a few animation frames, and an
## acts-like block that says how it behaves. Plain data, kept in the level
## (LevelData.blocks); AsciiLevel draws them, LevelFormat stores them.
##
## Colors work like the SNES: the level has PALETTES palettes of COLORS colors;
## a pixel holds 0 (transparent) or 1..COLORS (a color of the block's
## palette), so editing a palette recolors every block that uses it.
##
## A block: {name: String, acts_like: StringName, palette: int,
## frames: Array[PackedByteArray] (SIZE * SIZE pixels, row by row),
## speed: int (frames of the game per animation frame), used: StringName (the
## drawn block whose look a hit surprise or item spinner block takes; "" =
## the plain used block), pixel_hitbox: bool (touch effects such as hurting,
## killing or a coin only happen on the drawn pixels, like the custom blocks
## of ROM hacks; the solid part still comes from acts-like), rules: Array of
## BlockRules rules}. Ids: "level:N".

const SIZE := 16
const PALETTES := 8
const COLORS := 15
const MAX_FRAMES := 8
const MAX_BLOCKS := 512
const DEFAULT_SPEED := 8
const MAX_SPEED := 120
const PREFIX := "level:"
## Blocks a drawn block can act like: the game's own behaviors (Lunar Magic:
## "acts like" a Map16 tile). Decoration is passable and drawn behind.
const ACTS_LIKE: Array[StringName] = [
	&"base:ground", &"base:block", &"base:one_way", &"base:ledge", &"base:coin",
	&"base:surprise", &"base:spinner", &"base:used", &"base:vine", &"base:triangle",
	&"base:message", &"base:dirt", &"base:spikes", &"base:lava", &"base:note_block", &"base:wall_jump",
]

## How solid a drawn block is for the capybara and for sprites, apart from
## each other: as its acts-like block, fully, from above only, or not at all
## (sprite-only blocks, enemy walls, ghost floors).
const SOLIDITY: Array[StringName] = [&"acts_like", &"solid", &"top", &"none"]

## Blocks whose touch effect can be limited to the drawn pixels.
const TOUCH_EFFECTS: Array[StringName] = [&"base:spikes", &"base:lava", &"base:coin"]

## Starting colors (original), one row per palette. The game's own blocks
## are drawn with the first colors of the rows (BASE_USERS says which), so a
## level that changes a color recolors them too, like the original editor's
## palettes; the rest are free for drawn blocks.
const DEFAULT_COLORS := [
	# 0 earth: grass, dark/mid earth, hill outline and front, soil.
	["#5fae4e", "#4a3826", "#2e2218", "#5a4530", "#6b4f2f", "#3e7a35", "#8fd27a", "#8a6a44",
		"#c9b48a", "#e8dcc0", "#1a1a1a", "#555555", "#8a8a8a", "#c0c0c0", "#ffffff"],
	# 1 wood: solid block, platform, used block, spinner.
	["#e0a35e", "#c9853a", "#d9c28a", "#8f6a4a", "#7d5a3c", "#d9a441", "#9c6f22", "#f2c98a",
		"#5a3a1a", "#3a2410", "#1a1a1a", "#555555", "#8a8a8a", "#c0c0c0", "#ffffff"],
	# 2 plants: pipes, vine.
	["#3c9b4a", "#6fd17a", "#2d6e36", "#3f8f3a", "#6fbf4a", "#1f5e2a", "#a8e8a8", "#145020",
		"#d4506e", "#e8708a", "#1a1a1a", "#555555", "#8a8a8a", "#c0c0c0", "#ffffff"],
	# 3 water: surprise block, message block.
	["#2f8f83", "#3fb3a3", "#1e5e56", "#f2e8b0", "#3d6fb8", "#6f9be0", "#f2efe4", "#1d3f78",
		"#a8c8f0", "#e0f0ff", "#1a1a1a", "#555555", "#8a8a8a", "#c0c0c0", "#ffffff"],
	# 4 fire and gold: coins, lava, dotted outline.
	["#f4c542", "#c8961e", "#c8321e", "#9a2216", "#f2b33a", "#e6d36a", "#fff2b0", "#d9412b",
		"#e7843a", "#5a1e1e", "#1a1a1a", "#555555", "#8a8a8a", "#c0c0c0", "#ffffff"],
	# 5 purple: wall-run ramp.
	["#8a5fb0", "#3a1e5a", "#5a3a8a", "#b8a0d8", "#e0d0f0", "#d4506e", "#f2a0c0", "#58d0c8",
		"#f4c542", "#2e2218", "#1a1a1a", "#555555", "#8a8a8a", "#c0c0c0", "#ffffff"],
	# 6 stone and metal: posts, spikes, checkpoint tape.
	["#b9bec8", "#8a8f99", "#d8d4e0", "#3b3540", "#e8e2d0", "#20303a", "#56707e", "#7e98a6",
		"#dce8ee", "#d9412b", "#1a1a1a", "#555555", "#8a8a8a", "#c0c0c0", "#ffffff"],
	# 7 greys, free.
	["#000000", "#1a1a1a", "#333333", "#4d4d4d", "#666666", "#808080", "#999999", "#b3b3b3",
		"#cccccc", "#e6e6e6", "#ffffff", "#d9412b", "#f4c542", "#3c9b4a", "#3d6fb8"],
]
## The game's blocks drawn with each palette (shown in the blocks editor).
const BASE_USERS := [
	[&"base:ground", &"base:terrain", &"base:hill", &"base:ledge", &"base:dirt", &"base:hill_side", &"base:soil"],
	[&"base:block", &"base:one_way", &"base:platform", &"base:used", &"base:spinner"],
	[&"base:pipe", &"base:vine"],
	[&"base:surprise", &"base:message"],
	[&"base:coin", &"base:big_coin_top", &"base:lava", &"base:dotted", &"base:goal"],
	[&"base:triangle"],
	[&"base:post", &"base:spikes", &"base:checkpoint"],
	[],
]


static func is_custom(id: StringName) -> bool:
	return String(id).begins_with(PREFIX)


static func default_palettes() -> Array[PackedColorArray]:
	var palettes: Array[PackedColorArray] = []
	for row: Array in DEFAULT_COLORS:
		var colors := PackedColorArray()
		for hex: String in row:
			colors.append(Color(hex))
		palettes.append(colors)
	return palettes


static func blank_frame() -> PackedByteArray:
	var frame := PackedByteArray()
	frame.resize(SIZE * SIZE)
	return frame


## A new block: one transparent frame, acting like a solid block.
static func new_block(block_name: String) -> Dictionary:
	return {
		"name": block_name, "acts_like": &"base:block", "palette": 0, "frames": [blank_frame()],
		"speed": DEFAULT_SPEED, "used": &"", "pixel_hitbox": false, "rules": [],
		"solid_player": &"acts_like", "solid_sprites": &"acts_like", "credits": [],
	}


## The block's frames side by side (SIZE * frames x SIZE).
static func render(block: Dictionary, palettes: Array[PackedColorArray]) -> Image:
	var frames: Array = block.frames
	var image := Image.create_empty(SIZE * frames.size(), SIZE, false, Image.FORMAT_RGBA8)
	var colors: PackedColorArray = palettes[clampi(block.palette, 0, PALETTES - 1)]
	for f in frames.size():
		var pixels: PackedByteArray = frames[f]
		for i in SIZE * SIZE:
			var index := pixels[i]
			if index > 0:
				image.set_pixel(f * SIZE + i % SIZE, i / SIZE, colors[index - 1])
	return image


## 1 where any frame has a drawn pixel, row by row (pixel_hitbox).
static func mask(block: Dictionary) -> PackedByteArray:
	var out := blank_frame()
	for frame: PackedByteArray in block.frames:
		for i in frame.size():
			if frame[i] > 0:
				out[i] = 1
	return out


## Color -> Vector2i(palette, index) of its first place in DEFAULT_COLORS:
## where the game's own block art takes its colors from.
static func base_slots() -> Dictionary:
	var slots := {}
	for p in DEFAULT_COLORS.size():
		for i in (DEFAULT_COLORS[p] as Array).size():
			var color := Color(DEFAULT_COLORS[p][i] as String)
			if not slots.has(color):
				slots[color] = Vector2i(p, i)
	return slots


## Pixels as a hex string, one digit per pixel (0 = transparent).
static func frame_to_hex(frame: PackedByteArray) -> String:
	var out := ""
	for index in frame:
		out += "%x" % index
	return out


## Pixels from frame_to_hex(), or an empty array when the text is not one.
static func frame_from_hex(text: String) -> PackedByteArray:
	if text.length() != SIZE * SIZE:
		return PackedByteArray()
	var frame := blank_frame()
	for i in text.length():
		var index := "0123456789abcdef".find(text[i].to_lower())
		if index < 0:
			return PackedByteArray()
		frame[i] = index
	return frame
