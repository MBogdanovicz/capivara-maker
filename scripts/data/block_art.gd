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
## of ROM hacks; the solid part still comes from acts-like)}. Ids: "level:N".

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
	&"base:message", &"base:dirt", &"base:spikes", &"base:lava",
]

## Blocks whose touch effect can be limited to the drawn pixels.
const TOUCH_EFFECTS: Array[StringName] = [&"base:spikes", &"base:lava", &"base:coin"]

## Starting colors (original): earth, grass, stone, wood, gold, leaf, sky,
## greys. Each row is one palette.
const DEFAULT_COLORS := [
	["#2e2218", "#4a3826", "#6b4f2f", "#8a6a44", "#3e7a35", "#5fae4e", "#8fd27a", "#c9b48a",
		"#e8dcc0", "#1a1a1a", "#555555", "#8a8a8a", "#c0c0c0", "#ffffff", "#d9412b"],
	["#7a4a1e", "#a8692e", "#c9853a", "#e0a35e", "#f2c98a", "#5a3a1a", "#3a2410", "#f4c542",
		"#c8961e", "#fff2b0", "#1a1a1a", "#555555", "#8a8a8a", "#c0c0c0", "#ffffff"],
	["#1f5e2a", "#2d6e36", "#3c9b4a", "#6fd17a", "#a8e8a8", "#2f8a3c", "#145020", "#d4506e",
		"#e8708a", "#f4c542", "#1a1a1a", "#555555", "#8a8a8a", "#c0c0c0", "#ffffff"],
	["#1d3f78", "#3d6fb8", "#6f9be0", "#a8c8f0", "#e0f0ff", "#2a8a8a", "#58d0c8", "#a8f0e8",
		"#f4c542", "#d9412b", "#1a1a1a", "#555555", "#8a8a8a", "#c0c0c0", "#ffffff"],
	["#5a1e1e", "#8a2e24", "#d9412b", "#e7843a", "#f4c542", "#fff2b0", "#7d5a3c", "#8f6a4a",
		"#c9a37a", "#3a2410", "#1a1a1a", "#555555", "#8a8a8a", "#c0c0c0", "#ffffff"],
	["#3a1e5a", "#5a3a8a", "#8b6fb0", "#b8a0d8", "#e0d0f0", "#d4506e", "#f2a0c0", "#58d0c8",
		"#f4c542", "#2e2218", "#1a1a1a", "#555555", "#8a8a8a", "#c0c0c0", "#ffffff"],
	["#20303a", "#384a56", "#56707e", "#7e98a6", "#b0c4ce", "#dce8ee", "#3c9b4a", "#6fd17a",
		"#c9853a", "#d9412b", "#1a1a1a", "#555555", "#8a8a8a", "#c0c0c0", "#ffffff"],
	["#000000", "#1a1a1a", "#333333", "#4d4d4d", "#666666", "#808080", "#999999", "#b3b3b3",
		"#cccccc", "#e6e6e6", "#ffffff", "#d9412b", "#f4c542", "#3c9b4a", "#3d6fb8"],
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
	return {"name": block_name, "acts_like": &"base:block", "palette": 0, "frames": [blank_frame()], "speed": DEFAULT_SPEED, "used": &"", "pixel_hitbox": false}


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
