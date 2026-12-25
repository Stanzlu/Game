class_name MelodyBox
extends Decor
## The music box in the house (Nachspiel; Game Bible section 31, melodies "können zuhause gehört
## werden"): looking at it opens the list of the tunes the player has heard (`MelodyMenu`). Params
## as for Decor plus "radius" (the reach of the look, 22). Nothing counts and nothing is said
## about what was picked.

const DIALOGUE := "res://content/dialogue/akt7/nachspiel.dialogue"

var _busy := false


func apply_params(params: Dictionary) -> void:
	super(params)
	var area := Talk.add_area(
		self, "INTERACT_EXAMINE", float(params.get("radius", 22.0)), Vector2(0, 8)
	)
	area.interacted.connect(_on_interacted)


func _on_interacted(actor: Node) -> void:
	_use.call_deferred(actor)


func _use(actor: Node) -> void:
	if _busy:
		return
	_busy = true
	if MelodyMenu.heard().is_empty():
		await Talk.present(self, DIALOGUE, "music_box_empty", actor)
		_busy = false
		return
	var scene := get_tree().get_first_node_in_group(SaveService.CONTEXT_GROUP)
	var menu := MelodyMenu.new()
	menu.name = "MelodyMenu"
	scene.add_child(menu)
	var tree := get_tree()
	tree.paused = true
	menu.open()
	await menu.closed
	tree.paused = false
	menu.queue_free()
	_busy = false
