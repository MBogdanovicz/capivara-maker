class_name GameRules
extends RefCounted
## Gameplay options a level can turn on or off: changes from the original
## (quality-of-life patches) and the original's quirks. Each is a PlayerPhysics
## setting; a level stores only the ones it sets (LevelData.options), the rest
## keep PlayerPhysics' defaults.

## key (PlayerPhysics property) -> [name key, description key] for the editor.
const OPTIONS := {
	"consistent_p_speed_jump": [&"RULE_P_SPEED_JUMP", &"RULE_P_SPEED_JUMP_INFO"],
	"kite_turn_always_reverses": [&"RULE_KITE_TURN", &"RULE_KITE_TURN_INFO"],
	"kite_consistent_float": [&"RULE_KITE_FLOAT", &"RULE_KITE_FLOAT_INFO"],
	"bump_coin_leaves_no_block": [&"RULE_BUMP_COIN", &"RULE_BUMP_COIN_INFO"],
	"block_dupe": [&"RULE_BLOCK_DUPE", &"RULE_BLOCK_DUPE_INFO"],
}


static func default_value(key: String) -> bool:
	return PlayerPhysics.new().get(key)


static func value(options: Dictionary, key: String) -> bool:
	var stored: Variant = options.get(key)
	return stored if stored is bool else default_value(key)


## A copy of `base` with the level's options applied.
static func physics_for(options: Dictionary, base: PlayerPhysics) -> PlayerPhysics:
	var physics := base.duplicate() as PlayerPhysics
	for key: String in OPTIONS:
		physics.set(key, value(options, key))
	return physics
