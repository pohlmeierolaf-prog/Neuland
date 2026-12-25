class_name Data
extends RefCounted
## Spielinhalte als Daten: Gelände, Waren, Gebäude.

# Gelände
const WASSER := 0
const SAND := 1
const WIESE := 2
const BERG := 3

const TERRAIN_COLORS := [Color("3d7fa8"), Color("d8c58a"), Color("79a94a"), Color("8a8070")]

const WARE_NAMES := {"erz": "Erz", "kohle": "Kohle", "eisen": "Eisen", "staemme": "Stämme", "bretter": "Bretter", "stein": "Stein", "fisch": "Fisch",
	"getreide": "Getreide", "mehl": "Mehl", "brot": "Brot", "met": "Met", "werkzeug": "Werkzeug", "nahrung": "Nahrung", "wissen": "Wissen", "waffe": "Speere", "soldat": "Soldaten", "schwert": "Schwerter", "bogen": "Bögen"}
const WARE_ORDER := ["staemme", "bretter", "stein", "fisch", "getreide", "mehl", "brot", "met", "werkzeug", "waffe", "bogen", "schwert", "erz", "kohle", "eisen"]
const IRON_WARES := ["erz", "kohle", "eisen"]  # erst ab der Eisenzeit in der Leiste
const FOODS := ["brot", "fisch"]  # was als „Nahrung“ zählt, in dieser Reihenfolge bevorzugt
const START_STOCK := {"staemme": 0, "bretter": 30, "stein": 20, "fisch": 6, "getreide": 0, "mehl": 0, "brot": 0, "met": 0,
	"werkzeug": 8, "waffe": 0, "bogen": 0, "schwert": 0, "erz": 0, "kohle": 0, "eisen": 0}
const START_SETTLERS := 12
const START_SOLDIERS := 5
const ENEMY_GARRISON := {"burg": 7, "wachturm": 2}

const TEAM_COLORS := [Color("2f6fd0"), Color("c83a32")]

## size: 1 = kleines Haus (1 Kachel), 2 = großes Haus (2×2 Kacheln).
## time: Bauzeit in Sekunden, sobald Bauarbeiter und Material da sind.
## land: Radius, um den das Gebäude das Gebiet erweitert.
## worker: braucht einen Arbeiter; tool: Arbeiter braucht dafür ein Werkzeug.
## gather: Arbeiter geht hinaus (tree/rock/fish/plant/field) im Umkreis radius.
## inputs/makes/work: verarbeitet Waren zu einer neuen Ware in work Sekunden.
const BUILDINGS := {
	"burg": {"name": "Burg", "size": 2, "cost": {}, "time": 0.0, "land": 9, "storage": true, "military": 4,
		"info": "Lager und Herz deiner Siedlung."},
	"holzfaeller": {"name": "Holzfäller", "size": 1, "cost": {"bretter": 2}, "time": 15.0,
		"worker": true, "tool": true, "gather": "tree", "radius": 6, "makes": "staemme", "work": 4.0,
		"info": "Fällt Bäume in der Nähe und liefert Stämme."},
	"foerster": {"name": "Förster", "size": 1, "cost": {"bretter": 2}, "time": 15.0,
		"worker": true, "tool": true, "gather": "plant", "radius": 5, "work": 3.0,
		"info": "Pflanzt Setzlinge, die zu Bäumen wachsen."},
	"steinbruch": {"name": "Steinbruch", "size": 1, "cost": {"bretter": 2}, "time": 15.0,
		"worker": true, "tool": true, "gather": "rock", "radius": 6, "makes": "stein", "work": 5.0,
		"info": "Schlägt Stein aus Felsen. Sind keine mehr da, arbeitet er (langsamer) am Berghang – dort geht der Stein nie aus."},
	"fischer": {"name": "Fischer", "size": 1, "cost": {"bretter": 2}, "time": 15.0, "water": true,
		"worker": true, "tool": true, "gather": "fish", "radius": 5, "makes": "fisch", "work": 6.0,
		"info": "Angelt am Ufer. Muss nah am Wasser stehen."},
	"bauernhof": {"name": "Bauernhof", "tech": "ackerbau", "size": 2, "cost": {"bretter": 4, "stein": 1}, "time": 25.0,
		"worker": true, "tool": true, "gather": "field", "radius": 3, "makes": "getreide", "work": 3.0,
		"info": "Sät Felder und erntet Getreide."},
	"saegewerk": {"name": "Sägewerk", "size": 2, "cost": {"bretter": 3, "stein": 2}, "time": 25.0,
		"worker": true, "tool": true, "inputs": {"staemme": 1}, "makes": "bretter", "work": 6.0,
		"info": "Sägt Stämme zu Brettern."},
	"muehle": {"name": "Mühle", "tech": "ackerbau", "size": 1, "cost": {"bretter": 3, "stein": 2}, "time": 20.0,
		"worker": true, "tool": true, "inputs": {"getreide": 1}, "makes": "mehl", "work": 7.0,
		"info": "Mahlt Getreide zu Mehl."},
	"baeckerei": {"name": "Bäckerei", "tech": "ackerbau", "size": 1, "cost": {"bretter": 2, "stein": 2}, "time": 20.0,
		"worker": true, "tool": true, "inputs": {"mehl": 1}, "makes": "brot", "work": 7.0,
		"info": "Backt Brot aus Mehl."},
	"methalle": {"name": "Methalle", "tech": "ackerbau", "size": 1, "cost": {"bretter": 3, "stein": 1}, "time": 20.0,
		"worker": true, "tool": true, "inputs": {"getreide": 1}, "makes": "met", "work": 10.0,
		"info": "Braut Met aus Getreide. Met lässt Siedler doppelt so schnell einziehen und stärkt Soldaten."},
	"werkzeugmacher": {"name": "Werkzeugmacher", "size": 1, "cost": {"bretter": 3, "stein": 1}, "time": 20.0,
		"worker": true, "inputs": {"bretter": 1, "stein": 1}, "makes": "werkzeug", "work": 10.0, "limit": 8,
		"info": "Fertigt Werkzeug aus Brettern und Stein (bis 8 im Lager). Jeder Arbeiter braucht eins."},
	"wohnhaus": {"name": "Wohnhaus", "size": 1, "cost": {"bretter": 3, "stein": 1}, "time": 20.0, "houses": 6,
		"inputs": {"nahrung": 1}, "bonus_input": "met",
		"info": "Bis zu 6 neue Siedler ziehen ein, jeder braucht 1 Nahrung (Brot oder Fisch)."},
	"lager": {"name": "Lagerhaus", "tech": "vorratshaltung", "size": 2, "cost": {"bretter": 4, "stein": 3}, "time": 25.0, "storage": true,
		"info": "Zweites Warenlager. Träger nutzen immer das nächste Lager."},
	"gelehrtenhaus": {"name": "Gelehrtenhaus", "size": 1, "cost": {"bretter": 3, "stein": 3}, "time": 25.0,
		"worker": true, "inputs": {"nahrung": 1}, "makes": "wissen", "work": 20.0,
		"info": "Ein Gelehrter forscht und braucht dafür Nahrung. Erzeugt Wissen."},
	"erzmine": {"name": "Erzmine", "size": 1, "cost": {"bretter": 4, "stein": 2}, "time": 25.0, "mine": true,
		"tech": "bergbau", "worker": true, "tool": true, "inputs": {"nahrung": 1}, "makes": "erz", "work": 8.0,
		"info": "Fördert Erz aus dem Berg. Muss am Berg stehen, braucht Nahrung."},
	"kohlemine": {"name": "Kohlemine", "size": 1, "cost": {"bretter": 4, "stein": 2}, "time": 25.0, "mine": true,
		"tech": "bergbau", "worker": true, "tool": true, "inputs": {"nahrung": 1}, "makes": "kohle", "work": 8.0,
		"info": "Fördert Kohle aus dem Berg. Muss am Berg stehen, braucht Nahrung."},
	"schmelze": {"name": "Schmelzhütte", "size": 1, "cost": {"bretter": 2, "stein": 5}, "time": 30.0,
		"tech": "verhuettung", "worker": true, "tool": true, "inputs": {"erz": 1, "kohle": 1}, "makes": "eisen",
		"work": 9.0, "info": "Schmilzt Erz mit Kohle zu Eisen."},
	"wachturm": {"name": "Wachturm", "size": 1, "cost": {"bretter": 2, "stein": 3}, "time": 30.0, "land": 6,
		"military": 2, "info": "Erweitert dein Land, sobald Soldaten ihn besetzen (bis zu 2)."},
	"festung": {"name": "Festung", "size": 2, "cost": {"bretter": 4, "stein": 8, "eisen": 2}, "time": 45.0, "land": 9,
		"military": 5, "tech": "kriegskunst", "info": "Großes Bollwerk für bis zu 5 Soldaten, sichert viel Land."},
	"kaserne": {"name": "Kaserne", "size": 2, "cost": {"bretter": 4, "stein": 4}, "time": 30.0, "tech": "befestigung",
		"worker": true, "inputs": {"waffe": 1, "bogen": 1, "schwert": 1}, "makes": "soldat", "work": 12.0,
		"info": "Bildet aus einem freien Siedler und einer Waffe einen Soldaten aus – Speerträger, Bogenschütze oder Schwertkämpfer."},
	"bogner": {"name": "Bogner", "size": 1, "cost": {"bretter": 3, "stein": 1}, "time": 20.0, "tech": "befestigung",
		"worker": true, "tool": true, "inputs": {"bretter": 1}, "makes": "bogen", "work": 10.0,
		"info": "Fertigt Bögen aus Brettern – für Bogenschützen."},
	"schwertschmiede": {"name": "Schwertschmiede", "size": 1, "cost": {"bretter": 3, "stein": 4}, "time": 30.0,
		"tech": "kriegskunst", "worker": true, "tool": true, "inputs": {"eisen": 1, "kohle": 1}, "makes": "schwert",
		"work": 12.0, "info": "Schmiedet Schwerter aus Eisen und Kohle – für Schwertkämpfer."},
	"heerlager": {"name": "Heerlager", "size": 1, "cost": {"staemme": 2}, "time": 10.0, "military": 8,
		"info": "Sammelplatz für bis zu 8 Soldaten, wo du sie haben willst. Sie helfen nahen Gebäuden bei Angriffen."},
	"waffenschmied": {"name": "Waffenschmied", "size": 1, "cost": {"bretter": 3, "stein": 2}, "time": 25.0,
		"tech": "befestigung", "worker": true, "tool": true, "inputs": {"bretter": 1, "stein": 1}, "makes": "waffe",
		"work": 10.0, "info": "Fertigt Speere und Schilde aus Brettern und Stein."},
}

## Berufsbezeichnung des Arbeiters je Betrieb.
const WORKER_NAMES := {"holzfaeller": "Holzfäller", "foerster": "Förster", "steinbruch": "Steinmetz",
	"fischer": "Fischer", "bauernhof": "Bauer", "saegewerk": "Säger", "muehle": "Müller", "baeckerei": "Bäcker",
	"werkzeugmacher": "Werkzeugmacher", "gelehrtenhaus": "Gelehrte", "erzmine": "Bergmann", "kohlemine": "Bergmann",
	"schmelze": "Schmelzer", "kaserne": "Ausbilder", "waffenschmied": "Waffenschmied", "methalle": "Metbrauer",
	"bogner": "Bogner", "schwertschmiede": "Schwertschmied"}

## Truppenarten. str: Kraft im Nahkampf · weapon: Ware für die Ausbildung · shoot: Bogenschütze (schießt aus der Nähe)
const UNITS := {
	"krieger": {"name": "Speerträger", "str": 1.0, "weapon": "waffe"},
	"bogen": {"name": "Bogenschütze", "str": 0.7, "weapon": "bogen", "shoot": true, "tech": "befestigung"},
	"schwert": {"name": "Schwertkämpfer", "str": 1.6, "weapon": "schwert", "tech": "kriegskunst"},
}
const UNIT_ORDER := ["krieger", "bogen", "schwert"]
const MELEE_FIRST := ["schwert", "krieger", "bogen"]  # wer zuerst in den Nahkampf geht

## Völker mit ihren Fähigkeiten. Der Spieler spielt (vorerst) die Germanen.
const PEOPLES := {
	"germanen": {"name": "Germanen", "desc": "Ein Volk der Wälder, das in Langhäusern lebt und hinter Palisaden wacht.",
		"skills": [
			{"id": "waldvolk", "name": "Waldvolk",
				"desc": "Holzfäller und Förster arbeiten 25 % schneller, Setzlinge wachsen doppelt so schnell."},
			{"id": "palisaden", "name": "Palisaden",
				"desc": "Wachtürme aus Holz: 3 Stämme und 1 Stein, 30 % schneller gebaut."},
			{"id": "met", "name": "Methalle & Gelage",
				"desc": "Met aus der Methalle lässt Siedler doppelt so schnell einziehen; mit Met im Lager kämpfen Soldaten 15 % stärker."},
		]},
}
const PLAYER_PEOPLE := "germanen"

## Schwierigkeit des Computer-Gegners.
## grace: Sekunden ohne Angriff · every: Sekunden zwischen Angriffen · army: Heer = base + Minuten / per_min
## civil: Wirtschaftsgebäude je Turm · delay: erster Turm frühestens · need: Übermacht für Angriffe (×, +)
## defense: Verteidigungsbonus für deine Soldaten · strength: Kampfkraft des Gegners mit Kriegskunst
## toward: Türme gezielt in deine Richtung · peaceful: greift erst an, nachdem du angegriffen hast
const DIFFICULTIES := {
	"gemuetlich": {"name": "Gemütlich", "peaceful": true, "grace": 1200.0, "every": 240.0, "army_base": 6, "per_min": 4.0,
		"civil": 6, "delay": 600.0, "need_f": 2.0, "need_add": 3, "defense": 1.3, "strength": 1.2, "toward": false},
	"normal": {"name": "Normal", "grace": 1200.0, "every": 150.0, "army_base": 8, "per_min": 3.0,
		"civil": 5, "delay": 360.0, "need_f": 1.5, "need_add": 2, "defense": 1.15, "strength": 1.35, "toward": false},
	"hart": {"name": "Hart", "grace": 900.0, "every": 75.0, "army_base": 10, "per_min": 2.0,
		"civil": 4, "delay": 300.0, "need_f": 1.0, "need_add": 2, "defense": 1.0, "strength": 1.5, "toward": true},
}
const DIFFICULTY_ORDER := ["gemuetlich", "normal", "hart"]
const PALISADE_COST := {"staemme": 3, "stein": 1}


static func has_skill(skill: String, team := 0) -> bool:
	if team != 0:
		return false
	for s in PEOPLES[PLAYER_PEOPLE].skills:
		if s.id == skill:
			return true
	return false


## Baukosten mit Volksfähigkeiten (Palisaden: Wachturm aus Holz).
static func cost(type: String, team := 0) -> Dictionary:
	if type == "wachturm" and has_skill("palisaden", team):
		return PALISADE_COST
	return BUILDINGS[type].cost

const BUILD_MENU := ["holzfaeller", "foerster", "saegewerk", "steinbruch", "fischer", "werkzeugmacher",
	"wohnhaus", "gelehrtenhaus", "wachturm", "bauernhof", "muehle", "baeckerei", "methalle", "lager", "erzmine", "kohlemine",
	"schmelze", "waffenschmied", "bogner", "schwertschmiede", "kaserne", "heerlager", "festung"]

const EPOCHS := ["Holzzeit", "Steinzeit", "Eisenzeit", "Dampfzeit"]

## Ausbaustufen für Betriebe: Kosten, nötige Forschung, Arbeitstempo.
const UPGRADES := [
	{},
	{"cost": {"bretter": 2, "stein": 3}, "tech": "steinmetz", "name": "Steinhaus", "to": "zum Steinhaus"},
	{"cost": {"stein": 3, "eisen": 2}, "tech": "manufaktur", "name": "Manufaktur", "to": "zur Manufaktur"},
]
const LEVEL_SPEED := [1.0, 1.4, 1.9]
## Eigene Stufennamen für Gebäude, die nicht schneller, sondern größer werden.
const LEVEL_NAMES := {
	"wohnhaus": [["Wohnhaus", ""], ["Bürgerhaus", "zum Bürgerhaus"], ["Stadthaus", "zum Stadthaus"]],
	"wachturm": [["Wachturm", ""], ["Steinturm", "zum Steinturm"], ["Bergfried", "zum Bergfried"]],
}
const HOUSES_BY_LEVEL := [6, 12, 20]  # neue Siedler je Wohnhaus-Stufe


static func upgradable(type: String) -> bool:
	var def: Dictionary = BUILDINGS[type]
	return def.get("worker", false) or def.has("houses") or type == "wachturm"


## Name der Stufe (1–3) bzw. mit to=true der Text „zum …“ für den Ausbau.
static func level_name(type: String, lvl: int, to := false) -> String:
	if LEVEL_NAMES.has(type):
		return LEVEL_NAMES[type][lvl - 1][1 if to else 0]
	return UPGRADES[lvl - 1].get("to" if to else "name", "")


static func houses(b: Dictionary) -> int:
	return HOUSES_BY_LEVEL[b.get("level", 1) - 1]

## Techniken. epoch: ab welcher Epoche erforschbar. req: vorher nötig.
## Wirkungen: unlock (nur Text, Gebäude tragen "tech"), boost {types, f}, carrier, build, fields, tower, epoch_up.
const TECHS := {
	"ackerbau": {"name": "Ackerbau", "epoch": 0, "cost": 12, "req": [],
		"desc": "Schaltet Bauernhof, Mühle und Bäckerei frei."},
	"wegebau": {"name": "Wegebau", "epoch": 0, "cost": 9, "req": [], "carrier": 1.25,
		"desc": "Träger laufen 25 % schneller."},
	"forstwirtschaft": {"name": "Forstwirtschaft", "epoch": 0, "cost": 12, "req": [],
		"boost": {"types": ["holzfaeller", "foerster"], "f": 1.3}, "desc": "Holzfäller und Förster arbeiten 30 % schneller."},
	"vorratshaltung": {"name": "Lagerwesen", "epoch": 0, "cost": 12, "req": [],
		"desc": "Schaltet das Lagerhaus frei."},
	"steinzeit": {"name": "Steinzeit", "epoch": 0, "cost": 24, "req": ["ackerbau"], "epoch_up": 1,
		"desc": "Beginn der Steinzeit: neue Forschungen werden möglich."},
	"steinmetz": {"name": "Steinmetzkunst", "epoch": 1, "cost": 18, "req": [],
		"desc": "Betriebe können zum Steinhaus (Stufe 2) ausgebaut werden: 40 % schneller."},
	"baukunst": {"name": "Baukunst", "epoch": 1, "cost": 18, "req": [], "build": 1.5,
		"desc": "Bauarbeiter bauen 50 % schneller."},
	"befestigung": {"name": "Befestigung", "epoch": 1, "cost": 18, "req": [], "tower": 2,
		"desc": "Wachtürme sichern 2 Felder mehr Land. Schaltet Kaserne, Waffenschmied und Bogner (Bogenschützen) frei."},
	"netzfischerei": {"name": "Netzfischerei", "epoch": 1, "cost": 15, "req": [],
		"boost": {"types": ["fischer"], "f": 1.5}, "desc": "Fischer fangen 50 % schneller."},
	"eisenzeit": {"name": "Eisenzeit", "epoch": 1, "cost": 36, "req": ["steinmetz", "baukunst"], "epoch_up": 2,
		"desc": "Beginn der Eisenzeit: Bergbau wird erforschbar."},
	"bergbau": {"name": "Bergbau", "epoch": 2, "cost": 24, "req": [],
		"desc": "Schaltet Erzmine und Kohlemine frei (am Berg bauen)."},
	"verhuettung": {"name": "Verhüttung", "epoch": 2, "cost": 24, "req": ["bergbau"],
		"desc": "Schaltet die Schmelzhütte frei: Erz + Kohle = Eisen."},
	"wassermuehle": {"name": "Wasserräder", "epoch": 2, "cost": 24, "req": [],
		"boost": {"types": ["muehle", "baeckerei"], "f": 1.4}, "desc": "Mühle und Bäckerei arbeiten 40 % schneller."},
	"bergrecht": {"name": "Bergrecht", "epoch": 2, "cost": 24, "req": ["bergbau"],
		"boost": {"types": ["erzmine", "kohlemine", "steinbruch"], "f": 1.4},
		"desc": "Minen und Steinbruch arbeiten 40 % schneller."},
	"kriegskunst": {"name": "Kriegskunst", "epoch": 2, "cost": 30, "req": ["verhuettung"], "soldier": 1.5,
		"desc": "Eiserne Waffen: deine Soldaten kämpfen 50 % stärker. Schaltet Festung und Schwertschmiede (Schwertkämpfer) frei."},
	"dampfzeit": {"name": "Dampfzeit", "epoch": 2, "cost": 48, "req": ["verhuettung"], "epoch_up": 3,
		"desc": "Beginn der Dampfzeit: das Zeitalter der Maschinen."},
	"manufaktur": {"name": "Manufakturen", "epoch": 3, "cost": 36, "req": [],
		"desc": "Steinhäuser können zur Manufaktur (Stufe 3) ausgebaut werden: 90 % schneller als eine Hütte."},
	"dampfmaschine": {"name": "Dampfmaschine", "epoch": 3, "cost": 36, "req": [],
		"boost": {"types": ["saegewerk", "werkzeugmacher", "schmelze"], "f": 2.0},
		"desc": "Sägewerk, Werkzeugmacher und Schmelzhütte arbeiten doppelt so schnell."},
	"pflaster": {"name": "Pflasterstraßen", "epoch": 3, "cost": 30, "req": [], "carrier": 1.25,
		"desc": "Träger laufen nochmals 25 % schneller."},
	"buchdruck": {"name": "Buchdruck", "epoch": 3, "cost": 30, "req": [],
		"boost": {"types": ["gelehrtenhaus"], "f": 2.0}, "desc": "Gelehrte forschen doppelt so schnell."},
	"fruchtwechsel": {"name": "Fruchtwechsel", "epoch": 3, "cost": 30, "req": [], "fields": 2.0,
		"desc": "Felder wachsen doppelt so schnell."},
}


## „deine Burg“ / „deinen Wachturm“ (akk) bzw. „Deine Burg“ / „Dein Wachturm“ (nom, groß).
static func your(type: String, akk := true) -> String:
	var female: bool = type in ["burg", "festung", "kaserne", "muehle", "baeckerei", "schmelze", "erzmine", "kohlemine"]
	var neuter: bool = type in ["saegewerk", "wohnhaus", "lagerhaus", "lager", "gelehrtenhaus"]
	var art := "deine" if female else ("dein" if neuter else ("deinen" if akk else "dein"))
	if not akk:
		art = art.capitalize()
	return "%s %s" % [art, BUILDINGS[type].name]


static func cost_text(type: String) -> String:
	var parts: Array[String] = []
	var c: Dictionary = cost(type)
	for w in WARE_ORDER:
		if c.has(w):
			parts.append("%d %s" % [c[w], WARE_NAMES[w]])
	return ", ".join(parts)
