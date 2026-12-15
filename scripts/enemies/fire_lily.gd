class_name FireLily
extends PillBug
## A fire lily that sits on the ground: it glows for a while, then spits four
## sparks that rise, slow down and drift down, zigzagging.
##
## Behavior of the reference game's volcano plant (sprite $99, main
## $02:DF93), checked in its ROM code; art and name are original. Tweakers
## ($07:F26C+): $1656=80 (cannot be stomped), $1662=00, $166E=9B (embers pass
## through), $167A=01, $1686=10, $190F=00.

## Phase lengths (ROM $02:DFC9-DFFF): rest 128 frames, glow 64, spit 64.
const REST_FRAMES := 0x80
const GLOW_FRAMES := 0x40
const SPIT_FRAMES := 0x40
## Sparks leave when the spit timer reads this (ROM $02:DFFA).
const SPIT_AT := 0x38
## Spark speeds (ROM $02:E071, $02:E075), from the last one spawned down.
const SPARK_X: Array[float] = [16.0, -16.0, 6.0, -6.0]
const SPARK_Y: Array[float] = [-20.0, -20.0, -24.0, -24.0]

## 0 rests, 1 glows, 2 spits (ROM $C2).
var phase: int = 0
var _timer: int = 0


func _ready() -> void:
	super._ready()
	gravity = 1  # Y speed +1 per frame up to 64 (ROM $02:DFAD).
	# Body for the ground check (built in code: it has no scene).
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = SIZE
	shape.shape = rect
	shape.position = Vector2(0, -SIZE.y / 2.0)
	add_child(shape)


func _can_be_stomped() -> bool:
	return false


func _ember_proof() -> bool:
	return true


func _faces_on_touch() -> bool:
	return false  # $1686 = 10.


func turns_on_contact() -> bool:
	return false


## Knocked off by the kite or a quake like by a shell. Not within 8 frames
## of touching the capybara ($154C, skipped by the cape at $02:93C0): so a
## spin jump bounces off it without the kite hurting it.
func bump_from_below(player_x: float, _hop: float = BUMP_HOP_SPEED) -> void:
	if _grace > 0:
		return
	knock_out(-1 if player_x >= global_position.x else 1)


func is_glowing() -> bool:
	return phase == 1


func _process_mode() -> void:
	if mode == Mode.DEAD:
		_process_dead()
		return
	if _timer > 0:
		_timer -= 1
	x_speed = 0.0
	_move()
	match phase:
		0:
			if _timer == 0:
				_timer = GLOW_FRAMES
				phase = 1
		1:
			if _timer == 0:
				_timer = SPIT_FRAMES
				phase = 2
		2:
			if _timer == 0:
				_timer = REST_FRAMES
				phase = 0
			elif _timer == SPIT_AT:
				_spit()


## Four sparks from 4 px right of its left edge, at its top (ROM $02:E079);
## none while it is off screen.
func _spit() -> void:
	var camera := get_viewport().get_camera_2d()
	if camera != null:
		var size := get_viewport_rect().size / camera.zoom
		if not Rect2(camera.get_screen_center_position() - size / 2.0, size).has_point(global_position):
			return
	var start := global_position + Vector2(-AsciiLevel.TILE_SIZE / 2.0 + 4.0, -AsciiLevel.TILE_SIZE)
	for i in range(3, -1, -1):
		var spark := LilySpark.new()
		spark.setup(start, SPARK_X[i], SPARK_Y[i], i)
		get_parent().add_child(spark)
		spark.reset_physics_interpolation()


## Placeholder art: a flat lily pad with an orange bud that glows before it
## spits.
func _draw() -> void:
	if _puffed:
		draw_circle(Vector2(0, -6), 3.0 + _dead_frames * 0.4, Color(1, 1, 1, 0.7))
		return
	draw_rect(Rect2(Vector2(-8, -3), Vector2(16, 3)), Color("#2f7d3a"))
	draw_rect(Rect2(Vector2(-7, -4), Vector2(14, 1)), Color("#5fb04a"))
	var bud := Color("#f08a24")
	if phase == 1 and (_timer >> 1) & 1 == 1:
		bud = Color("#ffe07a")  # Flashing while it glows.
	var open := 2.0 if phase == 2 or (phase == 0 and (_timer >> 3) & 1 == 1) else 0.0
	draw_colored_polygon(PackedVector2Array([Vector2(-5 - open, -4), Vector2(-2, -13), Vector2(0, -9),
		Vector2(2, -13), Vector2(5 + open, -4)]), bud)
