class_name QueroQuero
extends PillBug
## A lapwing that dives at the capybara, or runs along the ground and takes
## off. Some carry a kite: stomping one of those knocks the kite loose.
##
## Behavior follows the reference game's caped flying walkers (sprites $71/$72
## dive, $73 takes off; SuperKoopaMain $02:EB31-EBF8, init $01:8506-851B);
## art and name are original. It flies through walls (no object contact), is
## stomped like a walker (clipping 0) and touched every other frame
## ($167A = 01).

enum Kind { DIVE, TAKE_OFF }

const BareJabutiScene := preload("res://scenes/enemies/jabuti_bare.tscn")

## Flying X speed (ROM $02:EB2F / $02:EB89: $18 right, $E8 left).
const FLY_SPEED := 24.0
## Diving start speed (ROM $01:8506: Y speed $28); then -1 every other frame
## while the speed is -$10 or more, so it settles climbing at -17
## ($02:EB69-EB7B).
const DIVE_START := 40.0
const CLIMB_SPEED := -16.0
## Taking off: run for $30 frames, accelerating by 1 a frame, hop at -$30,
## add 2 a frame until $14, then level out by 1 a frame (ROM $02:EB8D-EBF6).
const RUN_FRAMES := 0x30
const TAKE_OFF_SPEED := -48.0
const TAKE_OFF_GRAVITY := 2.0
const TAKE_OFF_END := 20.0
## Kite knocked loose by a stomp: starts at -$30 and cannot be taken for $30
## frames (ROM $02:EAF2-EB2A).
const KITE_POP_SPEED := -48.0
const KITE_POP_DELAY := 0x30

var kind: Kind = Kind.DIVE
## Carries a kite (ROM: $73 placed on an even tile column keeps tweaker $1686
## bit 6, "spawns a sprite when stomped"; $01:850F).
var carries_kite := false

## TAKE_OFF phase (ROM $C2): 0 run, 1 hop, 2 fly.
var _phase := 0
## Frames run so far (ROM $151C).
var _run_frames := 0


## Sets the kind from the original's sprite number and its tile column.
func setup_from_sprite(number: int, tile_x: int) -> void:
	kind = Kind.TAKE_OFF if number == 0x73 else Kind.DIVE
	carries_kite = number == 0x73 and tile_x % 2 == 0


func _ready() -> void:
	super._ready()
	collision_mask = 0  # Flies through blocks (no object interaction).
	floor_snap_length = 0.0


## Called once it is placed: faces the capybara; a diver starts going down.
func start(player_x: float) -> void:
	face_toward(player_x)
	if kind == Kind.DIVE:
		y_speed = DIVE_START


func _process_mode() -> void:
	if mode == Mode.DEAD:
		_process_dead()
		return
	# Position first, with the speeds of the last frame (ROM $02:EB52-EB55).
	global_position += Vector2(x_speed, y_speed) / PlayerPhysics.SUBPIXELS_PER_PIXEL
	if kind == Kind.DIVE:
		x_speed = FLY_SPEED * direction
		if Engine.get_physics_frames() % 2 == 0 and y_speed >= CLIMB_SPEED:
			y_speed -= 1.0
		return
	match _phase:
		0:
			if x_speed != FLY_SPEED * direction:
				x_speed += direction
			_run_frames += 1
			if _run_frames == RUN_FRAMES:
				_phase = 1
				y_speed = TAKE_OFF_SPEED
		1:
			y_speed += TAKE_OFF_GRAVITY
			if y_speed >= TAKE_OFF_END:
				_phase = 2
		2:
			x_speed = FLY_SPEED * direction
			if y_speed != 0.0:
				y_speed -= 1.0


## Keeps its direction when it hurts the capybara ($1686 = 10).
func _faces_on_touch() -> bool:
	return false


## Never turns away from other enemies; only thrown things hit it.
func turns_on_contact() -> bool:
	return false


## Stomped: one with a kite lets it go (ROM $01:A95D-A976); the others fall
## straight off the screen ($1662 bit 7: status 2, speeds 0; $01:A9E3).
## A kite carrier turns into the blue shell-less walker, going on in the
## direction it flew with its flying speed until it lands (ROM: sprite number
## set to $02, Y speed 0, X speed kept; confirmed by Marcelo in the original).
## Same slot, so the walker keeps the level's load entry: erased off screen
## alive, the kite carrier loads again.
func stomp() -> void:
	if not carries_kite:
		fall_off()
		return
	carries_kite = false
	var item: PowerItem = PowerItem.new()
	item.kind = PowerItem.Kind.KITE
	get_parent().add_child(item)
	item.pop_kite(global_position, KITE_POP_SPEED, KITE_POP_DELAY)
	var walker: BareJabuti = BareJabutiScene.instantiate()
	get_parent().add_child(walker)
	walker.global_position = global_position
	walker.reset_physics_interpolation()
	walker.make_blue(direction, x_speed)
	walker.mark_spawned_now()
	walker.block_player_contact(8)
	replaced.emit(walker)
	mode = Mode.DEAD
	queue_free()


## The kite spin, a quake or a bumped block kill it at once: it can't be
## stunned ($1662 bit 7), so it stays status 2, flipped, hopping 8 away from
## the capybara and falling off the screen; no kite comes out (ROM
## $02:9404-94BD; the kite only drops on a stomp, $01:A95D).
func bump_from_below(player_x: float, hop: float = BUMP_HOP_SPEED) -> void:
	if mode == Mode.DEAD:
		return
	mode = Mode.DEAD
	_dead_frames = 0
	x_speed = BUMP_SIDE_SPEED * (-1 if player_x >= global_position.x else 1)
	y_speed = -hop
	collision_mask = 0


## Falls straight down off the screen.
func fall_off() -> void:
	mode = Mode.DEAD
	_dead_frames = 0
	x_speed = 0.0
	y_speed = 0.0
	collision_mask = 0


## Placeholder art: an original long-legged bird with a dark crest; one that
## carries a kite has a striped tail.
func _draw() -> void:
	if _puffed:
		draw_circle(Vector2(0, -6), 3.0 + _dead_frames * 0.4, Color(1, 1, 1, 0.7))
		return
	var body := Color("#8c96a0")
	var dark := Color("#2b2f36")
	var flip := -1.0 if mode == Mode.DEAD else 1.0
	var d := float(direction)
	draw_rect(Rect2(Vector2(-6, -10 * flip - (0 if flip > 0 else 6)), Vector2(12, 6)), body)
	draw_rect(Rect2(Vector2(d * 4.0 - 2.0, -13 * flip - (0 if flip > 0 else 4)), Vector2(4, 4)), body)
	draw_rect(Rect2(Vector2(d * 2.0 - 1.0, -15 * flip - (0 if flip > 0 else 2)), Vector2(2, 2)), dark)
	draw_rect(Rect2(Vector2(d * 6.0, -12 * flip - (0 if flip > 0 else 1)), Vector2(2 * d, 1)), Color("#e0a030"))
	var flap := 2.0 if (Engine.get_physics_frames() / 4) % 2 == 0 else -2.0
	if kind == Kind.TAKE_OFF and _phase == 0:
		flap = 0.0
		draw_rect(Rect2(Vector2(-2, -4), Vector2(1, 4)), dark)
		draw_rect(Rect2(Vector2(1, -4), Vector2(1, 4)), dark)
	draw_rect(Rect2(Vector2(-3, -10 - flap), Vector2(6, 2)), dark)
	if carries_kite:
		var tail := Color("#e0533d") if (Engine.get_physics_frames() / 4) % 2 == 0 else Color("#f2f2f2")
		draw_rect(Rect2(Vector2(-d * 6.0 - (3.0 if d > 0 else 0.0), -9), Vector2(3, 3)), tail)
