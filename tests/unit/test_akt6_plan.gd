extends GutTest
## Act VI, R11: what the plan for doing nothing says (docs/akt6/REGIONSBRIEFE.md, section R11; Plan
## 5.3 "Antreiber-Freizeit"; Bible §32, §42). On the sheet on the wall the drover has drawn a box
## beside the line for five o'clock and written "Gast" in it, and the box is empty; whoever sits at
## the fire at five is the guest, and the afternoon with nothing in it is kept in order. His joke is
## his own: a post he did not plan, a tick no longer than the others. No thanks, no praise, no
## reason. The scene (sitting down on the rug) is tested in test_akt6_plan_szene.

const FILE := "res://content/dialogue/akt6/plan.dialogue"
const BOARD_FILE := "res://content/dialogue/akt6/heimkehr.dialogue"
const QUEST := "side_house_plan"
const NEVER: PackedStringArray = [
	"Kind",
	"Gefühl",
	"fühlen",
	"Betäub",
	"Trost",
	"Heilung",
	"Danke",
	"Lob",
	"gut gemacht",
	"endlich",
	"richtig",
	"falsch",
	"Mira",
	"Richter",
	"Elysia",
	"Wirt",
]


func before_each() -> void:
	WorldState.new_game()
	WorldState.set_ui_mode(GameState.UiMode.REAL)


func after_each() -> void:
	WorldState.new_game()


func _source(path := FILE) -> String:
	return FileAccess.get_file_as_string(path)


func _ids() -> PackedStringArray:
	var found: PackedStringArray = []
	for hit: RegExMatch in RegEx.create_from_string("\\[ID:(pln_[a-z0-9_]+)\\]").search_all(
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


func test_the_file_has_its_one_cue_in_draft_with_unique_ids() -> void:
	var names: PackedStringArray = []
	for hit: RegExMatch in RegEx.create_from_string("(?m)^~ ([a-z0-9_]+)$").search_all(_source()):
		names.append(hit.get_string(1))
	assert_eq(names, PackedStringArray(["plan_sit"]))
	var unique := {}
	for id in _ids():
		assert_false(unique.has(id), "no ID twice: %s" % id)
		unique[id] = true
	assert_eq(_source().count("[#draft]"), _ids().size(), "every line is a draft")
	assert_false(_source().contains("[#ph]"))
	assert_eq(unique.size(), 6)


func test_nothing_is_a_digit_a_thanks_or_a_reason_and_the_drover_asks_nothing() -> void:
	var spoken := _spoken()
	for digit: String in "0123456789":
		assert_false(spoken.contains(digit), "numbers are written out: " + digit)
	for word: String in NEVER:
		assert_false(spoken.contains(word), "the text never says %s" % word)
	for line: String in spoken.split("\n"):
		var text := line.strip_edges()
		if text.is_empty():
			continue
		for mark: String in ["!", "?", "…"]:
			assert_false(text.contains(mark), "no %s: %s" % [mark, text])
		if not text.begins_with("Antreiber: "):
			assert_false(text.contains(": "), "narration has no speaker: " + text)


func test_the_drover_says_what_the_sheet_says_in_short_sentences() -> void:
	var told := "\n".join(await DialogueWalk.play(FILE, "plan_sit"))
	assert_true(told.contains("Fünf Uhr."), "the hour")
	assert_true(told.contains("Eingetragen ist ein Gast. Anwesend."), "the entry on the sheet")
	assert_true(told.contains("Ich hab ihn nicht eingeplant"), "the post that he did not plan")
	assert_true(told.contains("Haken"), "the tick on the sheet")
	assert_true(told.contains("nicht länger als die anderen"), "and it proves nothing")
	var drover := 0
	for line: String in _source().split("\n"):
		if line.begins_with("Antreiber: "):
			drover += 1
			var text := line.substr(0, line.find("[ID:")).strip_edges()
			assert_lte(text.length(), 80, "short: " + text)
	assert_eq(drover, 2, "he says little")


func test_the_cue_ends_the_quest_and_sets_the_flag_that_the_sheet_reads() -> void:
	var raw := _source()
	assert_eq(raw.count('advance_quest("side_house_plan", "done")'), 1)
	assert_eq(raw.count('set_flag("house.plan_done")'), 1)
	assert_eq(raw.count("do "), 2, "nothing else is set")
	for call: String in [
		"add_item", "add_xp", "add_gold", "set_facet", "start_quest", "add_memory"
	]:
		assert_false(raw.contains(call), "no %s" % call)
	# the sheet reads it, in the other file: setter and reader never in the same cue
	assert_false(raw.contains('has_flag("house.plan_done")'))
	assert_true(_source(BOARD_FILE).contains('has_flag("house.plan_done")'))
	WorldState.start_quest(QUEST)
	await DialogueWalk.play(FILE, "plan_sit")
	assert_eq(WorldState.quest_stage(QUEST), "done")
	assert_true(WorldState.has_flag("house.plan_done"))
	assert_eq(WorldState.state.inventory.size(), 0)
	assert_eq(WorldState.state.elysia.xp, 0)


func test_the_sheet_shows_the_empty_box_and_begins_the_plan_and_then_shows_the_tick() -> void:
	assert_false(WorldState.is_quest_started(QUEST))
	var first := "\n".join(await DialogueWalk.play(BOARD_FILE, "plan_board_back"))
	assert_true(first.contains("Kasten") and first.contains("»Gast«"), "the box with the word")
	assert_true(first.contains("Im Kasten steht nichts"), "and it is empty")
	assert_eq(WorldState.quest_stage(QUEST), "five", "reading it begins the plan")
	# reading it again begins nothing new
	await DialogueWalk.play(BOARD_FILE, "plan_board_back")
	assert_eq(WorldState.quest_stage(QUEST), "five")
	await DialogueWalk.play(FILE, "plan_sit")
	var after := "\n".join(await DialogueWalk.play(BOARD_FILE, "plan_board_back"))
	assert_true(after.contains("Haken geworden"), "the stroke is a tick now")
	assert_false(after.contains("Im Kasten steht nichts"), "the box is not empty")
	assert_false(after.contains("nicht ausgewischt"), "and the stroke is no longer a stroke")
	assert_eq(WorldState.quest_stage(QUEST), "done", "and it is not begun again")


func test_the_quest_has_two_stages_and_a_journal_that_writes_the_numbers_out() -> void:
	var quest := ContentDB.quest(QUEST)
	assert_not_null(quest)
	assert_eq(quest.stage("five").next, PackedStringArray(["done"]))
	assert_true(quest.stage("done").is_final())
	for key: String in [
		"QUEST_SIDE_HOUSE_PLAN_TITLE", "QUEST_SIDE_HOUSE_PLAN_FIVE", "QUEST_SIDE_HOUSE_PLAN_DONE"
	]:
		var line := tr(key)
		assert_ne(line, key, "%s has its text" % key)
		for digit: String in "0123456789":
			assert_false(line.contains(digit), "numbers are written out in %s" % key)
		for word: String in ["Therapie", "Gefühl", "Heilung", "Elysia"]:
			assert_false(line.contains(word), "no %s in %s" % [word, key])
	assert_eq(tr("QUEST_SIDE_HOUSE_PLAN_TITLE"), "Der Plan fürs Nichtstun")
