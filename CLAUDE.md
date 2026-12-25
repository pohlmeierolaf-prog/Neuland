# Neuland – Projektnotizen für Claude

Gemütliches Aufbau-Strategiespiel (Godot 4.4.1, GDScript) im Stil klassischer Siedlungs-Wuselspiele, mit Forschung.
Sprache im Spiel und in der Doku: Deutsch. Eigenes Spiel – keine Namen, Figuren, Grafiken oder Welten aus bestehenden Spielen.

## Design-Entscheidungen
- Schräge Ansicht von oben (Rauten-Kacheln 32×16), Karte frei verschiebbar/zoombar. Basisauflösung 640×360, Querformat.
- Sichtbare Träger tragen jede Ware über Wege. Gebäude: klein (1 Kachel) oder groß (2×2), Fahne/Tür eine Kachel darunter (`World.door`).
- Ein Volk für alle; Spieler und Computer-Gegner unterscheiden sich nur in der Farbe (`Data.TEAM_COLORS`).
- Kampf: Kasernen → Soldaten, Wachtürme erweitern Gebiet, gegnerische Türme erobern. Gegner: Computer-Volk.
- Forschung: 4 Epochen (Holz, Stein, Eisen, Dampf), ~20 Techniken, Gebäude-Aufwertungen.
- Lange Partien (mehrere Stunden) → Speichern wichtig.
- Ziel: Browser (GitHub Pages, Single-Thread-Web-Export). Android später aus demselben Code.

## Meilensteine
1. ✅ Karte (Zufallsgelände mit Wasser, Sand, Wiese, Berg, Wald, Felsen), Kamera (ziehen, Rad/Pinch-Zoom, WASD),
   Gebiet mit Grenzsteinen, Gebäude setzen (Bauplatz-Marker), Wege (A*), Abreißen, Baustellen wachsen bei Wegverbindung, Web-Deploy
2. ✅ Siedler-Vorrat (`World.settlers`), Träger holen Material vom nächsten Lager (BFS übers Wegenetz, `path_from_storage`),
   Bauarbeiter läuft zur Baustelle, Bau erst bei vollständigem Material; Lagerhaus, Wohnhaus (+6 Siedler)
3. ✅ Produktionsketten (`production.gd`): Sammler (Holzfäller, Förster, Steinbruch, Fischer, Bauernhof mit Feldern) und
   Werkstätten (Sägewerk, Mühle, Bäckerei, Werkzeugmacher). Arbeiter brauchen Werkzeug, Wohnhaus braucht Nahrung.
   Alles läuft übers Lager: Abholer holen Waren an der Fahne, Träger liefern Rohstoffe (max. 2 je Sorte). Vollbild-Knopf.
4. ✅ Forschung (`Data.TECHS`, 20 Techniken in 4 Epochen, `World.research`), Wissen aus dem Gelehrtenhaus, Gebäude mit
   `"tech"` gesperrt, Boni (`World.bonus`, `work_speed`), Ausbau Stufe 2/3 (`Data.UPGRADES`, `Art.level` färbt Häuser),
   Eisenzeit: Erz-/Kohlemine am Berg, Schmelzhütte → Eisen
5. ✅ Militär (Abschnitt „Militär“ in `world.gd`): Soldaten-Vorrat `World.soldiers`, Besatzung `b.soldiers` (Türme
   halten nur besetzt Land), `troops` laufen querfeldein, Zweikämpfe an der Tür (`_fight`, Stärke `strength()`),
   Eroberung `_capture`, Land je Team (`land` 1 = Spieler, 2 = Feind), zivile Gebäude in fremdem Land brennen ab.
   Kaserne + Waffenschmied (Befestigung), Festung (Kriegskunst). Feind (Team 1) wird bei der Kartenerzeugung gesetzt (passiv).
6. ✅ Computer-Gegner (`ai.gd`): eigene vereinfachte Wirtschaft (Betriebe liefern direkt ins KI-Lager, langsamer),
   Bauplan `PLAN`, Forschung `RESEARCH`, Türme Richtung Spieler, Angriff nach 10 min Schonzeit bei Überlegenheit.
   Burg-Soldaten greifen bis 28 Felder an (`HQ_RANGE`), Türme 16. Fällt eine Burg: `game_ended` → Sieg/Niederlage-Fenster.
7. ✅ Speichern (`save_game.gd`, JSON in `user://spielstand.json` = IndexedDB im Browser; jeder Wert geprüft,
   Karte aus `map_seed` neu erzeugt, laufende Träger/Soldaten beim Speichern heimgeschickt; Autosave 60 s + Fokusverlust),
   Titelbildschirm Weiterspielen/Neues Spiel (Zufallskarte), Ziele (`goals.gd`, 10 Stück mit Belohnung), Tempo 1–3×.
   Bei Speicher-Änderungen `SaveGame.VERSION` erhöhen.

## Sicherheit
- Workflow: Godot-Downloads per SHA-512 geprüft, Schreibrechte nur im Deploy-Job.
- Speichern: nur JSON/einfache Daten, beim Laden validieren, keine Objekt-Deserialisierung.
  Geprüft: Typen, Wertebereiche, Gebäude ganz auf der Karte, keine Überlappung, eindeutige IDs, Burg = Team 0.
- Content-Security-Policy per `html/head_include` (export_presets.cfg): nur eigene Herkunft, `connect-src 'self'`
  (keine Verbindungen nach außen), dazu `referrer: no-referrer`. Nach Änderungen im Browser auf CSP-Meldungen prüfen.
- Keine externen Dienste, keine Tracker, keine personenbezogenen Daten. Commits nur mit noreply-Adresse.
- `JavaScriptBridge.eval` nur mit festen Texten, nie mit Daten aus Spielstand oder Adresse zusammensetzen.

## Arbeitsweise (Volumen sparen – Nutzer hat begrenztes Budget)
- Ein Meilenstein pro Sitzung, danach committen und stoppen.
- Grafik nur per Code (`_draw`), keine Asset-Pipelines. Inhalte als Daten in `scripts/data.gd`.
- Prüfen: `godot --headless --import`, dann Web-Export + kurzer Playwright-Test – sparsam mit Screenshots.
  `index.html#demo` legt eine kleine Siedlung an, spult 300 s vor und gibt 30 Wissen.
  Headless-Simulationen (`godot --headless -s sim.gd` mit `World.new()` + `update()`) sind billiger als Screenshots.
  Kamera startet zentriert auf der Burg, Zoom 1,6: Kachel-Versatz (dx,dy) zur Burg ≙ Bildschirm
  ((dx−dy)·16, (dx+dy)·8) × 3,2 bei 1280×720.
- Polygone immer über `Art.fill()` zeichnen (fängt ungültige Vielecke ab).
- Schrift kennt keine Sonderzeichen wie ✕ oder │ – nur normale Zeichen verwenden.
- Eingabe: ein Finger = emulierte Maus (ziehen = verschieben, tippen = Aktion), zwei Finger = Pinch-Zoom.

## Aufbau
- `scripts/main.gd` – Szene, Kamera, Eingabe, Werkzeug-Modi (Bauen/Weg/Abreißen)
- `scripts/world.gd` – Spielzustand, Kartenerzeugung, Bauregeln, Wegsuche, Gebiet
- `scripts/data.gd` – Gelände, Waren, Gebäude · `scripts/iso.gd` – Koordinaten
- `scripts/art.gd` – alle Zeichnungen · `ground_layer.gd`, `object_layer.gd` + `object_band.gd` (Diagonal-Streifen, nur geänderte werden neu gezeichnet – `objects.refresh()` statt `queue_redraw()`), `overlay.gd` (Marker, Animationen)
- `scripts/production.gd` – Arbeiter-Zustände, Werkstätten, Wachstum von Setzlingen/Feldern
- `scripts/ai.gd` – Computer-Gegner (Türme nur 1 je 4 Wirtschaftsgebäude, erster nach 5 Min.; 20 Min. Schonzeit; Burg nur mit doppelter Übermacht) · `scripts/save_game.gd` – Speichern/Laden · `scripts/goals.gd` – Ziele
- `scripts/unit_layer.gd` – laufende Figuren (`World.carriers`: kind traeger/bauarbeiter/rueckweg, path, i, f)
- `scripts/hud.gd` – Oberfläche (Theme, Leisten, Baumenü, Infotafel)
- Gebiet: Land bleibt beim Besitzer, solange er es abdeckt – nur Eroberung (`_recompute_land(erobertes_id)`) nimmt es weg.
  Wird im Spielstand mitgespeichert (Feld `land`, optional).
- Ausbau auch für Wohnhaus (Bürgerhaus/Stadthaus: 6/12/20 Siedler) und Wachturm (Steinturm/Bergfried: 2/3/4 Soldaten),
  siehe `Data.LEVEL_NAMES`, `Data.upgradable()`.
- Siedlermangel: `_dispatch` bedient zuerst Baustellen; fehlen Siedler, ruht alles andere und `_free_worker()` holt
  einen Arbeiter (Reihenfolge `World.RECALL_ORDER`, Holz/Bretter/Stein zuletzt) samt Werkzeug zurück.
- Grafik: Zunftschild je Gewerk (`Art.SIGNS`, Rahmen Holz/Silber/Gold = Stufe), `house()` zeigt Stufe 2/3 deutlich
  (Sockel, Schornstein, 2. Stock, Gaube). Symbole in transformierten Zeichnungen über `Art.icon_at` / `Art.xf`.
- Test-Abkürzungen: `#demo`, `#galerie` / `#galerie2` (alle Gebäude in Stufe 1–3).
- Völker: `Data.PEOPLES`, Spieler = `Data.PLAYER_PEOPLE` ("germanen"). Fähigkeiten über `Data.has_skill(id, team)`
  (nur Team 0): waldvolk (`work_speed`, Setzlinge), palisaden (`Data.cost()` statt `def.cost` verwenden!, Bauzeit),
  met (Methalle → Ware "met": Wohnhaus `bonus_input` ×2 Tempo, `strength()` ×1,15, Angriff verbraucht 1 Met).
  Germanische Grafik: `Art.horse_gable` (automatisch bei Strohdach), `Art.palisade`, Langhaus-Wohnhaus, Fürstenhof als Burg.
- Durchgangsregel (nur Spieler): `placement_error` → `_blocks_passage` verbietet Bauplätze, die freies Land in zwei
  große Teile zerschneiden (Ring-Abschnitte + Flutfüllung, Bäume/Felsen/Felder gelten als frei, Nischen < 8 Kacheln erlaubt).
- Wege haben Vorrang: Spieler plant über Bäume/Felsen/Felder (`road_plannable`, A*-Gewicht 3); solche Kacheln `road = 2`
  („geplant“, Pflöcke). `_dispatch_clearing()` schickt Siedler („roder“, max. 3, Vorrang wie Baustellen), die räumen
  und Stämme/Stein heimbringen. `is_road` = nur 1; `has_road_or_plan` = 1 oder 2.
- Stein: `rock` = Vorrat 1..9 (Zeichengröße (v+2)/3); Steinbruch arbeitet ohne Felsen am Berghang weiter
  (`MOUNTAIN_SLOWER` 1,6), Stein geht also nie ganz aus.
- Verteilung (`_dispatch`): 1. dringendes Abholen (Lager < Baustellenbedarf oder 0, knappste zuerst, `_pickup_jobs`),
  2. Baustellen, Wege räumen (fehlen Siedler → `_free_worker`), 3. übriges Abholen (knappste zuerst), 4. Arbeiter/Rohstoffe.
- Prüfen: Release-Web-Builds zeigen Skriptfehler nicht in der Konsole → zusätzlich `frame_bench`-artig die Hauptszene
  headless laufen lassen und auf „SCRIPT ERROR“ prüfen.
- Schwierigkeit: `Data.DIFFICULTIES` (gemuetlich/normal/hart), `World.difficulty`, Auswahl im Startbild, gespeichert.
  Gemütlich = `peaceful`: Gegner greift erst an, wenn `World.provoked` (Spieler hat angegriffen). `toward` nur bei Hart:
  sonst baut die KI Türme weg vom Spieler. Spieler-Verteidiger bekommen `defense`-Bonus in `_fight`.
- Sims: GDScript-Lambdas können äußere Zähler nicht ändern → Zähler in einem Dictionary führen.
- Truppen: `Data.UNITS` (krieger/bogen/schwert). Jedes Gebäude hat `units` (Art → Anzahl, Summe = `soldiers`); nur über
  `add_unit`/`take_unit`/`set_units` ändern. `World.soldiers` ist nur noch ein Getter (= Besatzung der eigenen Burg).
  `want` = Soll-Besatzung (− / + im Infofenster), Heerlager (8 Plätze, kein Land) zum freien Platzieren.
  Angriff auf eigenes Gebäude → `_call_help` (Nahkämpfer aus ≤ 9 Feldern, Burg zuletzt), `_archers` schießen aus ≤ 6 Feldern.
  Kaserne: `train` wählt die Art, `input_slots(b)` fordert nur die passende Waffe an. Sims: def_sim.gd, mil_sim.gd.
- Handy: `head_include` in export_presets.cfg verhindert Seiten-Zoom (iOS ignoriert user-scalable=no → gesturestart
  abfangen), Doppeltipp-Zoom, Überscrollen/Neuladen und stößt nach Drehen/Vollbild verzögerte resize-Events an.
  Hochformat → `RotateHint` in hud.gd, Spiel pausiert (`hud.is_portrait()`). Test: mobile.js (Playwright-Geräte).
- Infofenster: feste Breite `INFO_W`, `_fit_info()` begrenzt die Höhe auf den Platz unter der Zielzeile, Inhalt in ScrollContainer. Test: `#demo-info` (Kaserne ausgewählt), info.js.
- Siedler: `_dispatch` Schritt 0 = Nahrung für nicht volle Wohnhäuser (vor allem anderen, bei 0 frei → `_free_worker`). Arbeiter werden nur eingestellt, solange ≥ 2 Siedler frei sind (1 bleibt Träger). Sim: pop_sim.gd.
- Kaserne bildet nur aus, wenn ≥ `KASERNE_RESERVE` (3) Siedler frei sind und kein `settler_shortage` besteht; `train = "aus"` schaltet sie ab.
- **Arbeitsverteilung nach Engpässen** (ersetzt feste Reihenfolge und RECALL_ORDER): `_compute_scarcity()` → Knappheit je
  Ware = (Bedarf+1)/(verfügbar+1) (Bedarf: Baustellen ×3, leere Eingänge, Werkzeug für Arbeiter, Nahrung für Häuser).
  `_collect_jobs()` bewertet alle Aufgaben (PRIO_* × Knappheit), `_dispatch` arbeitet sie absteigend ab. Wartet eine
  Aufgabe ≥ `URGENT`, zieht `_free_worker` den Arbeiter mit dem kleinsten `_worker_value` ab (Abkühlzeit 60 s).
  HUD: Vorrat mit Knappheit ≥ 2 rot. Sims: bottle_sim.gd (viel Holz/0 Stein), pop_sim.gd.
- Besetzen: Quelle ist die Burg; ist sie leer (oder der Turm ganz leer und ein Heerlager näher), `_nearest_camp()`. Heerlager selbst füllt nur die Burg auf. Sim: camp_sim.gd.
