class_name SlopeSlide
extends RefCounted
## Sliding on the ground, like the reference game's slope pose (ROM `$13ED`):
## - Butt slide: down held while standing on a slope (here only the wall-run
##   triangle) starts it ($00:EEEF, $13ED = $1C). Left or right ends it
##   ($00:D6B1), and so does a jump; in the air it goes on.
## - Belly slide: the kite form landing from a flight that is not a dive
##   ($00:EF99, bit 7). Left and right do nothing; the air or a jump ends it.
## - On the slope the speed moves toward the slope's slide speed (40 down the
##   triangle, 0.5 per frame); elsewhere it slows by 1 per frame. Standing
##   still on flat ground ends either slide ($00:EEE1).
## - Enemies touched while sliding are knocked out ($01:A8E6). The original
##   spares those that take five embers; here that is only the monkey, which
##   has its own player contact.

const BUTT := 0x1C
const BELLY := 0x80
## Triangle slide: ROM tables MarioAccel_ $78/$7A and $00:D535 $88/$89
## (slope types $0E/$0F use SlopeType $08/$10).
const SLIDE_ACCEL := 128
const SLIDE_SPEED := 40

## ROM `$13ED`.
var pose := 0
## ROM CurrentSlope: the downhill direction of the slope under the feet
## (-1 or 1), 0 on flat ground.
var slope := 0


func is_sliding() -> bool:
	return pose != 0


func is_belly() -> bool:
	return pose & BELLY != 0


func start_belly() -> void:
	pose |= BELLY


## Each frame on the ground, after the move (ROM `$00:EEE1-EF02`).
## `triangle` is the wall side of the triangle under the feet (0 if none).
func on_ground(c: Capybara, input: PlayerInput, triangle: int) -> void:
	slope = -triangle
	if slope == 0:
		if pose != 0 and (c.x_raw >> 8) == 0:
			pose = 0
		return
	if input.down_held and c.carried == null and pose == 0:
		pose = BUTT


## In the air (ROM `$00:D7E4`): the belly slide ends, the butt slide goes on.
func in_air(c: Capybara) -> void:
	slope = 0
	if c.carried == null and not c.is_spinning and is_belly():
		pose = 0


## Replaces the horizontal speed code on the ground while sliding. Returns
## false when the slide does not handle this frame (a butt slide ended by a
## direction). ROM `$00:D682-D6B1`, `$00:D692`, `$00:D742`, `$00:D764`.
func update(c: Capybara, input: PlayerInput) -> bool:
	if pose == 0:
		return false
	if not is_belly() and input.direction != 0:
		pose = 0
		return false
	var whole := c.x_raw >> 8
	var target := SLIDE_SPEED * slope
	if slope != 0 and whole != target and signi(whole - target) != signi(target):
		c.x_raw += SLIDE_ACCEL * slope
	else:
		var friction := c.physics.ground_friction
		c.x_raw -= signi(c.x_raw) * mini(absi(c.x_raw), friction)
	return true


## Knocks out an enemy touched while sliding. Returns true when it did.
func hit_enemy(c: Capybara, bug: PillBug) -> bool:
	if pose == 0:
		return false
	bug.knock_out(1 if bug.global_position.x >= c.global_position.x else -1)
	return true
