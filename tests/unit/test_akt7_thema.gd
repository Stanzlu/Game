extends GutTest
## Act VII, M11: the main theme (docs/akt7/REGIONSBRIEFE.md, O14). Eight loops, theme_0 to theme_7:
## the more tunes the player has heard, the more voices play, in a fixed order, and none is ever
## missed. It plays on the boat and in the last scene of the act.


func before_each() -> void:
	WorldState.new_game()


func after_each() -> void:
	WorldState.new_game()


func _theme() -> String:
	return AudioDirector.theme_track(WorldState.has_flag)


func test_without_a_tune_the_theme_plays_with_its_carrier_alone() -> void:
	assert_eq(_theme(), "theme_0")


func test_every_person_with_a_tune_adds_one_voice_and_two_tunes_of_a_person_add_one() -> void:
	WorldState.set_flag("melody.child_hum")
	assert_eq(_theme(), "theme_1")
	WorldState.set_flag("melody.hermit_flute")
	assert_eq(_theme(), "theme_2")
	WorldState.set_flag("melody.lio_street")
	WorldState.set_flag("melody.lio_concert")
	assert_eq(_theme(), "theme_3", "the street and the concert are one voice: Lio")
	WorldState.set_flag("melody.mira_whistle")
	WorldState.set_flag("melody.tess_whistle")
	assert_eq(_theme(), "theme_4", "Mira and Tess whistle one voice")
	WorldState.set_flag("melody.machine_count")
	WorldState.set_flag("melody.elysia_home")
	WorldState.set_flag("melody.sea_song")
	assert_eq(_theme(), "theme_7", "all seven")


func test_no_other_melody_changes_the_theme() -> void:
	WorldState.set_flag("melody.house_hum")
	WorldState.set_flag("melody.some_other")
	assert_eq(_theme(), "theme_0", "only the tunes of the people on the way count")


func test_every_loop_is_a_track_with_a_file_that_loops() -> void:
	for voices in AudioDirector.THEME_VOICES.size() + 1:
		var track := "theme_%d" % voices
		assert_true(AudioDirector.is_track(track), track)
		var path := AudioDirector.track_path(track)
		assert_true(ResourceLoader.exists(path), path)
		var stream := load(path) as AudioStreamOggVorbis
		assert_not_null(stream, track)
		assert_true(stream.loop, "%s loops" % track)
		assert_almost_eq(stream.get_length(), 26.67, 0.1, "%s: eight bars at seventy-two" % track)
		assert_true(AudioDirector.TRACK_DB.has(track), "%s has its mix level" % track)


func test_the_theme_names_exactly_the_tunes_the_game_can_set() -> void:
	# a voice that waits for a flag nothing sets would never play: every name is a melody the
	# story or a scene sets (StoryLint reads the literals, this keeps the list honest)
	var sources := ""
	for dir: String in ["res://content/dialogue/", "res://world/"]:
		for file in _files(dir):
			sources += FileAccess.get_file_as_string(file)
	for flags: Array in AudioDirector.THEME_VOICES:
		var any := false
		for flag: String in flags:
			if sources.contains('"%s"' % flag):
				any = true
		assert_true(any, "somebody sets %s" % str(flags))


func _files(dir: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".gd") or name.ends_with(".dialogue"):
			found.append(dir + name)
	for sub in DirAccess.get_directories_at(dir):
		found.append_array(_files(dir + sub + "/"))
	return found
