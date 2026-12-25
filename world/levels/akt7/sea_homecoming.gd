class_name SeaHomecoming
extends Node
## Act VII, M8: the way home from the sea ends in the house (docs/akt7/REGIONSBRIEFE.md, O10, O11,
## O13). A cutscene on the first entry in the stage "home" of `main_sea_way`: the house as it is
## after the voyage, a few lines of things (`home_things`: every figure by its flag, as a thing or a
## guest, never a rating, never a list: a game in which none of it is true has a quiet room), and
## the act ends quietly in one block without a wait: stage "done", the mark of the chapter and the
## beat. No black and no title here: the credits (`Credits`, M9) follow the beat.
##
## A phase of the physics step like the homecomings of Acts III to VI. A game closed meanwhile has
## saved nothing of it (the cutscene blocks saving): the stage is still "home" and it plays again.

enum Part { WAIT, IN, THINGS, CLOSE, END, OFF }

const DIALOGUE := "res://content/dialogue/akt7/heimkehr.dialogue"
const BEAT := "act7_home"
const QUEST := "main_sea_way"
const PAUSE := 0.8

var _scene: HausScene
var _cut: Cutscene
var _part := Part.WAIT
var _clock := 0.0
var _busy := false


## Puts the homecoming into the house, unless it has been played.
static func attach(on: HausScene) -> SeaHomecoming:
	var home := SeaHomecoming.new()
	home.name = "SeaHomecoming"
	home._scene = on
	on.add_child(home)
	return home


## True while the way home waits in the house: the stage is "home" and the act has not ended.
static func due() -> bool:
	return WorldState.quest_stage(QUEST) == "home" and not Beat.reached(BEAT)


## Mira's place follows the state of the relationship (never whether she rode along), and the map
## reads flags only: set before the map of the house is built. Idempotent.
static func prepare() -> void:
	if WorldState.quest_stage(QUEST) not in ["home", "done"]:
		return
	var state := WorldState.relationship_state("mira")
	WorldState.set_flag("house.mira_close", state == "close")
	WorldState.set_flag("house.mira_strained", state == "strained")
	WorldState.set_flag("house.mira_familiar", state != "close" and state != "strained")
	WorldState.set_flag("house.mira_away", state != "close")


func _physics_process(delta: float) -> void:
	if _busy or _part == Part.OFF or _scene.player == null:
		return
	_clock += delta
	match _part:
		Part.WAIT:
			if _scene.is_quiet() and not _scene.player.is_locked():
				_cut = Cutscene.begin(_scene)
				# the last scene plays the main theme (O14), as many voices as tunes were heard
				AudioDirector.play_music(AudioDirector.theme_track(WorldState.has_flag), 6.0)
				_to(Part.IN)
		Part.IN:
			if _clock >= PAUSE:
				_say("home_in", Part.THINGS)
		Part.THINGS:
			if _clock >= PAUSE:
				_say("home_things", Part.CLOSE)
		Part.CLOSE:
			if _clock >= PAUSE:
				_say("home_close", Part.END)
		Part.END:
			if _clock >= PAUSE:
				_finish()


func _to(part: Part) -> void:
	_part = part
	_clock = 0.0


func _say(cue: String, next: Part) -> void:
	_busy = true
	await _cut.say(DIALOGUE, cue)
	_busy = false
	_to(next)


## The act ends, quietly: one block without a wait, so the autosave that the mark asks for is
## written when the cutscene lets go of the room, with all three in it.
func _finish() -> void:
	_to(Part.OFF)
	WorldState.advance_quest(QUEST, "done")
	Chapter.mark("act7")
	Beat.mark(BEAT)
	_cut.end()
	Credits.attach(_scene)
