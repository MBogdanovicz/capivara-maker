class_name LevelData
extends RefCounted
## A level: its rooms (sublevels), the room play starts in, and the gameplay
## options its creator set. Read and written by LevelFormat.

var name := ""
var author := ""
var start_room := ""
## Time to finish in seconds (0 = no limit).
var time := 0
## Room id -> RoomData.
var rooms: Dictionary = {}
## Gameplay options (deviations from the original that the creator turned on
## or off). Kept as given so newer options survive a round trip.
var options: Dictionary = {}
## Colors of the blocks drawn in the level (BlockArt.PALETTES x COLORS).
var palettes: Array[PackedColorArray] = BlockArt.default_palettes()
## Blocks drawn in the level: id ("level:N") -> BlockArt block.
var blocks: Dictionary = {}
## Sprites drawn in the level: id ("sprite:N") -> SpriteArt sprite.
var sprites: Dictionary = {}
## Characters drawn in the level: id ("character:N") -> CharacterArt character.
var characters: Dictionary = {}
## Forms (power-ups) made in the level: id ("form:N") -> FormArt form.
var forms: Dictionary = {}
## The character played in the level; "" = the capybara.
var character: StringName = &""
## Level state the block rules read and change (LevelState.new_state()):
## named switches (start on/off), counters (start value) and timers.
var state: Dictionary = LevelState.new_state()


func add_room(room: RoomData) -> void:
	rooms[room.id] = room
	if start_room == "":
		start_room = room.id


## An id no drawn block uses yet.
func next_block_id() -> StringName:
	var n := 1
	while blocks.has(StringName(BlockArt.PREFIX + str(n))):
		n += 1
	return StringName(BlockArt.PREFIX + str(n))


## An id no drawn sprite uses yet.
func next_sprite_id() -> StringName:
	var n := 1
	while sprites.has(StringName(SpriteArt.PREFIX + str(n))):
		n += 1
	return StringName(SpriteArt.PREFIX + str(n))


## An id no drawn character uses yet.
func next_character_id() -> StringName:
	var n := 1
	while characters.has(StringName(CharacterArt.PREFIX + str(n))):
		n += 1
	return StringName(CharacterArt.PREFIX + str(n))


## An id no drawn form uses yet.
func next_form_id() -> StringName:
	var n := 1
	while forms.has(StringName(FormArt.PREFIX + str(n))):
		n += 1
	return StringName(FormArt.PREFIX + str(n))


## The character played in the level (CharacterArt), or empty for the capybara.
func played_character() -> Dictionary:
	return characters.get(character, {})


## The block a drawn block behaves as (BlockArt acts-like); other ids as they are.
func acts_like(id: StringName) -> StringName:
	return blocks[id].acts_like if blocks.has(id) else id


## A block id the level can use: the game's own or one drawn in it.
func knows_block(id: StringName) -> bool:
	return BlockIds.is_known(id) or blocks.has(id)


func room(id: String) -> RoomData:
	return rooms.get(id) as RoomData


func first_room() -> RoomData:
	return room(start_room)


## A room id no room uses yet: "2", "3", ...
func new_room_id() -> String:
	var n := rooms.size() + 1
	while rooms.has(str(n)):
		n += 1
	return str(n)


## Removes a room and the exits that lead to it; the start moves to another
## room when it was this one. The last room cannot be removed.
func remove_room(id: String) -> bool:
	if rooms.size() <= 1 or not rooms.has(id):
		return false
	rooms.erase(id)
	for other: RoomData in rooms.values():
		for screen: int in other.exits.keys():
			if other.exits[screen].room == id:
				other.exits.erase(screen)
		for object in other.objects:
			if object.get("link", {}).get("room") == id:
				object.erase("link")
				object.erase("label")
	if start_room == id:
		start_room = rooms.keys()[0]
	return true


## Gives room `id` a new size (RoomData.resized) and moves the arrival points
## of the exits that lead into it along with its contents.
func resize_room(id: String, new_width: int, new_height: int) -> void:
	var old := room(id)
	if old == null:
		return
	var copy := old.resized(new_width, new_height)
	rooms[id] = copy
	var offset := Vector2(0, (new_height - old.height) * RoomData.TILE)
	for other: RoomData in rooms.values():
		for screen: int in other.exits:
			var target: Dictionary = other.exits[screen]
			if target.room == id and target.position != Vector2.ZERO:
				target.position = copy.clamp_point(target.position + offset)


# --- Pipe links (like the maker games: two pipes linked one to one, marked
# by the same letter) -----------------------------------------------------------
# Each linked pipe has `link` = {room, pipe: id of its partner, enter: true
# when going into it leads to the partner} and the pair's `label`. A one-way
# link: only the way in has enter = true.

## An id no pipe of the level uses yet.
func next_object_id() -> int:
	var top := 0
	for each: RoomData in rooms.values():
		for object in each.objects:
			top = maxi(top, object.get("id", 0))
	return top + 1


## The pipe `id` in room `room_id`, or {} (the dictionary itself: changes
## stick).
func pipe(room_id: String, id: int) -> Dictionary:
	var where := room(room_id)
	return where.object_with_id(id) if where != null and id > 0 else {}


## Gives pipes without an id one (old files, pasted copies).
func give_ids() -> void:
	var next := next_object_id()
	for each: RoomData in rooms.values():
		for object in each.objects:
			if object.get("id", 0) == 0:
				object.id = next
				next += 1


## The partner of pipe `object` (in room `room_id`) when the two are linked
## to each other, or {}. A link whose partner was erased or relinked counts
## as no link.
func partner(room_id: String, object: Dictionary) -> Dictionary:
	var link: Dictionary = object.get("link", {})
	var other := pipe(link.get("room", ""), link.get("pipe", 0))
	var back: Dictionary = other.get("link", {})
	if other.is_empty() or back.get("room") != room_id or back.get("pipe") != object.get("id", 0):
		return {}
	return other


func is_linked(room_id: String, object: Dictionary) -> bool:
	return not partner(room_id, object).is_empty()


## Links pipe `from` (room `from_room`, the way in) with pipe `to`; two-way
## links lead back too. False when either is missing, the same pipe, or
## already linked (unlink it first).
func link_pipes(from_room: String, from: int, to_room: String, to: int, two_way: bool) -> bool:
	var source := pipe(from_room, from)
	var target := pipe(to_room, to)
	if source.is_empty() or target.is_empty() or (from_room == to_room and from == to):
		return false
	if is_linked(from_room, source) or is_linked(to_room, target):
		return false
	var label := _free_label()
	source.link = {"room": to_room, "pipe": to, "enter": true}
	target.link = {"room": from_room, "pipe": from, "enter": two_way}
	source.label = label
	target.label = label
	return true


## Unlinks pipe `id` and its partner.
func unlink_pipe(room_id: String, id: int) -> void:
	var object := pipe(room_id, id)
	var other := partner(room_id, object)
	for each in [object, other]:
		each.erase("link")
		each.erase("label")


## Where going into pipe `object` leads: its partner, or {} when it is not
## linked or is the way out of a one-way link.
func pipe_target(room_id: String, object: Dictionary) -> Dictionary:
	if not object.get("link", {}).get("enter", false):
		return {}
	return partner(room_id, object)


func _free_label() -> String:
	var used := {}
	for each: RoomData in rooms.values():
		for object in each.objects:
			if is_linked(each.id, object):
				used[object.get("label", "")] = true
	var label := ""
	var n := 0
	while label == "" or used.has(label):
		label = String.chr(65 + n % 26) + ("" if n < 26 else str(n / 26 + 1))
		n += 1
	return label
