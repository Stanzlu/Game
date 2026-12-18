extends GutTest
## Act VII, segment M1: the way to the sea (docs/akt7/REGIONSBRIEFE.md). Two mornings (the house,
## the valley) that say that the wind comes from the west and never where it goes, the cart ruts at
## the road's southern bay, the first view of the sea and four things on the coast (the pier, the
## lighthouse without light, a net hung to dry, a crate). Nobody speaks; only `sea_first` sets a
## flag. The map and the scenes are tested in test_akt7_weg_szene.

const FILE := "res://content/dialogue/akt7/weg.dialogue"
const CUES: PackedStringArray = [
	"morning_house",
	"morning_valley",
	"salt_road",
	"sea_first",
	"sea_again",
	"pier",
	"lighthouse",
	"net",
	"crate",
]
## Words the two mornings never use: the morning says that the wind comes from a direction, not
## where it goes and not what lies there.
const NOT_IN_THE_MORNING: PackedStringArray = [
	"Meer", "Küste", "Wasser", "Boot", "Salz", "wohin", "Ziel", "Mira", "Segel", "Ufer"
]


func before_each() -> void:
	WorldState.new_game()
	WorldState.set_ui_mode(GameState.UiMode.REAL)


func after_each() -> void:
	WorldState.new_game()


func _has(seen: PackedStringArray, id: String) -> bool:
	return LineText.of(id) in seen


func _source() -> String:
	return FileAccess.get_file_as_string(FILE)


func _ids() -> PackedStringArray:
	var found: PackedStringArray = []
	for hit in RegEx.create_from_string("\\[ID:(weg_[a-z0-9_]+)\\]").search_all(_source()):
		found.append(hit.get_string(1))
	return found


## The text of every line (before its ID), comments and code left out.
func _spoken() -> String:
	var spoken := ""
	for line in _source().split("\n"):
		var at := line.find("[ID:")
		if at > -1 and not line.strip_edges().begins_with("#"):
			spoken += line.substr(0, at) + "\n"
	return spoken


## The lines of one cue in the source, up to the next cue.
func _cue_text(cue: String) -> String:
	var source := _source()
	var start := source.find("~ %s\n" % cue)
	assert_gt(start, -1, cue)
	var end := source.find("\n~ ", start + 1)
	var block := source.substr(start, (end if end > -1 else source.length()) - start)
	var spoken := ""
	for line in block.split("\n"):
		var at := line.find("[ID:")
		if at > -1:
			spoken += line.substr(0, at) + "\n"
	return spoken


# --- The file ---------------------------------------------------------------------------------


func test_the_file_tells_its_cues_in_draft_with_unique_ids_within_the_budget() -> void:
	var names: PackedStringArray = []
	for hit in RegEx.create_from_string("(?m)^~ ([a-z_]+)$").search_all(_source()):
		names.append(hit.get_string(1))
	assert_eq(names, CUES, "the cues of the contract, in this order")
	var ids := _ids()
	var unique := {}
	for id in ids:
		unique[id] = true
	assert_eq(unique.size(), ids.size(), "no ID twice")
	assert_eq(_source().count("[#draft]"), ids.size(), "every line is a draft")
	assert_false(_source().contains("[#ph]"), "no placeholder in a story file")
	# the segment plans about thirty lines and no answer
	assert_lte(ids.size(), 34, "the lines of the segment")
	assert_gte(ids.size(), 24, "and not a way without things")
	for line in _source().split("\n"):
		assert_false(line.begins_with("- "), "nobody answers: no choice in this file")


func test_nobody_speaks_and_every_line_is_told_without_a_number_or_a_colon() -> void:
	for line in _spoken().split("\n", false):
		var text := line.strip_edges()
		assert_false(text.contains(": "), "narration has no speaker: " + text)
		for mark: String in ["!", "?", "…", "..."]:
			assert_false(text.contains(mark), "narration has no %s: %s" % [mark, text])
	for digit: String in "0123456789":
		assert_false(_spoken().contains(digit), "no number in the text: " + digit)
	for name: String in ["Mira", "Antreiber", "Wächter"]:
		assert_false(_spoken().contains(name), "no person on the way: " + name)


func test_no_line_speaks_in_therapy_words_or_explains_what_the_sea_is_for() -> void:
	for word: String in [
		"Trauma",
		"Heilung",
		"Gefühl",
		"Sehnsucht",
		"Freiheit",
		"Ziel",
		"Sinn",
		"Bedeutung",
		"Auftrag"
	]:
		assert_false(_spoken().contains(word), "no %s" % word)


# --- The mornings ------------------------------------------------------------------------------


func test_both_mornings_say_that_the_wind_comes_from_the_west_and_nothing_about_where_it_goes(
) -> void:
	for cue: String in ["morning_house", "morning_valley"]:
		var text := _cue_text(cue)
		assert_true(text.contains("Westen"), "%s: the wind has a side" % cue)
		for word: String in NOT_IN_THE_MORNING:
			assert_false(text.contains(word), "%s: no %s" % [cue, word])


func test_the_house_morning_moves_the_herbs_and_the_sheet_and_asks_for_nothing() -> void:
	var told := "\n".join(await DialogueWalk.play(FILE, "morning_house"))
	assert_true(told.contains("Kräuterbündel unter dem Balken"), "the bundle under the beam moves")
	assert_true(told.contains("Blattes"), "and a corner of the sheet")
	assert_true(told.contains("Fenster"), "a clear window")
	for word: String in ["musst", "sollst", "solltest", "Aufgabe", "Weg ", "gehen"]:
		assert_false(told.contains(word), "no task in the morning: " + word)


func test_the_valley_morning_leaves_the_shell_where_it_hung() -> void:
	var told := "\n".join(await DialogueWalk.play(FILE, "morning_valley"))
	assert_true(told.contains("Muschel an ihrer Schnur"), "the shell hangs on its cord")
	assert_true(told.contains("wo sie gehangen hat"), "where it hung")
	assert_true(told.contains("Plane"), "at the tarp that Act VI left standing")


func test_the_mornings_set_nothing_and_can_be_told_again() -> void:
	for cue: String in ["morning_house", "morning_valley", "salt_road"]:
		var before := WorldState.state.flags.duplicate()
		var first := await DialogueWalk.play(FILE, cue)
		assert_gte(first.size(), 3, "%s: three lines at least" % cue)
		assert_eq(await DialogueWalk.play(FILE, cue), first, "%s: the same twice" % cue)
		assert_eq(WorldState.state.flags, before, "%s sets nothing" % cue)


# --- The road, the first view, the things -------------------------------------------------------


func test_the_cart_ruts_show_that_something_heavy_went_that_way_and_say_nothing_of_the_sea(
) -> void:
	var told := "\n".join(await DialogueWalk.play(FILE, "salt_road"))
	assert_true(told.contains("Karrenräder"))
	assert_true(told.contains("Lücke in der Hecke"), "they lead to the gap in the hedge")
	for word: String in ["Meer", "Küste", "Salz", "Wasser", "Boot"]:
		assert_false(told.contains(word), "no %s: the road does not say where it leads" % word)


func test_the_first_view_is_one_line_and_sets_the_flag_the_scene_reads() -> void:
	var first := await DialogueWalk.play(FILE, "sea_first")
	assert_eq(first.size(), 1, "a picture without a line, then one line")
	assert_true(_has(first, "weg_first_1"))
	assert_true(WorldState.has_flag("coast.sea_seen"))
	var text := _cue_text("sea_first")
	for word: String in ["Boot", "Mira", "Ziel", "Weg", "gehen", "fahren", "hinaus"]:
		assert_false(text.contains(word), "nothing promised: " + word)


func test_the_flag_has_one_setter_and_the_second_look_is_another_cue() -> void:
	assert_eq(_source().count('set_flag("coast.sea_seen")'), 1, "set once, by `sea_first`")
	var again := await DialogueWalk.play(FILE, "sea_again")
	assert_eq(again.size(), 1)
	assert_true(_has(again, "weg_again_1"))
	var flags := WorldState.state.flags.duplicate()
	assert_false(flags.has("coast.sea_seen"), "the second look sets nothing")
	for cue: String in ["salt_road", "pier", "lighthouse", "net", "crate", "morning_house"]:
		await DialogueWalk.play(FILE, cue)
	assert_false(WorldState.has_flag("coast.sea_seen"), "no other cue sets it")


func test_the_four_things_are_things_and_none_of_them_explains_itself() -> void:
	var told := {}
	for cue: String in ["pier", "lighthouse", "net", "crate"]:
		told[cue] = "\n".join(await DialogueWalk.play(FILE, cue))
		assert_gte(told[cue].split("\n", false).size(), 2, "%s: two lines at least" % cue)
	assert_true(told["pier"].contains("Seil"), "a rope round the posts")
	assert_true(told["lighthouse"].contains("brennt nichts"), "nothing burns in it")
	assert_true(told["net"].contains("Loch"), "one hole in it")
	assert_true(told["crate"].contains("halb im Sand"), "half in the sand")
	for cue: String in told:
		for word: String in ["Mira", "Fragment", "Erinnerung", "Kind", "Bedeutung", "Symbol"]:
			assert_false(told[cue].contains(word), "%s: no %s" % [cue, word])


func test_nothing_is_a_joke_about_the_player_or_after_the_sea() -> void:
	# the humour sits in the things that wait (the sheet that does not get on, the lighthouse off
	# duty), never in the first look at the water and never about her (STIL.md, Risiko 7)
	var first := _cue_text("sea_first") + _cue_text("sea_again")
	for word: String in ["Witz", "lach", "Feierabend", "Meinung"]:
		assert_false(first.contains(word), "no joke at the water: " + word)
