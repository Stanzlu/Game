extends GutTest
## Act VII, the collectibles (docs/akt7/REGIONSBRIEFE.md, section M11; Plan 5.5; Bible §31, §46,
## §51): four curiosities (a splinter of a shell, a cork float in the weed, a glass of salt on
## Mira's barrel, a compass without a needle among her shavings) and three traces of the world
## (the furrow of a keel, the lighthouse without light, the net nobody took down). The traces
## are things that stand in a place and say what happened there, never a child, never a figure,
## never a reason. The cues are tested here, the props of the coast that carry them in the
## second half of the file.

const FILE := "res://content/dialogue/akt7/sammlung.dialogue"
const WEG := "res://content/dialogue/akt7/weg.dialogue"
const KUESTE := preload("res://world/levels/akt7/kueste.tscn")
const CUES: PackedStringArray = [
	"keel_furrow",
	"shell_splinter",
	"weed_float",
	"barrel_after",
	"planks_after",
	"shell_hung",
	"boat_after",
]
## cue: the thing, the flag that says it is gone, the answer that takes it, the one that leaves it
const TAKES := {
	"shell_splinter":
	[
		"curiosity_shell_splinter",
		"coast.splinter_taken",
		"Den Splitter aufheben.",
		"Liegen lassen."
	],
	"weed_float":
	["curiosity_net_float", "coast.float_taken", "Den Korken aufheben.", "Im Tang lassen."],
	"barrel_after":
	["curiosity_salt_jar", "coast.salt_taken", "Das Glas nehmen.", "Stehen lassen."],
	"planks_after":
	["curiosity_empty_compass", "coast.compass_taken", "Den Kompass aufklappen.", "Liegen lassen."],
}
const NEVER: PackedStringArray = [
	"Kind", "Fragment", "Erinnerung", "Bedeutung", "Symbol", "Gefühl", "Trost", "Heilung", "weil"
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


func _raw(cue: String) -> String:
	var start := _source().find("\n~ %s\n" % cue)
	assert_gt(start, -1, "cue %s exists" % cue)
	var end := _source().find("\n~ ", start + 3)
	return _source().substr(start, (end if end > -1 else _source().length()) - start)


func test_the_file_tells_its_cues_in_draft_with_unique_ids() -> void:
	var names: PackedStringArray = []
	for hit in RegEx.create_from_string("(?m)^~ ([a-z_]+)$").search_all(_source()):
		names.append(hit.get_string(1))
	assert_eq(names, CUES, "the cues of the contract, in this order")
	var ids: PackedStringArray = []
	for hit in RegEx.create_from_string("\\[ID:(ksam_[a-z0-9_]+)\\]").search_all(_source()):
		ids.append(hit.get_string(1))
	var unique := {}
	for id in ids:
		unique[id] = true
	assert_eq(unique.size(), ids.size(), "no ID twice")
	assert_eq(_source().count("[#draft]"), ids.size(), "every line is a draft")
	assert_false(_source().contains("[#ph]"))
	assert_lte(ids.size(), 50, "the collectibles are a few lines each")


func test_nothing_is_a_digit_a_verdict_or_a_voice() -> void:
	var told := ""
	for cue in CUES:
		told += "\n".join(await DialogueWalk.play(FILE, cue))
	for digit: String in "0123456789":
		assert_false(told.contains(digit), "numbers are written out: " + digit)
	for word: String in NEVER:
		assert_false(told.contains(word), "the text never says %s" % word)
	for line in told.split("\n", false):
		assert_false(line.contains(": "), "narration has no speaker: " + line)


func test_the_trace_is_only_narration_and_sets_only_its_fragment() -> void:
	var raw := _raw("keel_furrow")
	assert_false(raw.contains("\n- "), "it asks nothing")
	assert_eq(raw.count("do "), 1, "it sets one thing")
	assert_true(raw.contains('set_flag("fragment.keel_furrow")'))
	await DialogueWalk.play(FILE, "keel_furrow")
	assert_true(Collection.has_fragment("keel_furrow"))
	assert_eq(WorldState.state.inventory.size(), 0, "no thing came from it")


func test_the_lighthouse_and_the_net_set_their_traces_in_the_file_of_the_way() -> void:
	await DialogueWalk.play(WEG, "lighthouse")
	assert_true(Collection.has_fragment("dark_lighthouse"))
	await DialogueWalk.play(WEG, "net")
	assert_true(Collection.has_fragment("forgotten_net"))
	assert_false(Collection.has_fragment("keel_furrow"))
	assert_eq(Collection.fragments(), 2, "two traces of the world, none of the child")


func test_a_curiosity_is_one_answer_that_takes_it_and_one_that_leaves_it() -> void:
	for cue: String in TAKES:
		var thing: String = TAKES[cue][0]
		var gone: String = TAKES[cue][1]
		var raw := _raw(cue)
		assert_eq(raw.count("add_item("), 1, "%s gives one thing" % cue)
		assert_true(raw.contains('add_item("%s")' % thing), cue)
		assert_true(raw.contains('[if not WorldState.has_flag("%s") /]' % gone), cue)
		var offered := await DialogueWalk.answers(FILE, cue)
		assert_true(offered.has(TAKES[cue][2]), "%s offers it" % cue)
		assert_true(offered.has(TAKES[cue][3]), "%s has a way on" % cue)
		await DialogueWalk.play(FILE, cue, PackedStringArray([TAKES[cue][3]]))
		assert_eq(WorldState.state.inventory.size(), 0, "%s: leaving it takes nothing" % cue)
		assert_false(WorldState.has_flag(gone))
		await DialogueWalk.play(FILE, cue, PackedStringArray([TAKES[cue][2]]))
		assert_eq(WorldState.item_count(thing), 1, "%s: she holds it" % cue)
		var after := await DialogueWalk.answers(FILE, cue)
		assert_false(after.has(TAKES[cue][2]), "%s: nothing lies there any more" % cue)
		assert_true(after.has(TAKES[cue][3]))
		WorldState.new_game()
		WorldState.set_ui_mode(GameState.UiMode.REAL)


func test_every_thing_has_a_name_and_a_picture() -> void:
	for cue: String in TAKES:
		var id: String = TAKES[cue][0]
		assert_true(ResourceLoader.exists("res://content/items/%s.tres" % id), id)
		assert_true(ResourceLoader.exists("res://assets/generated/items/%s.png" % id), id)
		assert_ne(tr(id.to_upper() + "_NAME"), id.to_upper() + "_NAME", "%s has a name" % id)
		assert_ne(tr(id.to_upper() + "_DESC"), id.to_upper() + "_DESC", "%s has a text" % id)
	for fragment: String in ["keel_furrow", "dark_lighthouse", "forgotten_net"]:
		assert_true(
			ResourceLoader.exists("res://assets/generated/fragments/fragment_%s.png" % fragment),
			fragment
		)


# --- The two side quests ---------------------------------------------------------------------


func test_the_shell_goes_from_the_tarp_in_the_valley_to_the_others_on_the_beach() -> void:
	assert_false(WorldState.is_quest_started("side_coast_shell"))
	var offered := await DialogueWalk.answers(FILE, "shell_hung")
	assert_true(offered.has("Die Muschel abnehmen."))
	assert_true(offered.has("Hängen lassen."), "she may leave it hanging")
	await DialogueWalk.play(FILE, "shell_hung", PackedStringArray(["Hängen lassen."]))
	assert_false(WorldState.is_quest_started("side_coast_shell"), "leaving it starts nothing")
	await DialogueWalk.play(FILE, "shell_hung", PackedStringArray(["Die Muschel abnehmen."]))
	assert_true(WorldState.has_item("item_hung_shell"))
	assert_eq(WorldState.quest_stage("side_coast_shell"), "carry")
	var again := "\n".join(await DialogueWalk.play(FILE, "shell_hung"))
	assert_true(again.contains("nur noch die Schnur"), "the cord hangs there alone")
	assert_eq(WorldState.item_count("item_hung_shell"), 1, "and no second shell")
	var beach := await DialogueWalk.answers(FILE, "shell_splinter")
	assert_true(beach.has("Die Muschel aus dem Tal dazulegen."), "the others lie on the beach")
	await DialogueWalk.play(
		FILE, "shell_splinter", PackedStringArray(["Die Muschel aus dem Tal dazulegen."])
	)
	assert_false(WorldState.has_item("item_hung_shell"))
	assert_true(WorldState.is_quest_done("side_coast_shell"), "nothing is proved, it is done")


func test_the_shell_is_only_offered_on_the_beach_to_the_one_who_carries_it() -> void:
	var beach := await DialogueWalk.answers(FILE, "shell_splinter")
	assert_false(beach.has("Die Muschel aus dem Tal dazulegen."), "no shell, no answer")


func test_the_boat_is_christened_with_a_pinch_of_salt_and_mira_says_nothing() -> void:
	var raw := _raw("boat_after")
	assert_false(raw.contains("Mira:"), "Mira does not speak at her boat")
	var offered := await DialogueWalk.answers(FILE, "boat_after")
	assert_false(offered.has("Eine Prise Salz an den Bug streuen."), "no salt, no pinch")
	assert_true(offered.has("Das Boot ansehen."), "the way on is always there")
	assert_eq(WorldState.quest_stage("side_coast_christen"), "bare", "the look starts it")
	WorldState.add_item("curiosity_salt_jar")
	offered = await DialogueWalk.answers(FILE, "boat_after")
	assert_true(offered.has("Eine Prise Salz an den Bug streuen."))
	await DialogueWalk.play(
		FILE, "boat_after", PackedStringArray(["Eine Prise Salz an den Bug streuen."])
	)
	assert_true(WorldState.is_quest_done("side_coast_christen"))
	assert_true(WorldState.has_item("curiosity_salt_jar"), "the jar stays hers")
	offered = await DialogueWalk.answers(FILE, "boat_after")
	assert_false(offered.has("Eine Prise Salz an den Bug streuen."), "once")


func test_the_valley_and_the_boat_choose_the_new_cues_only_after_their_flag() -> void:
	var tal := FileAccess.get_file_as_string("res://content/maps/tal.txt")
	assert_true(
		tal.contains(
			'"talk_when": {"beat.act7_morning": {"dialogue": "%s", "cue": "shell_hung"}}' % FILE
		),
		"the tarp: from the morning after on"
	)
	var coast := FileAccess.get_file_as_string("res://content/maps/kueste.txt")
	assert_true(
		coast.contains(
			'"talk_when": {"coast.mira_met": {"dialogue": "%s", "cue": "boat_after"}}' % FILE
		),
		"the boat: after the meeting with Mira"
	)


# --- The coast --------------------------------------------------------------------------------


func _coast() -> GameScene:
	var scene: GameScene = KUESTE.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(3)
	return scene


func _all(scene: GameScene, cue: String) -> Array:
	return scene.map.entities.get_children().filter(
		func(node: Node) -> bool:
			return (
				not node.is_queued_for_deletion()
				and node.has_meta(&"cue")
				and node.get_meta(&"cue") == cue
			)
	)


func test_the_coast_carries_each_find_once() -> void:
	var scene := await _coast()
	for cue: String in ["keel_furrow", "shell_splinter", "weed_float"]:
		assert_eq(_all(scene, cue).size(), 1, "%s stands on the coast once" % cue)


func test_the_camp_changes_its_cue_only_after_the_meeting_with_mira() -> void:
	# the legend of the map: the barrel and the planks keep their own cue and name the new one
	# for the flag of the meeting (Talk.pick reads it when she looks, test_akt6_garten_szene)
	var map := FileAccess.get_file_as_string("res://content/maps/kueste.txt")
	for pair: Array in [["O", "barrel", "barrel_after"], ["P", "planks", "planks_after"]]:
		var line := ""
		for candidate in map.split("\n"):
			if candidate.begins_with("%s = {" % pair[0]):
				line = candidate
		assert_false(line.is_empty(), "%s is in the legend" % pair[0])
		assert_true(line.contains('"cue": "%s"' % pair[1]), "its own cue stays")
		assert_true(
			line.contains(
				'"talk_when": {"coast.mira_met": {"dialogue": "%s", "cue": "%s"}}' % [FILE, pair[2]]
			),
			"%s: the second look after the meeting" % pair[0]
		)
	var scene := await _coast()
	assert_eq(_all(scene, "barrel").size(), 1)
	assert_eq(_all(scene, "planks").size(), 1)


# --- What the coast sings ---------------------------------------------------------------------


func _put(scene: GameScene, cell: Vector2i) -> void:
	scene.player.global_position = scene.map.cell_to_world(cell)
	await wait_physics_frames(2)


func test_mira_whistles_when_the_player_comes_near_the_camp_and_the_water_sings_at_the_pier(
) -> void:
	var scene := await _coast()
	await _put(scene, Vector2i(60, 30))
	assert_false(WorldState.has_flag("melody.mira_whistle"), "far away nothing is heard")
	assert_false(WorldState.has_flag("melody.sea_song"))
	await _put(scene, Vector2i(33, 31))
	assert_true(
		WorldState.has_flag("melody.mira_whistle"), "near the camp she whistles at her work"
	)
	assert_false(WorldState.has_flag("melody.sea_song"))
	await _put(scene, Vector2i(14, 19))
	assert_true(WorldState.has_flag("melody.sea_song"), "at the head of the pier the water sings")


func test_nothing_is_whistled_over_a_voice() -> void:
	var scene := await _coast()
	scene.dialogue_box.present(load(FILE), "keel_furrow")
	await wait_physics_frames(2)
	await _put(scene, Vector2i(31, 38))
	assert_false(
		WorldState.has_flag("melody.mira_whistle"), "Mira never whistles while a voice speaks"
	)


func test_the_two_tunes_are_sounds_with_a_text() -> void:
	for sound: String in ["mira_whistle", "sea_song"]:
		assert_true(FileAccess.file_exists("res://assets/generated/sfx/%s_0.wav" % sound), sound)
		assert_true(AudioDirector.CAPTIONS.has(sound), "%s has a text" % sound)
		var key: String = AudioDirector.CAPTIONS[sound]
		assert_ne(tr(key), key, "%s is translated" % sound)
