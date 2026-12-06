# R11 Tanz und Plan fürs Nichtstun (Akt VI)

<!-- Erzeugt mit `python3 tools/writing/readable.py`. Nicht von Hand ändern: Änderungen gehören in die .dialogue-Dateien. -->

Lesefassung: der Text in der Reihenfolge, in der das Spiel ihn zeigt. *Kursiv* ist Erzählung, **fett** sprechen die Figuren, ▸ sind deine Antworten. Eingerückt steht, was nur unter einer Bedingung oder nach einer Antwort kommt. Hinter jeder Zeile die ID in klein.

**So antwortest du:** je Szene (E3, T12 …) „OK“, „ändern: …“ oder „raus“. Was du nicht nennst, gilt als OK.


## tanz


### R11a-1 · `dance_floor`

- *Hier liegt kein Pflaster, sondern eine glatte Fläche, ein wenig heller als der Platz ringsum. Irgendwoher spielt die Musikerin das Lied, das sie immer spielt.* `[#draft]`  <sub>tz_1</sub>
*wenn* `elysia.danced`
  - *Das Lied beginnt nicht von vorn, es ist einfach da, wie beim letzten Mal.* `[#draft]`  <sub>tz_2</sub>
- ▸ **Tanzen.**
  - *Du stellst die Füße hin, wie man sie zum Tanzen hinstellt, und niemand sieht her.* `[#draft]`  <sub>tz_3</sub>
- ▸ **Weitergehen.**

### R11a-2 · `dance_after`

> --- Danach ---------------------------------------------------------------------------------------------------------------------
> Die Szene spielt es, wenn der Tanz zu Ende ist. Nichts ändert sich im Bild, und die Erzählung sagt es ohne Urteil.

- *Das Lied spielt weiter, wie es immer spielt. Niemand klatscht, und in der Ecke des Bildes rührt sich nichts.* `[#draft]`  <sub>tz_4</sub>
- *Du hast Staub an den Schuhen, den es hier nicht gibt.* `[#draft]`  <sub>tz_5</sub>

## plan


### R11b-1 · `plan_sit`

- *Du setzt dich auf den Teppich am Kamin. Am Werkbrett hebt der Antreiber den Kopf und sieht zum Blatt an der Wand.* `[#draft]`  <sub>pln_1</sub>
- **Antreiber:** Fünf Uhr. Eingetragen ist ein Gast. Anwesend. `[#draft]`  <sub>pln_2</sub>
- *Er legt den Hammer neben das Brett, genau parallel zur Kante, und lässt die Hand daneben liegen.* `[#draft]`  <sub>pln_3</sub>
- *Eine Weile geschieht nichts, und es geschieht sehr gründlich. Das Licht auf den Dielen wandert ein Stück weiter.* `[#draft]`  <sub>pln_4</sub>
- **Antreiber:** Das ist ein Posten. Ich hab ihn nicht eingeplant. `[#draft]`  <sub>pln_5</sub>
- *Er sagt nichts mehr. Als du später aufstehst, steht bei fünf Uhr ein Haken auf dem Blatt, nicht länger als die anderen.* `[#draft]`  <sub>pln_6</sub>

## heimkehr


### R8-7 · `plan_board_back`

> --- Das Blatt, danach -------------------------------------------------------------------------------------------------------------
> Die Karte (Zelle Y, talk_when mit elysia.left) zeigt statt plan_board (akt3/heimkehr.dialogue) diesen Cue: dasselbe Blatt mit dem roten Streifen, eine Zeile neu: der leere Nachmittag, den er eingetragen hat und der nichts enthält. Der Strich am Ende der
> Zeile ist nicht ausgewischt (sein Siegel). Für den Einsiedler steht sein Name bei "Besuch" (Akt III), für den Wirt der seine, mit der Dauer, die zu ihm passt; ohne beide steht noch "unangemeldet" da. Seit R11 (plan_sit, plan.dialogue) gibt es einen Kasten dafür, einen Posten fürs Nichtstun, den er nicht eingeplant hat (zweiter Teil des Cues, mit house.plan_done: der Strich wird ein Haken, und die Zeile mit dem Strich entfällt). Nur Dinge, nichts gezählt außer einer Uhrzeit.

- *Zwischen Regal und Fenster hängt das Blatt mit dem roten Streifen. Eine Zeile ist neu.* `[#draft]`  <sub>hk6_22</sub>
*wenn* `house.plan_done nicht`
  - *Um fünf Uhr steht nichts, nur der Strich am Ende der Zeile. Er ist nicht ausgewischt.* `[#draft]`  <sub>hk6_23</sub>
*wenn* `house.guest_hermit`
  - *Bei »Besuch« steht »Einsiedler«, und als Dauer »offen«.* `[#draft]`  <sub>hk6_26</sub>
*wenn* `house.guest_host`
  - *Bei »Besuch« steht jetzt »Gastwirt« dabei, und als Dauer »nichts mitgebracht«.* `[#draft]`  <sub>hk6_24</sub>
*sonst wenn* `house.guest_hermit nicht`
  - *Bei »Besuch« steht noch immer »unangemeldet«.* `[#draft]`  <sub>hk6_25</sub>
*wenn* `house.plan_done`
  - *Der Strich bei fünf Uhr ist ein Haken geworden, nicht länger als die anderen.* `[#draft]`  <sub>hk6_28</sub>
*sonst*
  - *Neben der Zeile für fünf Uhr hat der Antreiber mit dem Lineal einen Kasten gezogen und »Gast« darübergesetzt. Im Kasten steht nichts.* `[#draft]`  <sub>hk6_27</sub>
