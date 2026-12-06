class_name PlanHour
extends Node
## Act VI, R11 (docs/akt6/REGIONSBRIEFE.md, section R11): the side quest "Der Plan fürs Nichtstun".
## On the sheet on the wall of the house the drover has drawn a box beside the line for five
## o'clock and written "Gast" in it, and the box is empty (the cue `plan_board_back` shows it and
## begins the quest in the stage "five"). Whoever sits down on the rug at the fire is the guest:
## the scene plays `plan_sit` once (a conversation, no cutscene, nothing is locked), and the cue
## ends the quest and sets `house.plan_done` that the sheet reads. No proof, no thanks, no praise.
##
## Sitting down opens it once per sitting, as soon as she has settled on the rug (she glides to a
## seat first); getting up needs nothing (the cue has set what it sets before). A game loaded while
## she sits finds the quest as it was saved.

const DIALOGUE := "res://content/dialogue/akt6/plan.dialogue"
const CUE := "plan_sit"
const QUEST := "side_house_plan"
## The rug at the fire, and how far from its middle she may sit and still be on it (pixels).
const SEAT_CELL := Vector2i(17, 11)
const SEAT_REACH := 24.0

var _scene: GameScene
var _asked := false
## True from the moment she sits down until the rug has been looked at, once per sitting.
var _settling := false


## Hangs the hour on the house.
static func attach(on: GameScene) -> PlanHour:
	var hour := PlanHour.new()
	hour.name = "PlanHour"
	hour._scene = on
	on.add_child(hour)
	on.player.state_changed.connect(hour._on_player_state)
	return hour


func _on_player_state(state: Player.State) -> void:
	_settling = state == Player.State.SIT


## Waits until the glide to the seat is over, then looks where she sits.
func _physics_process(_delta: float) -> void:
	if not _settling or _asked or _scene.player.is_locked():
		return
	_settling = false
	if _on_the_rug():
		_play()


func _play() -> void:
	_asked = true
	await Talk.present(_scene, DIALOGUE, CUE, _scene.player)
	_asked = false


## True while the quest waits in "five" and the player sits on the rug at the fire.
func _on_the_rug() -> bool:
	if WorldState.quest_stage(QUEST) != "five":
		return false
	var player := _scene.player
	if player == null or player.state != Player.State.SIT:
		return false
	return player.global_position.distance_to(_scene.map.cell_to_world(SEAT_CELL)) <= SEAT_REACH
