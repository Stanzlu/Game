class_name SeaSurface
extends Node2D
## The water of the voyage (Act VII, M3): flat streaks in the style of the valley, drawn each frame
## around the camera and scrolled by the boat's way, three layers: the dark water, the long
## swell lines that move with the swell (`BoatModel.swell`) and the short wind streaks that run
## east, fast. No light and no flicker (a glint is a slow pale line, never a flash).

const WATER := Color("#2f5d6e")
const WATER_DEEP := Color("#294f60")
const SWELL_LINE := Color("#4f8294")
const WIND_LINE := Color("#8fb4bd")
## The fog (M5, `fog` 0 to 1): a pale veil over everything but the boat, never a flash.
const FOG := Color("#c4cdd0")
const SKY_CLOUD := Color("#1f4150")

## Set by the scene each frame: where the camera is and the boat's play time.
var focus := Vector2.ZERO
var time := 0.0
var slow := 1.0
var view_size := Vector2(640, 360)
var fog := 0.0


func _process(_delta: float) -> void:
	position = focus.round()
	queue_redraw()


func _draw() -> void:
	var half := view_size * 0.5 + Vector2(40, 40)
	draw_rect(Rect2(-half, half * 2.0), WATER)
	# the swell: lines across the direction of travel of the wave, as many as fit in the view
	var dir := BoatModel.SWELL_TO.normalized()
	var across := Vector2(-dir.y, dir.x)
	var span := half.length()
	var phase := focus.dot(dir) - BoatModel.WAVE_SPEED * time / slow
	var first := floorf((-span + phase) / BoatModel.WAVE_LENGTH)
	var k := first
	while k * BoatModel.WAVE_LENGTH - phase < span:
		var d := k * BoatModel.WAVE_LENGTH - phase
		var from := dir * d + across * -span
		var to := dir * d + across * span
		# the crest line is broken into dashes of different length: it reads as water, not a ruler
		var seed_value := int(k)
		var t := 0.0
		while t < 2.0 * span:
			var len_dash := 26.0 + float(posmod(seed_value * 31 + int(t / 9.0) * 17, 7)) * 6.0
			var gap := 18.0 + float(posmod(seed_value * 13 + int(t / 7.0) * 11, 5)) * 9.0
			var a := from.lerp(to, t / (2.0 * span))
			var b := from.lerp(to, minf(t + len_dash, 2.0 * span) / (2.0 * span))
			draw_line(a.round(), b.round(), SWELL_LINE, 1.0)
			t += len_dash + gap
		k += 1.0
	# the wind: short pale streaks that run east; they are drawn on a grid that follows the boat
	var cell := 56.0
	var origin := focus / cell
	for gx in range(int(floorf(origin.x)) - 7, int(floorf(origin.x)) + 8):
		for gy in range(int(floorf(origin.y)) - 4, int(floorf(origin.y)) + 5):
			var h := (gx * 73856093) ^ (gy * 19349663)
			if (h & 3) != 0:
				continue
			var base := Vector2(
				gx * cell + float(posmod(h >> 3, 40)), gy * cell + float(posmod(h >> 9, 40))
			)
			var run := fposmod(time * 70.0 / slow + float(posmod(h >> 5, 200)), 200.0)
			var p := base + Vector2(run - 100.0, 0.0) - focus
			draw_line(
				p.round(),
				(p + Vector2(14.0 + float(posmod(h >> 11, 10)), 0.0)).round(),
				WIND_LINE,
				1.0
			)

	if fog > 0.0:
		draw_rect(Rect2(-half, half * 2.0), Color(FOG.r, FOG.g, FOG.b, 0.78 * fog))
