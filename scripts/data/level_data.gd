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
