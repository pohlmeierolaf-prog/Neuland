class_name Goals
extends RefCounted
## Ziele der Partie, nacheinander zu erfüllen, jeweils mit kleiner Belohnung.

const LIST := [
	{"text": "Baue einen Holzfäller", "check": "building:holzfaeller", "reward": {"bretter": 5}},
	{"text": "Baue ein Sägewerk", "check": "building:saegewerk", "reward": {"stein": 5}},
	{"text": "Baue ein Gelehrtenhaus", "check": "building:gelehrtenhaus", "reward": {"fisch": 5}},
	{"text": "Erforsche Ackerbau", "check": "tech:ackerbau", "reward": {"bretter": 8}},
	{"text": "Wachse auf 20 Siedler", "check": "population:20", "reward": {"werkzeug": 4}},
	{"text": "Erreiche die Steinzeit", "check": "epoch:1", "reward": {"stein": 10}},
	{"text": "Habe 10 Soldaten", "check": "army:10", "reward": {"waffe": 3}},
	{"text": "Erobere einen feindlichen Turm", "check": "capture", "reward": {"bretter": 10, "stein": 10}},
	{"text": "Erreiche die Eisenzeit", "check": "epoch:2", "reward": {"werkzeug": 5}},
	{"text": "Erobere die feindliche Burg", "check": "victory", "reward": {}},
]


static func done(w: World, i: int) -> bool:
	var parts: PackedStringArray = LIST[i].check.split(":")
	match parts[0]:
		"building":
			for id in w.buildings:
				var b: Dictionary = w.buildings[id]
				if b.team == 0 and b.done and b.type == parts[1]:
					return true
		"tech":
			return w.techs.has(parts[1])
		"population":
			return w.population() >= int(parts[1])
		"epoch":
			return w.epoch >= int(parts[1])
		"army":
			return w.army() >= int(parts[1])
		"capture":
			for id in w.buildings:
				var b: Dictionary = w.buildings[id]
				if b.team == 0 and b.get("captured", false):
					return true
		"victory":
			return w.enemy_hq == -1 or w.buildings[w.enemy_hq].team == 0
	return false


static func reward_text(i: int) -> String:
	var parts: Array[String] = []
	var r: Dictionary = LIST[i].reward
	for k in r:
		parts.append("%d %s" % [r[k], Data.WARE_NAMES[k]])
	return ", ".join(parts)
