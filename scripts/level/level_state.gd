class_name LevelState
extends RefCounted
## The level state block rules read and change (BlockRules): named switches
## (on/off), counters (whole numbers) and timers (frames left), so blocks can
## talk to each other (a key block opens a gate, the fifth coin block gives a
## 1-up). It lasts for one try of the level: rooms keep it, dying or a
## restart sets it back to the start values. A switch marked "pack" is a
## pack flag (switch palaces): played in a pack it starts as the pack has it
## (PackPlay.flags, by name) and the pack keeps its value when the level is
## beaten; played alone it starts as set here.
##
## Definitions (LevelData.state): {"switches": [{"name", "on", "pack"?}],
## "counters": [{"name", "value"}], "timers": [{"name"}]}.

const MAX_SWITCHES := 32
const MAX_COUNTERS := 32
const MAX_TIMERS := 16
const MAX_NAME := 24
const COUNTER_LIMIT := 9999
## Longest timer: ten minutes.
const MAX_TIMER_FRAMES := 36000
const KINDS: Array[String] = ["switches", "counters", "timers"]

var switches: Array[bool] = []
## Switch names (index order), and pack flags set by name that no switch of
## the level defines (the built-in palace switch): name -> on.
var names: Array[String] = []
var extra_flags: Dictionary = {}
var counters: Array[int] = []
## Frames left; 0 = not running.
var timers: Array[int] = []


static func new_state() -> Dictionary:
	return {"switches": [], "counters": [], "timers": []}


static func new_entry(kind: String, entry_name: String) -> Dictionary:
	match kind:
		"switches":
			return {"name": entry_name, "on": false}
		"counters":
			return {"name": entry_name, "value": 0}
	return {"name": entry_name}


static func limit_of(kind: String) -> int:
	match kind:
		"switches":
			return MAX_SWITCHES
		"counters":
			return MAX_COUNTERS
	return MAX_TIMERS


static func to_data(state: Dictionary) -> Dictionary:
	return state.duplicate(true)


## The definitions from a level file, or null when they are damaged.
static func from_data(data: Variant) -> Variant:
	if not data is Dictionary:
		return null
	var state := new_state()
	for kind in KINDS:
		var entries: Variant = data.get(kind, [])
		if not entries is Array or (entries as Array).size() > limit_of(kind):
			return null
		for entry: Variant in entries:
			if not entry is Dictionary or not entry.get("name", "") is String:
				return null
			var out := new_entry(kind, (entry.name as String).left(MAX_NAME))
			if kind == "switches":
				out.on = entry.get("on", false) == true
				if entry.get("pack", false) == true:
					out.pack = true
			elif kind == "counters":
				var value: Variant = entry.get("value", 0)
				if not (value is int or value is float):
					return null
				out.value = clampi(int(value), -COUNTER_LIMIT, COUNTER_LIMIT)
			state[kind].append(out)
	return state


## Back to the start values of `defs` (LevelData.state).
## `flags` (name -> on) gives the pack switches their start.
func reset(defs: Dictionary, flags := {}) -> void:
	switches.assign(defs.get("switches", []).map(func(e: Dictionary) -> bool: return flags.get(e.name, e.on) if e.get("pack", false) else e.on))
	names.assign(defs.get("switches", []).map(func(e: Dictionary) -> String: return e.name))
	extra_flags.clear()
	counters.assign(defs.get("counters", []).map(func(e: Dictionary) -> int: return e.value))
	timers.assign(defs.get("timers", []).map(func(_e: Dictionary) -> int: return 0))


## The pack switches of `defs` as they are now: name -> on.
func pack_flags(defs: Dictionary) -> Dictionary:
	var out := extra_flags.duplicate()
	var entries: Array = defs.get("switches", [])
	for i in mini(entries.size(), switches.size()):
		if entries[i].get("pack", false):
			out[entries[i].name] = switches[i]
	return out


## The switch named `switch_name` (-1 when the level has none).
func index_of(switch_name: String) -> int:
	return names.find(switch_name)


func switch_on(index: int) -> bool:
	return index >= 0 and index < switches.size() and switches[index]


## Turns switch `index` on (mode 0), off (1) or the other way (2). Returns
## true when it changed.
func set_switch(index: int, mode: int) -> bool:
	if index < 0 or index >= switches.size():
		return false
	var on: bool = not switches[index] if mode == 2 else mode == 0
	var changed := on != switches[index]
	switches[index] = on
	return changed


func counter(index: int) -> int:
	return counters[index] if index >= 0 and index < counters.size() else 0


## Sets (or with `add`, adds to) counter `index`. Returns true when it
## changed.
func set_counter(index: int, value: int, add: bool) -> bool:
	if index < 0 or index >= counters.size():
		return false
	var before := counters[index]
	counters[index] = clampi(before + value if add else value, -COUNTER_LIMIT, COUNTER_LIMIT)
	return counters[index] != before


func timer_running(index: int) -> bool:
	return index >= 0 and index < timers.size() and timers[index] > 0


## Starts timer `index` with `frames` left (0 stops it).
func set_timer(index: int, frames: int) -> void:
	if index >= 0 and index < timers.size():
		timers[index] = clampi(frames, 0, MAX_TIMER_FRAMES)


## One frame: counts the timers down. Returns the ones that just ran out.
func tick() -> Array[int]:
	var ended: Array[int] = []
	for i in timers.size():
		if timers[i] > 0:
			timers[i] -= 1
			if timers[i] == 0:
				ended.append(i)
	return ended
