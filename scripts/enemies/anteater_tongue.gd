class_name AnteaterTongue
extends RefCounted
## The anteater's tongue, the reference game's mount tongue (ROM bank 01,
## `$01:F0A2-F609`). Owned and stepped by an Anteater.
##
## - Ridden, a new press of a run button with nothing in the mouth starts it
##   (`$01:F1DF`, `$01:F309`): a timer of 18 that drops every frame; at 16 a
##   6-frame wait begins, and then the tongue goes out (`$01:F0B1`, `$01:F1C2`).
## - Out: its length grows by 3 a frame; at 32 or more it stays for 8 frames,
##   then comes back 4 a frame (`$01:F314`, `$01:F332`).
## - While nothing is caught, its tip (8x4 px) catches the first sprite it
##   touches (`$01:F524`). An inedible one only bonks; a caught one makes the
##   tongue wait 10 frames and come back (`TryEatSprite`). The caught sprite
##   rides the tip with no speed (`$01:F4B2`). Height and reach depend on the
##   anteater's pose (`$01:F60A`, `$01:F61A`, pose from `$01:EB00`): in the air,
##   or holding up, or on the frame the tongue starts, the tip is 22 px above
##   the feet, 11 + length px ahead of the center, and the caught sprite's
##   center is 15 + length ahead with its feet 12 px up; with the tongue out on
##   the ground the tongue is low: tip 11 px up, 16 + length ahead, and the
##   caught sprite 20 + length ahead with its feet 1 px up.
## - Back in, the sprite is eaten (+1 coin, `$01:F0D3`); an item is collected
##   instead (`$167A` bit 6, `$01:F3B9`); a shell or a key stays in the mouth
##   (`$1686` bit 1): a jabuti becomes an empty shell (`$01:F35E`). It is
##   swallowed after 255 steps of 4 frames (`$01:F1A2`), with the gulp coin.
## - A run press with something in the mouth spits it (`$01:F1F0-F2DF`): 16 px
##   ahead of the center and 16 px above the feet, sliding at 48 (kicked), or at
##   16 and stunned when the rider ducks. The tongue then rests 16 frames.

enum State { IN, OUT, BACK, REST }

const START_TIMER := 18
const START_EAT_AT := 16
const START_EAT_FRAMES := 6
const GROW := 3
const SHRINK := 4
const FULL := 32
const HOLD_FRAMES := 8
const CATCH_HOLD_FRAMES := 10
const REST_FRAMES := 16
const SWALLOW_STEPS := 255
const TIP := Rect2(11, -22, 8, 4)
const LOW_TIP := Rect2(16, -11, 8, 4)
const CAUGHT_X := 15.0
const CAUGHT_FEET := 12.0
const LOW_CAUGHT_X := 20.0
const LOW_CAUGHT_FEET := 1.0
const SPIT_X := 16.0
const SPIT_FEET := 16.0
const SPIT_KICK := 48.0
const SPIT_DROP := 16.0
## Groups a sprite leaves while on the tongue or in the mouth.
const GROUPS: Array[StringName] = [&"enemies", &"items", &"keys"]

var state := State.IN
var length := 0
var mouth: Node2D = null
var swallow := 0
var _owner: Anteater
var _start := 0
var _start_eat := 0
var _wait := 0
var _caught: Node2D = null
var _groups := {}
## Low pose: tongue out on the ground, up not held (ROM pose 7).
var _low := false


func _init(anteater: Anteater) -> void:
	_owner = anteater


func is_out() -> bool:
	return length > 0


func is_low() -> bool:
	return _low


func has_key() -> bool:
	return mouth is GoldKey


## One frame (`$01:F0A2`). input is the rider's, or null when not ridden.
func step(input: PlayerInput, frame: int) -> void:
	var r := _owner.rider
	_low = r != null and length > 0 and r.is_on_floor() and not (input != null and input.up_held)
	if _start > 0:
		_start -= 1
		if _start == START_EAT_AT and _start_eat == 0:
			_start_eat = START_EAT_FRAMES
	if _wait > 0:
		_wait -= 1
	match state:
		State.IN:
			_step_in(input, frame)
		State.OUT:
			length += GROW
			if length >= FULL:
				_wait = HOLD_FRAMES
				state = State.BACK
			_reach()
		State.BACK:
			if _wait == 0:
				length -= SHRINK
				if length < 0:
					length = 0
					state = State.IN
					_resolve()
					return
			_reach()
		State.REST:
			if _wait == 0:
				state = State.IN


func _step_in(input: PlayerInput, frame: int) -> void:
	if frame & 3 == 0 and swallow > 0:
		swallow -= 1
		if swallow == 0:
			_eat(mouth)
			mouth = null
			return
	if _start_eat > 0:
		_start_eat -= 1
		if _start_eat == 0:
			state = State.OUT
			length = 0
			_caught = null
		return
	if input == null or not input.run_pressed:
		return
	if swallow > 0:
		_spit()
	else:
		_start = START_TIMER


func _tip_rect() -> Rect2:
	var box := LOW_TIP if _low else TIP
	var x := box.position.x + length
	if _owner.facing < 0:
		x = -x - box.size.x
	return Rect2(_owner.global_position + Vector2(x, box.position.y), box.size)


## Catches a sprite with the tip, or carries the caught one.
func _reach() -> void:
	if _caught != null:
		if not is_instance_valid(_caught):
			_caught = null
			return
		var ahead := (LOW_CAUGHT_X if _low else CAUGHT_X) + length
		_caught.global_position = _owner.global_position + Vector2(ahead * _owner.facing, -(LOW_CAUGHT_FEET if _low else CAUGHT_FEET))
		_caught.reset_physics_interpolation()
		return
	var tip := _tip_rect()
	for group in GROUPS:
		for node in _owner.get_tree().get_nodes_in_group(group):
			if _catch(node as Node2D, tip):
				return


func _catch(node: Node2D, tip: Rect2) -> bool:
	if node == null or node.is_queued_for_deletion():
		return false
	var bug := node as PillBug
	if bug != null and bug.mode in [PillBug.Mode.DEAD, PillBug.Mode.CARRIED]:
		return false
	if not (node.call(&"get_contact_rect") as Rect2).intersects(tip, true):
		return false
	if bug != null and bug.tongue_kind() == &"bonk":
		return false  # Only a bonk sound; the tongue goes on.
	_caught = node
	_take(node)
	if bug != null:
		bug.x_speed = 0.0
		bug.y_speed = 0.0
	state = State.BACK
	_wait = CATCH_HOLD_FRAMES
	return true


## Back in the mouth: eat it, collect it, or keep it.
func _resolve() -> void:
	var node := _caught
	_caught = null
	if node == null or not is_instance_valid(node):
		return
	var bug := node as PillBug
	if bug != null and bug.tongue_kind() == &"mouth":
		mouth = node
		swallow = SWALLOW_STEPS
		node.visible = false
		var shell := node as Jabuti
		if shell != null:
			shell.winged = false
			shell.mode = PillBug.Mode.STUNNED
			shell.stun_timer = 0
		return
	var item := node as PowerItem
	if item != null:
		var c := _player()
		if c != null:
			c.collect_item(item.kind)
		node.queue_free()
		return
	_eat(node)


func _eat(node: Node2D) -> void:
	if node != null and is_instance_valid(node):
		node.queue_free()
	var c := _player()
	if c != null:
		c.add_coin()


func _spit() -> void:
	var node := mouth
	mouth = null
	swallow = 0
	_wait = REST_FRAMES
	state = State.REST
	if node == null or not is_instance_valid(node):
		return
	var dir := _owner.facing
	node.global_position = _owner.global_position + Vector2(SPIT_X * dir, -SPIT_FEET)
	node.reset_physics_interpolation()
	node.visible = true
	_release(node)
	var bug := node as PillBug
	if bug == null:
		return
	var ducking := _owner.rider != null and _owner.rider.is_ducking
	bug.collision_mask = AsciiLevel.SPRITE_MASK
	bug.mode = PillBug.Mode.STUNNED
	bug.stun_timer = 0
	bug.direction = dir
	bug.y_speed = 0.0
	bug.x_speed = (SPIT_DROP if ducking else SPIT_KICK) * dir
	if not ducking:
		bug.call(&"_start_kick")


## Takes the sprite out of the world while the tongue holds it.
func _take(node: Node2D) -> void:
	var kept: Array[StringName] = []
	for group in GROUPS:
		if node.is_in_group(group):
			kept.append(group)
			node.remove_from_group(group)
	_groups[node.get_instance_id()] = kept
	node.process_mode = Node.PROCESS_MODE_DISABLED


func _release(node: Node2D) -> void:
	var kept: Array = _groups.get(node.get_instance_id(), [])
	_groups.erase(node.get_instance_id())
	for group in kept:
		node.add_to_group(group)
	node.process_mode = Node.PROCESS_MODE_INHERIT


func _player() -> Capybara:
	return _owner.get_tree().get_first_node_in_group(&"player") as Capybara
