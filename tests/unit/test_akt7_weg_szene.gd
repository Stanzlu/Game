extends GutTest
## Act VII, segment M1 in its scenes (docs/akt7/REGIONSBRIEFE.md, O1, O3): "Weiter" after the end of
## Act VI begins the day after in the house (or, for a game saved outside, in the valley) with a few
## lines of things and the walk "Zum Meer" (`SeaBeat`); the road has a door in its southern bay
## from the end of Act VI on. The coast itself is tested in test_akt7_kueste_szene, what the
## cues say in test_akt7_weg, the technique of sand and sea in test_akt7_technik.

const HAUS := preload("res://world/levels/slice/haus.tscn")
const TAL := preload("res://world/levels/slice/tal.tscn")
const STRASSE := preload("res://world/levels/akt4/strasse.tscn")
const QUEST := "main_sea_way"
const ROAD_DOOR_CELL := Vector2i(85, 52)
const ROAD_ARRIVAL := Vector2i(85, 51)
var _polls := 0


func before_each() -> void:
	SceneTravel.stay = true
	WorldState.new_game()
	WorldState.set_ui_mode(GameState.UiMode.REAL)
	Settings.set_value("text.auto_advance", false, false)
	Settings.set_value("text.speed", 3, false)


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


## The end of Act VI as the frozen save has it: the chapter is marked, the day after Act V is told.
func _after_act_six() -> void:
	for flag: String in ["chapter.act5", "chapter.act6", "valley.mira_gone", "valley.mira_met"]:
		WorldState.set_flag(flag)
	WorldState.set_flag("valley.bridge_fixed")
	Beat.mark("act6_morning")
	WorldState.set_day_preset("morgen")


func _instance(packed: PackedScene) -> GameScene:
	var scene: GameScene = packed.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(3)
	return scene


func _cell(scene: GameScene) -> Vector2i:
	return scene.map.world_to_cell(scene.player.global_position)


## A prop with this cue (a Decor keeps it as meta, a walker as a property), or null.
func _first(scene: GameScene, cue: String) -> Node:
	for node in scene.map.entities.get_children():
		if node.is_queued_for_deletion():
			continue
		if node.has_meta(&"cue") and node.get_meta(&"cue") == cue:
			return node
	return null


func _doors_to(scene: GameScene, target: String) -> Array:
	return scene.map.entities.get_children().filter(
		func(node: Node) -> bool:
			return node.get(&"target") == target and not node.is_queued_for_deletion()
	)


func _confirm() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"interact"
		event.pressed = pressed
		Input.parse_input_event(event)


## Moves the text on as a player does until `until` holds.
func _told(scene: GameScene, until: Callable, seconds := 90.0) -> bool:
	return await wait_until(
		func() -> bool:
			_polls += 1
			if _polls % 8 == 0 and scene.dialogue_box.is_open():
				_confirm()
			return until.call(),
		seconds
	)


# --- The morning ----------------------------------------------------------------------------------


func test_the_morning_is_due_after_the_end_of_act_six_and_until_it_is_told() -> void:
	assert_false(SeaBeat.morning_due(), "not before the end of Act VI")
	_after_act_six()
	assert_true(SeaBeat.morning_due())
	assert_false(ReturnBeat.morning_due(), "and never both mornings: Act VI's is told")
	Beat.mark("act7_morning")
	assert_false(SeaBeat.morning_due(), "told once, never twice")


func test_weiter_in_the_house_tells_the_morning_and_begins_the_walk_to_the_sea() -> void:
	_after_act_six()
	var scene := await _instance(HAUS)
	assert_false(WorldState.is_quest_started(QUEST), "the walk begins with the lines, not before")
	assert_not_null(scene.get_node_or_null("SeaBeatMorning"))
	var done := func() -> bool: return Beat.reached("act7_morning")
	assert_true(await _told(scene, done), "the morning runs to its end")
	await wait_physics_frames(3)
	assert_eq(WorldState.quest_stage(QUEST), "coast", "the walk of the day after: nothing asked")
	assert_true(get_tree().get_nodes_in_group(&"cutscene").is_empty())
	assert_false(scene.player.is_locked(), "she is free")
	assert_false(Chapter.reached("act7"), "the chapter is marked at the end of the way home (M8)")


func test_a_game_saved_in_the_valley_tells_the_morning_there_and_the_wind_blows() -> void:
	_after_act_six()
	var scene := await _instance(TAL)
	assert_not_null(scene.get_node_or_null("SeaBeatMorning"))
	var look := scene as LookScene
	assert_true(look.wind_leaves, "the leaves blow")
	assert_gte(look.cloud_shadows, SeaBeat.CLOUD_SHADOWS, "and the clouds' shadows run")
	assert_eq(WorldState.day_preset(), "morgen", "the time of day is the stored one, not a new one")
	var done := func() -> bool: return Beat.reached("act7_morning")
	assert_true(await _told(scene, done))
	assert_eq(WorldState.quest_stage(QUEST), "coast")


func test_the_valley_of_the_other_days_does_not_blow_harder() -> void:
	var scene := await _instance(TAL)
	assert_null(scene.get_node_or_null("SeaBeatMorning"))
	assert_lt(
		(scene as LookScene).cloud_shadows, SeaBeat.CLOUD_SHADOWS, "only the morning's export"
	)


func test_a_morning_that_was_told_is_not_told_again_in_either_scene() -> void:
	_after_act_six()
	Beat.mark("act7_morning")
	for packed: PackedScene in [HAUS, TAL]:
		var scene := await _instance(packed)
		assert_null(scene.get_node_or_null("SeaBeatMorning"), "told once: nothing plays")
		assert_false(scene.player.is_locked())


func test_the_morning_sets_no_flag_of_act_six_and_changes_no_time_of_day() -> void:
	_after_act_six()
	var flags := WorldState.state.flags.duplicate()
	var scene := await _instance(HAUS)
	var done := func() -> bool: return Beat.reached("act7_morning")
	assert_true(await _told(scene, done))
	for flag: String in flags:
		assert_true(WorldState.has_flag(flag), "%s stays" % flag)
	assert_eq(WorldState.day_preset(), "morgen")
	assert_false(WorldState.has_flag("valley.mira_leaving"), "Act VI's morning is not played again")


# --- The road ------------------------------------------------------------


func test_the_road_has_a_door_to_the_coast_from_the_end_of_act_six_on_and_not_before() -> void:
	var before := await _instance(STRASSE)
	assert_eq(_doors_to(before, "kueste").size(), 0, "no door before the end of Act VI")
	assert_null(_first(before, "salt_road"), "and no ruts")
	before.queue_free()
	await wait_physics_frames(2)
	_after_act_six()
	var scene := await _instance(STRASSE)
	var doors := _doors_to(scene, "kueste")
	assert_eq(doors.size(), 1)
	assert_eq(scene.map.world_to_cell(doors[0].global_position), ROAD_DOOR_CELL)
	assert_eq(doors[0].get(&"spawn"), "land")
	assert_not_null(_first(scene, "salt_road"), "the ruts that lead to it")
	var marker := scene.map.data.find_marker("spawn_salzweg")
	assert_eq(marker.size(), 1)
	assert_eq(marker[0]["cell"], ROAD_ARRIVAL)


func test_the_road_is_not_baked_again_so_the_ruts_are_props_and_the_door_a_zone() -> void:
	_after_act_six()
	var scene := await _instance(STRASSE)
	var ruts := 0
	for node in scene.map.entities.get_children():
		if node is Decor and (node as Decor).sprite_id == "tal/ks_cart_ruts":
			ruts += 1
	assert_eq(ruts, 2, "two cart ruts in front of the door")
