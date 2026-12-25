class_name MelodyMenu
extends MenuLayer
## The melodies at home (Game Bible section 31: "Können zuhause gehört werden"; Nachspiel): one row
## for every tune the player has heard on the way, in the order of the journey. A row plays the
## tune once and the menu stays open, so one can listen to the next. No count, no gaps shown: a tune
## that was never heard is not listed. The sounds are the ones the scenes play.

## Flag, sound name (as AudioDirector.sfx takes it), translation key of the row, in journey order.
const TUNES: Array[Dictionary] = [
	{"flag": "melody.child_hum", "sound": "child_hum", "key": "MELODY_CHILD_HUM"},
	{"flag": "melody.house_hum", "sound": "house_hum", "key": "MELODY_HOUSE_HUM"},
	{"flag": "melody.hermit_flute", "sound": "hermit_flute", "key": "MELODY_HERMIT_FLUTE"},
	{"flag": "melody.lio_street", "sound": "lio_street", "key": "MELODY_LIO_STREET"},
	{"flag": "melody.lio_concert", "sound": "lio_concert", "key": "MELODY_LIO_CONCERT"},
	{"flag": "melody.tess_whistle", "sound": "tess_whistle", "key": "MELODY_TESS_WHISTLE"},
	{"flag": "melody.machine_count", "sound": "machine_count", "key": "MELODY_MACHINE_COUNT"},
	{"flag": "melody.elysia_home", "sound": "elysia_home", "key": "MELODY_ELYSIA_HOME"},
	{"flag": "melody.mira_whistle", "sound": "mira_whistle", "key": "MELODY_MIRA_WHISTLE"},
	{"flag": "melody.sea_song", "sound": "sea_song", "key": "MELODY_SEA_SONG"},
	# the twelfth: the main theme, in as many voices as tunes were heard (music, so no sound name)
	{"flag": "melody.main_theme", "sound": "", "key": "MELODY_MAIN_THEME"},
]

## The music that played when the menu opened, put back when the last tune was a theme.
var _resume := ""
var _theme_played := false


## The tunes the player can play now, in order.
static func heard() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for tune in TUNES:
		if WorldState.has_flag(str(tune["flag"])):
			found.append(tune)
	return found


func _ready() -> void:
	title_key = "MELODY_TITLE"
	panel_width = 260
	super()
	closed.connect(_on_closed)


func _build() -> void:
	for tune in heard():
		var sound := str(tune["sound"])
		if sound.is_empty():
			list.add_action(str(tune["key"]), _play_theme)
		else:
			list.add_action(str(tune["key"]), func() -> void: AudioDirector.sfx(sound, -2.0, 1.0))
	list.add_action("MENU_BACK", close)


func _play_theme() -> void:
	if not _theme_played:
		_resume = AudioDirector.current
		_theme_played = true
	AudioDirector.play_music(AudioDirector.theme_track(WorldState.has_flag), 1.5)


func _on_closed() -> void:
	if _theme_played:
		AudioDirector.play_music(_resume, 2.0)
