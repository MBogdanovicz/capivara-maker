class_name WorldClock
extends RefCounted
## Shared "world freeze" counter.
##
## While the capybara changes form (grows, gets a power or shrinks after a
## hit), the original stops every object on screen for a few frames (ROM $9D).
## The capybara counts the frames down; enemies, items and projectiles skip
## their update while it is above zero.

static var freeze_frames: int = 0


static func is_frozen() -> bool:
	return freeze_frames > 0
