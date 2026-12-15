class_name ScreenTransition
extends CanvasLayer
## The screen transition between the map and a level, between rooms (pipes)
## and after losing a life. The game is paused while it runs. It lives under
## the tree's root, so it outlives a scene change in the middle.
##
## MOSAIC is the original's: one step every 2 frames, brightness 15 -> 0 while
## the mosaic grows 1 -> 16 px, then the other way (GMTransitionMosaic,
## ROM $00:9F37; KeepGameModeActive holds each step 2 frames). The original
## applies the mosaic to BG1/BG2 only; here it covers the whole screen.

enum Style { MOSAIC, FADE, IRIS, NONE }

const STYLE_KEYS: Array[StringName] = [&"TRANSITION_MOSAIC", &"TRANSITION_FADE", &"TRANSITION_IRIS", &"TRANSITION_NONE"]
## Brightness levels (SNES $2100: 15 = full).
const STEPS := 15
## Frames per step (ROM: the game mode runs every other frame).
const STEP_FRAMES := 2
## Frames on black between the halves, so the new scene draws once.
const HOLD_FRAMES := 2
const SHADER := """
shader_type canvas_item;
uniform sampler2D screen: hint_screen_texture, filter_nearest;
uniform float block = 1.0;
uniform float brightness = 1.0;
uniform float iris = 2.0;
uniform vec2 center = vec2(0.5);
void fragment() {
	vec2 uv = SCREEN_UV;
	if (block > 1.0) {
		vec2 cell = SCREEN_PIXEL_SIZE * block;
		uv = floor(uv / cell) * cell + SCREEN_PIXEL_SIZE * 0.5;
	}
	vec3 color = texture(screen, uv).rgb * brightness;
	vec2 d = (SCREEN_UV - center) / SCREEN_PIXEL_SIZE * SCREEN_PIXEL_SIZE.y;
	if (length(d) > iris) {
		color = vec3(0.0);
	}
	COLOR = vec4(color, 1.0);
}
"""

## The style used (GameSettings keeps the player's choice).
static var style := Style.MOSAIC
static var _running: ScreenTransition = null

var _action: Callable
var _style := Style.MOSAIC
var _frame := 0
var _material: ShaderMaterial
var _rect: ColorRect


## Darkens the screen, runs `action` (a scene change, a room change...) and
## brightens it again, with the game paused all along. Without a style the
## action just runs; while another transition runs it is dropped.
## `plain` keeps the mosaic out of it: the original only fades to and from
## the overworld (GMTransitionFade).
static func run(tree: SceneTree, action: Callable, plain := false) -> void:
	if _running != null:
		return  # One at a time: the first one's action wins.
	if style == Style.NONE or tree == null:
		action.call()
		return
	var node := ScreenTransition.new()
	node._action = action
	node._style = Style.FADE if plain and style == Style.MOSAIC else style
	_running = node
	tree.paused = true
	tree.root.add_child(node)


static func running() -> bool:
	return _running != null


## Frames from the start until the action runs.
static func out_frames() -> int:
	return 0 if style == Style.NONE else STEPS * STEP_FRAMES


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shader := Shader.new()
	shader.code = SHADER
	_material = ShaderMaterial.new()
	_material.shader = shader
	_rect = ColorRect.new()
	_rect.material = _material
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	_show(0)


func _physics_process(_delta: float) -> void:
	_frame += 1
	var out := STEPS * STEP_FRAMES
	if _frame == out:
		_show(STEPS)
		_action.call()
	elif _frame < out:
		_show(_frame / STEP_FRAMES)
	elif _frame < out + HOLD_FRAMES:
		_show(STEPS)
	else:
		var back := STEPS - (_frame - out - HOLD_FRAMES) / STEP_FRAMES
		if back <= 0:
			get_tree().paused = false
			_running = null
			queue_free()
			return
		_show(back)


## Shows step `k` of the way to black (0 = normal, STEPS = black).
func _show(k: int) -> void:
	var scale := get_viewport().get_final_transform().get_scale().x if get_viewport() != null else 1.0
	var t := k / float(STEPS)
	_material.set_shader_parameter(&"block", (1.0 + k) * scale if _style == Style.MOSAIC else 1.0)
	_material.set_shader_parameter(&"brightness", 1.0 - t if _style != Style.IRIS else 1.0)
	_material.set_shader_parameter(&"iris", (1.0 - t) * 1.2 if _style == Style.IRIS else 2.0)
