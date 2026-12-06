extends GutTest
## Act VI, R11: what the dance says (docs/akt6/REGIONSBRIEFE.md, O7, O20; Bible §16, §46). A smooth
## floor beside the fountain, one answer that dances and one that walks on; the cue only sets the
## wish that the scene reads, and the lines after the dance are narration without a verdict. The
## dance itself (the turns, the hop, the facet, nothing given) is tested in test_akt6_tanz_szene.

const FILE := "res://content/dialogue/akt6/tanz.dialogue"
const CUES: PackedStringArray = ["dance_floor", "dance_after"]
## What the text never says: the name of the facet, a feeling, a reward, a verdict.
const NEVER: PackedStringArray = [
	"Lebendigkeit",
	"lebendig",
	"Freude",
	"Spaß",
	"Glück",
	"Gefühl",
	"Erfahrung",
	"Punkte",
	"Gold",
	"Lob",
	"belohn",
	"Bedeutung",
	"Kind",
	"Richter",
	"Betäub",
	"richtig",
	"falsch",
]


func before_each() -> void:
	WorldState.new_game()
	WorldState.set_ui_mode(GameState.UiMode.ELYSIA)


func after_each() -> void:
	WorldState.new_game()


func _source() -> String:
	return FileAccess.get_file_as_string(FILE)


func _ids() -> PackedStringArray:
	var found: PackedStringArray = []
	for hit: RegExMatch in RegEx.create_from_string("\\[ID:(tz_[a-z0-9_]+)\\]").search_all(
		_source()
	):
		found.append(hit.get_string(1))
	return found


## The text of every line (before its ID), comments, code and conditions left out.
func _spoken() -> String:
	var spoken := ""
	for line: String in _source().split("\n"):
		var at := line.find("[ID:")
		if at > -1 and not line.strip_edges().begins_with("#"):
			spoken += RegEx.create_from_string("\\[[^\\]]*/?\\]").sub(line.substr(0, at), "", true)
			spoken += "\n"
	return spoken


## The raw lines of one cue (code and conditions included), comments left out.
func _raw(cue: String) -> String:
	var text := ""
	var inside := false
	for line: String in _source().split("\n"):
		if line.begins_with("~ "):
			inside = line.substr(2).strip_edges() == cue
		elif inside and not line.begins_with("#"):
			text += line + "\n"
	return text


func test_the_file_has_the_cues_in_draft_with_unique_ids() -> void:
	var names: PackedStringArray = []
	for hit: RegExMatch in RegEx.create_from_string("(?m)^~ ([a-z0-9_]+)$").search_all(_source()):
		names.append(hit.get_string(1))
	assert_eq(names, CUES, "the cues of the contract, in this order")
	var unique := {}
	for id in _ids():
		assert_false(unique.has(id), "no ID twice: %s" % id)
		unique[id] = true
	assert_eq(_source().count("[#draft]"), _ids().size(), "every line is a draft")
	assert_false(_source().contains("[#ph]"))
	assert_gte(unique.size(), 5)
	assert_lte(unique.size(), 10)


func test_nothing_is_a_digit_a_verdict_or_a_name_for_what_it_is() -> void:
	var spoken := _spoken()
	for digit: String in "0123456789":
		assert_false(spoken.contains(digit), "numbers are written out: " + digit)
	for word: String in NEVER:
		assert_false(spoken.contains(word), "the text never says %s" % word)
	# narration has no voice: no speaker, no question, no cry, no pause
	for line: String in spoken.split("\n"):
		var text := line.strip_edges()
		if text.is_empty() or text.begins_with("-"):
			continue
		assert_false(text.contains(": "), "narration has no speaker: " + text)
		for mark: String in ["!", "?", "…"]:
			assert_false(text.contains(mark), "no %s in narration: %s" % [mark, text])


func test_the_floor_sets_only_the_wish_and_the_lines_after_set_nothing() -> void:
	var floor_raw := _raw("dance_floor")
	assert_eq(floor_raw.count("do "), 1, "one thing is set")
	assert_true(floor_raw.contains('set_flag("elysia.dance_asked")'), "the wish")
	assert_false(
		floor_raw.contains("set_facet"), "the facet is the scene's, when the dance is done"
	)
	assert_true(floor_raw.contains('has_flag("elysia.danced")'), "the floor remembers")
	assert_false(
		floor_raw.contains('set_flag("elysia.danced")'), "and never sets it: the scene does"
	)
	for call: String in [
		"add_item", "add_xp", "add_gold", "spend_gold", "start_quest", "advance_quest"
	]:
		assert_false(_source().contains(call), "no %s: the dance gives nothing" % call)
	assert_false(_raw("dance_after").contains("do "), "the lines after set nothing")


func test_the_choice_is_to_dance_or_to_walk_on_and_only_dancing_sets_the_wish() -> void:
	var offered := await DialogueWalk.answers(FILE, "dance_floor")
	assert_eq(offered, PackedStringArray(["Tanzen.", "Weitergehen."]))
	await DialogueWalk.play(FILE, "dance_floor", PackedStringArray(["Weitergehen."]))
	assert_false(WorldState.has_flag("elysia.dance_asked"), "walking on sets nothing")
	var seen := await DialogueWalk.play(FILE, "dance_floor", PackedStringArray(["Tanzen."]))
	assert_true(WorldState.has_flag("elysia.dance_asked"), "dancing sets the wish")
	assert_false(WorldState.has_facet("aliveness"), "and the facet waits for the dance")
	assert_eq(seen.size(), 3, "the floor, the answer and its line")
	assert_eq(WorldState.state.inventory.size(), 0)
	assert_eq(WorldState.state.elysia.xp, 0)


func test_a_floor_that_was_danced_on_says_the_song_does_not_begin_again() -> void:
	var first := "\n".join(
		await DialogueWalk.play(FILE, "dance_floor", PackedStringArray(["Weitergehen."]))
	)
	assert_false(first.contains("nicht von vorn"))
	WorldState.set_flag("elysia.danced")
	var again := "\n".join(
		await DialogueWalk.play(FILE, "dance_floor", PackedStringArray(["Weitergehen."]))
	)
	assert_true(again.contains("nicht von vorn"), "the song is just there")
	assert_ne(again, first, "the floor says something it did not say before")


func test_the_lines_after_the_dance_are_quiet_and_say_no_one_clapped() -> void:
	var told := "\n".join(await DialogueWalk.play(FILE, "dance_after"))
	assert_true(told.contains("Niemand klatscht"), "no applause")
	assert_true(told.contains("rührt sich nichts"), "the corner of the picture stays")
	assert_true(told.contains("Staub"), "and the dust that is not there")
