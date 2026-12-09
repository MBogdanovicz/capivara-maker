extends RefCounted
## Headless tests for ducking, standing up under a ceiling and the spin grab.
## Run from physics_tests.gd, whose helpers they use.

## A one-tile-high tunnel: the capybara starts inside it, 4 tiles from its
## left end.
const TUNNEL := [
	"#..............#",
	"#..............#",
	"#..BBBBBBBB....#",
	"#......S.......#",
	"################",
]

var t: PhysicsTests


func _init(runner: PhysicsTests) -> void:
	t = runner


func run_all() -> void:
	await test_big_duck_uses_small_body()
	await test_small_duck_keeps_body()
	await test_duck_slides_to_a_stop()
	await test_duck_lasts_through_a_jump()
	await test_stand_up_in_tunnel_pushes_left()
	await test_spin_jump_grabs_item_rising()
	await test_spin_facing_alternates()
	await test_stunned_bug_settles_in_tunnel()
	await test_standing_up_under_blocks_hits_them()
	await test_ducked_spin_breaks_spinner_floor()
	await test_ducked_spin_falls_through_solid_floor()
	await test_ducked_spin_usually_lands_back()


func test_big_duck_uses_small_body() -> void:
	await t._setup(t._flat_map(20))
	t._player.set_power(Capybara.Power.BIG)
	t._input.down_held = true
	await t._frames(1)
	var p := t._player
	t._check(p.is_ducking and p.body_size() == Capybara.BODY_SIZE and p.contact_size() == Capybara.CONTACT_SIZE,
			"a big capybara ducking uses the small body and contact box")
	t._input.down_held = false
	await t._frames(1)
	t._check(not p.is_ducking and p.body_size() == Capybara.BIG_BODY_SIZE,
			"releasing down stands up with the big body")


func test_small_duck_keeps_body() -> void:
	await t._setup(t._flat_map(20))
	t._input.down_held = true
	await t._frames(2)
	var p := t._player
	t._check(p.is_ducking and p.state == Capybara.State.DUCK and p.body_size() == Capybara.BODY_SIZE,
			"a small capybara ducks with the same body (only the pose changes)")
	t._input.down_held = false


## On the ground left and right are ignored while ducking: no acceleration, no
## turn, the no-direction friction slows it down (ROM $00:D61E -> $00:D764).
func test_duck_slides_to_a_stop() -> void:
	await t._setup(t._flat_map(30))
	var p := t._player
	t._input.direction = 1
	await t._frames(20)
	var speed := p.x_raw
	t._input.down_held = true
	t._input.direction = -1
	await t._frames(1)
	t._check(p.facing == 1 and p.x_raw == speed - p.physics.ground_friction,
			"ducking ignores the held direction and slows by the friction (%d -> %d)" % [speed, p.x_raw])
	await t._frames(40)
	t._check(p.x_raw == 0 and p.facing == 1, "it slides to a stop without turning")
	t._input.direction = 0
	t._input.down_held = false


## The duck flag is only updated on the ground, so a duck jump stays ducked
## (and small) until it lands, even with down released.
func test_duck_lasts_through_a_jump() -> void:
	await t._setup(t._flat_map(20))
	var p := t._player
	p.set_power(Capybara.Power.BIG)
	t._input.down_held = true
	await t._frames(2)
	t._input.jump_held = true
	await t._press_jump()
	t._input.down_held = false
	await t._frames(5)
	t._check(not p.is_on_floor() and p.is_ducking and p.body_size() == Capybara.BODY_SIZE,
			"a duck jump stays ducked in the air after releasing down")
	t._input.jump_held = false
	var landed := await t._wait_for(func() -> bool: return p.is_on_floor(), 90)
	await t._frames(1)
	t._check(landed and not p.is_ducking and p.body_size() == Capybara.BIG_BODY_SIZE,
			"landing without down stands up")


## Standing up in a one-tile tunnel: the head point is in the ceiling, so the
## capybara is pushed 1 px left per frame with no speed and cannot jump until
## the big body fits (ROM $00:ED17, $00:EA0D).
func test_stand_up_in_tunnel_pushes_left() -> void:
	await t._setup(PackedStringArray(TUNNEL))
	var p := t._player
	t._input.down_held = true
	await t._frames(1)
	p.set_power(Capybara.Power.BIG)
	await t._frames(1)
	t._check(p.body_size() == Capybara.BODY_SIZE, "growing while ducked in a tunnel keeps the small body")
	var start_x := p.global_position.x
	t._input.down_held = false
	t._input.direction = 1
	await t._frames(1)
	await t._frames(10)
	var moved := p.global_position.x - start_x
	# Holding right still adds 1 subpx/frame each frame (the speed is cleared
	# and rebuilt every frame, like the original): 11 px minus 11/16.
	t._check(p.is_stuck_in_ceiling() and is_equal_approx(moved, -11.0 + 11.0 / 16.0),
			"standing up under a ceiling pushes 1 px left per frame, even holding right (moved %.2f)" % moved)
	await t._press_jump()
	t._check(p.y_speed >= 0.0, "no jump while the head is in the ceiling")
	var free := await t._wait_for(func() -> bool: return p.body_size() == Capybara.BIG_BODY_SIZE, 120)
	var tunnel_left := 3.0 * AsciiLevel.TILE_SIZE
	t._check(free and not p.is_stuck_in_ceiling() and p.global_position.x <= tunnel_left + 0.5,
			"it stands up once the head clears the tunnel (x %.1f)" % p.global_position.x)
	t._input.direction = 0


## A rising spin jump grabs a stunned object with run held (ROM $01:AA42: only
## a falling spin destroys it), and the spin goes on.
func test_spin_jump_grabs_item_rising() -> void:
	await t._setup(t._flat_map(30))
	var p := t._player
	var bug := t._spawn_bug(p.global_position + Vector2(0, -64), 0)
	bug.stomp()
	await t._frames(1)
	bug.y_speed = 0.0
	t._input.run_held = true
	t._input.spin_held = true
	t._input.spin_pressed = true
	var grabbed := await t._wait_for(func() -> bool: return p.carried == bug, 40)
	t._check(grabbed and p.is_spinning and bug.mode == PillBug.Mode.CARRIED,
			"a rising spin jump with run held grabs the object in the air")
	t._input.spin_held = false
	await t._wait_for(func() -> bool: return p.is_on_floor(), 120)
	t._input.run_held = false
	await t._frames(2)


## While spinning the facing alternates every 4 frames (ROM $00:CF1C).
func test_spin_facing_alternates() -> void:
	await t._setup(t._flat_map(20))
	var p := t._player
	t._input.spin_held = true
	t._input.spin_pressed = true
	await t._frames(1)
	var sides: Array[int] = []
	for i in 8:
		sides.append(p.facing)
		await t._frames(1)
	var changes := 0
	for i in range(1, sides.size()):
		if sides[i] != sides[i - 1]:
			changes += 1
	t._check(changes >= 1 and changes <= 2 and sides.count(1) == 4,
			"spinning faces each side for 4 frames (%s)" % [sides])
	t._input.spin_held = false
	await t._wait_for(func() -> bool: return p.is_on_floor(), 120)


## A stunned enemy hopping in a one-tile tunnel settles down: its block box is
## 14 px tall like the original's top point (ROM $01:9284, clipping 0), so the
## ceiling stops a hop before it builds up speed.
func test_stunned_bug_settles_in_tunnel() -> void:
	await t._setup(PackedStringArray(TUNNEL))
	var bug := t._spawn_bug(t._player.global_position + Vector2(-40, 0), 0)
	bug.stomp()
	await t._frames(1)
	bug.y_speed = -20.0
	await t._frames(90)
	t._check(bug.is_on_floor() and bug.y_speed == 0.0, "a stunned bug stops bouncing in a one-tile tunnel (y speed %.0f)" % bug.y_speed)


## ROM $00:EC86 -> $00:F127: the block at the head point is hit every frame,
## whatever the speed. Standing up in a one-block gap under a surprise block
## hits it; under a spinner it spins, and when it stops around the head it is
## hit again.
func test_standing_up_under_blocks_hits_them() -> void:
	await t._setup(PackedStringArray(["#............#", "#............#", "#..BB?TBBBB..#", "#............#", "##############"]))
	var p := t._player
	p.global_position = Vector2(5.5 * AsciiLevel.TILE_SIZE, 4 * AsciiLevel.TILE_SIZE)
	t._input.down_held = true
	await t._frames(1)
	p.set_power(Capybara.Power.BIG)
	await t._frames(2)
	t._check(t._level.is_hittable(Vector2i(5, 2)), "ducking under a surprise block does not hit it")
	t._input.down_held = false
	await t._frames(2)
	t._check(not t._level.is_hittable(Vector2i(5, 2)), "standing up with the head in it hits it")
	p.global_position = Vector2(6.5 * AsciiLevel.TILE_SIZE, 4 * AsciiLevel.TILE_SIZE)
	await t._frames(2)
	t._check(t._level.tile_at(Vector2i(6, 2)) != AsciiLevel.SPINNER, "standing in a spinner sets it spinning")
	await t._frames(AsciiLevel.SPIN_FRAMES + 30)
	t._check(t._level.tile_at(Vector2i(6, 2)) != AsciiLevel.SPINNER and p.global_position.y == 4.0 * AsciiLevel.TILE_SIZE,
		"when it stops around the head it is hit again (tile %s)" % t._level.tile_at(Vector2i(6, 2)))


## A spin jump clears ducking ($00:CEB1 area: SpinJumpFlag -> STZ $73), so in
## a one-block gap the big head bonks at once and the spin lands on the floor
## right away: a spinner floor breaks ($00:EE57) and the capybara falls through.
func test_ducked_spin_breaks_spinner_floor() -> void:
	var rows := ["#............#", "#............#", "#..BBBBBBBB..#", "#.....S......#", "####TTTTTT####", "#............#", "##############"]
	await t._setup(PackedStringArray(rows))
	var p := t._player
	t._input.down_held = true
	await t._frames(1)
	p.set_power(Capybara.Power.BIG)
	await t._frames(3)
	t._input.spin_pressed = true
	t._input.spin_held = true
	await t._frames(1)
	t._input.spin_pressed = false
	await t._frames(30)
	t._input.spin_held = false
	t._input.down_held = false
	var y := p.global_position.y
	t._check(y > 5 * AsciiLevel.TILE_SIZE, "a ducked spin jump in the gap breaks the spinner floor and falls through (y %.1f)" % y)


## The reference game's "spin jump through the floor": over solid ground the
## ducked spin jump in a one-block gap falls through the floor.
func test_ducked_spin_falls_through_solid_floor() -> void:
	var air := "#............#"
	var rows := [air, air, "#..BBBBBBBB..#", "#.....S......#", "##############", air, air, air, "##############"]
	await t._setup(PackedStringArray(rows))
	var p := t._player
	t._input.down_held = true
	await t._frames(1)
	p.set_power(Capybara.Power.BIG)
	await t._frames(3)
	p.y_sub = 5  # (5 - 74 + 3) & 15 = 14: with gravity 3 the next move crosses a pixel.
	t._input.spin_pressed = true
	t._input.spin_held = true
	await t._frames(1)
	t._input.spin_pressed = false
	await t._frames(60)
	t._input.spin_held = false
	t._input.down_held = false
	var y := p.global_position.y
	t._check(absf(y - 8 * AsciiLevel.TILE_SIZE) < 0.5 and not p.phasing, "it falls through the solid floor and lands on the ground below (y %.1f)" % y)


## With most subpixels the original lands back on the floor the frame after
## the bonk, and the capybara ducks again.
func test_ducked_spin_usually_lands_back() -> void:
	var air := "#............#"
	var rows := [air, air, "#..BBBBBBBB..#", "#.....S......#", "##############", air, air, air, "##############"]
	await t._setup(PackedStringArray(rows))
	var p := t._player
	t._input.down_held = true
	await t._frames(1)
	p.set_power(Capybara.Power.BIG)
	await t._frames(3)
	p.y_sub = 0  # (0 - 71) & 15 = 9; 9 + 3 < 16: lands.
	t._input.spin_pressed = true
	t._input.spin_held = true
	await t._frames(1)
	t._input.spin_pressed = false
	await t._frames(30)
	t._input.spin_held = false
	var y := p.global_position.y
	t._check(absf(y - 4 * AsciiLevel.TILE_SIZE) < 0.5 and p.is_ducking and not p.phasing, "with this subpixel it lands back and ducks (y %.1f)" % y)
	t._input.down_held = false
