class_name SeaBeat
extends Node
## Act VII, M1 (docs/akt7/REGIONSBRIEFE.md, O1): the morning of the day after the end of Act VI,
## played once in the scene that holds the player. "Weiter" after the quiet end (the house, or,
## for a game saved outside, the valley) begins it: a few lines of things (the herb bundle that
## swings, the corner of the sheet, the wind that comes from the west, never where it goes),
## nothing is asked, nothing is explained; then the walk "Zum Meer" begins and the morning is
## marked (the mark autosaves).
##
## A phase of the physics step like the homecomings of Acts III to VI (the pauses count play
## time; the lines run by themselves and hand the phase on). A game closed during the lines has
## marked nothing: it plays again, and everything it sets is idempotent. The morning does not
## change the time of day (the stored day light of the end of Act VI is already the clear
## morning): wind and clouds are the scene's own exports (`windy`), never `day_preset`.

enum Part { WAIT, SAY, OFF }

const DIALOGUE := "res://content/dialogue/akt7/weg.dialogue"
const QUEST := "main_sea_way"
const MORNING_BEAT := "act7_morning"
## Pause before the first line, in seconds of play time: the picture is up, the room holds still.
const PAUSE_MORNING := 0.8
## The clouds' shadow on the ground in a windy morning, stronger than the calm day's (an export of
## the scene).
const CLOUD_SHADOWS := 0.04

var _scene: GameScene
var _cue := ""
var _cut: Cutscene
var _part := Part.WAIT
var _clock := 0.0
var _busy := false


## True while the day after the end of Act VI has not begun: the chapter is reached, the morning
## is not marked.
static func morning_due() -> bool:
	return Chapter.reached("act6") and not Beat.reached(MORNING_BEAT)


## Wind and clouds of the morning as exports of a scene that is not built yet (call it before
## `super()`).
static func windy(on: LookScene) -> void:
	on.wind_leaves = true
	on.cloud_shadows = maxf(on.cloud_shadows, CLOUD_SHADOWS)


## Puts the morning into the scene (`cue`: its lines for this place), unless it has been told.
static func attach_morning(on: GameScene, cue: String) -> SeaBeat:
	var beat := SeaBeat.new()
	beat.name = "SeaBeatMorning"
	beat._scene = on
	beat._cue = cue
	on.add_child(beat)
	return beat


func _physics_process(delta: float) -> void:
	if _busy or _part == Part.OFF or _scene.player == null:
		return
	_clock += delta
	match _part:
		Part.WAIT:
			# nothing starts while a line is up, a menu or another scene holds the room, or the
			# picture still comes back from the black of a door or of the load
			if _quiet():
				_cut = Cutscene.begin(_scene)
				_part = Part.SAY
				_clock = 0.0
		Part.SAY:
			if _clock >= PAUSE_MORNING:
				_play()


func _quiet() -> bool:
	return not (
		_scene.dialogue_box.is_open()
		or MenuLayer.any_open(_scene.get_tree())
		or ScreenFade.is_covered()
		or ScreenFade.is_fading()
		or _scene.player.is_locked()
	)


func _play() -> void:
	_busy = true
	await _cut.say(DIALOGUE, _cue)
	_busy = false
	_part = Part.OFF
	# one block without a wait: the autosave that the mark asks for is written when the cutscene
	# lets go of the room, with all of it in it
	if not WorldState.is_quest_started(QUEST):
		WorldState.start_quest(QUEST)
	Beat.mark(MORNING_BEAT)
	_cut.end()
