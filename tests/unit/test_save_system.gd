extends GutTest
## SaveSystem on disk (test profile only): atomic writes, backups, refusing and deferring
## saves while blocked, reading broken files without crashing.

var dir_path := RuntimeEnv.user_dir() + "saves_unit"

var saves: SaveService
var context: FakeContext


class FakeContext:
	extends Node
	var saveable := true
	var map := "sandbox"

	func is_saveable() -> bool:
		return saveable

	func save_location() -> Dictionary:
		return {"map": map, "position": Vector2(40, 24)}


func before_each() -> void:
	_clear_dir()
	WorldState.new_game()
	saves = SaveService.new()
	saves.save_dir = dir_path
	add_child_autofree(saves)
	context = FakeContext.new()
	context.add_to_group(SaveService.CONTEXT_GROUP)
	add_child_autofree(context)


func after_all() -> void:
	_clear_dir()
	WorldState.new_game()


func _clear_dir() -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for file_name in dir.get_files():
		dir.remove(file_name)


func _write_raw(slot: String, text: String, backup := false) -> void:
	DirAccess.make_dir_recursive_absolute(dir_path)
	var file := FileAccess.open(saves.path_for(slot, backup), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_save_writes_a_readable_slot_with_location() -> void:
	WorldState.set_flag("valley.saved_once")
	assert_eq(saves.save_slot("slot_1"), OK)
	assert_true(FileAccess.file_exists(dir_path + "/slot_1.json"))
	assert_false(FileAccess.file_exists(dir_path + "/slot_1.json.tmp"), "temp file is renamed")
	var result := saves.read_slot("slot_1")
	assert_true(result.ok, result.error)
	assert_true(result.state.flags.has("valley.saved_once"))
	assert_eq(result.state.player.map, "sandbox")
	assert_eq(result.state.player.position, Vector2(40, 24))
	var info := saves.summary("slot_1")
	assert_eq(info["status"], "ok")
	assert_eq(info["map"], "sandbox")
	assert_eq(saves.summary("slot_2")["status"], "empty")


func test_second_save_keeps_the_previous_one_as_backup() -> void:
	WorldState.set_flag("valley.first")
	saves.save_slot("slot_1")
	WorldState.set_flag("valley.second")
	saves.save_slot("slot_1")
	assert_true(saves.has_backup("slot_1"))
	var backup := saves.read_slot("slot_1", true)
	assert_true(backup.state.flags.has("valley.first"))
	assert_false(backup.state.flags.has("valley.second"))
	assert_true(saves.read_slot("slot_1").state.flags.has("valley.second"))


func test_broken_file_never_replaces_a_good_backup() -> void:
	WorldState.set_flag("valley.good")
	saves.save_slot("slot_2")
	saves.save_slot("slot_2")
	_write_raw("slot_2", "{ not json")
	assert_eq(saves.summary("slot_2")["status"], "broken")
	assert_eq(saves.read_slot("slot_2").error, "parse")
	saves.save_slot("slot_2")
	assert_true(saves.read_slot("slot_2", true).ok, "backup is still the good file")


func test_saving_is_refused_while_blocked_and_autosave_waits() -> void:
	saves.block(&"dialogue")
	assert_false(saves.can_save())
	assert_eq(saves.save_slot("slot_1"), ERR_BUSY)
	saves.request_autosave("quest:test")
	assert_true(saves.has_pending_autosave())
	assert_false(FileAccess.file_exists(saves.path_for("autosave")))
	saves.unblock(&"dialogue")
	assert_true(FileAccess.file_exists(saves.path_for("autosave")), "written after unblock")
	assert_false(saves.has_pending_autosave())


func test_unsaveable_scene_defers_autosave_until_next_area() -> void:
	context.saveable = false
	saves.request_autosave("quest:test")
	assert_true(saves.has_pending_autosave())
	assert_eq(saves.save_slot("slot_3"), ERR_BUSY)
	context.saveable = true
	saves.scene_entered("sandbox")
	assert_true(saves.read_slot("autosave").ok)


func test_scene_entered_after_load_returns_saved_position() -> void:
	saves._arrival = {"map": "sandbox", "position": Vector2(7, 9)}
	saves.loading = true
	var arrival := saves.scene_entered("sandbox")
	assert_eq(arrival.get("position"), Vector2(7, 9))
	assert_false(saves.loading)
	assert_false(FileAccess.file_exists(saves.path_for("autosave")), "no autosave on load")


func test_reading_missing_broken_and_foreign_files() -> void:
	WorldState.set_flag("test.running_game")
	assert_eq(saves.read_slot("slot_3").error, "missing")
	_write_raw("slot_3", "")
	assert_eq(saves.read_slot("slot_3").error, "parse")
	var state := GameState.new()
	state.player.map = "atlantis"
	_write_raw("slot_3", SaveCodec.encode(state))
	assert_eq(saves.read_slot("slot_3").error, "unknown_map")
	assert_eq(saves.load_slot("slot_3"), ERR_FILE_CORRUPT, "load refuses and changes nothing")
	assert_push_warning("load failed")
	assert_true(WorldState.has_flag("test.running_game"), "the running game is untouched")
	assert_false(saves.loading)
	assert_eq(saves.save_slot("slot_9"), ERR_INVALID_PARAMETER)
	assert_push_error("unknown slot")


func test_debug_slot_is_separate_from_player_slots() -> void:
	assert_eq(saves.save_slot(SaveService.DEBUG_SLOT), OK)
	assert_true(saves.read_slot(SaveService.DEBUG_SLOT).ok)
	assert_eq(saves.latest_slot(), "", "continue never picks the debug slot")


func test_latest_slot_is_the_newest_readable_one() -> void:
	var older := GameState.new()
	older.player.map = "sandbox"
	_write_raw("slot_1", SaveCodec.encode(older, "2026-10-01T10:00:00Z"))
	_write_raw("slot_2", SaveCodec.encode(older, "2026-10-02T10:00:00Z"))
	_write_raw("slot_3", "broken")
	assert_eq(saves.latest_slot(), "slot_2")


func test_reaching_reality_is_read_from_the_saves() -> void:
	assert_false(saves.reached_reality(), "no saves: still Elysia's title")
	assert_eq(saves.save_slot("slot_1"), OK)
	assert_false(saves.reached_reality(), "an Elysia save keeps the fake title")
	assert_eq(saves.summary("slot_1")["ui_mode"], GameState.UiMode.ELYSIA)
	WorldState.set_ui_mode(GameState.UiMode.REAL)
	assert_eq(saves.save_slot("slot_2"), OK)
	assert_true(saves.reached_reality(), "a save after the crossing shows REAL")


## A save of a bare state that has reached `chapter` ("" = none), stamped explicitly: saves written
## within one second tie in latest_slot(), so "the newest" is never left to the clock.
func _write_chapter(slot: String, saved_at: String, chapter := "") -> void:
	var written := GameState.new()
	written.player.map = "sandbox"
	if not chapter.is_empty():
		written.flags[Chapter.flag_for(chapter)] = true
	_write_raw(slot, SaveCodec.encode(written, saved_at))


func test_the_end_of_the_game_is_read_from_the_saves() -> void:
	assert_false(saves.slice_finished(), "no saves: nothing finished")
	_write_chapter("slot_1", "2026-10-01T10:00:00Z")
	assert_false(saves.summary("slot_1")["finished"])
	assert_false(saves.slice_finished())
	_write_chapter("slot_2", "2026-10-02T10:00:00Z", "slice")
	assert_false(saves.summary("slot_2")["finished"], "the end of Act II is not the end (ADR-070)")
	assert_false(saves.slice_finished())
	_write_chapter("slot_3", "2026-10-03T10:00:00Z", Chapter.LAST)
	assert_true(saves.summary("slot_3")["finished"])
	assert_true(saves.slice_finished(), "the newest save has reached the last chapter")


func test_the_frozen_ends_of_the_acts_say_whether_the_game_is_over() -> void:
	# real runs, not made-up chapters: the end of Act II goes on in the morning, the end of Act III
	# on the road west (ADR-070, ADR-071), the end of Act IV in the mountains (ADR-073), the end of
	# Act V in the day after (ADR-074), the end of Act VI on the way to the sea (ADR-075); the
	# build's last chapter is Act VII's (M1), so none of the frozen ends counts as the end of the
	# game
	var fixtures := "res://tests/fixtures/saves/"
	_write_raw("slot_1", FileAccess.get_file_as_string(fixtures + "v2_akt2_end.json"))
	assert_false(saves.summary("slot_1")["finished"], "the evening after the rift is not the end")
	assert_false(saves.slice_finished())
	_write_raw("slot_2", FileAccess.get_file_as_string(fixtures + "v2_akt3_end.json"))
	assert_false(saves.summary("slot_2")["finished"], "the way home is not the end any more")
	assert_false(saves.slice_finished(), "and the newer save of the two says nothing")
	# the end of Act IV is not the end any more: the way north into the mountains goes on (G1)
	_write_raw("slot_3", FileAccess.get_file_as_string(fixtures + "v2_akt4_end.json"))
	assert_false(saves.summary("slot_3")["finished"], "the act is over, the way goes on")
	assert_false(saves.slice_finished(), "and the newest save says nothing")
	# the end of Act V is not the end any more: the day after goes on (R1)
	_write_raw("slot_3", FileAccess.get_file_as_string(fixtures + "v2_akt5_end.json"))
	assert_false(saves.summary("slot_3")["finished"], "the mountains are climbed and left")
	assert_false(saves.slice_finished(), "and the newest save says nothing")
	# the end of Act VI is not the end any more: the day after goes on, to the sea (M1)
	_write_raw("slot_3", FileAccess.get_file_as_string(fixtures + "v2_akt6_end.json"))
	assert_false(saves.summary("slot_3")["finished"], "the way back is walked, the way goes on")
	assert_false(saves.slice_finished(), "and the newest save says nothing")
	# the end of the build is the mark of Act VII: the same end with the mark added is "finished"
	# (the frozen file stays as it is, the copy gets the flag)
	var ended: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(fixtures + "v2_akt6_end.json")
	)
	ended["world_state"]["flags"][Chapter.flag_for(Chapter.LAST)] = true
	_write_raw("slot_3", JSON.stringify(ended))
	assert_true(saves.summary("slot_3")["finished"], "the mark of Act VII is the end of the game")
	assert_true(saves.slice_finished(), "and the newest save says so")
	# the frozen end of Act VII (M10) is the end of the game as it is
	_write_raw("slot_3", FileAccess.get_file_as_string(fixtures + "v2_akt7_end.json"))
	assert_true(saves.summary("slot_3")["finished"], "the voyage is over, the game is told")


func test_the_closing_line_follows_the_newest_save_only() -> void:
	_write_chapter("slot_1", "2026-10-01T10:00:00Z", Chapter.LAST)
	_write_chapter("slot_2", "2026-10-02T10:00:00Z")
	assert_false(saves.slice_finished(), "a game begun after the end says nothing about it")
	_write_chapter("slot_3", "2026-10-03T10:00:00Z", Chapter.LAST)
	assert_true(saves.slice_finished())
	_write_raw("slot_3", "broken")
	assert_false(saves.slice_finished(), "a broken newest slot falls back to the one before it")


func test_a_quest_step_and_what_follows_are_saved_together() -> void:
	var writes: Array[String] = []
	saves.saved.connect(func(slot: String) -> void: writes.append(slot))
	WorldState.start_quest("side_sandbox_gate")
	WorldState.add_xp(100)
	assert_false(FileAccess.file_exists(saves.path_for("autosave")), "not in the middle of it")
	await wait_physics_frames(2)
	var slot := saves.read_slot("autosave")
	assert_true(slot.ok, "written at the end of the frame")
	assert_eq(slot.state.elysia.xp, WorldState.state.elysia.xp, "with the XP that came after")
	assert_eq(writes, ["autosave"] as Array[String], "once")
