class_name AppearanceMenu
extends MenuLayer
## "Neues Spiel", after the name: how the hero looks (Game Bible section 6; HeroLook). Four rows,
## the first one is the default and has the cursor. Emits `chosen` with the index. No wrong
## answer and nothing is said about the choice.

signal chosen(index: int)


func _ready() -> void:
	title_key = "LOOK_TITLE"
	panel_width = 240
	super()


func _build() -> void:
	for index in HeroLook.NAME_KEYS.size():
		list.add_action(HeroLook.NAME_KEYS[index], func() -> void: _pick(index))
	list.add_action("MENU_BACK", close)
	hint.text = tr("LOOK_HINT")


func _pick(index: int) -> void:
	close()
	chosen.emit(index)
