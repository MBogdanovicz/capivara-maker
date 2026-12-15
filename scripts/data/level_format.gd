class_name LevelFormat
extends RefCounted
## Reads and writes levels as versioned JSON.
##
## Levels are shared between players, so this format never holds code and
## never goes through Godot resources (.tres/.res can carry scripts). Every
## field is checked on load: a level that fails any check does not load at all,
## and the reasons are listed in `errors`.
##
## Layout (version 12 added form shots (FormArt "shot") and "rules" to
## characters and forms (BlockRules.CHARACTER_TRIGGERS); version 11 added "forms" (FormArt.to_data plus "id"), sprites with
## Model "form item" and form art in characters ("<form id>_<state>");
## version 10 added "credits" to drawn blocks, sprites and characters:
## the authors of graphics imported into them (GraphicsImportWindow), see read_credits;
## version 9 added drawn playable characters "characters" (CharacterArt,
## blank states left out) and the played "character";
## version 8 added drawn sprites "sprite_art" (SpriteArt.to_data plus "id");
## version 7 added sprite "props" (MovingPlatform); version 6 added the level state (switches, counters, timers,
## LevelState.to_data); version 5 added open block rules (BlockRules, older rules are
## converted) and solidity per kind of thing; version 4 added drawn blocks; version 2 kept the time in each room (the start room's
## counted); version 1 files had a room "messages" list and one block id per
## variation; older files are converted on load):
## {
##   "format": "capivara-level", "version": 5,
##   "name": "...", "author": "...", "start_room": "main", "time": 300, "options": {...},
##   "palettes": [["#rrggbb" x 15] x 8],   (colors of drawn blocks, BlockArt)
##   "blocks": [{"id": "level:1", "name": "...", "acts_like": "base:block", "palette": 0,
##               "speed": 8, "frames": ["<256 hex digits>", ...]}],  (version 4)
##   "rooms": [{
##     "id": "main", "width": 133, "height": 32,
##     "palette": ["", "base:ground", ...],   (index 0 = empty space)
##     "layer1": [run, index, run, index, ...], (row by row, run-length)
##     "props": [{"x": 5, "y": 24, "content": "base:kite"}, {"x": 9, "y": 20, "text": "Hi"}],
##     "objects": [{"type": "base:pipe", "x": 60, "y": 26, "dir": 0, "length": 3,
##                  "id": 4, "label": "A", "link": {"room": "2", "pipe": 7, "enter": true}}],
##       (id: unique in the level; link: the pipe it is linked with, and if
##       going in leads there (false: way out of a one-way link); label: the
##       pair's letter; bends: [[dir, length], ...] after the straight part)
##     Also {"type": "base:goal" or "base:checkpoint", "x", "y", "dir": 0,
##     "length"}: posts standing on (x, y), `length` tall; and the boxes
##     {"type": "base:terrain", "base:hill" or "base:platform", "x", "y" (top-left),
##     "dir": 0, "width", "length" (height)}.
##     "sprites": [{"type": "base:pill_bug", "x": 8, "y": 28, "extra": 0}],
##     "entrance": {"x": 40.0, "y": 464.0, "type": 0},
##     "midway": {"x": 0.0, "y": 0.0},
##     "exits": [{"screen": 3, "room": "bonus", "type": 4, "x": 0.0, "y": 0.0}]
##   }]
## }

const FORMAT := "capivara-level"
const VERSION := 12
## Credit lines a drawing keeps, and their length.
const MAX_CREDITS := 8
const MAX_CREDIT := 120

const MAX_ROOMS := 64
const MAX_WIDTH := 4096
const MAX_HEIGHT := 1024
const MAX_CELLS := 1 << 20
const MAX_PALETTE := 1024
const MAX_SPRITES := 4096
const MAX_MESSAGES := 16
const MAX_OBJECTS := 4096
const MAX_LENGTH := 256
const MAX_TEXT := 1000
## Longest level name the editor offers.
const MAX_NAME := 64
const MAX_TIME := 999
const MAX_LABEL := 3
const MAX_BENDS := 64
const MAX_ENTRANCE_TYPE := 4


## Credit lines from data: at most MAX_CREDITS texts of MAX_CREDIT letters.
static func read_credits(data: Variant) -> Array[String]:
	var out: Array[String] = []
	if not data is Array:
		return out
	for line: Variant in data:
		if line is String and (line as String).strip_edges() != "" and out.size() < MAX_CREDITS:
			out.append((line as String).strip_edges().left(MAX_CREDIT))
	return out


## Adds `credit` to a drawing's credits (once; the oldest go past the limit).
static func add_credit(art: Dictionary, credit: String) -> void:
	var credits: Array[String] = read_credits(art.get("credits", []))
	credit = credit.strip_edges().left(MAX_CREDIT)
	if credit != "" and not credit in credits:
		credits.append(credit)
	art.credits = credits.slice(maxi(0, credits.size() - MAX_CREDITS))


static func save_file(level: LevelData, path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(to_json(level))
	return OK


static func load_file(path: String, errors: Array[String]) -> LevelData:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("cannot open %s" % path)
		return null
	return from_json(file.get_as_text(), errors)


static func to_json(level: LevelData) -> String:
	return JSON.stringify(to_dict(level), "\t", false)


static func from_json(text: String, errors: Array[String]) -> LevelData:
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("not valid JSON (line %d): %s" % [json.get_error_line(), json.get_error_message()])
		return null
	return from_dict(json.data, errors)


static func to_dict(level: LevelData) -> Dictionary:
	var rooms: Array = []
	for id: String in level.rooms:
		rooms.append(_room_to_dict(level.rooms[id]))
	return {
		"format": FORMAT,
		"version": VERSION,
		"name": level.name,
		"author": level.author,
		"start_room": level.start_room,
		"time": level.time,
		"options": level.options,
		"palettes": _palettes_to_list(level.palettes),
		"blocks": _blocks_to_list(level.blocks),
		"sprite_art": _sprites_to_list(level.sprites),
		"forms": _forms_to_list(level.forms),
		"characters": _characters_to_list(level.characters),
		"character": String(level.character),
		"state": LevelState.to_data(level.state),
		"rooms": rooms,
	}


static func from_dict(data: Variant, errors: Array[String]) -> LevelData:
	var start := errors.size()
	if not data is Dictionary:
		errors.append("the file is not a level")
		return null
	var d: Dictionary = data
	if d.get("format") != FORMAT:
		errors.append("the file is not a level")
		return null
	var version := _int(d.get("version"), -1)
	if version < 1 or version > VERSION:
		errors.append("level format version %d is not supported (newest: %d)" % [version, VERSION])
		return null
	var level := LevelData.new()
	level.name = _text(d.get("name", ""), "name", errors)
	level.author = _text(d.get("author", ""), "author", errors)
	level.options = _options(d.get("options", {}), errors)
	level.time = clampi(_int(d.get("time", 0), 0), 0, MAX_TIME)
	if d.has("palettes"):
		_read_palettes(level, d.palettes, errors)
	if d.has("blocks"):
		_read_blocks(level, d.blocks, errors)
	if d.has("sprite_art"):
		_read_sprite_art(level, d.sprite_art, errors)
	if d.has("forms"):
		_read_forms(level, d.forms, errors)
	if d.has("characters"):
		_read_characters(level, d.characters, errors)
	level.character = StringName(str(d.get("character", "")))
	if level.character != &"" and not level.characters.has(level.character):
		errors.append("the played character '%s' is missing" % level.character)
	if d.has("state"):
		var state: Variant = LevelState.from_data(d.state)
		if state == null:
			errors.append("the level state (switches, counters, timers) is damaged")
		else:
			level.state = state
	var rooms: Variant = d.get("rooms")
	if not rooms is Array or (rooms as Array).is_empty() or (rooms as Array).size() > MAX_ROOMS:
		errors.append("a level needs 1 to %d rooms" % MAX_ROOMS)
		return null
	for room_data: Variant in rooms:
		var room := _room_from_dict(room_data, version, errors, level.blocks)
		if room == null:
			continue
		if level.rooms.has(room.id):
			errors.append("room '%s' appears twice" % room.id)
			continue
		level.rooms[room.id] = room
	level.start_room = str(d.get("start_room", ""))
	if not level.rooms.has(level.start_room):
		errors.append("the start room '%s' does not exist" % level.start_room)
	elif version < 3:
		for room_data: Variant in rooms:
			if room_data is Dictionary and str(room_data.get("id", "")) == level.start_room:
				level.time = clampi(_int(room_data.get("time", 0), 0), 0, MAX_TIME)
	_check_pipe_links(level, errors)
	for room: RoomData in level.rooms.values():
		for sprite: Dictionary in room.sprites:
			if SpriteArt.is_custom(sprite.type) and not level.sprites.has(sprite.type):
				errors.append("room '%s': drawn sprite '%s' is missing" % [room.id, sprite.type])
		for screen: int in room.exits:
			if not level.rooms.has(room.exits[screen].room):
				errors.append("room '%s': an exit leads to the missing room '%s'" % [room.id, room.exits[screen].room])
	return level if errors.size() == start else null


static func _room_to_dict(room: RoomData) -> Dictionary:
	var sprites: Array = []
	for sprite in room.sprites:
		var cell: Vector2i = sprite.cell
		var out := {"type": String(sprite.type), "x": cell.x, "y": cell.y, "extra": sprite.extra}
		if sprite.has("props"):
			var props: Dictionary = sprite.props.duplicate()
			for key: String in props:
				if props[key] is StringName:
					props[key] = String(props[key])
			out.props = props
		sprites.append(out)
	var exits: Array = []
	for screen: int in room.exits:
		var target: Dictionary = room.exits[screen]
		var position: Vector2 = target.position
		exits.append({"screen": screen, "room": target.room, "type": target.type, "x": position.x, "y": position.y})
	var palette: Array = []
	for block in room.palette:
		palette.append(String(block))
	var props: Array = []
	for cell: Vector2i in room.props:
		var entry := {"x": cell.x, "y": cell.y}
		for key: String in room.props[cell]:
			var value: Variant = room.props[cell][key]
			entry[key] = String(value) if value is StringName else value
		props.append(entry)
	var objects: Array = []
	for object in room.objects:
		var cell: Vector2i = object.cell
		var entry := {"type": String(object.type), "x": cell.x, "y": cell.y, "dir": object.dir, "length": object.length}
		if object.has("exit"):
			entry.exit = object.exit
		for key: String in ["id", "label", "link", "bends", "width"]:
			if object.has(key):
				entry[key] = object[key].duplicate() if object[key] is Dictionary else object[key]
		objects.append(entry)
	return {
		"id": room.id,
		"width": room.width,
		"height": room.height,
		"palette": palette,
		"layer1": encode_runs(room.layer1),
		"props": props,
		"objects": objects,
		"sprites": sprites,
		"entrance": {"x": room.entrance.x, "y": room.entrance.y, "type": room.entrance_type},
		"midway": {"x": room.midway.x, "y": room.midway.y},
		"exits": exits,
	}


static func _room_from_dict(data: Variant, version: int, errors: Array[String], drawn: Dictionary) -> RoomData:
	if not data is Dictionary:
		errors.append("a room is not an object")
		return null
	var d: Dictionary = data
	var room := RoomData.new()
	room.id = str(d.get("id", ""))
	if room.id == "" or room.id.length() > 64:
		errors.append("a room has no valid id")
		return null
	var where := "room '%s': " % room.id
	var width := _int(d.get("width"), 0)
	var height := _int(d.get("height"), 0)
	if width < 1 or height < 1 or width > MAX_WIDTH or height > MAX_HEIGHT or width * height > MAX_CELLS:
		errors.append(where + "size %d x %d is out of range" % [width, height])
		return null
	room.resize(width, height)
	if not _read_palette(room, d.get("palette"), where, errors, drawn):
		return null
	var cells: Variant = decode_runs(d.get("layer1"), width * height, room.palette.size())
	if cells == null:
		errors.append(where + "layer 1 is damaged")
		return null
	room.layer1 = cells
	_read_props(room, d.get("props", []), where, errors)
	_read_objects(room, d.get("objects", []), where, errors)
	_read_sprites(room, d.get("sprites", []), where, errors)
	var entrance: Variant = d.get("entrance", {})
	if entrance is Dictionary:
		room.entrance = _point(entrance)
		room.entrance_type = clampi(_int(entrance.get("type", 0), 0), 0, MAX_ENTRANCE_TYPE)
	var midway: Variant = d.get("midway", {})
	if midway is Dictionary:
		room.midway = _point(midway)
	_read_exits(room, d.get("exits", []), where, errors)
	if version == 1:
		var texts := PackedStringArray()
		var messages: Variant = d.get("messages", [])
		if messages is Array and (messages as Array).size() <= MAX_MESSAGES:
			for text: Variant in messages:
				texts.append(_text(text, where + "message", errors))
		else:
			errors.append(where + "too many messages")
		room.normalize(texts)
	for block in room.palette:
		if BlockIds.LEGACY.has(block):
			errors.append(where + "old block '%s' in a version %d file" % [block, version])
	return room


static func _read_props(room: RoomData, data: Variant, where: String, errors: Array[String]) -> void:
	if not data is Array or (data as Array).size() > room.width * room.height:
		errors.append(where + "too many block properties")
		return
	for entry: Variant in data:
		if not entry is Dictionary:
			errors.append(where + "a block property is not an object")
			continue
		var cell := Vector2i(_int(entry.get("x"), -1), _int(entry.get("y"), -1))
		if cell.x < 0 or cell.y < 0 or cell.x >= room.width or cell.y >= room.height:
			errors.append(where + "a block property is outside the room")
			continue
		var values := {}
		for key: Variant in entry:
			var value: Variant = entry[key]
			match key:
				"x", "y":
					pass
				"content":
					# A drawn sprite id gives that sprite (a form item).
					if not value is String or not (StringName(value) in BlockIds.CONTENTS or SpriteArt.is_custom(value)):
						errors.append(where + "unknown block content '%s'" % str(value))
					else:
						values.content = StringName(value)
				"text":
					values.text = _text(value, where + "message", errors)
				"flip":
					values.flip = value == true
				"number":
					values.number = clampi(_int(value, 1), 1, BlockIds.HIDDEN_POINTS)
				_:
					errors.append(where + "unknown block property '%s'" % str(key))
		room.set_props(cell, values)


static func _read_objects(room: RoomData, data: Variant, where: String, errors: Array[String]) -> void:
	if not data is Array or (data as Array).size() > MAX_OBJECTS:
		errors.append(where + "too many objects")
		return
	for entry: Variant in data:
		if not entry is Dictionary or not StringName(str(entry.get("type", ""))) in BlockIds.OBJECTS:
			errors.append(where + "unknown object")
			continue
		var object := {
			"type": StringName(entry.type),
			"cell": Vector2i(_int(entry.get("x"), -1), _int(entry.get("y"), -1)),
			"dir": _int(entry.get("dir"), -1),
			"length": _int(entry.get("length"), 0),
		}
		var inside: bool = object.dir >= 0 and object.dir <= 3 and object.length >= 1
		if object.type in BlockIds.AREAS:
			object.width = _int(entry.get("width"), 0)
			inside = inside and object.width >= 1 and object.width <= MAX_WIDTH and object.length <= MAX_HEIGHT
		elif object.length > MAX_LENGTH:
			inside = false
		if inside and object.type == &"base:pipe" and entry.has("bends"):
			var bends: Variant = _read_bends(entry.bends)
			inside = bends != null
			if inside:
				object.bends = bends
		if inside:
			for cell: Vector2i in RoomData.object_cells(object):
				inside = inside and cell.x >= 0 and cell.y >= 0 and cell.x < room.width and cell.y < room.height
		if not inside:
			errors.append(where + "a pipe is outside the room or has a bad size")
			continue
		if object.type == &"base:pipe":
			_read_pipe_link(object, entry, where, errors)
		elif object.type == &"base:goal" and entry.has("exit"):
			object.exit = clampi(_int(entry.exit, 0), 0, PackData.MAX_EXITS - 1)
		room.objects.append(object)


## [[dir, length], ...] or null when damaged.
static func _read_bends(data: Variant) -> Variant:
	if not data is Array or (data as Array).size() > MAX_BENDS:
		return null
	var bends: Array = []
	for bend: Variant in data:
		if not bend is Array or (bend as Array).size() != 2:
			return null
		var dir := _int(bend[0], -1)
		var length := _int(bend[1], 0)
		if dir < 0 or dir > 3 or length < 1 or length > MAX_LENGTH:
			return null
		bends.append([dir, length])
	return bends


## A pipe's id, label and exit (LevelData pipe links); checked against the
## other rooms in _check_pipe_links.
static func _read_pipe_link(object: Dictionary, entry: Dictionary, where: String, errors: Array[String]) -> void:
	var id := _int(entry.get("id", 0), -1)
	if id < 0:
		errors.append(where + "a pipe has a bad id")
	elif id > 0:
		object.id = id
	var label: Variant = entry.get("label")
	if label is String and (label as String).length() >= 1 and (label as String).length() <= MAX_LABEL:
		object.label = label
	elif label != null:
		errors.append(where + "a pipe has a bad label")
	var link: Variant = entry.get("link")
	if link is Dictionary and link.get("room") is String and _int(link.get("pipe"), -1) > 0 and link.get("enter") is bool:
		object.link = {"room": link.room, "pipe": _int(link.pipe, 0), "enter": link.enter}
	elif link != null:
		errors.append(where + "a pipe has a bad link")


## Pipe ids are unique in the level and exits lead to rooms that exist (the
## pipe itself may be gone: entering it then leads nowhere).
static func _check_pipe_links(level: LevelData, errors: Array[String]) -> void:
	var seen := {}
	for room: RoomData in level.rooms.values():
		for object in room.objects:
			var id: int = object.get("id", 0)
			if id > 0 and seen.has(id):
				errors.append("room '%s': pipe id %d is used twice" % [room.id, id])
			seen[id] = true
			if object.has("link") and not level.rooms.has(object.link.room):
				errors.append("room '%s': a pipe leads to the missing room '%s'" % [room.id, object.link.room])


static func _read_palette(room: RoomData, data: Variant, where: String, errors: Array[String], drawn: Dictionary) -> bool:
	if not data is Array or (data as Array).is_empty() or (data as Array).size() > MAX_PALETTE:
		errors.append(where + "the block palette is missing or too long")
		return false
	room.palette.clear()
	for entry: Variant in data:
		var block := StringName(str(entry))
		if not entry is String or not (BlockIds.is_known(block) or drawn.has(block)):
			errors.append(where + "unknown block '%s'" % str(entry))
			return false
		room.palette.append(block)
	if room.palette[0] != BlockIds.EMPTY:
		errors.append(where + "the palette must start with empty space")
		return false
	return true


static func _read_sprites(room: RoomData, data: Variant, where: String, errors: Array[String]) -> void:
	if not data is Array or (data as Array).size() > MAX_SPRITES:
		errors.append(where + "too many sprites")
		return
	for entry: Variant in data:
		if not entry is Dictionary:
			errors.append(where + "a sprite is not an object")
			continue
		var type := StringName(str(entry.get("type", "")))
		var cell := Vector2i(_int(entry.get("x"), -1), _int(entry.get("y"), -1))
		if not SpriteIds.is_known(type) and not SpriteArt.is_custom(type):
			errors.append(where + "unknown sprite '%s'" % type)
		elif cell.x < 0 or cell.y < 0 or cell.x >= room.width or cell.y >= room.height:
			errors.append(where + "sprite '%s' is outside the room" % type)
		else:
			var props := {}
			if type == &"base:platform":
				props = MovingPlatform.clean_props(entry.get("props"))
			room.add_sprite(type, cell, clampi(_int(entry.get("extra", 0), 0), 0, 255), props)


static func _read_exits(room: RoomData, data: Variant, where: String, errors: Array[String]) -> void:
	if not data is Array or (data as Array).size() > MAX_WIDTH:
		errors.append(where + "too many exits")
		return
	for entry: Variant in data:
		if not entry is Dictionary:
			errors.append(where + "an exit is not an object")
			continue
		var screen := _int(entry.get("screen"), -1)
		if screen < 0 or screen * 16 >= room.width:
			errors.append(where + "an exit is on a screen outside the room")
			continue
		room.exits[screen] = {
			"room": str(entry.get("room", "")),
			"position": _point(entry),
			"type": clampi(_int(entry.get("type", 0), 0), 0, MAX_ENTRANCE_TYPE),
		}


static func _palettes_to_list(palettes: Array[PackedColorArray]) -> Array:
	var out: Array = []
	for colors in palettes:
		var row: Array = []
		for color in colors:
			row.append("#" + color.to_html(false))
		out.append(row)
	return out


static func _blocks_to_list(blocks: Dictionary) -> Array:
	var out: Array = []
	for id: StringName in blocks:
		var block: Dictionary = blocks[id]
		var frames: Array = []
		for frame: PackedByteArray in block.frames:
			frames.append(BlockArt.frame_to_hex(frame))
		var entry := {
			"id": String(id), "name": block.name, "acts_like": String(block.acts_like),
			"palette": block.palette, "speed": block.speed, "frames": frames,
			"used": String(block.get("used", &"")), "pixel_hitbox": block.get("pixel_hitbox", false),
			"credits": block.get("credits", []),
			"rules": (block.get("rules", []) as Array).map(BlockRules.to_data),
			"solid_player": String(block.get("solid_player", &"acts_like")),
			"solid_sprites": String(block.get("solid_sprites", &"acts_like")),
		}
		if block.has("model"):
			entry.model = String(block.model)
		out.append(entry)
	return out


static func _sprites_to_list(sprites: Dictionary) -> Array:
	var out: Array = []
	for id: StringName in sprites:
		var entry := SpriteArt.to_data(sprites[id])
		entry.id = String(id)
		out.append(entry)
	return out


static func _forms_to_list(forms: Dictionary) -> Array:
	var out: Array = []
	for id: StringName in forms:
		var entry := FormArt.to_data(forms[id])
		entry.id = String(id)
		out.append(entry)
	return out


static func _read_forms(level: LevelData, data: Variant, errors: Array[String]) -> void:
	if not data is Array or (data as Array).size() > FormArt.MAX_FORMS:
		errors.append("too many forms")
		return
	for entry: Variant in data:
		var form := FormArt.from_data(entry)
		var id := StringName(str(entry.get("id", ""))) if entry is Dictionary else &""
		if form.is_empty() or not FormArt.is_custom(id):
			errors.append("a form is damaged")
		elif level.forms.has(id):
			errors.append("form '%s' appears twice" % id)
		else:
			level.forms[id] = form
	for id: StringName in level.forms:
		var to: StringName = level.forms[id].damage_to
		if FormArt.is_custom(to) and not level.forms.has(to):
			level.forms[id].damage_to = FormArt.DAMAGE_SMALL  # A form that is gone.


static func _characters_to_list(characters: Dictionary) -> Array:
	var out: Array = []
	for id: StringName in characters:
		var entry := SpriteArt.to_data(characters[id])
		var states: Dictionary = entry.states
		for key: String in states.keys():
			var frames: Array = states[key].frames
			if frames.size() == 1 and (frames[0] as String).replace("0", "") == "":
				states.erase(key)
		entry.hitbox = CharacterArt.hitbox_to_data(characters[id].get("hitbox", CharacterArt.default_hitbox()))
		entry.id = String(id)
		out.append(entry)
	return out


static func _read_characters(level: LevelData, data: Variant, errors: Array[String]) -> void:
	if not data is Array or (data as Array).size() > CharacterArt.MAX_CHARACTERS:
		errors.append("too many drawn characters")
		return
	for entry: Variant in data:
		var art := CharacterArt.from_data(entry)
		var id := StringName(str(entry.get("id", ""))) if entry is Dictionary else &""
		if art.is_empty() or not CharacterArt.is_custom(id):
			errors.append("a drawn character is damaged")
		elif level.characters.has(id):
			errors.append("drawn character '%s' appears twice" % id)
		else:
			level.characters[id] = art


static func _read_sprite_art(level: LevelData, data: Variant, errors: Array[String]) -> void:
	if not data is Array or (data as Array).size() > SpriteArt.MAX_SPRITES:
		errors.append("too many drawn sprites")
		return
	for entry: Variant in data:
		var sprite := SpriteArt.from_data(entry)
		var id := StringName(str(entry.get("id", ""))) if entry is Dictionary else &""
		if sprite.is_empty() or not SpriteArt.is_custom(id):
			errors.append("a drawn sprite is damaged")
		elif level.sprites.has(id):
			errors.append("drawn sprite '%s' appears twice" % id)
		else:
			level.sprites[id] = sprite


static func _read_palettes(level: LevelData, data: Variant, errors: Array[String]) -> void:
	if not data is Array or (data as Array).size() != BlockArt.PALETTES:
		errors.append("the block colors are damaged")
		return
	for p in BlockArt.PALETTES:
		var row: Variant = data[p]
		if not row is Array or (row as Array).size() != BlockArt.COLORS:
			errors.append("the block colors are damaged")
			return
		var colors := PackedColorArray()
		for hex: Variant in row:
			if not hex is String or not Color.html_is_valid(hex):
				errors.append("the block colors are damaged")
				return
			colors.append(Color.html(hex))
		level.palettes[p] = colors


static func _read_blocks(level: LevelData, data: Variant, errors: Array[String]) -> void:
	if not data is Array or (data as Array).size() > BlockArt.MAX_BLOCKS:
		errors.append("too many drawn blocks")
		return
	for entry: Variant in data:
		var block: Variant = _read_block(entry)
		if block == null:
			errors.append("a drawn block is damaged")
			continue
		var id := StringName(str(entry.id))
		if level.blocks.has(id):
			errors.append("drawn block '%s' appears twice" % id)
			continue
		level.blocks[id] = block
	for block: Dictionary in level.blocks.values():
		if not level.blocks.has(block.used):
			block.used = &""  # A look that is gone: the plain used block.


## A BlockArt block, or null.
static func _read_block(entry: Variant) -> Variant:
	if not entry is Dictionary or not BlockArt.is_custom(StringName(str(entry.get("id", "")))):
		return null
	var acts_like := StringName(str(entry.get("acts_like", "")))
	var frames: Variant = entry.get("frames")
	var palette := _int(entry.get("palette"), -1)
	var name: Variant = entry.get("name", "")
	if not acts_like in BlockArt.ACTS_LIKE or not frames is Array or palette < 0 or palette >= BlockArt.PALETTES:
		return null
	if not name is String or (name as String).length() > MAX_NAME or (frames as Array).is_empty() or (frames as Array).size() > BlockArt.MAX_FRAMES:
		return null
	var pixels: Array[PackedByteArray] = []
	for text: Variant in frames:
		var frame := BlockArt.frame_from_hex(str(text))
		if frame.is_empty():
			return null
		pixels.append(frame)
	var speed := clampi(_int(entry.get("speed"), BlockArt.DEFAULT_SPEED), 1, BlockArt.MAX_SPEED)
	var used := StringName(str(entry.get("used", "")))
	var rules: Variant = BlockRules.read_rules(entry.get("rules", []))
	var solid_player := StringName(str(entry.get("solid_player", "acts_like")))
	var solid_sprites := StringName(str(entry.get("solid_sprites", "acts_like")))
	if rules == null or not solid_player in BlockArt.SOLIDITY or not solid_sprites in BlockArt.SOLIDITY:
		return null
	var block := {"name": name, "acts_like": acts_like, "palette": palette, "frames": pixels, "speed": speed, "used": used,
		"pixel_hitbox": entry.get("pixel_hitbox", false) == true, "rules": rules,
		"solid_player": solid_player, "solid_sprites": solid_sprites, "credits": read_credits(entry.get("credits", []))}
	var model := StringName(str(entry.get("model", "")))
	if model in BlockTemplates.models():
		block.model = model  # The blocks editor's Model menu (BlockTemplates).
	return block


## Row-by-row cells as [run, index, run, index, ...].
static func encode_runs(cells: PackedInt32Array) -> Array:
	var runs: Array = []
	var i := 0
	while i < cells.size():
		var value := cells[i]
		var run := 1
		while i + run < cells.size() and cells[i + run] == value:
			run += 1
		runs.append(run)
		runs.append(value)
		i += run
	return runs


## The cells, or null when the runs are malformed, too long or too short, or
## point past the palette.
static func decode_runs(data: Variant, count: int, palette_size: int) -> Variant:
	if not data is Array or (data as Array).size() % 2 != 0:
		return null
	var runs: Array = data
	var cells := PackedInt32Array()
	cells.resize(count)
	var at := 0
	for i in range(0, runs.size(), 2):
		var run := _int(runs[i], 0)
		var value := _int(runs[i + 1], -1)
		if run < 1 or at + run > count or value < 0 or value >= palette_size:
			return null
		for j in run:
			cells[at + j] = value
		at += run
	return cells if at == count else null


static func _options(data: Variant, errors: Array[String]) -> Dictionary:
	var options := {}
	if not data is Dictionary:
		errors.append("options are not an object")
		return options
	for key: Variant in data:
		var value: Variant = data[key]
		if key is String and (key as String).length() <= 64 and (value is bool or value is float or value is int):
			# JSON has no integers: whole numbers come back as int.
			var whole := _int(value, 0)
			options[key] = whole if value is float and whole == value else value
		else:
			errors.append("option '%s' is not valid" % str(key))
	return options


## Whole numbers only (JSON numbers arrive as floats).
static func _int(value: Variant, fallback: int) -> int:
	if value is int:
		return value
	if value is float and is_finite(value) and value == floorf(value) and absf(value) < 1e9:
		return int(value)
	return fallback


static func _point(d: Dictionary) -> Vector2:
	var x: Variant = d.get("x", 0.0)
	var y: Variant = d.get("y", 0.0)
	if (x is float or x is int) and (y is float or y is int) and is_finite(float(x)) and is_finite(float(y)):
		return Vector2(clampf(x, -1e6, 1e6), clampf(y, -1e6, 1e6))
	return Vector2.ZERO


static func _text(value: Variant, what: String, errors: Array[String]) -> String:
	if not value is String or (value as String).length() > MAX_TEXT:
		errors.append("%s is not valid text" % what)
		return ""
	return value
