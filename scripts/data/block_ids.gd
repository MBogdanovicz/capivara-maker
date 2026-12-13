class_name BlockIds
extends RefCounted
## Ids of the built-in blocks (the base pack's Map16 tiles) and the legend of
## the text maps used by tests and by the reference level tool.
##
## Every id is namespaced: `base:` for the game's own content. Packs will add
## their own namespaces later; a level that names an unknown block does not
## load (LevelFormat validates it).

const EMPTY := &""

## Legend character -> block id. Characters not listed here are either empty
## space or one of the MARKERS below.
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

## Blocks with no legend character (placed by another block or by tools).
const EXTRA := [&"base:big_coin_bottom", &"base:message_2"]

## Legend characters that place a sprite or the entrance instead of a block.
const MARKERS := {
	"S": &"entrance",
	"E": &"base:pill_bug",
	"J": &"base:jabuti",
	"F": &"base:goal_tape",
}


static func is_known(id: StringName) -> bool:
	return id == EMPTY or id in LEGEND.values() or id in EXTRA
