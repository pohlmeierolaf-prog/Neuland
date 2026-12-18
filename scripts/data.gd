class_name Data
extends RefCounted
## Spielinhalte als Daten: Gelände, Waren, Gebäude.

# Gelände
const WASSER := 0
const SAND := 1
const WIESE := 2
const BERG := 3

const TERRAIN_COLORS := [Color("3d7fa8"), Color("d8c58a"), Color("79a94a"), Color("8a8070")]

const WARE_NAMES := {"staemme": "Stämme", "bretter": "Bretter", "stein": "Stein"}
const WARE_ORDER := ["staemme", "bretter", "stein"]
const START_STOCK := {"staemme": 0, "bretter": 30, "stein": 20}
const START_SETTLERS := 12

const TEAM_COLORS := [Color("2f6fd0"), Color("c83a32")]

## size: 1 = kleines Haus (1 Kachel), 2 = großes Haus (2×2 Kacheln).
## time: Bauzeit in Sekunden (später bringen Träger das Material).
## land: Radius, um den das Gebäude das Gebiet erweitert.
const BUILDINGS := {
	"burg": {"name": "Burg", "size": 2, "cost": {}, "time": 0.0, "land": 9, "storage": true,
		"info": "Lager und Herz deiner Siedlung."},
	"holzfaeller": {"name": "Holzfäller", "size": 1, "cost": {"bretter": 2}, "time": 15.0,
		"info": "Fällt Bäume in der Nähe."},
	"foerster": {"name": "Förster", "size": 1, "cost": {"bretter": 2}, "time": 15.0,
		"info": "Pflanzt neue Bäume."},
	"steinbruch": {"name": "Steinbruch", "size": 1, "cost": {"bretter": 2}, "time": 15.0,
		"info": "Schlägt Stein aus Felsen in der Nähe."},
	"saegewerk": {"name": "Sägewerk", "size": 2, "cost": {"bretter": 3, "stein": 2}, "time": 25.0,
		"info": "Sägt Stämme zu Brettern."},
	"fischer": {"name": "Fischer", "size": 1, "cost": {"bretter": 2}, "time": 15.0, "water": true,
		"info": "Fängt Fische. Muss nah am Wasser stehen."},
	"lager": {"name": "Lagerhaus", "size": 2, "cost": {"bretter": 4, "stein": 3}, "time": 25.0, "storage": true,
		"info": "Zweites Warenlager. Träger holen Waren vom nächsten Lager."},
	"wohnhaus": {"name": "Wohnhaus", "size": 1, "cost": {"bretter": 3, "stein": 1}, "time": 20.0, "houses": 6,
		"info": "Hier ziehen bis zu 6 neue Siedler ein."},
	"wachturm": {"name": "Wachturm", "size": 1, "cost": {"bretter": 2, "stein": 3}, "time": 30.0, "land": 6,
		"info": "Erweitert dein Land."},
}

const BUILD_MENU := ["holzfaeller", "foerster", "steinbruch", "saegewerk", "fischer", "wohnhaus", "lager", "wachturm"]


static func cost_text(type: String) -> String:
	var parts: Array[String] = []
	var cost: Dictionary = BUILDINGS[type].cost
	for w in WARE_ORDER:
		if cost.has(w):
			parts.append("%d %s" % [cost[w], WARE_NAMES[w]])
	return ", ".join(parts)
