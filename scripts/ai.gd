class_name Ai
extends RefCounted
## Computer-Gegner (Team 1). Vereinfachte Wirtschaft: Gebäude liefern direkt ins eigene Lager,
## gebaut wird nach einem festen Plan, geforscht nach einer Reihenfolge, angegriffen bei Überlegenheit.

const TEAM := 1
const THINK := 5.0           # Sekunden zwischen Entscheidungen
const PROD_SLOWNESS := 2.2   # Betriebe arbeiten langsamer als beim Spieler (dafür ohne Träger)
const BUILD_SLOWNESS := 1.5
const MAX_SITES := 2

const MAX_BUILDINGS := 45

## Wirtschaftsplan ohne Türme; Türme kommen über _want_military() dazu.
const PLAN := ["holzfaeller", "saegewerk", "steinbruch", "fischer", "holzfaeller", "gelehrtenhaus",
	"wohnhaus", "saegewerk", "fischer", "waffenschmied", "kaserne", "bauernhof", "muehle",
	"baeckerei", "steinbruch", "gelehrtenhaus", "waffenschmied", "wohnhaus", "erzmine", "kohlemine",
	"schmelze", "kaserne", "holzfaeller", "fischer", "bauernhof"]
const PLAN_LOOP := 10          # am Ende die letzten Einträge wiederholen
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


## Werte der gewählten Schwierigkeit.
func cfg() -> Dictionary:
	return Data.DIFFICULTIES[w.difficulty]


func soldier_strength() -> float:
	return float(cfg().strength) if techs.has("kriegskunst") else 1.0


func army() -> int:
	var n := 0
	for id in w.buildings:
		if w.buildings[id].team == TEAM:
			n += w.buildings[id].soldiers
	for t in w.troops:
		n += int(t.team == TEAM)
	return n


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
	var peaceful: bool = cfg().get("peaceful", false) and not w.provoked
	if _attack_timer <= 0.0 and w.time > cfg().grace and not peaceful:
		_attack_timer = cfg().every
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
			if army() >= cfg().army_base + int(w.time / 60.0 / cfg().per_min):
				return  # Heer wächst nur langsam
			var hq := w.hq_of(TEAM)
			if hq != -1:
				# Mischheer je nach Forschung
				var u := "krieger"
				var r := randf()
				if techs.has("kriegskunst") and r < 0.35:
					u = "schwert"
				elif techs.has("befestigung") and r > 0.75:
					u = "bogen"
				w._troop("heim", w.door(b.pos), w.door(w.buildings[hq].pos), -1, TEAM, u)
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
			var u := w.take_unit(hq, ["krieger", "bogen", "schwert"])
			b.sold_sent += 1
			w._troop("besetzen", w.door(hq.pos), w.door(b.pos), id, TEAM, u)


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
	var civil := 0
	var military := 0
	for id in w.buildings:
		var b: Dictionary = w.buildings[id]
		if b.team != TEAM or id == w.hq_of(TEAM):
			continue
		sites += int(not b.done)
		if Data.BUILDINGS[b.type].has("military"):
			military += 1
		else:
			civil += 1
	if sites >= MAX_SITES or civil + military >= MAX_BUILDINGS:
		return false
	var delay: float = cfg().delay
	var want_mil := w.time >= delay * (military + 1) * 0.5 + delay * 0.5 \
		and civil >= int(cfg().civil) * (military + 1)
	if want_mil:
		var tower := "festung" if techs.has("kriegskunst") and stock.get("eisen", 0) >= 2 and military % 3 == 2 \
			else "wachturm"
		var r := _try_build(tower)
		if r != -1:
			return r == 1  # bei Materialmangel lieber sparen
	for attempt in 3:
		if _plan_i >= PLAN.size():
			_plan_i = PLAN.size() - PLAN_LOOP
		var type: String = PLAN[_plan_i]
		var def: Dictionary = Data.BUILDINGS[type]
		if def.has("tech") and not techs.has(def.tech):
			if attempt == 0:
				return false  # warten, bis erforscht
			_plan_i += 1
			continue
		var r := _try_build(type)
		if r == 1:
			_plan_i += 1
			return true
		if r == 0:
			return false  # zu wenig Material
		# kein Platz: Land nötig – dann darf ein Turm vorgezogen werden
		_plan_i += 1
		if w.time >= delay * 0.5 and military <= civil / 2:
			return _try_build("wachturm") == 1
	return false


## 1 = gebaut, 0 = zu wenig Material, -1 = kein Platz.
func _try_build(type: String) -> int:
	var cost: Dictionary = Data.BUILDINGS[type].cost
	for k in cost:
		if stock.get(k, 0) < cost[k]:
			return 0
	var spot := _find_spot(type)
	if spot == World.NONE:
		return -1
	for k in cost:
		stock[k] -= cost[k]
	w.place(type, spot, false, TEAM)
	_connect_road(spot)
	return 1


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
				if cfg().toward:
					score = Vector2(c).distance_to(goal) - dh * 0.3
				else:
					# in Ruhe ausbreiten: nah an der eigenen Burg, Abstand zu dir halten
					var dp := Vector2(c).distance_to(goal)
					score = -dh * 0.5 - dp * 0.7 + maxf(0.0, 22.0 - dp) * 2.0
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
		var need := int(ceil(w.defenders(b) * float(cfg().need_f))) + int(cfg().need_add)
		if b.type == "burg":
			need = w.defenders(b) * 2 + 3  # an die Burg nur mit großer Übermacht (ab 3 Verteidigern nie)
		if n < need:
			continue
		var d := Vector2(b.pos).distance_to(Vector2(w.buildings[w.hq_of(TEAM)].pos))
		if d < best_d:
			best_d = d
			best = id
	if best != -1:
		var n := w._gather_attackers(best, true, TEAM)
		w.message.emit("Alarm! %d feindliche Soldaten greifen %s an!" % [n, Data.your(w.buildings[best].type)])
