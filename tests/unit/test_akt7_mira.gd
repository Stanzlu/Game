extends GutTest
## Act VII, segment M2: Mira at her boat (docs/akt7/REGIONSBRIEFE.md, O7). The camp on the beach
## of the bay (boat, planks, barrel, sail cloth), Mira's tone by the state of the relationship,
## the one question the player may ask (`connection`) and the answers that follow; nothing is
## a lock, she never asks.

const FILE := "res://content/dialogue/akt7/mira.dialogue"
const KUESTE := preload("res://world/levels/akt7/kueste.tscn")
const QUEST := "main_sea_way"
const CAMP_CUES: PackedStringArray = ["boat", "planks", "barrel", "sail", "mira_meet"]


func before_each() -> void:
	SceneTravel.stay = true
	WorldState.new_game()
	WorldState.set_ui_mode(GameState.UiMode.REAL)


func after_each() -> void:
	SceneTravel.pending_spawn = ""
	SceneTravel.arrival_fade = -1.0
	SceneTravel.stay = false
	SceneTravel.last_target = ""
	WorldState.new_game()
	ScreenFade.fade_in(0.0)
	get_tree().paused = false


func _has(seen: PackedStringArray, id: String) -> bool:
	return LineText.of(id) in seen


func _source() -> String:
	return FileAccess.get_file_as_string(FILE)


func _meet(state: String) -> PackedStringArray:
	WorldState.new_game()
	WorldState.set_relationship("mira", state)
	return await DialogueWalk.play(FILE, "mira_meet")


# --- The file -----------


func test_the_file_is_a_draft_with_unique_ids_inside_the_budget() -> void:
	var ids: PackedStringArray = []
	for hit in RegEx.create_from_string("\\[ID:(mir_[a-z0-9_]+)\\]").search_all(_source()):
		ids.append(hit.get_string(1))
	var unique := {}
	for id in ids:
		unique[id] = true
	assert_eq(unique.size(), ids.size(), "no ID twice")
	assert_eq(_source().count("[#draft]"), ids.size())
	assert_false(_source().contains("[#ph]"))
	assert_lte(ids.size(), 54, "the segment plans about forty-five lines")
	assert_gte(ids.size(), 36)
	for cue in CAMP_CUES:
		assert_true(_source().contains("~ %s\n" % cue), cue)


func test_mira_never_uses_an_exclamation_mark_or_asks_to_come_along() -> void:
	for line in _source().split("\n"):
		var at := line.find("[ID:")
		if at < 0 or line.strip_edges().begins_with("#"):
			continue
		var text := line.substr(0, at)
		if text.strip_edges().begins_with("Mira:"):
			assert_false(text.contains("!"), "no exclamation mark: " + text)
		for word: String in ["Bitte", "Komm mit", "loslassen", "heilen"]:
			assert_false(text.contains(word), "%s in %s" % [word, text])


# --- Her tone -----------


func test_the_first_talk_reads_the_relationship_as_a_stance_not_a_verdict() -> void:
	var close := await _meet("close")
	var familiar := await _meet("familiar")
	var strained := await _meet("strained")
	assert_true(_has(close, "mir_meet_2"), "close: warm, without sentiment")
	assert_true(_has(familiar, "mir_meet_6"), "familiar: dry, a nod")
	assert_true(_has(strained, "mir_meet_5"), "strained: distance, she works on")
	assert_false(_has(strained, "mir_meet_2"))
	for seen: PackedStringArray in [close, familiar, strained]:
		assert_true(_has(seen, "mir_meet_8"), "the boat is told for all three")
		assert_true(_has(seen, "mir_meet_10"))
	assert_true(WorldState.has_flag("coast.mira_met"))


func test_the_question_is_a_reader_of_connection_next_to_the_unconditional_answer() -> void:
	var without := await DialogueWalk.answers(FILE, "mira_again")
	assert_eq(without.size(), 2, "the question and the silence")
	WorldState.set_facet("connection")
	var with_facet := await DialogueWalk.answers(FILE, "mira_again")
	assert_eq(with_facet.size(), 3)
	assert_true("Fahren wir zusammen?" in with_facet)
	assert_eq(with_facet[-1], "…", "the silence stays the last one")
	assert_true("Wann fährst du los?" in with_facet, "the unconditional answer")


func test_the_answer_by_state_close_and_familiar_say_yes_strained_stays_ashore() -> void:
	for state: String in ["close", "familiar"]:
		WorldState.new_game()
		WorldState.set_relationship("mira", state)
		WorldState.set_facet("connection")
		var seen := await DialogueWalk.play(FILE, "mira_again", ["Fahren wir"])
		assert_true(WorldState.has_flag("sea.mira_aboard"), state)
		assert_false(WorldState.has_flag("sea.mira_ashore"), state)
		assert_true(WorldState.has_memory("mira", "sea"), state)
		assert_true(_has(seen, "mir_ask_c2" if state == "close" else "mir_ask_f1"))
	WorldState.new_game()
	WorldState.set_relationship("mira", "strained")
	WorldState.set_facet("connection")
	var strained := await DialogueWalk.play(FILE, "mira_again", ["Fahren wir"])
	assert_true(WorldState.has_flag("sea.mira_ashore"))
	assert_false(WorldState.has_flag("sea.mira_aboard"))
	assert_true(_has(strained, "mir_ask_s2"), "Fahr du. Ich seh zu.")


func test_asked_once_the_question_is_gone_and_without_the_facet_she_is_never_asked() -> void:
	WorldState.set_facet("connection")
	WorldState.set_flag("sea.mira_ashore")
	var answers := await DialogueWalk.answers(FILE, "mira_again")
	assert_false("Fahren wir zusammen?" in answers)
	WorldState.new_game()
	await DialogueWalk.play(FILE, "mira_again", [""])
	assert_false(WorldState.has_flag("sea.mira_aboard"), "no facet, no answer, nothing set")
	assert_false(WorldState.has_flag("sea.mira_ashore"))


# --- The camp and the walk -----------


func test_mira_stands_at_her_boat_and_the_first_talk_moves_the_walk_on() -> void:
	var scene: GameScene = KUESTE.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(3)
	var found := PackedStringArray()
	for node in scene.map.entities.get_children():
		if node.has_meta(&"cue"):
			found.append(str(node.get_meta(&"cue")))
		elif node.get(&"cue") != null:
			found.append(str(node.get(&"cue")))
	for cue in CAMP_CUES:
		assert_true(cue in found, "on the beach: " + cue)
	assert_eq(WorldState.quest_stage(QUEST), "coast")
	WorldState.set_flag("coast.mira_met")
	await wait_physics_frames(2)
	assert_eq(WorldState.quest_stage(QUEST), "mira")
	assert_ne(tr("QUEST_MAIN_SEA_WAY_MIRA"), "QUEST_MAIN_SEA_WAY_MIRA")


func test_a_game_loaded_after_meeting_her_finds_the_stage_done() -> void:
	WorldState.start_quest(QUEST)
	WorldState.set_flag("coast.mira_met")
	var scene: GameScene = KUESTE.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(3)
	assert_eq(WorldState.quest_stage(QUEST), "mira")
