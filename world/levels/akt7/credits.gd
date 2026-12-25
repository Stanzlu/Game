class_name Credits
extends Node
## Act VII, M9: the credits (docs/akt7/REGIONSBRIEFE.md, O18, O19, with the owner's answers): after
## the quiet end of the act (`act7_home`) the picture goes black, one line out of the game stands
## on it (`QuoteCard`, skippable with any key), then the title without a line (`TitleCard`), the
## beat `act7_credits` and the start menu. A game closed between the end of the act and the end of
## the credits (the stage is `done`, `act7_credits` is missing) plays them on its first entry in
## the house. "Continue" afterwards leads into the day after in the house (the afterplay).

const BEAT := "act7_credits"
const MAIN_MENU := "res://core/boot/boot.tscn"
const QUOTE := "CREDITS_QUOTE"

## Where the credits lead; tests set it empty (the scene of the test stays).
static var menu_scene := MAIN_MENU

var _scene: GameScene
var _started := false


## True when the act has ended and the credits have not been seen to their end.
static func due() -> bool:
	return Beat.reached(SeaHomecoming.BEAT) and not Beat.reached(BEAT)


## Puts the credits into the scene; they begin when the room is quiet.
static func attach(on: GameScene) -> Credits:
	var credits := Credits.new()
	credits.name = "Credits"
	credits._scene = on
	on.add_child(credits)
	return credits


func _physics_process(_delta: float) -> void:
	if _started or _scene.player == null:
		return
	if _scene.is_quiet() and not _scene.player.is_locked():
		_started = true
		_play()


func _play() -> void:
	var tree := _scene.get_tree()
	var cut := Cutscene.begin(_scene)
	await cut.wait(1.0)
	await ScreenFade.fade_out(2.0)
	AudioDirector.play_music("silence", 3.0)
	var quote := QuoteCard.play(_scene, QUOTE)
	await quote.finished
	var title := TitleCard.play(_scene, "")
	await title.finished
	Beat.mark(BEAT)
	cut.end()
	if not menu_scene.is_empty():
		tree.change_scene_to_file(menu_scene)
