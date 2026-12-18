class_name Ai
extends RefCounted
## Computer-Gegner (Team 1). Vereinfachte Wirtschaft: Gebäude liefern direkt ins eigene Lager,
## gebaut wird nach einem festen Plan, geforscht nach einer Reihenfolge, angegriffen bei Überlegenheit.

const TEAM := 1
const THINK := 5.0           # Sekunden zwischen Entscheidungen
const GRACE := 600.0         # Schonzeit in Sekunden, bevor angegriffen wird
const ATTACK_EVERY := 45.0
const PROD_SLOWNESS := 2.2   # Betriebe arbeiten langsamer als beim Spieler (dafür ohne Träger)
const BUILD_SLOWNESS := 1.5
const MAX_SITES := 2

const PLAN := ["holzfaeller", "saegewerk", "steinbruch", "wachturm", "fischer", "holzfaeller", "gelehrtenhaus",
	"wachturm", "wohnhaus", "saegewerk", "waffenschmied", "kaserne", "wachturm", "bauernhof", "muehle",
	"baeckerei", "fischer", "wachturm", "gelehrtenhaus", "waffenschmied", "wachturm", "erzmine", "kohlemine",
	"schmelze", "wachturm", "festung", "kaserne", "wachturm", "holzfaeller", "wachturm", "festung"]
const RESEARCH := ["ackerbau", "steinzeit", "befestigung", "baukunst", "steinmetz", "eisenzeit", "bergbau",
	"verhuettung", "kriegskunst", "dampfzeit"]

var w: World
var stock := {"bretter": 30, "stein": 20, "staemme": 0, "fisch": 6, "getreide": 0, "mehl": 0, "brot": 0,
	"waffe": 0, "erz": 0, "kohle": 0, "eisen": 0}
var techs := {}
var epoch := 0
var knowledge := 0.0
var _plan_i := 0
var _think := 2.0
var _attack_timer := 0.0
var _timers := {}            # Gebäude-ID -> Sekunden


func _init(world: World) -> void:
	w = world


func soldier_strength() -> float:
	return 1.5 if techs.has("kriegskunst") else 1.0


func alive() -> bool:
	return w.hq_of(TEAM) != -1


func tick(delta: float) -> bool:
	if not alive():
		return false
	var visual := false
	knowledge += delta / 90.0  # Grundwissen, auch ohne Gelehrte
	for id in w.buildings.keys():
		var b: Dictionary = w.buildings[id]
		if b.team != TEAM:
			continue
		if not b.done:
			if _construct(b, delta):
				visual = true
		else:
			_produce(b, delta)
	_occupy()
	_think -= delta
	if _think <= 0.0:
		_think = THINK
		_research()
		if _build_next():
			visual = true
	_attack_timer -= delta
	if _attack_timer <= 0.0 and w.time > GRACE:
		_attack_timer = ATTACK_EVERY
		_attack()
	return visual


func _construct(b: Dictionary, delta: float) -> bool:
	var def: Dictionary = Data.BUILDINGS[b.type]
	var before := int(b.progress * 10.0)
	var speed := 1.5 if techs.has("baukunst") else 1.0
	b.progress = minf(1.0, b.progress + delta * speed / (def.time * BUILD_SLOWNESS))
	if b.progress >= 1.0:
		b.done = true
		b.worker = def.get("worker", false)
		w.objects_changed.emit()
	return int(b.progress * 10.0) != before


func _produce(b: Dictionary, delta: float) -> void:
	var def: Dictionary = Data.BUILDINGS[b.type]
	if not def.has("makes"):
		return
	var t: float = _timers.get(b.id, 0.0) + delta * (Data.LEVEL_SPEED[b.level - 1])
	if t < def.work * PROD_SLOWNESS:
		_timers[b.id] = t
		return
	_timers[b.id] = 0.0
	var inputs: Dictionary = def.get("inputs", {})
	var take := {}
	for k in inputs:
		var ware: String = k
		if k == "nahrung":
			ware = ""
			for f in Data.FOODS:
				if stock.get(f, 0) > 0:
					ware = f
					break
			if ware == "":
				return
		if stock.get(ware, 0) < inputs[k]:
			return
		take[ware] = inputs[k]
	for ware in take:
		stock[ware] -= take[ware]
	match def.makes:
		"wissen":
			knowledge += 1.0
		"soldat":
			var hq := w.hq_of(TEAM)
			if hq != -1:
				w._troop("heim", w.door(b.pos), w.door(w.buildings[hq].pos), -1, TEAM)
		_:
			stock[def.makes] = stock.get(def.makes, 0) + 1


## Besatzung für eigene Türme aus der Burg schicken (die Burg behält 2 Mann).
func _occupy() -> void:
	var hq: Dictionary = w.buildings[w.hq_of(TEAM)]
	for id in w.buildings:
		var b: Dictionary = w.buildings[id]
		if b.team != TEAM or not b.done or id == hq.id or w.capacity(b) == 0:
			continue
		if hq.soldiers <= 2:
			return
		if b.soldiers + b.sold_sent < w.capacity(b):
			hq.soldiers -= 1
			b.sold_sent += 1
			w._troop("besetzen", w.door(hq.pos), w.door(b.pos), id, TEAM)


func _research() -> void:
	for id in RESEARCH:
		if techs.has(id):
			continue
		var t: Dictionary = Data.TECHS[id]
		if t.epoch > epoch or knowledge < t.cost:
			return
		knowledge -= t.cost
		techs[id] = true
		if t.has("epoch_up"):
			epoch = t.epoch_up
			w.message.emit("Der Feind ist in der %s angekommen." % Data.EPOCHS[epoch])
		if id == "befestigung":
			w._recompute_land()
			w._changed()
		return


func _build_next() -> bool:
	var sites := 0
	for id in w.buildings:
		var b: Dictionary = w.buildings[id]
		sites += int(b.team == TEAM and not b.done)
	if sites >= MAX_SITES:
		return false
	for attempt in 3:
		if _plan_i >= PLAN.size():
			_plan_i = PLAN.size() - 8  # Ende des Plans: Türme und Festungen wiederholen
		var type: String = PLAN[_plan_i]
		var def: Dictionary = Data.BUILDINGS[type]
		if def.has("tech") and not techs.has(def.tech):
			if attempt == 0:
				return false  # warten, bis erforscht
			_plan_i += 1
			continue
		var cost: Dictionary = def.cost
		for k in cost:
			if stock.get(k, 0) < cost[k]:
				return false
		var spot := _find_spot(type)
		if spot == World.NONE:
			_plan_i += 1
			continue
		for k in cost:
			stock[k] -= cost[k]
		w.place(type, spot, false, TEAM)
		_connect_road(spot)
		_plan_i += 1
		return true
	return false


func _connect_road(spot: Vector2i) -> void:
	var hq: Dictionary = w.buildings[w.hq_of(TEAM)]
	var path := w.road_path(w.door(hq.pos), w.door(spot), TEAM)
	if path.is_empty():
		path = w.road_path(w.door(spot), w.door(hq.pos), TEAM)
	if not path.is_empty():
		w.build_road(path)


## Bauplatz suchen: Türme an den Rand Richtung Spieler, sonst nahe der eigenen Burg.
func _find_spot(type: String) -> Vector2i:
	var hq: Dictionary = w.buildings[w.hq_of(TEAM)]
	var enemy := w.hq_of(0)
	var goal: Vector2 = Vector2(w.buildings[enemy].pos) if enemy != -1 else Vector2(hq.pos)
	var military: bool = Data.BUILDINGS[type].has("military")
	var best := World.NONE
	var best_score := 1e9
	for y in World.H:
		for x in World.W:
			var c := Vector2i(x, y)
			if w.land[w.idx(c)] != TEAM + 1:
				continue
			var dh := Vector2(c).distance_to(Vector2(hq.pos))
			var score := dh
			if military:
				score = Vector2(c).distance_to(goal) - dh * 0.3
				if dh < 4.0:
					continue
			if score >= best_score:
				continue
			if w.placement_error(type, c, TEAM) == "":
				best_score = score
				best = c
	return best


func _attack() -> void:
	var best := -1
	var best_d := 1e9
	for id in w.buildings:
		var b: Dictionary = w.buildings[id]
		if b.team != 0 or not b.done or w.capacity(b) == 0:
			continue
		var n := w._gather_attackers(id, false, TEAM)
		if n < w.defenders(b) + 2:
			continue
		var d := Vector2(b.pos).distance_to(Vector2(w.buildings[w.hq_of(TEAM)].pos))
		if d < best_d:
			best_d = d
			best = id
	if best != -1:
		var n := w._gather_attackers(best, true, TEAM)
		w.message.emit("Alarm! %d feindliche Soldaten greifen %s an!" % [n, Data.your(w.buildings[best].type)])
