# Architektur

Kurz und praktisch. Grundsätze: einfach, modular, datengetrieben, testbar, austauschbar.
Autoloads nur für echte Querschnittsaufgaben. Keine Questlogik in UI, kein Spielzustand im Rendering-Code.
Herleitung und Alternativen: [`PRE_IMPLEMENTATION_REVIEW.md`](PRE_IMPLEMENTATION_REVIEW.md), Abschnitt D.

Legende: ✅ vorhanden · 🔜 geplant (Phase)

## Verzeichnisse

```
core/        Querschnitt: Autoloads, Boot/Startmenü, Physik-Layer  ✅ · state/, save/, content/ (Phase 2) · util/, benchmark/ (Phase 3)
entities/    Player, NPC, Interaktion, Figuren-Sheets             ✅ Phase 1
world/       Karten, GameView, Props, FX, Shader, Szenen           ✅ Phase 1 · Look-Prototyp: Wetter, Licht, Himmel ✅
encounters/  eigenständige Encounter-Szenen                       ✅ antreiber/ (Grey-Box und Slice-Fassung)
ui/          Theme, Skins Elysia/Real, HUD, Dialogbox, Prompt, Menüs, Journal, Debug-Panel ✅
content/     Daten: locale/, dialogue/, maps/, quests/, items/     ✅
assets/      Placeholder-Grafik, -Audio, Schriften                ✅ fonts/, placeholder/, generated/ (ADR-017)
tests/       GUT-Unit-Tests und Fixtures                           ✅
tools/       Toolchain-, Export-, Capture-Skripte, Generatoren     ✅ art/, audio/ (ADR-017)
addons/      vendored: dialogue_manager, gut                       ✅
docs/        Dokumentation                                         ✅
```

## Autoloads

| Name | Datei | Aufgabe | Status |
|------|-------|---------|--------|
| `Log` | `core/log.gd` | strukturiertes Logging mit Kategorien und Levels; `--log-debug` in Release-Builds | ✅ |
| `DialogueManager` | `addons/dialogue_manager/dialogue_manager.gd` | Dialog-Runtime | ✅ (Addon) |
| `InputDevice` | `core/input_device.gd` | letztes Eingabegerät, Beschriftung von Actions und Ereignissen (`label_for`, `labels_for_kind`, `data_label`, `move_label`; Tasten deutsch, Trigger und Knöpfe je Pad), `labels_changed` und `observe` (ADR-048), Hotplug (letztes Pad weg: zurück auf Tasten) | ✅ |
| `Settings` | `core/settings.gd` | Einstellungen (JSON, ADR-018): Lautstärken, Text, Steuerung, Anzeige, Barrierefreiheit; `bindings` (`InputBindings`) hält die Tastenbelegung (ADR-048); Schreiben gesammelt je Frame (`request_save`, `flush`) | ✅ |
| `WorldState` | `core/world_state.gd` | typisierter Spielzustand (`GameState`), einzige Schreibstelle (ADR-019) | ✅ |
| `SaveSystem` | `core/save_system.gd` | JSON-Saves, Slots, Autosave, Sperren, Laden (ADR-021) | ✅ |
| `AudioDirector` | `core/audio_director.gd` | Musik-Tracks mit Überblendung, Ducking (Dialog: Musik −7 dB, Soundscape und Bett −3 dB; Belohnungen: Musik −3 dB für 1,2 s), Rasten der Tal-Musik (`TRACK_REST`), Bandstopp, Ambience (ADR-023); Menü-, Spiel- und Stimmklänge `ui()`, `sfx()`, `voice()` (ADR-027) | ✅ |
| `ScreenFade` | `core/screen_fade.gd` | schwarze (oder farbige) Abdeckung über Szenenwechsel (ADR-025); `is_fading_in()`: Menüs dürfen während der Aufblende öffnen | ✅ |
| `AppGuard` | `core/app_guard.gd` | Fenster schließen schreibt Autosave und Einstellungen, Fokusverlust öffnet das Pause-Menü oder hält den Baum an; Headless und Autopilot ignorieren den Fokus (ADR-047) | ✅ |

## Spielszenen

```
GameScene (world/game_scene.gd)          gemeinsame Komposition, Gruppe "save_context"
├─ GameView                              Welt im SubViewport, Kamera Weich/Pixelgenau (ADR-012), Zoom (ADR-045)
│  ├─ WorldViewport/World                MapView (Karte, Props), Player, FX, NPCs
│  └─ WorldDisplay                       Sprite, um Bruchteile verschoben
├─ PromptLayer (CanvasLayer 11)          Interaktions-Hinweis (GameScene.prompt), unter dem HUD
├─ Hud (CanvasLayer 12)                  Elysia: Level, XP, Gold, Quest, Popups · Real: leise Zeile
├─ DialogueBox (CanvasLayer 20)          Gruppe "dialogue_presenter", sperrt Speichern, Musik leiser
├─ Journal (MenuLayer 42)                J / Back; Quests, Menschen, Dinge
├─ InfoOverlay (CanvasLayer 30)          F3
├─ PauseMenu (MenuLayer 40)              Esc / Start
│  ├─ SettingsMenu (50)
│  ├─ SaveMenu (50)                      Speichern / Laden (Slot-Karten)
│  ├─ ControlsMenu (55)                  Tastenbelegung (MenuLayer, ADR-048)
│  │  └─ ControlsNotes (56)              Weitere Tasten (ScrollPage)
│  └─ ConfirmLeave                       Rückfrage beim Verlassen ohne Speichern
└─ DebugPanel (MenuLayer 60)             F4, nur Debug-Builds
```

- Die Szene liefert `SaveSystem` Ort und Speicherbarkeit (`is_saveable()`, `save_location()`), wendet
  Einstellungen an und setzt die Figur nach dem Laden an die gespeicherte Position. Beim Betreten ohne
  Laden fordert sie ein Autosave an. Encounter setzen `saveable = false`.
- Alle UI-Teile folgen dem UI-Modus über `UiSkin.attach` (ADR-024): Elysia golden und verziert,
  Real minimal. Szenen wählen Musik und Ambience über Exports (`music`, `ambience`, ADR-023).
- Menüs erben von `MenuLayer` (`ui/menus/menu_layer.gd`) und nutzen `OptionList`: Hoch/Runter mit
  Umbruch, Links/Rechts ändert Werte, Bestätigen mit Enter, Leertaste, E oder A, Zurück mit Esc oder B.
  Sie laufen auch bei pausiertem Baum. Listen scrollen nie seitwärts (`MenuLayer.keep_upright`), der
  Scrollbalken ist 3 UI-Pixel breit. Textseiten (`CreditsMenu`, `ControlsNotes`) erben von `ScrollPage`
  (`ui/menus/scroll_page.gd`): der Fokus zieht die Seite nicht nach unten, Hoch/Runter und der rechte Stick
  blättern. Gefüllte Slots sind zweizeilige Karten (`OptionList.add_card`, `SaveMenu.card_title` und
  `card_subtitle`), Lautstärkeregler stoppen an den Enden (`add_choice(..., clamped)`) und spielen auf
  Wunsch einen Probeklang (`preview`).
- Das Pause-Menü (`MenuLayer.can_pause`) öffnet auch im Gespräch, in Zwischensequenzen nur, solange
  `Cutscene.in_dialogue` wahr ist (`Cutscene.say()` setzt es; zeitgesteuerte Phasen bleiben gesperrt), und
  schon während einer Aufblende, nicht in Türblenden. Es hat acht Zeilen: Weiter, Journal, Speichern, Laden,
  Einstellungen, Tastenbelegung, Zum Startmenü, Spiel beenden. „Bewegungsgefühl“ und „Richtungen“
  stehen in den Einstellungen nur in Debug-Builds (Gruppe „Entwicklung“).
- Startmenü: Fortsetzen (neuester lesbarer Stand), Neues Spiel (Namenswahl `NameEntry`, dann Elysia; nach
  dem Ende des Spiels, `Chapter.LAST`, ohne Rückfrage, am Ende von Akt II und Akt III mit), Laden (nur mit Stand), Prototypen (Debug-Builds; in Release-Builds stattdessen
  der Leistungstest), Einstellungen, Mitwirkende (`CreditsMenu`, im Elysia-Titel „Die Helden hinter dem
  Helden“), Beenden. Die Fußzeile trägt den Tastenhinweis des benutzten Geräts und die Version. Unter dem
  Logo „Nach Elysia“ steht `END_OF_SLICE`, sobald der neueste lesbare Stand das letzte Kapitel trägt
  (`SaveSystem.slice_finished()`, liest `Chapter.LAST`; seit Akt III, W1, ist das Ende von Akt II nicht mehr das
  Ende: „Weiter“ beginnt den Morgen danach, ADR-070; seit Akt III, W6, setzt die Heimkehr im Haus `chapter.act3`, und das war bis Akt IV, S1, das Ende des Builds; seit S1 ist es `chapter.act4`, das Akt IV am Ende von S8 setzt, ADR-071; seit Akt V, G1, ist es `chapter.act5`, das G9 setzt, ADR-073; seit Akt VI, R1, ist es `chapter.act6`, das R8 setzt, ADR-074; seit Akt VII, M1, ist es `chapter.act7`, das M8 setzen wird, ADR-075). `--start=<schlüssel>` und
  `--continue` für Tests und Aufnahmen. Zwei Titel (ADR-030): „Elysia“, bis
  `SaveSystem.reached_reality()` wahr ist, danach „Nach Elysia“ (ADR-035); `--title=elysia|real`.

### Vertical Slice (Phase 4, ADR-037)

```
elysia  world/levels/slice/elysia.tscn   ElysiaScene: Erwachen, Schmetterlinge, Truhe; nach dem Fest: Wiederholung, Kind, Riss
tal     world/levels/slice/tal.tscn      TalScene: Ankunft, Miras Nein, Trittsteine, Abend, Ziege, Schluss
haus    world/levels/slice/haus.tscn     HausScene: kalter Kamin, Feuer, Miras Besuch, Katze
weg     encounters/antreiber/slice_antreiber.tscn   SliceAntreiber: der Weg zum Schuppen (ADR-038)
```

- Szenen-Skripte reagieren nur auf `WorldState` (Flags, Quests, Haus) und inszenieren: `Cutscene`
  (sperrt Spieler und Speichern, zeigt Cues nacheinander), Licht, Musik, Rückfälle gegen Festhängen.
  `Beat.mark(id)` loggt die Spielminute jedes Beats; `Chapter.mark(id)` setzt `chapter.<id>` (Slice und später die Akte, ADR-052).
- Erwachen (`ElysiaScene._wake`): weißes Licht (`ScreenFade.fade_out(0.0, WAKE_LIGHT)`, 0,4 s Halt, 2,6 s
  Aufblende), die Figur sitzt (`Player.sit_on`) und steht auf, die Begrüßerin (Cue `favor`) dreht sich zu
  ihr, `Hud.hold_back()` und `Hud.reveal_elysia()` bauen Level, XP und Gold nacheinander auf. Geladene
  Stände (`elysia.woke`) überspringen es.
- Ende (`TalScene._play_ending`): Cue `ending` (darin Miras Lesung der Wahl vom Feuer, `evening_values`), Kamera-Schwenk zu den Bergen (`MOUNTAIN_PAN_SECONDS` 4,0 s),
  Halt (2,5 s), Cue `ending_sea`, Halt (2,5 s), Kapitelmarken `chapter.act2` und `chapter.slice` (`Chapter.mark`, ein Block mit dem Speichern), Abblende (2,5 s),
  `TitleCard.play(self, "")` (nur das Logo, ohne Zeile; Bible §56), zurück ins Startmenü.
- `Cutscene.in_dialogue` ist der Vertrag mit `MenuLayer.can_pause`. `GuestWalker`
  (`world/levels/slice/guest_walker.gd`) ist ein Besucher, den ein Szenen-Skript von Hand führt (`appear`,
  `walk_to`, `sit_down`, `stand_up`, `vanish`): Miras Auftritt im Haus. `Fireplace` zündet in zwei Takten
  (`IGNITE_DELAY`, Aufflackern, Glut). `Decor` und `Pickup` nehmen das Karten-Param `"sound"` (SoundBank-
  Präfix, hörbar am Requisit), `NpcWalker` zusätzlich `"work_face"`.
- Karten: Requisiten mit `"if"`/`"unless"` erscheinen live (MapView); wer einen eigenen Abgang hat
  (`leave()`: das Kind verblasst, der Schmetterling blitzt auf), spielt ihn zu Ende. Was sich selbst
  entfernt hat (eingesammelt, gefangen), bleibt weg. `"sprite_when"` baut das Requisit mit dem neuen
  Bild neu auf (Licht, Form, Ebene, Spiegelzwilling). `door` (Tür oder Kartenrand mit `"auto"`),
  Spawn-Marker `spawn_<name>`, `SceneTravel.go()` blendet über und setzt die Figur vor dem Autosave an
  den Marker; während der Blende öffnet kein Pausenmenü. `blocker` sperrt Wege mit Erklärung, mit
  `"offset"` auch über Zellen mit anderen Requisiten (der Bach bis zu Miras Nein, die Haustür bis zu
  ihrem Besuch). `test_content` prüft, dass jedes gelesene Flag irgendwo gesetzt wird.
- Karten, Gespräche (Akt VI, R3): `NpcWalker` und `Decor` nehmen `"talk_when"` =
  `{<flag>: {"dialogue": <pfad>, "cue": <cue>}}`: das erste gesetzte Flag tauscht Pfad und Cue, wenn
  man das Ding anspricht (`Talk.pick`, also auch im laufenden Bild; ohne Flag bleibt alles, wie es
  war). Ein Eintrag kann mit `"and": "<flag>"` ein zweites Flag verlangen (R4: Bäckerin und Tafel
  erst nach dem Auftrag). `StoryLint` prüft die Cues und zählt die Flags als gelesen; an anderen
  Requisiten (Schild, Blocker, Tür) wirkt `"talk_when"` nicht.
- Stimme ohne Körper (Akt VI, R4): `VoiceLine` (`world/fx/voice_line.gd`) tippt eine Zeile in Spielzeit
  über das Bild (HUD-Ebene, nicht blockierend) und bricht mitten im Wort ab, wenn der Angesprochene
  weiter als `cut_distance` weggeht; `HallVoice` (`world/levels/akt6/hall_voice.gd`) ist der eine
  Auftritt des Richters in der Spiegelhalle.
- Der Tisch im Gasthaus (Akt VI, R5): `InnTable` (`world/levels/akt6/inn_table.gd`) fragt einmal je
  Sitzen (`stay`), setzt je Antwort `elysia.stay_N` und schließt das Bild in Schritten, solange die
  Spielerin sitzt (Muster der Hütte); Aufstehen gibt das Bild zurück.
- Das Aufstehen (Akt VI, R6): dieselbe `InnTable` merkt, wenn die Spielerin nach `elysia.stay_3` von der Bank
  aufsteht, und spielt einmal `stand_first` (`akt6/aufstehen.dialogue`: der Wirt fragt, lässt los, gibt die
  Suppe mit; `elysia.stood_up`, Quest `main_return_way` von `inn` auf `stand`, Beat `inn_stood`); der Wirt
  spricht danach `host_after` (`talk_when`).
- Der Ausgang (Akt VI, R7): `RiftSequence` kennt zwei Überquerungen: mit `elysia.returned` ist es die sanfte
  (`_let_go`: zwei Zwischensequenzen aus `akt6/ausgang.dialogue`, das Zählwerk lautlos Stück für Stück, die Musik
  läuft aus, nichts gekürzt), sonst der Sturz von Akt I; `ReturnBeat.leave_elysia` setzt `elysia.left` und rückt die
  Quest `main_return_way` auf `home`, `TalScene` spielt die Ankunft (`ReturnBeat`, Art `EXIT`, Beat `act6_exit`).
- Die Heimkehr (Akt VI, R8): `ReturnHomecoming` (`world/levels/akt6/return_homecoming.gd`) ist in der Stufe `home` der
  Phasenautomat des Hauses (Muster `MountainHomecoming`): das Haus, der Besuch des Wirts ohne Angebot (nur mit
  `elysia.stood_up`, `house.guest_host`, Zelle Φ), der Antreiber liest das Blatt, `melody.elysia_home` (`elysia_home_0`),
  Stufe `done`, `Chapter.mark("act6")` und Beat `act6_home` still in einem Block.
- Tanz und Plan (Akt VI, R11): `MarketDance` (`world/levels/akt6/market_dance.gd`, `MarktScene` hängt es mit
  `elysia.returned` an) dreht die Spielerin auf den zwei Marmorfeldern des Marktes in Vierteldrehungen und hüpft nur mit
  „Bildschirmwackeln“, wenn der Cue `dance_floor` den Wunsch `elysia.dance_asked` gesetzt hat; am Ende Facette
  `aliveness` und `elysia.danced`, kein Beat. `PlanHour` (`world/levels/akt6/plan_hour.gd`, `HausScene` hängt es an)
  spielt `plan_sit`, wenn sie sich bei offener Quest `side_house_plan` auf den Teppich am Kamin setzt (nach dem Gleiten
  zum Sitz); die Karte `markt` trägt den Boden der Felder gebacken, nichts sonst ist neu.
- Der Durchlauf (Akt VI, R9): `tools/autopilot/akt6_full.json` spielt den ganzen Akt von `v2_akt5_end` ohne
  Voreinstellung (Marken in `check.sh`, Messung `tools/writing/calibration_akt6.json`); sein letzter Autosave ist
  der eingefrorene Stand `tests/fixtures/saves/v2_akt6_end.json`, der seit Akt VII, M1, nicht mehr als Ende des Spiels zählt (`Chapter.LAST` ist `act7`).
- Die Küste (Akt VII, M1): Szene `kueste` (`KuesteScene`, Klasse M, 96 × 56; Karte `content/maps/kueste.txt`, Generator `tools/art/layout_akt7_maps.py`, Requisiten `tools/art/akt7_props.py` mit dem Präfix `ks_`); der Morgen danach ist `SeaBeat` (`world/levels/akt7/sea_beat.gd`, Phasenautomat in `_physics_process` wie `ReturnBeat`, `HausScene` und `TalScene` hängen ihn an, solange der Beat `act7_morning` fehlt); die Baker-Materialien `sand` und `sea` stehen in `tools/art/bake_ground.py`, die Oberfläche `sand` in `FootstepPlayer`.
- Neue Requisiten: `stepping_stone` (runde kippen, zurück ans Ufer), `golden_butterfly`, `goat`
  (`"perch"` hebt sie auf den Holzstapel), `fireplace`, `blocker`; `Talk` (Interaktionsfläche und
  Dialog über den Presenter); `ChildGuide` (NpcWalker, der vorausgeht, wartet und das Hauptmotiv summt).
- `NpcWalker`: `"pause": [min, max]` lässt Menschen an Wegpunkten verschieden lange verweilen (Mira),
  Elysianer laufen ohne Pause im Gleichtakt; `"face"` ist die Blickrichtung im Stand. `Decor` mit
  `"sit"` ist ein Sitzplatz (der Teppich am Kamin). Bringt die Geschichte ein Requisit während der
  Szene, bekommt es `"live": true` und darf auftreten (die Ziege erscheint mit Verzögerung).
- Tiefe nach ADR-042: `NpcWalker` mit `"sit": true` sitzt (Mira, der Antreiber); `Decor` mit
  `"lift"` zeichnet höher, als es sortiert (die Katze auf dem Schoß); `ItemDef.placeable` lässt ein
  normales Item ins Regal (der Stein). `AntreiberActor.trail`, `walk_to`, `sit_down` inszenieren ihn
  nach dem Schuppen (`TalScene`, `HausScene`). `AmbientLife`: Frösche kommen, wenn die Spielfigur
  still steht. `NameEntry` ist wiederverwendbar (`title_key`, `suggestions`) und benennt die Katze
  (`WorldState.cat_name`). Das Journal zeigt in der Wirklichkeit keine Häkchen und unter „Menschen“
  die Erinnerungen als Sätze (`MEMORY_<FIGUR>_<ID>`); `Journal.entry_parts` liefert Absätze
  (`text`, `open`, `done`; in Elysia ein Juwel vor offenen Zielen, `JournalMark`), `thing_parts` die Seite
  eines Gegenstands unter „Dinge“. Dialoge nutzen `=><` (Teilgespräch mit
  Rückkehr) und Antworten mit `[if … /]`, die nur erscheinen, wenn man das Erzählte erlebt hat (trifft die
  Bedingung nicht zu, fehlt die Antwort in der Liste: jede Gruppe braucht eine unbedingte Antwort). Die
  `DialogueBox` meldet `opened`, `finished` und `syllable(character)`; `NpcWalker`, `ChildGuide` und
  `AntreiberActor` wippen damit beim Sprechen.
- Autopilot: `"meet": "<cue>"` stellt die Figur neben die NPC mit diesem Cue, wo immer sie gerade ist.
- Autopilot v2 (ADR-065): `wait_for` hält die Skriptuhr an, bis ein Flag, Beat, eine Szene, Quest-Stufe oder das Ende eines Gesprächs da ist (ein Ablauf ist ein ERROR); Makros `talk`, `use`, `enter`; `{"relative": true}`; `quit`. `tools/autopilot/akt1_full.json` spielt Akt I ohne gesetztes Flag; `akt2_full.json` spielt Akt II aus dem Stand `tests/fixtures/saves/v2_akt1_end.json` (ADR-069; `check.sh`: Szene `@<stand>` kopiert ihn als Autosave und startet mit `--continue`).
- Der Riss gibt das Ziel samt Spawn weiter (`RiftSequence.spawn`), die Ankunft blendet langsam auf.
- Durchlauf ohne Hand: `tools/autopilot/slice_full.json` (Hauptmenü bis Titelkarte); Teilstrecken
  `slice_{elysia,tal,haus,weg,abend}.json`. Der Autopilot klickt Gespräche durch (`"dialogue"`) und
  setzt bei Bedarf Zustand (`"give"`, `"flag"`).

- Sandbox: `world/levels/sandbox.tscn` lädt `content/maps/sandbox.txt`.
- Antreiber: `encounters/antreiber/antreiber_encounter.gd` erbt von `GameScene` und baut endlose Segmente;
  Hooks (`segment_*`, `goal_scene`, `_configure_actor`, `_after_resolved`) für die Slice-Fassung.
- Kopplung ohne Event-Bus: Schilder und NPCs rufen die Gruppe `dialogue_presenter`, Hebel die Gruppe
  `link_<id>`. Zustandsänderungen laufen über `WorldState` und dessen typisierte Signale.
- Reine Logik ohne Knoten, voll getestet: `MovementModel`, `MapData`, `InteractionSelector`, `CameraMath`,
  `AntreiberModel`, `GameState`, `SaveCodec`, `ContentValidator`, `StateActions`.

## Zustandsmodell (ADR-019)

`WorldState` hält einen `GameState` (`core/state/game_state.gd`) aus typisierten Teilen statt einer losen
Flag-Sammlung: Flags (Namensraum-IDs wie `elysia.mirror_noticed`), Quests (Stufe, Verlauf, erledigte
Ziele; Ausgang aus der Endstufe), Beziehungen (Zustand `stranger/cautious/familiar/close/strained` plus
Erinnerungen), Facetten (im Slice nur Flags), Haus (Feuer, Kuriositäten-Plätze), Inventar, entdeckte Orte,
Spieler (Name, Preset, Szene, Position), UI-Modus (`ELYSIA`/`REAL`), Elysia-Werte (XP, Gold; Level aus XP)
und Spielzeit. Änderungen nur über `WorldState`-Methoden; sie prüfen gegen `ContentDB`, loggen unter
`WORLD_STATE`/`QUEST` und senden typisierte Signale (`flag_changed`, `quest_changed`,
`relationship_changed`, `inventory_changed`, `ui_mode_changed`, …). Dialoge benutzen dieselben Methoden.

```
Inhalt (.tres, .dialogue, .txt) ──► ContentDB / ContentValidator
                                         │
Dialoge, Hebel, Zonen, Debug ──► WorldState ──► GameState ──► SaveCodec ──► SaveSystem ──► user://saves
                                         │ Signale
                         Journal, Autosave, (später HUD)
```

## Content-Formate

| Inhalt | Format | Status |
|--------|--------|--------|
| UI-Texte | CSV → Godot-Translation, Zugriff nur über `tr()` | ✅ |
| Dialoge | Dialogue-Manager-Dateien `.dialogue` mit statischen Zeilen-IDs (ADR-020) | ✅ · echte Inhalte 🔜 Phase 4 |
| Quests, Items, Kuriositäten | typisierte `.tres`-Ressourcen (`QuestDef`, `ItemDef`) mit Validator | ✅ |
| Maps | Textkarten mit globaler und lokaler Legende, `[meta]` für gebackene Böden (ADR-004, ADR-013, ADR-017) | ✅ |
| Prop-Grafik | `assets/generated/props/catalog.json` (Anker, Kollision, Wind, Licht), erzeugt von `tools/art/make_sprites.py` | ✅ Look-Prototyp |
| Einstellungen | `user://settings.json` (ADR-018) | ✅ |
| Spielstände | JSON (ADR-008, ADR-021, `SAVE_FORMAT.md`) | ✅ |

## Darstellung

640×360 Basisauflösung, Integer-Scaling, Nearest-Filter. Die Welt rendert pixelgenau im SubViewport
der `GameView`, die UI in Fensterauflösung (ADR-012). Szenen haben `view_zoom` (Vorgabe 1,25, ADR-045; das Haus 1,5 als Ausnahme für Innenräume; die Hütte des Einsiedlers ändert den Zoom beim Bleiben mit `GameView.zoom_to` in einem Schritt, ADR-070 O6): Der
Welt-Viewport schrumpft auf `view_size` = 640×360 / Zoom, das Anzeige-Sprite wächst um den Zoom, und
bei nicht ganzzahligem Zoom tastet `sharp_display.gdshader` bzw. `grade.gdshader` scharf ab
(`sharp_sample.gdshaderinc`). Welt nach UI rechnet `GameView.world_to_ui` um (zieht den Bruchteil der weichen Kamera ab, `camera_remainder`); der Interaktions-Hinweis nutzt es in einer eigenen CanvasLayer. Theme in
`ui/theme/base_theme.tres` (ADR-026): Grundschrift Jersey 10 in 19 px, `TitleLabel`/`SubtitleLabel` in
Jersey 15 (27 px), `SmallLabel`/`HintLabel`/`PromptText` in Tiny5 (8 px), dazu `MutedLabel`,
`MenuEntry`, `MenuCursor`, `DialogueNamePlate`, `PromptPanel`/`PromptKey`, `TitleMenuPanel`.
Die Skins Elysia und Real überschreiben nur Farben und Rahmen; der dritte, „persönlich“ (`personal_skin.tres`, ADR-072), ist ab `chapter.act4` der Anblick der Wirklichkeit (Patrick Hand, `UiSkin.theme_for`, nichts gespeichert) und nennt die Klein- und Titelschrift selbst, weil der Standardfont einer Skin dem Typ der Basis vorgeht. `TextSize` (`ui/theme/text_size.gd`)
schaltet für „Große Schrift“ die Schriftgrößen aller gemeinsamen Themes um (ADR-033). `MenuLayer` legt einen weichgezeichneten
Hintergrund (`menu_backdrop.gdshader`) unter das Panel; `OptionList` führt einen `MenuCursor` mit und
spielt die Menüklänge. Entwickler-Panels nutzen `compact_theme.tres`. Renderer: Compatibility
(OpenGL 3) auf allen Plattformen (ADR-022).

**Startmenü:** `core/boot/boot.tscn` mit `TitleBackground` (`ui/title/`) in zwei Stimmungen: Elysia
(symmetrische Insel, Zwillings-Wasserfälle, Vögel im exakten Takt) oder REAL (Abendtal mit Wind,
Laterne, Sternen). Prototyp-Szenen, Leistungstest, Titelkarte (`TitleCard`) und Titelwechsel im
Untermenü `PrototypeMenu`.

**HUD (`ui/hud/hud.gd`):** Elysia mit `XpBar`, hochzählendem Gold mit fliegenden Münzen, Level-up
(Strahlen, Funken, Aufblitzen), Beute-Karte mit Icon (`ItemDef.icon()`) und `fancy_text.gdshader`;
Real mit einer leisen Zeile. Für beide: Ortsname beim Betreten (`show_area`) und „Gespeichert“. Flags mit dem Präfix `fragment.` zeigen eine leise Bildkarte
(`_fragment_card`: 64-Pixel-Bild aus `assets/generated/fragments`, „Etwas fällt dir ein.“, kein Klang, kein Zähler; A8, ADR-063). In der Wirklichkeit liegt das Popup im unsichtbaren Elysia-Teil: die Erzählzeilen tragen das Fragment. Von den 24 Fragmenten sind sechs Bilder des Kindes und 18 Spuren der Welt (ADR-067 Nachtrag); `Collection.fragments()` zählt beide.

**Look-Prototyp (ADR-017, `docs/ART_DIRECTION.md`):** `LookScene` (`world/levels/look_scene.gd`) erweitert
`GameScene` um Atmosphäre. Ebenen in der Welt: Himmel `SkyLayer` (z −20) → gebackener Boden mit
`ground.gdshader` (z −10, Wasser, Regenringe, Wolkenschatten) → flache Deko (z −5) → nach Fußlinie
sortierte Figuren und Props (`decor.gd`, Wind über `wind_sway.gdshader`, Lichter, Rauch) → Partikel
(z 30). Tiefen-Bogen (ADR-043, Gruppe „Depth“ der `LookScene`): `Backdrop` (`world/fx/backdrop.gd`,
z −20) malt Himmel und Bergketten über der Karte und erweitert die Kamera-Grenzen nach oben; davor
liegt die gebackene Baumgrenze (`[meta] treeline`, Sprite `Treeline`, z −9, 64 px über den Kartenrand mit
Waldreihen in die Tiefe, ADR-045);
`depth_haze`/`haze_color` im Grade-Shader
folgen dem `DayLight`, das auch `Backdrop.clear` (Nebel) blendet; `display.parallax` schaltet die
Parallaxe ab. Regen liegt in einer eigenen `CanvasLayer` im SubViewport, damit `CanvasModulate` ihn nicht
abdunkelt. Die Farbstimmung (`grade.gdshader`: Bloom, Sättigung, Kontrast, Tönung, Vignette) sitzt auf
dem Anzeige-Sprite der `GameView` und wirkt auf das fertige Weltbild. `MapView` streut zusätzlich
Kleinvegetation nach `[meta]`-Regeln (`world/map/scatter.gd`, rein und getestet) und hängt Props und
NPCs nahe am Wasser eine Spiegelung an (`reflection.gdshader`, maskiert mit der Wassermaske). Den Player
spiegelt nur eine Szene mit `reflect_player` (Tal und Wald, auch in Pfützen), Elysia nie. `AmbientLife`
(`world/fx/ambient_life.gd`) bewegt Vögel, Fische, Koi und Libellen; mit `perfect_loops` (Elysia)
ohne Zufall und gespiegelt an der Achse aus `[meta] symmetry`, die auch Boden, Streu, Requisiten und
Wind (`wind_sway.gdshader`, `mirror_x`) spiegelt (ADR-031).
`PropCatalog` gibt die Grafiken als Ausschnitte eines Atlas je Stil aus (ADR-028); Shader rechnen
deshalb nicht mit `UV` als 0..1 der Figur.

## Eingabe

Nur Actions (ADR-011); die Standardbelegung steht in `project.godot`, Tests in
`tests/unit/test_project_settings.gd`. Der Spieler kann neun Actions umbelegen (ADR-048, Seite
„Tastenbelegung“); die Tabelle zeigt den Standard.

| Action | Tastatur | Controller |
|--------|----------|------------|
| `move_up/down/left/right` | WASD, Pfeiltasten | linker Stick, D-Pad (immer fest) |
| `interact` | E, Leertaste, Enter (fest) | A / Kreuz (fest) |
| `cancel` | Esc (fest), Backspace | B / Kreis |
| `sprint` | Shift | X / Quadrat, rechter Trigger |
| `menu` | Esc (fest), Tab | Start (fest) |
| `journal` | J | Back / Select |
| `scroll_up/scroll_down` | Bild auf / Bild ab | rechter Stick (vertikal), nicht umbelegbar |
| `debug_overlay` | F3 | – (nur Dev-Builds), nicht umbelegbar |
| `debug_panel` | F4 | – (nur Debug-Builds), nicht umbelegbar |

In Menüs bestätigen `ui_accept` (Enter, Num-Enter, Leertaste) und `interact` (E; am Controller A) gleichermaßen;
`ui_accept` hat keinen Pad-Knopf, A bestätigt nur über `interact`.

**Umbelegen (ADR-048):**

- Kern ohne Szene: `core/binding_codec.gd` (`BindingCodec`: Ereignis ↔ `{"type": ...}`, streng, nie geklemmt),
  `core/input_bindings.gd` (`InputBindings`, als `Settings.bindings`: Felder, feste Ereignisse, Regeln,
  Konflikte, Abgleich mit der `InputMap`, Laden und Schreiben) und `core/binding_capture.gd` (`BindingCapture`:
  Erfassung einer Taste als Zustandsmaschine; Entf und Y leeren das Feld, Esc und Start brechen ab). Die
  Standardwerte liest `InputBindings` aus `ProjectSettings`.
- Modell: je Aktion und Gerät feste Ereignisse (Esc, Enter, Start, A auf `interact`, Stick und Steuerkreuz für
  das Gehen) und bis zu zwei Felder; es bleibt immer mindestens eine Belegung, eine Taste gehört je Gerät einer
  Aktion. Reserviert sind Esc, Enter, Entf, Bild auf/ab, F3/F4, Pfeile und WASD (nur Gehen), Leertaste (`interact`,
  `sprint`), Tab (`menu`, `sprint`), am Controller A, Y, Start, Steuerkreuz; nie belegbar Alt, Meta, Sticks,
  Feststelltasten und Sondertasten, Trigger nur für `sprint`. Konflikte: tauschen, übernehmen oder erklären.
- Datei: `settings.json` Version 2 (`docs/SAVE_FORMAT.md`); ein Gerät gilt als überschrieben, wenn die Liste
  Ereignisse dieses Geräts enthält; feste Ereignisse und beide Geräte werden mitgeschrieben, Aktionen ohne
  Änderung nie.
- Signale: `InputBindings.changed(actions)` (die `InputMap` hält die neuen Ereignisse schon),
  `Settings.bindings_changed(actions)` und `InputDevice.labels_changed` (Hinweise mit Tastennamen
  aktualisieren sich: Interaktions-Hinweis, Fußzeile des Startmenüs, Hinweis des Pause-Menüs, die Seite).
  `Settings.changed(key)` bleibt den Werten vorbehalten.
- Oberfläche: `ui/menus/controls_menu.gd` (`ControlsMenu`, `MenuLayer`; fängt Tasten in `_input` ab, solange eine
  Erfassung wartet), `ui/menus/binding_row.gd` (`BindingRow`: Zeile mit Namen, festen Tasten und zwei Feldern),
  `ui/menus/controls_notes.gd` (`ControlsNotes`, `ScrollPage`: „Weitere Tasten“). Theme-Typen `BindCell*` und
  `BindFixed` in `base_theme.tres` und beiden Skins. `ConfirmMenu.ask_text` fragt mit fertigem Text. Die Seiten,
  die ein Menü öffnet, hängt `MenuLayer.stack` an; folgt es der Welt nicht (Startmenü), bekommen sie dessen Theme.
- Autopilot: `"key": ["F"]` und `"pad": [3]` senden echte Tasten und Knöpfe (`tools/autopilot/controls_rebind.json`,
  `controls_pad.json`).

## Audio

Busse `Master`, `Music`, `Ambience`, `SFX`, `UI`, `Voice` (alle → Master) in `default_bus_layout.tres`.
`AudioDirector` spielt die Musik-Loops (`assets/generated/music/`, `tools/audio/make_music.py`) auf `Music`
und die Ambience-Loops auf `Ambience`, je mit zwei Spielern zum Überblenden. Musik: Elysia, Tal (Abend),
Nachtwald, Antreiber, Stille. Elysias Loop schrumpft nach Spielzeit und Fortschritt (`ELYSIA_STAGES`,
Wechsel am Loop-Ende, ADR-032). Während Dialogen −7 dB. Der Brunnen hat einen positionalen Wasser-Loop,
der Riss ein Brummen. Effekte aus `assets/generated/sfx/` (`tools/audio/make_sfx.py`, ADR-027) laufen
über je sechs Spieler pro Bus: `ui()` wählt das Klangset nach UI-Modus, `voice()` die Stimme aus
`content/dialogue/voices.json`.

Die Mischung wird gemessen, nicht gehört (ADR-047): Effekte sind nach Lautheit je Gruppe normiert
(`tools/audio/loudness.py`, K-gewichtet, Gruppenziele in `make_sfx.GROUPS` und `make_slice_sfx.GROUPS`).
`tools/audio/check_levels.py` prüft Dateien, Schritte (`FootstepPlayer.SURFACE_DB`), Orte
(`content/audio/*.tres` bei ihrem Ambience-Pegel) und Klangklassen über dem Bett und vergleicht die
Aufrufgains in den Skripten mit seiner Tabelle `CLASSES` (Abweichungen meldet er als „note:“); er läuft als
Schritt „audio levels“ in `tools/check.sh`. `tools/audio/measure.sh` nimmt das Spiel mit Ton auf (Xvfb,
Movie-Writer) und gibt die Lautheit je Sekunde aus (`timeline.py`; `bed_probe.gd` spielt die sechs
Soundscapes nacheinander). Headless-Läufe rücken das Audio nicht vor: Musikpausen und Loop-Wechsel zeigt
nur eine Aufnahme. Positionsklänge (`SoundBank.play_at`) tragen 360 px; auf Karten mit `[meta] style =
"tal"` setzt `MapView` Bach-Emitter aus der Wassermaske. Schritte anderer Figuren erzeugt `NpcSteps`
(`entities/character/npc_steps.gd`, 6 dB unter dem Spieler, Elysianer stumm).

## Übergang und Licht (ADR-025)

- `RiftSequence` (`world/fx/rift_sequence.gd`) inszeniert den ersten Übertritt; der Riss
  (`world/props/rift.tscn`) startet sie (Schritt zum Riss, Anschwellen, Einfrieren des Weltbilds bei jedem Verlust eines HUD-Teils). Danach UI-Modus REAL, Inventar Stein und Samen, Tal.
- `DayLight` (`world/fx/day_light.gd`) in `LookScene` (`day_preset`): Regentag, Abend, Nacht, Morgen (Akt III).
  Die Bank im Tal (`pass_time`) und das Debug-Panel schalten weiter.
- Elysia-Objekte: Truhe (`chest.tscn`), Aufheben (`pickup.tscn`), Lob mit XP über Dialog-Mutationen.
- Während der Sequenz ist sie in der Gruppe `cutscene`: Pause-Menü und Tagebuch bleiben zu
  (`MenuLayer.any_open`), Speichern ist gesperrt und wird beim vorzeitigen Verlassen freigegeben.
- Wartezeiten in Szenenknoten laufen über `NodeTimer.after(owner, s)` statt
  `get_tree().create_timer()`: Der Timer stirbt mit seinem Besitzer, nichts läuft auf gelöschten Knoten weiter.

## Leistungstest

`core/benchmark/`: Startmenü „Leistungstest“ oder `--benchmark` (`=quick` für Smoke-Runs) fährt Elysia,
Tal und Wald je 12 s mit Bewegung ab und misst Frame-Zeiten (`FrameStats`). Bericht in
`benchmark.txt` im Nutzerordner, Ergebnis im Startmenü. Speichern ist dabei gesperrt.

## Build und Prüfung

- `tools/check.sh`: gdlint, gdformat, Pegel-Check (`audio levels`, braucht numpy, sonst „SKIPPED“), Import,
  Headless-Smoke-Runs (Menü, jede Szene, `--continue`, Leistungstest), der ganze Slice per Autopilot, GUT
  (`--fixed-fps 60`, ADR-051; `GUT_FIXED_FPS=0` für Echtzeit). Am Ende steht die Zeit je Schritt, nach GUT die
  langsamsten Testdateien (`tools/gut_times.py`); `tools/adr_index.py --check` hält den Index von `DECISIONS.md` aktuell.
  Gesamtzeit rund 3 Minuten (vorher 12). Dazu der Schritt „map stamps“ (`tools/art/map_stamp.py`, Stempel je gebackener
  Karte, ADR-052). Querprüfungen über Karten, Skripte, Dialoge und Quests: `StoryLint` (`core/content/story_lint.gd`, in GUT); Karten selbst
  (Spawn, Erreichbarkeit, feste Zellen, Spiegelsymmetrie): `MapLint` (`core/content/map_lint.gd`, ADR-055; Übersichtsbild mit
  `tools/art/map_overview.py`). Elysias Uhr und Stufen: `ElysiaDirector` (`world/elysia_director.gd`), Sammelstücke: `Collection`
  (`core/slice/collection.gd`), Smoke- und Leistungstestliste: `SceneRegistry.SMOKE`/`BENCHMARK`, Spielzeitmodell:
  `tools/writing/calibrate.py` (`docs/KALIBRIERUNG.md`).
  Automatische Läufe nutzen eigene Profile (`--profile=smoke`), nie die Spielstände des Spielers; das
  letzte `--profile` gewinnt.
- `tools/export.sh windows|macos|linux`: Export mit Build-Stempel (Commit, Datum).
- `tools/smoke_export.sh`: startet den exportierten Linux-Build, prüft Boot, Stempel, jede Szene,
  vorhandene Quests und Items sowie das Laden eines Spielstands.
- `tools/capture.sh`: rendert Frames per Xvfb + OpenGL3 zur Sichtprüfung; Startargumente werden durchgereicht.
  Jede Aufnahme bekommt ein Profil `capture_<pid>`, das danach gelöscht wird.
- `tools/autopilot/`: zeitgesteuerte Eingaben für Aufnahmen (nur Debug-Builds).
- `tools/placeholders/make_placeholders.py`: erzeugt die Grey-Box-Assets (ADR-014).
- `tools/audio/make_music.py`, `tools/art/make_ui.py`: Musik-Loops, UI-Rahmen, Truhe, Stein, Riss.
- `tools/audio/check_levels.py`, `loudness.py`, `timeline.py`, `measure.sh`, `bed_probe.gd`: Lautheit messen
  und prüfen (siehe Audio).
- `tools/release.sh` legt Lizenztexte (Ordner `Lizenzen`) in jedes Zip.
- CI: `.github/workflows/ci.yml` (ADR-009).
