class_name SpriteIds
extends RefCounted
## Ids of the built-in sprite types (the base pack's sprites). A placed sprite
## is {type, cell, extra}: `extra` works like the original editor's extra
## bits, picking a variant of the type (see each entry below). Behavior that
## the original derives from the sprite's position (a pitcher's pattern from
## its x, a winged walker's hop from its y) still comes from the position.

## type -> what `extra` means (documentation for the editor).
const TYPES := {
	&"base:pill_bug": "",
	&"base:jabuti": "",
	&"base:jabuti_winged": "",
	&"base:quero_quero": "0 dives from above, 1 takes off from the ground",
	&"base:bromeliad": "",
	&"base:fire_lily": "",
	&"base:macaco": "",
	&"base:kite": "",
	&"base:gold_key": "",
	&"base:keyhole": "0-2: the secret exit it opens (1-3)",
	&"base:hidden_guava": "",
	&"base:goal_tape": "0: normal exit, 1-3: a secret exit",
	&"base:platform": "",
	&"base:springboard": "",
}


static func is_known(type: StringName) -> bool:
	return TYPES.has(type)
