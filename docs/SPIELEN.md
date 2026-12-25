# Das Spiel auf dem Mac spielen

Kurzanleitung für den Durchlauf. Alles ist kostenlos, du brauchst nur ein GitHub-Konto mit Zugriff auf `Stanzlu/Game`.

1. **Herunterladen:** Öffne <https://github.com/Stanzlu/Game/releases> und lade beim neuesten Eintrag
   (`Playtest v0.9.0`, steht evtl. als „Draft“ oben) die Datei **`REAL-v0.9.0-macos.zip`** herunter.
   Gibt es den Eintrag nicht: **Actions → CI → Run workflow** (Branch `main`, Häkchen bei „Playtest-Release als
   Entwurf anlegen“), nach rund 15 Minuten erscheint er unter Releases.
2. **Entpacken:** Doppelklick auf die ZIP-Datei im Ordner „Downloads“. Darin liegt `REAL.zip`; auch die
   entpacken. Heraus kommt **`REAL.app`**. Ziehe sie, wohin du magst (z. B. auf den Schreibtisch).
3. **Starten:** Rechtsklick auf `REAL.app` → **Öffnen** → noch einmal **Öffnen**. Die App ist nicht signiert,
   deshalb warnt macOS beim ersten Mal.
4. **Wenn macOS trotzdem blockiert:** **Systemeinstellungen → Datenschutz & Sicherheit** ganz nach unten
   scrollen → **Dennoch öffnen**. Oder im Terminal: `xattr -dr com.apple.quarantine ~/Desktop/REAL.app`
   (Pfad anpassen).
5. **Spielen:** Im Startmenü **Neues Spiel**. Esc öffnet das Pause-Menü, J das Journal; Tasten lassen sich unter
   Einstellungen → Steuerung umbelegen. Wenn es ruckelt: Einstellungen → Anzeige → Bildsynchronisierung aus.
   Der Spielstand speichert selbst (`~/Library/Application Support/REAL/`).

Fehlerbericht: mit `REAL.app/Contents/MacOS/REAL -- --log-debug` starten; die Logs liegen in
`~/Library/Application Support/REAL/logs/`. Mehr: `docs/PLAYTEST.md`.
