class_name BoatModel
extends RefCounted
## The boat at sea (Act VII, M3; docs/akt7/REGIONSBRIEFE.md, O4 to O6): a body with inertia on a
## sea that carries it. Directions turn the boat (it turns with a limit and keeps gliding when the
## keys are let go), the held sail brings the wind into the cloth, and the swell lifts and pushes
## it. There is no failure: whatever happens, the sea carries the boat on (`DRIFT_PROGRESS`), so a
## section ends by itself; a wave only costs way, never the boat. Everything counts play time
## (`step(delta, ...)`), nothing the wall clock. The scene draws what the model says.

## The way the voyage goes: west, out to sea.
const GOAL := Vector2.LEFT
## Where the wind blows to (it comes from the west, never said where it goes).
const WIND_TO := Vector2(1.0, 0.12)
## The direction the swell moves in, a bit across the course.
const SWELL_TO := Vector2(0.94, 0.34)
const MAX_SPEED := 54.0
## The speed the boat keeps when the sail is loose (the cloth still catches a little).
const LOOSE_SPEED := 14.0
## What the sea carries the boat towards the goal at least (pixels per second): nobody is stuck.
const DRIFT_PROGRESS := 22.0
## Seconds the velocity needs to follow what the sail and the helm ask for (inertia).
const INERTIA := 1.3
## Radians per second the heading can turn.
const TURN_RATE := 1.6
## The swell: pixels per second of push at most (before the settings calm it) and the wave length.
const SWELL_PUSH := 9.0
const WAVE_LENGTH := 150.0
## Seconds of one rock of the picture (bow up, level, stern up, level).
const ROCK_SECONDS := 5.0
## Radians per second the rough sea shoves the bow at most.
const ROUGH_SHOVE := 1.4
const WAVE_SPEED := 38.0

var position := Vector2.ZERO
var heading := Vector2.LEFT
var velocity := Vector2.ZERO
## Way gained towards the goal (pixels), never less than it was (a wave pushes the boat back but
## the count does not go down).
var progress := 0.0
## M6: how high the sea runs, 0 to 1. The sea shoves the bow the more the harder it is held.
var rough := 0.0
## M6: the hands are off the helm: the boat rights itself and goes on with the swell.
var hands_off := false
## M6: the thrust is multiplied by this (the way through the breakers is faster).
var boost := 1.0

var _time := 0.0
var _trim := 0.0


## How far the settings stretch the swell and the wind ("more time", "pace of encounters").
static func stretch() -> float:
	return minf(Settings.timing_factor() / Settings.encounter_speed(), 4.0)


## What the sail gets from the wind at this heading: the most across the wind (a beam reach),
## a little over half with the wind dead ahead or dead behind: the way out to the west goes straight
## into the wind and still works, only without the best speed, and nobody has to tack.
static func wind_factor(direction: Vector2) -> float:
	var along := absf(direction.normalized().dot(WIND_TO.normalized()))
	return lerpf(1.0, 0.55, along)


## The height of the swell under a point at a time: -1 (trough) to 1 (crest). The phase runs
## along `SWELL_TO`; `slow` is the stretch of the settings.
static func swell(at: Vector2, time: float, slow: float = 1.0) -> float:
	var along := at.dot(SWELL_TO.normalized())
	return sin(TAU * (along - WAVE_SPEED * time / slow) / WAVE_LENGTH)


## How the boat is lifted now, for the three pictures: -1 bow up, 0 level, 1 stern up.
func roll() -> int:
	# the rocking keeps its own slow beat (about five seconds), whatever the speed over the swell
	var h := sin(TAU * _time / (ROCK_SECONDS * stretch()))
	if h > 0.4:
		return -1
	if h < -0.4:
		return 1
	return 0


## `steer`: the direction keys as a vector (length 0 means none); `sail`: the sail held.
func step(delta: float, steer: Vector2, sail: bool) -> void:
	_time += delta
	var slow := stretch()
	if hands_off:
		# the boat rights itself towards the goal; nothing the keys say turns it
		heading = heading.slerp(GOAL, 1.0 - exp(-delta / 1.2)).normalized()
	elif rough > 0.0:
		heading = heading.rotated(rough * ROUGH_SHOVE * sin(_time * 1.1) * delta).normalized()
	if steer.length() > 0.1 and not hands_off:
		var want := steer.normalized()
		var angle := heading.angle_to(want)
		var turn := clampf(angle, -TURN_RATE * delta, TURN_RATE * delta)
		heading = heading.rotated(turn).normalized()
	_trim = move_toward(_trim, 1.0 if sail else 0.0, delta * 2.5)
	var thrust := lerpf(LOOSE_SPEED, MAX_SPEED, _trim) * wind_factor(heading) * boost
	var push := SWELL_TO.normalized() * SWELL_PUSH * swell(position, _time, slow) / slow
	var wanted := heading * thrust + push
	# the sea carries: whatever the helm does, the way towards the goal is at least drift
	if wanted.dot(GOAL) < DRIFT_PROGRESS * 0.5:
		wanted += GOAL * (DRIFT_PROGRESS * 0.5 - wanted.dot(GOAL))
	velocity = velocity.lerp(wanted, 1.0 - exp(-delta / INERTIA))
	position += velocity * delta
	progress += maxf(velocity.dot(GOAL), DRIFT_PROGRESS) * delta
