class_name Data
extends RefCounted
## Spielinhalte als Daten: Gelände, Waren, Gebäude.

# Gelände
const WASSER := 0
const SAND := 1
const WIESE := 2
const BERG := 3

const TERRAIN_COLORS := [Color("3d7fa8"), Color("d8c58a"), Color("79a94a"), Color("8a8070")]

const WARE_NAMES := {"staemme": "Stämme", "bretter": "Bretter", "stein": "Stein", "fisch": "Fisch",
	"getreide": "Getreide", "mehl": "Mehl", "brot": "Brot", "werkzeug": "Werkzeug", "nahrung": "Nahrung"}
const WARE_ORDER := ["staemme", "bretter", "stein", "fisch", "getreide", "mehl", "brot", "werkzeug"]
const FOODS := ["brot", "fisch"]  # was als „Nahrung“ zählt, in dieser Reihenfolge bevorzugt
const START_STOCK := {"staemme": 0, "bretter": 30, "stein": 20, "fisch": 6, "getreide": 0, "mehl": 0, "brot": 0,
	"werkzeug": 8}
const START_SETTLERS := 12

const TEAM_COLORS := [Color("2f6fd0"), Color("c83a32")]

## size: 1 = kleines Haus (1 Kachel), 2 = großes Haus (2×2 Kacheln).
## time: Bauzeit in Sekunden, sobald Bauarbeiter und Material da sind.
## land: Radius, um den das Gebäude das Gebiet erweitert.
## worker: braucht einen Arbeiter; tool: Arbeiter braucht dafür ein Werkzeug.
## gather: Arbeiter geht hinaus (tree/rock/fish/plant/field) im Umkreis radius.
## inputs/makes/work: verarbeitet Waren zu einer neuen Ware in work Sekunden.
const BUILDINGS := {
	"burg": {"name": "Burg", "size": 2, "cost": {}, "time": 0.0, "land": 9, "storage": true,
		"info": "Lager und Herz deiner Siedlung."},
	"holzfaeller": {"name": "Holzfäller", "size": 1, "cost": {"bretter": 2}, "time": 15.0,
		"worker": true, "tool": true, "gather": "tree", "radius": 6, "makes": "staemme", "work": 4.0,
		"info": "Fällt Bäume in der Nähe und liefert Stämme."},
	"foerster": {"name": "Förster", "size": 1, "cost": {"bretter": 2}, "time": 15.0,
		"worker": true, "tool": true, "gather": "plant", "radius": 5, "work": 3.0,
		"info": "Pflanzt Setzlinge, die zu Bäumen wachsen."},
	"steinbruch": {"name": "Steinbruch", "size": 1, "cost": {"bretter": 2}, "time": 15.0,
		"worker": true, "tool": true, "gather": "rock", "radius": 6, "makes": "stein", "work": 5.0,
		"info": "Schlägt Stein aus Felsen in der Nähe."},
	"fischer": {"name": "Fischer", "size": 1, "cost": {"bretter": 2}, "time": 15.0, "water": true,
		"worker": true, "tool": true, "gather": "fish", "radius": 5, "makes": "fisch", "work": 6.0,
		"info": "Angelt am Ufer. Muss nah am Wasser stehen."},
	"bauernhof": {"name": "Bauernhof", "size": 2, "cost": {"bretter": 4, "stein": 1}, "time": 25.0,
		"worker": true, "tool": true, "gather": "field", "radius": 3, "makes": "getreide", "work": 3.0,
		"info": "Sät Felder und erntet Getreide."},
	"saegewerk": {"name": "Sägewerk", "size": 2, "cost": {"bretter": 3, "stein": 2}, "time": 25.0,
		"worker": true, "tool": true, "inputs": {"staemme": 1}, "makes": "bretter", "work": 6.0,
		"info": "Sägt Stämme zu Brettern."},
	"muehle": {"name": "Mühle", "size": 1, "cost": {"bretter": 3, "stein": 2}, "time": 20.0,
		"worker": true, "tool": true, "inputs": {"getreide": 1}, "makes": "mehl", "work": 7.0,
		"info": "Mahlt Getreide zu Mehl."},
	"baeckerei": {"name": "Bäckerei", "size": 1, "cost": {"bretter": 2, "stein": 2}, "time": 20.0,
		"worker": true, "tool": true, "inputs": {"mehl": 1}, "makes": "brot", "work": 7.0,
		"info": "Backt Brot aus Mehl."},
	"werkzeugmacher": {"name": "Werkzeugmacher", "size": 1, "cost": {"bretter": 3, "stein": 1}, "time": 20.0,
		"worker": true, "inputs": {"bretter": 1, "stein": 1}, "makes": "werkzeug", "work": 10.0, "limit": 8,
		"info": "Fertigt Werkzeug aus Brettern und Stein (bis 8 im Lager). Jeder Arbeiter braucht eins."},
	"wohnhaus": {"name": "Wohnhaus", "size": 1, "cost": {"bretter": 3, "stein": 1}, "time": 20.0, "houses": 6,
		"inputs": {"nahrung": 1},
		"info": "Bis zu 6 neue Siedler ziehen ein, jeder braucht 1 Nahrung (Brot oder Fisch)."},
	"lager": {"name": "Lagerhaus", "size": 2, "cost": {"bretter": 4, "stein": 3}, "time": 25.0, "storage": true,
		"info": "Zweites Warenlager. Träger nutzen immer das nächste Lager."},
	"wachturm": {"name": "Wachturm", "size": 1, "cost": {"bretter": 2, "stein": 3}, "time": 30.0, "land": 6,
		"info": "Erweitert dein Land."},
}

const BUILD_MENU := ["holzfaeller", "foerster", "saegewerk", "steinbruch", "fischer", "bauernhof", "muehle",
	"baeckerei", "werkzeugmacher", "wohnhaus", "lager", "wachturm"]


static func cost_text(type: String) -> String:
	var parts: Array[String] = []
	var cost: Dictionary = BUILDINGS[type].cost
	for w in WARE_ORDER:
		if cost.has(w):
			parts.append("%d %s" % [cost[w], WARE_NAMES[w]])
	return ", ".join(parts)
