extends GutTest
## Act VII, segment M8: the way home from the sea ends in the house (docs/akt7/REGIONSBRIEFE.md, O9
## to O13). The first entry in the stage "home" of `main_sea_way` plays the homecoming
## (`SeaHomecoming`): the house as it is after the voyage, every figure by its flag as a thing or a
## guest and never as a rating, Mira by the state of the relationship (not by whether she rode
## along), and the act ends quietly (stage `done`, the mark of the chapter and the beat, no black,
## no title). The seed can be planted in the bed in the valley; nobody knows what it becomes.

const FILE := "res://content/dialogue/akt7/heimkehr.dialogue"
const HAUS := preload("res://world/levels/slice/haus.tscn")
const QUEST := "main_sea_way"
var _polls := 0


func before_each() -> void:
	Credits.menu_scene = ""
	SceneTravel.stay = true
	WorldState.new_game()
	WorldState.set_ui_mode(GameState.UiMode.REAL)
	Settings.set_value("text.auto_advance", false, false)
	Settings.set_value("text.speed", 3, false)
	Beat.mark("act7_morning")


func after_each() -> void:
	Credits.menu_scene = Credits.MAIN_MENU
	Settings.set_value("text.auto_advance", false, false)
	Settings.set_value("text.speed", 1, false)
	SceneTravel.pending_spawn = ""
	SceneTravel.arrival_fade = -1.0
	SceneTravel.stay = false
	SceneTravel.last_target = ""
	WorldState.new_game()
	ScreenFade.fade_in(0.0)
	get_tree().paused = false


func _walk_on(stage: String) -> void:
	WorldState.start_quest(QUEST)
	for next: String in ["boat", "fog", "swell", "open", "home", "done"]:
		if WorldState.quest_stage(QUEST) == stage:
			break
		WorldState.advance_quest(QUEST, next)


func _house() -> HausScene:
	var scene: HausScene = HAUS.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(3)
	return scene


func _has_prop(scene: GameScene, cue: String) -> bool:
	for node in scene.map.entities.get_children():
		if node.is_queued_for_deletion():
			continue
		if str(node.get(&"cue")) == cue:
			return true
	return false


func _confirm() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"interact"
		event.pressed = pressed
		Input.parse_input_event(event)


func _told(scene: GameScene, seen: Array) -> bool:
	return await wait_until(
		func() -> bool:
			_polls += 1
			if scene.dialogue_box.is_open():
				var cue: String = scene.dialogue_box.cue
				if seen.is_empty() or seen[seen.size() - 1] != cue:
					seen.append(cue)
				if _polls % 8 == 0:
					_confirm()
			return Beat.reached(SeaHomecoming.BEAT),
		120.0
	)


func _source() -> String:
	return FileAccess.get_file_as_string(FILE)


# --- The lines ------------------------------------------------------------------------------


func test_the_file_is_a_draft_with_unique_ids_and_no_verdict() -> void:
	var ids: PackedStringArray = []
	for hit in RegEx.create_from_string("\\[ID:(hk7_[a-z0-9_]+)\\]").search_all(_source()):
		ids.append(hit.get_string(1))
	var unique := {}
	for id in ids:
		unique[id] = true
	assert_eq(unique.size(), ids.size(), "no ID twice")
	assert_eq(_source().count("[#draft]"), ids.size())
	assert_false(_source().contains("[#ph]"))
	for never: String in ["besser als", "Wirklichkeit", "Fantasie", "Bedeutung", "Kind "]:
		assert_false(_source().contains(never), never)


func test_a_game_in_which_nothing_is_true_has_a_quiet_room_and_the_lines_still_stand() -> void:
	var things := await DialogueWalk.play(FILE, "home_things")
	assert_eq(things.size(), 0, "nothing to say, nothing said")
	var close := await DialogueWalk.play(FILE, "home_close")
	assert_gt(close.size(), 0)


func test_each_figure_speaks_by_its_own_flag_and_mira_by_the_state() -> void:
	WorldState.set_flag("house.mira_close")
	var close := await DialogueWalk.play(FILE, "home_things")
	assert_eq(close.size(), 1)
	assert_true(LineText.of("hk7_t_mira_c") in close)
	WorldState.new_game()
	WorldState.set_flag("house.mira_strained")
	var strained := await DialogueWalk.play(FILE, "home_things")
	assert_true(LineText.of("hk7_t_mira_s") in strained)
	WorldState.new_game()
	for flag: String in ["house.workbench", "city.orin_met", "house.guest_waechter", "value.calm"]:
		WorldState.set_flag(flag)
	var many := await DialogueWalk.play(FILE, "home_things")
	assert_eq(many.size(), 4, "one line each, in no list")


func test_what_was_given_to_the_water_is_missing_and_what_was_kept_is_there() -> void:
	WorldState.set_flag("sea.gave_stone")
	WorldState.add_item("item_soup", 1, false)
	var seen := await DialogueWalk.play(FILE, "home_things")
	assert_true(LineText.of("hk7_t_stone_g") in seen)
	assert_true(LineText.of("hk7_t_soup_k") in seen)


# --- The scene --------------------------------------------------------------------------------


func test_the_homecoming_ends_the_act_quietly_and_mira_sits_at_the_table_when_close() -> void:
	WorldState.set_relationship("mira", "close")
	_walk_on("home")
	var scene := await _house()
	assert_true(_has_prop(scene, "mira_home"), "she sits at the table")
	var seen := []
	assert_true(await _told(scene, seen), "the homecoming runs to its end")
	await wait_physics_frames(2)
	assert_eq(seen[0], "home_in")
	assert_eq(seen[seen.size() - 1], "home_close")
	assert_eq(WorldState.quest_stage(QUEST), "done")
	assert_true(Chapter.reached("act7"), "the mark of the chapter, quietly")
	assert_not_null(scene.get_node_or_null("Credits"), "the credits follow the beat")


func test_whoever_is_not_close_finds_shells_and_no_one_at_the_table() -> void:
	for state: String in ["familiar", "strained"]:
		WorldState.new_game()
		Beat.mark("act7_morning")
		WorldState.set_relationship("mira", state)
		_walk_on("home")
		var scene := await _house()
		assert_false(_has_prop(scene, "mira_home"), state)
		assert_true(WorldState.has_flag("house.mira_away"), state)
		scene.queue_free()
		await wait_physics_frames(2)


func test_the_seed_is_planted_in_the_bed_or_the_bed_has_its_sprout() -> void:
	WorldState.add_item("item_seed", 1, false)
	var offered := await DialogueWalk.answers(FILE, "garden_bed_sea")
	assert_eq(offered.size(), 3, "plant, not yet, the silence")
	assert_eq(offered[2], "…")
	await DialogueWalk.play(FILE, "garden_bed_sea", ["Noch nicht"])
	assert_true(WorldState.has_item("item_seed"))
	assert_false(WorldState.has_flag("house.garden_planted"))
	await DialogueWalk.play(FILE, "garden_bed_sea", ["Pflanzen"])
	assert_false(WorldState.has_item("item_seed"))
	assert_true(WorldState.has_flag("house.garden_planted"))
	WorldState.new_game()
	var none := await DialogueWalk.answers(FILE, "garden_bed_sea")
	assert_eq(none.size(), 0, "no seed, nothing to answer")
