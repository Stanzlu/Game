extends GutTest
## Act VII, segment M4: setting out and navigating (docs/akt7/REGIONSBRIEFE.md, O6, O7, O16). The
## pier gets its boat once the player has met Mira, the answer "Ablegen." sends the boat to sea
## when the box has closed, and the first stretch reads three signs on the water: Mira gives the
## hand-holds only when she is aboard, without her they are things on the boat, and the facet
## `perception` adds a line to each sign and never locks one.

const FILE := "res://content/dialogue/akt7/navigieren.dialogue"
const KUESTE := preload("res://world/levels/akt7/kueste.tscn")
const MEER := preload("res://world/levels/akt7/meer.tscn")


func before_each() -> void:
	SceneTravel.stay = true
	WorldState.new_game()
	WorldState.set_ui_mode(GameState.UiMode.REAL)


func after_each() -> void:
	SceneTravel.pending_spawn = ""
	SceneTravel.last_target = ""
	SceneTravel.stay = false
	WorldState.new_game()
	ScreenFade.fade_in(0.0)
	Settings.set_value("access.timing", 0, false)


func _source() -> String:
	return FileAccess.get_file_as_string(FILE)


func _has(seen: PackedStringArray, id: String) -> bool:
	return LineText.of(id) in seen


func test_the_file_is_a_draft_with_unique_ids_inside_the_budget() -> void:
	var ids: PackedStringArray = []
	for hit in RegEx.create_from_string("\\[ID:(nav_[a-z0-9_]+)\\]").search_all(_source()):
		ids.append(hit.get_string(1))
	var unique := {}
	for id in ids:
		unique[id] = true
	assert_eq(unique.size(), ids.size(), "no ID twice")
	assert_eq(_source().count("[#draft]"), ids.size())
	assert_false(_source().contains("[#ph]"))
	assert_lte(ids.size(), 48, "the segment plans about forty lines")
	assert_gte(ids.size(), 20)


func test_the_pier_offers_the_boat_only_after_mira_and_the_map_says_so() -> void:
	var text := FileAccess.get_file_as_string("res://content/maps/kueste.txt")
	assert_true(
		text.contains('"coast.mira_met": {"dialogue": "res://content/dialogue/akt7/navigieren')
	)
	assert_true(text.contains('"cue": "pier_cast"'))


func test_the_pier_has_two_real_answers_and_only_one_sets_out() -> void:
	var answers := await DialogueWalk.answers(FILE, "pier_cast")
	assert_eq(answers.size(), 2)
	await DialogueWalk.play(FILE, "pier_cast", ["Noch nicht"])
	assert_false(WorldState.has_flag("sea.cast_off"), "waiting sets nothing")
	await DialogueWalk.play(FILE, "pier_cast", ["Ablegen"])
	assert_true(WorldState.has_flag("sea.cast_off"))


func test_mira_aboard_sits_in_the_stern_and_ashore_she_waves() -> void:
	WorldState.set_flag("sea.mira_aboard")
	var aboard := await DialogueWalk.play(FILE, "pier_cast", ["Noch nicht"])
	assert_true(_has(aboard, "nav_pier_3"))
	assert_false(_has(aboard, "nav_pier_5"))
	WorldState.new_game()
	WorldState.set_flag("sea.mira_ashore")
	var ashore := await DialogueWalk.play(FILE, "pier_cast", ["Noch nicht"])
	assert_true(_has(ashore, "nav_pier_5"))
	assert_false(_has(ashore, "nav_pier_3"))
	WorldState.new_game()
	var alone := await DialogueWalk.play(FILE, "pier_cast", ["Noch nicht"])
	assert_false(_has(alone, "nav_pier_3") or _has(alone, "nav_pier_5"), "nobody is mentioned")


func test_the_hand_holds_are_hers_aboard_and_things_on_the_boat_without_her() -> void:
	for cue: String in ["sea_a", "sea_b", "sea_c"]:
		WorldState.new_game()
		WorldState.set_flag("sea.mira_aboard")
		var with_her := await DialogueWalk.play(FILE, cue)
		WorldState.new_game()
		var without := await DialogueWalk.play(FILE, cue)
		assert_gt(with_her.size(), 1, cue)
		assert_gt(without.size(), 1, cue)
		assert_ne(with_her, without, "%s reads differently with her" % cue)
		for line in without:
			assert_false(line.begins_with("Mira"), "without her nobody speaks: %s" % cue)


func test_perception_adds_one_line_to_each_sign_and_locks_none() -> void:
	for cue: String in ["sea_a", "sea_b", "sea_c"]:
		WorldState.new_game()
		var plain := await DialogueWalk.play(FILE, cue)
		WorldState.set_facet("perception")
		var sharp := await DialogueWalk.play(FILE, cue)
		assert_eq(sharp.size(), plain.size() + 1, cue)
		for line in plain:
			assert_true(line in sharp, "the plain lines are all still there: %s" % cue)


func test_ablegen_sends_the_boat_when_the_box_has_closed() -> void:
	var scene: KuesteScene = KUESTE.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(2)
	WorldState.set_flag("sea.cast_off")
	assert_false(WorldState.has_flag("sea.cast_off"), "a request, not a state: asking again works")
	assert_eq(SceneTravel.last_target, "", "not while the box is open")
	scene.dialogue_box.finished.emit()
	assert_eq(SceneTravel.last_target, "meer")
	assert_true(WorldState.has_flag("beat.kueste_cast_off"))


func test_the_signs_are_read_over_the_picture_while_the_boat_sails_on() -> void:
	WorldState.set_flag("sea.mira_aboard")
	var scene: MeerScene = MEER.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(2)
	var spoke := [0]
	var ended := [false]
	scene.section_done.connect(func() -> void: ended[0] = true)
	var delta := 1.0 / 60.0
	for i in int(240.0 / delta):
		scene.advance(delta, Vector2.ZERO, false)
		if i % 20 == 0:
			await wait_physics_frames(1)
		if scene.hud.get_node_or_null("VoiceLine") != null:
			spoke[0] += 1
		if ended[0]:
			break
	assert_gt(spoke[0], 0, "a line was on the picture")
	assert_true(ended[0], "and the stretch still ended by itself, after the last line")
