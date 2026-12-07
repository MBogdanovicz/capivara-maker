class_name ReserveBox
extends RefCounted
## The reserve item box (ROM `$0DC2`). Touching a power item can put an item
## in the box, chosen by the item and the form before the touch (table
## `ItemBoxSprite` used at `$01:C540`); a new item replaces the old one. The
## box drops its item with the select button (`$00:C569`) or when a big form
## is hurt (`$00:F5F3` PowerDown). It is only cleared by a new game, so it
## survives a lost life.

signal changed(item: int)

const EMPTY := -1

## Column order of the ROM table: small, big, cape (kite), fire (pepper).
const _ROM_POWER: Array[int] = [0, 1, 3, 2]  # Indexed by Capybara.Power.

## Drop point (ROM `$02:8008`): the item sprite's top-left corner is put at
## screen + ($78, $20); as a bottom-center point that is the middle column of
## a 256 px screen and 48 px below the top.
const DROP_BELOW_TOP := 0x20 + 16

## Stored item by touched item (rows) and ROM power column.
const _TABLE := {
	PowerItem.Kind.GUAVA: [EMPTY, PowerItem.Kind.GUAVA, PowerItem.Kind.GUAVA, PowerItem.Kind.GUAVA],
	PowerItem.Kind.PEPPER: [EMPTY, PowerItem.Kind.GUAVA, PowerItem.Kind.KITE, PowerItem.Kind.PEPPER],
	PowerItem.Kind.KITE: [EMPTY, PowerItem.Kind.GUAVA, PowerItem.Kind.KITE, PowerItem.Kind.PEPPER],
}

var item: int = EMPTY


## Called before the touched item changes the form.
func on_collect(kind: PowerItem.Kind, power: int) -> void:
	if not _TABLE.has(kind):
		return
	var stored: int = _TABLE[kind][_ROM_POWER[power]]
	if stored != EMPTY:
		item = stored
		changed.emit(item)


## Drops the stored item from the top of `screen` (or above `fallback` when
## there is no camera) into `parent`. Returns the item, or null when empty.
func drop(parent: Node, screen: Rect2, fallback: Vector2) -> PowerItem:
	if item == EMPTY or parent == null:
		return null
	var dropped := PowerItem.new()
	dropped.kind = item as PowerItem.Kind
	item = EMPTY
	changed.emit(item)
	var at := fallback + Vector2(0, -160)
	if screen.has_area():
		at = Vector2(screen.get_center().x, screen.position.y + DROP_BELOW_TOP)
	parent.add_child(dropped)
	dropped.drop_from_reserve(at)
	return dropped
