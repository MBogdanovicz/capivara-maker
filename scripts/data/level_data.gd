class_name LevelData
extends RefCounted
## A level: its rooms (sublevels), the room play starts in, and the gameplay
## options its creator set. Read and written by LevelFormat.

var name := ""
var author := ""
var start_room := ""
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
