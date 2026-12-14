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


func add_room(room: RoomData) -> void:
	rooms[room.id] = room
	if start_room == "":
		start_room = room.id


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
			if object.get("exit", {}).get("room") == id:
				object.erase("exit")
	if start_room == id:
		start_room = rooms.keys()[0]
	tidy_labels()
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


# --- Pipe links (like the maker games: pipe to pipe, each pair or group
# marked by a letter) ---------------------------------------------------------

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


## Pipe `from` (in room `from_room`) leads to pipe `to` (in `to_room`); both
## have ids. Two-way: `to` also leads back. Pipes that lead to each other
## share a letter: the target keeps its own, takes the one its own exit shows,
## or gets a free one.
func link_pipes(from_room: String, from: int, to_room: String, to: int, two_way: bool) -> void:
	var source := pipe(from_room, from)
	var target := pipe(to_room, to)
	if source.is_empty() or target.is_empty() or (from_room == to_room and from == to):
		return
	source.exit = {"room": to_room, "pipe": to}
	if two_way:
		target.exit = {"room": from_room, "pipe": from}
	tidy_labels()


## Removes every link of pipe `id`: where it leads and the pipes leading to it.
func unlink_pipe(room_id: String, id: int) -> void:
	pipe(room_id, id).erase("exit")
	for each: RoomData in rooms.values():
		for object in each.objects:
			var link: Dictionary = object.get("exit", {})
			if link.get("room") == room_id and link.get("pipe") == id:
				object.erase("exit")
	tidy_labels()


## The letter shown on a pipe: its own (other pipes lead to it) or the one of
## the pipe it leads to; "" when it is not linked.
func pipe_label(object: Dictionary) -> String:
	if object.has("label"):
		return object.label
	var link: Dictionary = object.get("exit", {})
	return pipe(link.get("room", ""), link.get("pipe", 0)).get("label", "")


## Drops the letters of pipes nobody leads to and gives one to each pipe
## something leads to (the letter its own exit shows, or a free one).
func tidy_labels() -> void:
	var targets := {}
	for each: RoomData in rooms.values():
		for object in each.objects:
			if object.has("exit"):
				targets[[object.exit.room, object.exit.pipe]] = true
	for each: RoomData in rooms.values():
		for object in each.objects:
			if object.has("label") and not targets.has([each.id, object.get("id", 0)]):
				object.erase("label")
	for key: Array in targets:
		var target := pipe(key[0], key[1])
		if not target.is_empty() and not target.has("label"):
			var shown := pipe_label(target)
			target.label = shown if shown != "" else _free_label()


func _free_label() -> String:
	var used := {}
	for each: RoomData in rooms.values():
		for object in each.objects:
			used[object.get("label", "")] = true
	var label := ""
	var n := 0
	while label == "" or used.has(label):
		label = String.chr(65 + n % 26) + ("" if n < 26 else str(n / 26 + 1))
		n += 1
	return label
