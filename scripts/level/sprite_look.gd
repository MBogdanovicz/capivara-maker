class_name SpriteLook
extends Node2D
## A drawn sprite's art (SpriteArt) shown on its Model's node: the node's own
## drawing is hidden (self_modulate) and this child draws the frame of the
## state the Model is in, mirrored when it faces left and upside down while
## it dies.

var art: Dictionary = {}
## State -> Array[ImageTexture].
var _frames := {}


## Puts the art on `node` (made by SpriteFactory from the art's Model) and
## gives it the art's contact box.
static func attach(node: Node2D, sprite: Dictionary) -> void:
	node.self_modulate = Color(1, 1, 1, 0)
	var look := SpriteLook.new()
	look.art = sprite
	node.add_child(look)
	var bug := node as PillBug
	if bug != null:
		bug.contact_box = SpriteArt.contact_rect(sprite)
	SpriteTweaks.apply(node, sprite.get("props", {}))
	if bug != null and sprite.model == &"base:none":
		# With no Model it starts moving at once, at its walk speed toward
		# the capybara (it faces it when made), also in the air: a bullet
		# placed in the level flies (in the original, the way it goes is
		# picked from the player's side when it is loaded).
		bug.x_speed = bug.walk_speed * bug.direction


## The Model state `host` shows now (one of `states`).
static func state_of(host: Node, states: Array) -> StringName:
	var board := host as Springboard
	if board != null:
		return [&"up", &"half", &"down"][board.look]
	var bug := host as PillBug
	if bug == null or states.is_empty():
		return states[0] if not states.is_empty() else &""
	var down: bool = bug.mode in [PillBug.Mode.STUNNED, PillBug.Mode.CARRIED, PillBug.Mode.KICKED]
	var jabuti := host as Jabuti
	if jabuti != null:
		if down:
			return &"shell"
		return &"fly" if jabuti.winged and &"fly" in states else &"walk"
	if down and &"stunned" in states:
		return &"stunned"
	return states[0]


func _ready() -> void:
	for state: StringName in art.states:
		var textures: Array[ImageTexture] = []
		for frame: PackedByteArray in art.states[state].frames:
			textures.append(ImageTexture.create_from_image(SpriteArt.render(art, frame)))
		_frames[state] = textures


func _physics_process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var states: Array = SpriteArt.STATES.get(art.model, [])
	var state := state_of(get_parent(), states)
	if not _frames.has(state):
		state = states[0] if not states.is_empty() else &""
	var textures: Array = _frames.get(state, [])
	if textures.is_empty():
		return
	var speed: int = art.states[state].speed
	var texture: ImageTexture = textures[(Engine.get_physics_frames() / maxi(1, speed)) % textures.size()]
	var bug := get_parent() as PillBug
	var flip := bug != null and bug.direction < 0
	var dead := bug != null and bug.mode == PillBug.Mode.DEAD
	var half := Vector2(art.width, art.height) / 2.0
	if bug != null and bug.smushed:
		# Smushed flat on its feet.
		draw_set_transform(Vector2(0, -half.y / 2.0), 0.0, Vector2(-1.0 if flip else 1.0, 0.5))
		draw_texture(texture, -half)
		return
	draw_set_transform(Vector2(0, -half.y), 0.0, Vector2(-1.0 if flip else 1.0, -1.0 if dead else 1.0))
	draw_texture(texture, -half)
