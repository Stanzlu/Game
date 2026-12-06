extends GutTest
## Act VI, R11: the hour at the fire (docs/akt6/REGIONSBRIEFE.md, section R11). Whoever read the
## sheet has begun the plan in the stage "five"; whoever then sits down on the rug at the fire is
## the guest, the scene plays the cue once, and the quest ends with the tick on the sheet. Sitting
## anywhere else, or on the rug without the plan, plays nothing; nothing is locked, nothing is
## needed to go on. What the cue says is tested in test_akt6_plan.

const HAUS := preload("res://world/levels/slice/haus.tscn")
const QUEST := "side_house_plan"
const RUG := Vector2i(17, 11)
var _polls := 0


func before_each() -> void:
	SceneTravel.stay = true
	WorldState.new_game()
	WorldState.set_ui_mode(GameState.UiMode.REAL)
	Settings.set_value("text.auto_advance", false, false)
	Settings.set_value("text.speed", 3, false)
	# the way home is over: the workbench stands in the house, the drover sits at it
	WorldState.set_flag("house.workbench")
	WorldState.set_flag("elysia.left")
	Beat.mark("act6_morning")
	Beat.mark("act6_home")


func after_each() -> void:
	Settings.set_value("text.auto_advance", false, false)
	Settings.set_value("text.speed", 1, false)
	SceneTravel.pending_spawn = ""
	SceneTravel.arrival_fade = -1.0
	SceneTravel.stay = false
	SceneTravel.last_target = ""
	WorldState.new_game()
	ScreenFade.fade_in(0.0)
	get_tree().paused = false


func _house() -> HausScene:
	var scene: HausScene = HAUS.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(3)
	return scene


func _prop(scene: GameScene, cue: String) -> Node:
	for node in scene.map.entities.get_children():
		if node.is_queued_for_deletion():
			continue
		if node.has_meta(&"cue") and node.get_meta(&"cue") == cue:
			return node
		if str(node.get(&"cue")) == cue:
			return node
	return null


## The rug at the fire: a decor with a seat and no cue, found by its picture.
func _rug(scene: GameScene) -> Node:
	for node in scene.map.entities.get_children():
		if node.is_queued_for_deletion() or node.get_node_or_null("Interactable") == null:
			continue
		if scene.map.world_to_cell(node.global_position) == RUG:
			return node
	return null


func _confirm() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"interact"
		event.pressed = pressed
		Input.parse_input_event(event)


## Moves the text on as a player does until `until` holds; `seen` collects the cues, in order.
func _told(scene: GameScene, until: Callable, seen := []) -> bool:
	return await wait_until(
		func() -> bool:
			_polls += 1
			if scene.dialogue_box.is_open():
				var cue: String = scene.dialogue_box.cue
				if seen.is_empty() or seen[seen.size() - 1] != cue:
					seen.append(cue)
				if _polls % 8 == 0:
					_confirm()
			return until.call(),
		60.0
	)


## She sits on the rug as the player does: the rug seats whoever uses it.
func _sit_on_the_rug(scene: GameScene) -> void:
	var rug := _rug(scene)
	assert_not_null(rug, "there is a rug at the fire")
	if rug != null:
		(rug.get_node("Interactable") as Interactable).interacted.emit(scene.player)
	await wait_physics_frames(3)


func _read_the_sheet(scene: GameScene) -> void:
	var board := _prop(scene, "plan_board")
	assert_not_null(board, "the sheet hangs on the wall")
	(board.get_node("Interactable") as Interactable).interacted.emit(scene.player)
	var closed := func() -> bool: return not scene.dialogue_box.is_open()
	await _told(scene, closed)


# --- The plan -----------------------------------------------------------------------------------


func test_reading_the_sheet_begins_the_plan_and_sitting_at_the_fire_ends_it() -> void:
	var scene := await _house()
	assert_false(WorldState.is_quest_started(QUEST), "nothing has begun")
	await _read_the_sheet(scene)
	assert_eq(WorldState.quest_stage(QUEST), "five", "the empty box has begun it")
	var seen := []
	await _sit_on_the_rug(scene)
	var done := func() -> bool: return WorldState.quest_stage(QUEST) == "done"
	assert_true(await _told(scene, done, seen), "the hour is played and the quest ends")
	assert_eq(seen, ["plan_sit"], "the one cue, once")
	assert_true(WorldState.has_flag("house.plan_done"))
	assert_eq(WorldState.state.inventory.size(), 0, "no thing")
	assert_eq(WorldState.state.elysia.xp, 0, "no experience")
	var closed := func() -> bool: return not scene.dialogue_box.is_open()
	await _told(scene, closed)
	assert_false(scene.player.is_locked(), "and nothing holds her")


func test_the_sheet_shows_the_tick_after_the_hour() -> void:
	WorldState.start_quest(QUEST)
	WorldState.advance_quest(QUEST, "done")
	WorldState.set_flag("house.plan_done")
	var scene := await _house()
	var board := _prop(scene, "plan_board")
	(board.get_node("Interactable") as Interactable).interacted.emit(scene.player)
	assert_true(await wait_until(func() -> bool: return scene.dialogue_box.is_open(), 5.0))
	assert_eq(scene.dialogue_box.cue, "plan_board_back")
	var closed := func() -> bool: return not scene.dialogue_box.is_open()
	await _told(scene, closed)
	assert_eq(WorldState.quest_stage(QUEST), "done", "it is not begun again")


func test_the_rug_without_the_plan_is_only_a_rug() -> void:
	var scene := await _house()
	await _sit_on_the_rug(scene)
	await wait_physics_frames(90)
	assert_false(scene.dialogue_box.is_open(), "nobody speaks")
	assert_false(WorldState.is_quest_started(QUEST))
	assert_false(WorldState.has_flag("house.plan_done"))


func test_the_hour_is_played_once_and_a_finished_plan_plays_nothing_again() -> void:
	WorldState.start_quest(QUEST)
	var scene := await _house()
	await _sit_on_the_rug(scene)
	var done := func() -> bool: return WorldState.quest_stage(QUEST) == "done"
	assert_true(await _told(scene, done))
	var closed := func() -> bool: return not scene.dialogue_box.is_open()
	await _told(scene, closed)
	scene.player.stand_up()
	await wait_physics_frames(30)
	await _sit_on_the_rug(scene)
	await wait_physics_frames(90)
	assert_false(scene.dialogue_box.is_open(), "the rug is a rug again")


func test_a_game_with_a_finished_plan_loads_with_the_tick_and_nothing_plays() -> void:
	WorldState.start_quest(QUEST)
	WorldState.advance_quest(QUEST, "done")
	WorldState.set_flag("house.plan_done")
	var scene := await _house()
	await wait_physics_frames(60)
	assert_false(scene.dialogue_box.is_open())
	assert_not_null(scene.get_node_or_null("PlanHour"), "the hour is attached and quiet")
	assert_eq(WorldState.quest_stage(QUEST), "done")
