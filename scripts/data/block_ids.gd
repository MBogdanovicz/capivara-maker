class_name BlockIds
extends RefCounted
## Ids of the built-in blocks (the base pack's Map16 tiles), the items blocks
## can hold, and the legend of the text maps used by tests and by the
## reference level tool.
##
## Every id is namespaced: `base:` for the game's own content. A block's
## variations are properties of the placed block (RoomData.props), not
## separate ids: what a surprise or spinner block holds (`content`), the text
## of a message block (`text`), a mirrored ramp (`flip`) and the order of a
## hidden 1-up point (`number`).

const EMPTY := &""

## Blocks a level file may use (besides LEGACY, which loading converts).
const BLOCKS: Array[StringName] = [
	&"base:ground", &"base:block", &"base:one_way", &"base:ledge",
	&"base:surprise", &"base:spinner", &"base:used", &"base:coin",
	&"base:pipe", &"base:pipe_door_v", &"base:pipe_door_h", &"base:vine",
	&"base:triangle", &"base:message", &"base:hidden_point",
	&"base:big_coin_top", &"base:big_coin_bottom", &"base:midway",
	&"base:dirt", &"base:post", &"base:dotted", &"base:dirt_front", &"base:hill_side",
	&"base:pipe_door_down", &"base:pipe_door_right", &"base:soil",
	&"base:spikes", &"base:lava", &"base:note_block", &"base:wall_jump",
]
## Objects (RoomData.objects): placed and resized as a whole. In the editor
## they are painted like blocks.
const OBJECTS: Array[StringName] = [
	&"base:pipe", &"base:goal", &"base:checkpoint", &"base:terrain", &"base:hill", &"base:platform",
	&"base:palace_switch",
]
## Objects dragged out as a box (width x height, `cell` = top-left corner).
const AREAS: Array[StringName] = [&"base:terrain", &"base:hill", &"base:platform"]
## Blocks that only objects place: not in the editor's palette.
const OBJECT_PARTS: Array[StringName] = [
	&"base:pipe_door_v", &"base:pipe_door_h", &"base:pipe_door_down", &"base:pipe_door_right",
	&"base:big_coin_bottom", &"base:post", &"base:midway",
]
## Blocks that can be mirrored (`flip`): a ramp with its wall on the left, a
## hill's right side.
const FLIPPABLE: Array[StringName] = [&"base:triangle", &"base:hill_side"]
## Blocks that hold an item (`content`); a surprise block holds a coin when
## nothing else was put in it.
const CONTAINERS: Array[StringName] = [&"base:surprise", &"base:spinner"]
## Items a block can hold. Pepper and kite come out as a guava for a small
## capybara, like the original's power-up blocks.
const CONTENTS: Array[StringName] = [
	&"base:coin", &"base:guava", &"base:pepper", &"base:kite", &"base:egg", &"base:vine",
]
## Hidden 1-up points are touched in order: numbers 1 to this.
const HIDDEN_POINTS := 4

## Older ids -> [block, properties]. Text maps and version 1 level files
## use them; RoomData.normalize() turns them into the current form.
const LEGACY := {
	&"base:surprise_coin": [&"base:surprise", {"content": &"base:coin"}],
	&"base:surprise_grow": [&"base:surprise", {"content": &"base:guava"}],
	&"base:surprise_power": [&"base:surprise", {"content": &"base:pepper"}],
	&"base:surprise_kite": [&"base:surprise", {"content": &"base:kite"}],
	&"base:surprise_egg": [&"base:surprise", {"content": &"base:egg"}],
	&"base:spinner_coin": [&"base:spinner", {"content": &"base:coin"}],
	&"base:spinner_vine": [&"base:spinner", {"content": &"base:vine"}],
	&"base:triangle_right": [&"base:triangle", {}],
	&"base:triangle_left": [&"base:triangle", {"flip": true}],
	&"base:message_1": [&"base:message", {"message": 1}],
	&"base:message_2": [&"base:message", {"message": 2}],
	&"base:hidden_point_1": [&"base:hidden_point", {"number": 1}],
	&"base:hidden_point_2": [&"base:hidden_point", {"number": 2}],
	&"base:hidden_point_3": [&"base:hidden_point", {"number": 3}],
	&"base:hidden_point_4": [&"base:hidden_point", {"number": 4}],
	&"base:hill_left": [&"base:hill_side", {}],
	&"base:hill_right": [&"base:hill_side", {"flip": true}],
}

## Legend character -> block id (current or LEGACY). Characters not listed
## here are either empty space or one of the MARKERS below.
const LEGEND := {
	"#": &"base:ground",
	"B": &"base:block",
	"=": &"base:one_way",
	"_": &"base:ledge",
	"?": &"base:surprise_coin",
	"G": &"base:surprise_grow",
	"P": &"base:surprise_power",
	"K": &"base:surprise_kite",
	"A": &"base:surprise_egg",
	"T": &"base:spinner",
	"U": &"base:used",
	"o": &"base:coin",
	"p": &"base:pipe",
	"v": &"base:pipe_door_v",
	"h": &"base:pipe_door_h",
	"t": &"base:spinner_coin",
	"V": &"base:spinner_vine",
	"w": &"base:vine",
	"/": &"base:triangle_right",
	"\\": &"base:triangle_left",
	"I": &"base:message_1",
	"1": &"base:hidden_point_1",
	"2": &"base:hidden_point_2",
	"3": &"base:hidden_point_3",
	"4": &"base:hidden_point_4",
	"D": &"base:big_coin_top",
	"M": &"base:midway",
	",": &"base:dirt",
	"|": &"base:post",
	":": &"base:dotted",
	";": &"base:dirt_front",
	"(": &"base:hill_left",
	")": &"base:hill_right",
}

## Legend characters that place a sprite or the entrance instead of a block.
const MARKERS := {
	"S": &"entrance",
	"E": &"base:pill_bug",
	"J": &"base:jabuti",
	"F": &"base:goal_tape",
}


static func is_known(id: StringName) -> bool:
	return id == EMPTY or id in BLOCKS or LEGACY.has(id)
