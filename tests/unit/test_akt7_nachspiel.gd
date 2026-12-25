extends GutTest
## Act VII, the postgame (docs/akt7/REGIONSBRIEFE.md, section "Das Nachspiel"; Bible §42): the day
## after the credits, small human stories, nothing that has to be done. The goat in the town hall
## (reward: a potato), the drover's plan for doing nothing, the duck that Orin still refuses to
## look at, the cat that blocks something important. Cues here, props in the second half.

const FILE := "res://content/dialogue/akt7/nachspiel.dialogue"
const RATHAUS := preload("res://world/levels/akt4/rathaus.tscn")
const CUES: PackedStringArray = [
	"antreiber_after",
	"cat_after",
	"duck_after",
	"goat_hall",
	"clerk_goat",
	"clerk_after",
	"music_box_empty",
]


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


func _source() -> String:
	return FileAccess.get_file_as_string(FILE)


func test_the_file_tells_its_cues_in_draft_with_unique_ids() -> void:
	var names: PackedStringArray = []
	for hit in RegEx.create_from_string("(?m)^~ ([a-z_]+)$").search_all(_source()):
		names.append(hit.get_string(1))
	assert_eq(names, CUES)
	var ids: PackedStringArray = []
	for hit in RegEx.create_from_string("\\[ID:(nach_[a-z0-9_]+)\\]").search_all(_source()):
		ids.append(hit.get_string(1))
	var unique := {}
	for id in ids:
		unique[id] = true
	assert_eq(unique.size(), ids.size(), "no ID twice")
	assert_eq(_source().count("[#draft]"), ids.size(), "every line is a draft")
	assert_lte(ids.size(), 45, "the postgame is small on purpose")


func test_nothing_is_a_digit_a_therapy_word_or_an_order() -> void:
	var told := ""
	for cue in CUES.slice(0, 6):
		told += "\n".join(await DialogueWalk.play(FILE, cue))
	for digit: String in "0123456789":
		assert_false(told.contains(digit), "numbers are written out: " + digit)
	for word: String in ["Heilung", "Trauma", "Gefühl", "Muss", "musst", "Pflicht", "Kind"]:
		assert_false(told.contains(word), "the text never says %s" % word)


func test_the_drover_gives_the_goat_as_a_walk_with_a_direction_and_starts_the_quest() -> void:
	assert_false(WorldState.is_quest_started("side_after_goat"))
	var picks := PackedStringArray(["Ich sehe nach."])
	var told := "\n".join(await DialogueWalk.play(FILE, "antreiber_after", picks))
	assert_true(told.contains("Ziege"), "he names the goat")
	assert_eq(WorldState.quest_stage("side_after_goat"), "crisis")
	for answer in await DialogueWalk.answers(FILE, "antreiber_after"):
		assert_true(
			(
				answer
				in [
					"Ich sehe nach.",
					"Das klingt nach einem Tag.",
					"Den Zettel mit Nichts ansehen.",
					"…"
				]
			),
			answer
		)


func test_the_goat_is_asked_the_clerk_stamps_it_and_a_potato_lies_where_the_chair_is_missing(
) -> void:
	await DialogueWalk.play(
		FILE, "goat_hall", PackedStringArray(["Die Ziege fragen, was sie will."])
	)
	assert_true(WorldState.has_flag("after.goat_asked"))
	assert_eq(WorldState.quest_stage("side_after_goat"), "crisis")
	assert_false(WorldState.has_flag("after.goat_done"), "asking only asks")
	assert_eq(WorldState.item_count("item_potato"), 0)
	await DialogueWalk.play(FILE, "clerk_goat")
	assert_true(WorldState.has_flag("after.goat_done"))
	assert_eq(WorldState.item_count("item_potato"), 1, "the reward is a potato")
	assert_true(WorldState.is_quest_done("side_after_goat"))
	assert_eq(WorldState.item_count("curiosity_ticket_one"), 1, "and the number stays behind")
	var after := "\n".join(await DialogueWalk.play(FILE, "clerk_after"))
	assert_true(after.contains("Stuhl"), "the chair stays a riddle")
	assert_eq(WorldState.item_count("item_potato"), 1, "and nothing is given twice")


func test_the_goat_may_be_left_alone_and_nothing_follows() -> void:
	await DialogueWalk.play(FILE, "goat_hall", PackedStringArray(["Sie in Ruhe lassen."]))
	assert_false(WorldState.has_flag("after.goat_asked"))
	assert_false(WorldState.is_quest_started("side_after_goat"), "no quest from leaving it")


func test_the_town_hall_has_the_goat_only_after_the_credits_and_until_it_is_filed() -> void:
	var scene: RathausScene = RATHAUS.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(3)
	assert_eq(_goats(scene), 0, "before the credits the hall is as it was")
	scene.queue_free()
	await wait_physics_frames(2)
	Beat.mark("act7_credits")
	var later: RathausScene = RATHAUS.instantiate()
	add_child_autofree(later)
	await wait_physics_frames(3)
	assert_eq(_goats(later), 1, "the goat waits where the chair is missing")
	WorldState.set_flag("after.goat_done")
	await wait_seconds(2.0)
	assert_eq(_goats(later), 0, "filed, it walks off and is gone")


func _goats(scene: GameScene) -> int:
	var count := 0
	for node in scene.map.entities.get_children():
		if node.is_queued_for_deletion():
			continue
		if node.get_script() != null and str(node.get_script().resource_path).ends_with("goat.gd"):
			count += 1
	return count


func test_the_maps_choose_the_new_cues_after_the_credits() -> void:
	var expect := {
		"content/maps/haus.txt": ["antreiber_after", "cat_after"],
		"content/maps/stadt.txt": ["duck_after"],
		"content/maps/rathaus.txt": ["clerk_goat", "clerk_after", "goat_hall"],
	}
	for path: String in expect:
		var map := FileAccess.get_file_as_string("res://" + path)
		for cue: String in expect[path]:
			assert_true(
				map.contains('"cue": "%s"' % cue) or map.contains('"%s"' % cue),
				"%s: %s" % [path, cue]
			)


func test_the_drover_hands_over_the_note_with_nothing_once() -> void:
	var picks := PackedStringArray(["Den Zettel mit Nichts ansehen."])
	await DialogueWalk.play(FILE, "antreiber_after", picks)
	assert_eq(WorldState.item_count("curiosity_nothing_note"), 1)
	assert_true(WorldState.has_flag("after.note_taken"))
	for answer in await DialogueWalk.answers(FILE, "antreiber_after"):
		assert_ne(answer, "Den Zettel mit Nichts ansehen.", "the answer goes once it is taken")
