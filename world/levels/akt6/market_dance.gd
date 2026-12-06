class_name MarketDance
extends Node
## Act VI, R11 (docs/akt6/REGIONSBRIEFE.md, O7, O20): the dance on the market of Elysia, the
## second setter of the facet "aliveness" (the first is the basin in the garden). Beside the
## fountain lie two smooth floors (the market stands twice); whoever chooses "Tanzen." there (the
## cue `dance_floor` of tanz.dialogue sets the wish `elysia.dance_asked`) is turned on the spot,
## round and round, and hops a little to the song that the musician always plays. It gives
## nothing: no popup, no experience, no gold, no thing, no praise, no beat and no autosave, only
## the facet that nothing shows and the flag `elysia.danced` that the cue reads. One key, no beat
## to hit, no window of time (O20); the player is locked only while she dances, and the menu
## stays open to her.
##
## A phase of the physics step, in play time. The hop reads "Bildschirmwackeln": with the shake off
## she turns without hopping.

enum Part { WATCH, DANCE, AFTER }

const DIALOGUE := "res://content/dialogue/akt6/tanz.dialogue"
const AFTER_CUE := "dance_after"
const ASKED_FLAG := "elysia.dance_asked"
const DANCED_FLAG := "elysia.danced"
const LOCK := &"dance"
## The way she turns: front, left, back, right.
const TURNS: Array[Facing.Dir] = [Facing.Dir.S, Facing.Dir.W, Facing.Dir.N, Facing.Dir.E]
## Seconds a quarter turn takes, and how many quarter turns the dance has (two rounds and a half).
const TURN_SECONDS := 0.45
const TURN_COUNT := 10
const HOP_PIXELS := 2.0

var _scene: GameScene
var _part := Part.WATCH
var _clock := 0.0


## Puts the dance on the market for someone who has come back.
static func attach(on: GameScene) -> MarketDance:
	if not WorldState.has_flag("elysia.returned"):
		return null
	var dance := MarketDance.new()
	dance.name = "MarketDance"
	dance._scene = on
	# a wish left over from a game that was closed meanwhile is not a wish of this visit
	WorldState.clear_flag(ASKED_FLAG)
	on.add_child(dance)
	return dance


func _physics_process(delta: float) -> void:
	var player := _scene.player
	if player == null:
		return
	match _part:
		Part.WATCH:
			if WorldState.has_flag(ASKED_FLAG) and _quiet():
				WorldState.clear_flag(ASKED_FLAG)
				player.lock(LOCK)
				_clock = 0.0
				_part = Part.DANCE
		Part.DANCE:
			_clock += delta
			_turn(player)
			if _clock >= TURN_SECONDS * TURN_COUNT:
				_end(player)


## One quarter turn after the other, and between two of them a small hop.
func _turn(player: Player) -> void:
	var step := int(_clock / TURN_SECONDS)
	player.facing = TURNS[step % TURNS.size()]
	var hop := 0.0
	if Settings.get_bool("display.screen_shake"):
		var phase := fmod(_clock, TURN_SECONDS) / TURN_SECONDS
		hop = -HOP_PIXELS * sin(PI * phase)
	player.sprite.position.y = hop


func _end(player: Player) -> void:
	player.sprite.position.y = 0.0
	player.facing = Facing.Dir.S
	player.unlock(LOCK)
	WorldState.set_flag(DANCED_FLAG)
	WorldState.set_facet("aliveness")
	_part = Part.AFTER
	_after.call_deferred()


## The two quiet lines of the end, then the floor is a floor again.
func _after() -> void:
	await Talk.present(_scene, DIALOGUE, AFTER_CUE, _scene.player)
	_part = Part.WATCH


## True while nothing may start: no line is up and no menu is open.
func _quiet() -> bool:
	return not (_scene.dialogue_box.is_open() or MenuLayer.any_open(get_tree()))
