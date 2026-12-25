class_name World
extends RefCounted
## Spielzustand der Karte: Gelände, Bäume, Felsen, Wege, Gebäude, Gebiet.

signal ground_changed   # Wege oder Gebiet geändert -> Bodenebene neu zeichnen
signal objects_changed  # Bäume, Felsen, Gebäude geändert
signal stock_changed
signal message(text: String)

const W := 64
const H := 64
const N8: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]
const NONE := Vector2i(-1, -1)

var terrain := PackedByteArray()
var tree := PackedByteArray()   # 0 = kein Baum, sonst Baumart 1..4
var rock := PackedByteArray()   # 0 = kein Fels, sonst Steinvorrat 1..9 (Größe = (Vorrat + 2) / 3)
var road := PackedByteArray()
var field := PackedByteArray()  # Acker: 0 = keiner, 1..3 wächst, 4 = reif
var grow := {}                  # Kachelindex -> Sekunden bis zur nächsten Wachstumsstufe
var reserved := {}              # Kacheln, zu denen gerade ein Arbeiter unterwegs ist
var land := PackedByteArray()   # Gebietsbesitzer: 0 = niemand, 1 = Spieler
var bmap := PackedInt32Array()  # Gebäude-ID je Kachel oder -1
var buildings := {}             # ID -> {id, type, pos, done, progress}
var stock := {}
var connected := {}             # Wegkacheln, die mit der Burg verbunden sind
var hq_id := -1
var _next_id := 1
var _astar := AStarGrid2D.new()
var _astar_enemy := AStarGrid2D.new()
var ai: Ai
var map_seed := 0
var loading := false   # beim Laden: Gebiet erst am Ende berechnen
var loaded_goal := 0
var over := false   # Spiel entschieden
var time := 0.0
signal game_ended(won: bool)
var _astar_dirty := true
var settlers := 0
var settler_shortage := false   # Baustellen/Wohnhäuser warten auf Siedler (Kaserne bildet dann nicht aus)
const KASERNE_RESERVE := 3      # so viele freie Siedler lässt die Kaserne mindestens übrig
## Freie Soldaten = Besatzung der eigenen Burg (nur lesen; ändern über add_unit/take_unit).
var soldiers: int:
	get:
		return buildings[hq_id].soldiers if buildings.has(hq_id) and buildings[hq_id].team == 0 else 0
var troops: Array[Dictionary] = []  # laufende und kämpfende Soldaten
var enemy_hq := -1

const TROOP_SPEED := 1.6
const ATTACK_RANGE := 16.0
const HQ_RANGE := 28.0       # Soldaten aus der Burg reichen weiter
const MAX_ATTACKERS := 8
var techs := {}        # erforschte Techniken
var epoch := 0
var knowledge := 0     # Wissen zum Erforschen
var difficulty := "gemuetlich"  # Schlüssel in Data.DIFFICULTIES
var provoked := false           # hat der Spieler schon angegriffen? (Gemütlich: erst dann greift der Gegner an)
signal research_changed
var carriers: Array[Dictionary] = []
var _dispatch_timer := 0.0

const CARRIER_SPEED := 1.8  # Kacheln pro Sekunde


func idx(c: Vector2i) -> int:
	return c.y * W + c.x


func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < W and c.y < H


# --- Kartenerzeugung -------------------------------------------------------

func generate(seed_value: int) -> void:
	var n := W * H
	terrain.resize(n)
	tree.resize(n)
	rock.resize(n)
	road.resize(n)
	field.resize(n)
	field.fill(0)
	grow.clear()
	reserved.clear()
	land.resize(n)
	tree.fill(0)
	rock.fill(0)
	road.fill(0)
	land.fill(0)
	bmap.resize(n)
	bmap.fill(-1)
	buildings.clear()
	stock = Data.START_STOCK.duplicate()
	techs.clear()
	epoch = 0
	knowledge = 0
	settlers = Data.START_SETTLERS
	troops.clear()
	carriers.clear()
	clearing.clear()
	provoked = false
	map_seed = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var hn := FastNoiseLite.new()
	hn.seed = seed_value
	hn.frequency = 0.045
	hn.fractal_octaves = 4
	var fn := FastNoiseLite.new()
	fn.seed = seed_value + 7
	fn.frequency = 0.08
	for y in H:
		for x in W:
			var d := maxf(absf(x - W * 0.5), absf(y - H * 0.5)) / (W * 0.5)
			var h := hn.get_noise_2d(x, y) - pow(d, 4.0) * 0.9 + 0.06
			var t := Data.WIESE
			if h < -0.2:
				t = Data.WASSER
			elif h < -0.13:
				t = Data.SAND
			elif h > 0.32:
				t = Data.BERG
			var i := y * W + x
			terrain[i] = t
			if t == Data.WIESE and ((fn.get_noise_2d(x, y) > 0.15 and rng.randf() < 0.7) or rng.randf() < 0.03):
				tree[i] = rng.randi_range(1, 4)
	# Felsen am Gebirgsrand und vereinzelt auf Wiesen
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			var i := idx(c)
			if terrain[i] != Data.WIESE or tree[i] != 0:
				continue
			if (_near(c, Data.BERG, 1) and rng.randf() < 0.35) or rng.randf() < 0.008:
				rock[i] = rng.randi_range(3, 9)
	_place_start(rng)
	for a in [_astar, _astar_enemy]:
		a.region = Rect2i(0, 0, W, H)
		a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		a.update()
	over = false
	time = 0.0
	ai = Ai.new(self) if enemy_hq != -1 else null
	_astar_dirty = true


func _near(c: Vector2i, t: int, r: int) -> bool:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var o := c + Vector2i(dx, dy)
			if inside(o) and terrain[idx(o)] == t:
				return true
	return false


func _place_start(rng: RandomNumberGenerator) -> void:
	# Startplatz zufällig unter allen guten Plätzen der Karte wählen (nicht immer die Mitte)
	var cands: Array[Vector2i] = []
	var scores: Array[int] = []
	var top := 0
	for y in range(9, H - 9, 2):
		for x in range(9, W - 9, 2):
			var score := 0
			var ok := true
			for dy in range(-6, 7):
				for dx in range(-6, 7):
					var t := terrain[idx(Vector2i(x + dx, y + dy))]
					if absi(dx) <= 2 and absi(dy) <= 2 and t != Data.WIESE:
						ok = false
					if t == Data.WIESE:
						score += 1
			if ok:
				cands.append(Vector2i(x, y))
				scores.append(score)
				top = maxi(top, score)
	var good: Array[Vector2i] = []
	for k in cands.size():
		if scores[k] >= top * 0.8:
			good.append(cands[k])
	var best := Vector2i(W / 2, H / 2)
	if not good.is_empty():
		best = good[rng.randi() % good.size()]
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var o := best + Vector2i(dx, dy)
			tree[idx(o)] = 0
			rock[idx(o)] = 0
	# Genug Bäume und Felsen im Startgebiet sicherstellen
	var trees := 0
	var rocks := 0
	for dy in range(-9, 10):
		for dx in range(-9, 10):
			var o := best + Vector2i(dx, dy)
			if inside(o):
				trees += int(tree[idx(o)] > 0)
				rocks += int(rock[idx(o)] > 0)
	var tries := 0
	while (trees < 25 or rocks < 8) and tries < 2000:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(4.5, 8.5)
		var o := best + Vector2i(roundi(cos(a) * r), roundi(sin(a) * r))
		if not inside(o) or terrain[idx(o)] != Data.WIESE or tree[idx(o)] or rock[idx(o)]:
			continue
		if rocks < 8:
			rock[idx(o)] = rng.randi_range(6, 9)
			rocks += 1
		else:
			tree[idx(o)] = rng.randi_range(1, 4)
			trees += 1
	hq_id = place("burg", best, true)
	set_units(buildings[hq_id], "krieger", Data.START_SOLDIERS)
	_place_enemy(rng, best)


# --- Abfragen --------------------------------------------------------------

func footprint(type: String, c: Vector2i) -> Array[Vector2i]:
	if Data.BUILDINGS[type].size == 2:
		return [c, c + Vector2i(-1, 0), c + Vector2i(0, -1), c + Vector2i(-1, -1)]
	return [c]


## Die Fahne vor der Tür: liegt eine Kachel unterhalb des Hauses.
func door(c: Vector2i) -> Vector2i:
	return c + Vector2i(1, 1)


func is_road(c: Vector2i) -> bool:
	return inside(c) and road[idx(c)] == 1


func building_at(c: Vector2i) -> int:
	return bmap[idx(c)] if inside(c) else -1


func _buildable(c: Vector2i, team := 0) -> bool:
	if not inside(c):
		return false
	var i := idx(c)
	return land[i] == team + 1 and terrain[i] == Data.WIESE and tree[i] == 0 and rock[i] == 0 \
		and bmap[i] == -1 and road[i] == 0 and field[i] == 0


func road_passable(c: Vector2i, team := 0) -> bool:
	if not inside(c):
		return false
	var i := idx(c)
	return land[i] == team + 1 and (terrain[i] == Data.WIESE or terrain[i] == Data.SAND) \
		and tree[i] == 0 and rock[i] == 0 and bmap[i] == -1 and field[i] == 0


## Leerer Text = Bauplatz geeignet (Kosten werden getrennt geprüft).
func placement_error(type: String, c: Vector2i, team := 0) -> String:
	for f in footprint(type, c):
		if not _buildable(f, team):
			return "Hier ist kein Platz." if inside(f) and land[idx(f)] == team + 1 else "Das liegt nicht in deinem Land."
	var d := door(c)
	if not road_passable(d, team):
		return "Vor der Tür ist kein Platz für die Fahne."
	if Data.BUILDINGS[type].get("mine", false) and not _near(c, Data.BERG, 1):
		return "Eine Mine muss direkt am Berg stehen."
	if Data.BUILDINGS[type].get("water", false) and not _near(c, Data.WASSER, 2):
		return "Der Fischer muss nah am Wasser stehen."
	if team == 0 and _blocks_passage(type, c, team):
		return "Das würde den letzten Durchgang versperren."
	return ""


# --- Durchgangsregel ---------------------------------------------------------

var _stamp := PackedInt32Array()
var _stamp_n := 0


## Kachel, über die später ein Weg führen könnte (Bäume, Felsen, Felder zählen als frei: sie verschwinden).
func _open(c: Vector2i, team: int) -> bool:
	if not inside(c):
		return false
	var i := idx(c)
	return land[i] == team + 1 and (terrain[i] == Data.WIESE or terrain[i] == Data.SAND) and bmap[i] == -1


## true, wenn das Gebäude an c freies Land in zwei getrennte Teile zerschneiden würde.
func _blocks_passage(type: String, c: Vector2i, team: int) -> bool:
	var fp := footprint(type, c)
	var lo: Vector2i = fp[0]
	var hi: Vector2i = fp[0]
	for f in fp:
		lo = Vector2i(mini(lo.x, f.x), mini(lo.y, f.y))
		hi = Vector2i(maxi(hi.x, f.x), maxi(hi.y, f.y))
	# Ring um das Gebäude im Uhrzeigersinn
	var ring: Array[Vector2i] = []
	for x in range(lo.x - 1, hi.x + 2):
		ring.append(Vector2i(x, lo.y - 1))
	for y in range(lo.y, hi.y + 2):
		ring.append(Vector2i(hi.x + 1, y))
	for x in range(hi.x, lo.x - 2, -1):
		ring.append(Vector2i(x, hi.y + 1))
	for y in range(hi.y, lo.y - 1, -1):
		ring.append(Vector2i(lo.x - 1, y))
	# freie Abschnitte auf dem Ring zählen; je einen Vertreter merken
	var reps: Array[Vector2i] = []
	var n := ring.size()
	for k in n:
		if _open(ring[k], team) and not _open(ring[(k - 1 + n) % n], team):
			reps.append(ring[k])
	if reps.size() <= 1:
		return false  # nur ein zusammenhängender freier Rand: kann nichts abschneiden
	# Getrennte Gebiete suchen; winzige Nischen (unter POCKET Kacheln) dürfen zugebaut werden.
	if _stamp.size() != W * H:
		_stamp.resize(W * H)
		_stamp.fill(0)
	var mark := _new_mark(fp)
	var big: Array[Vector2i] = []
	for r in reps:
		if _stamp[idx(r)] == mark:
			continue  # gehört zu einem schon gefundenen Gebiet
		if _flood(r, mark, W * H if big.is_empty() else POCKET, team) >= POCKET:
			big.append(r)
	if big.size() <= 1:
		return false
	# Das erste große Gebiet wurde ganz durchsucht; liegt ein weiteres großes außerhalb, ist es abgeschnitten.
	# (Sonderfall: erst eine Nische, dann ein großes Gebiet – dann das große Gebiet vollständig prüfen.)
	var mark2 := _new_mark(fp)
	_flood(big[0], mark2, W * H, team)
	for k in range(1, big.size()):
		if _stamp[idx(big[k])] != mark2:
			return true
	return false


const POCKET := 8


func _new_mark(fp: Array[Vector2i]) -> int:
	_stamp_n += 1
	for f in fp:
		_stamp[idx(f)] = _stamp_n  # die neuen Kacheln gelten als besetzt
	return _stamp_n


## Füllt freie Kacheln ab start mit mark (höchstens limit Stück) und gibt die Anzahl zurück.
func _flood(start: Vector2i, mark: int, limit: int, team: int) -> int:
	var queue: Array[Vector2i] = [start]
	_stamp[idx(start)] = mark
	var head := 0
	while head < queue.size() and queue.size() < limit:
		var q: Vector2i = queue[head]
		head += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var o: Vector2i = q + d
			if _open(o, team) and _stamp[idx(o)] != mark:
				_stamp[idx(o)] = mark
				queue.append(o)
	return queue.size()


func missing_cost(type: String) -> String:
	var cost: Dictionary = Data.cost(type)
	for w in cost:
		if stock.get(w, 0) < cost[w]:
			return Data.WARE_NAMES[w]
	return ""


func has_road_link(b: Dictionary) -> bool:
	return connected.has(door(b.pos))


func door_owner(c: Vector2i) -> int:
	for id in buildings:
		if door(buildings[id].pos) == c:
			return id
	return -1


# --- Aktionen --------------------------------------------------------------

func place(type: String, c: Vector2i, instant := false, team := 0) -> int:
	var id := _next_id
	_next_id += 1
	var b := {"id": id, "type": type, "pos": c, "done": instant, "progress": 1.0 if instant else 0.0}
	if not instant:
		# Baustelle: Material wird von Trägern gebracht, ein Bauarbeiter baut.
		b.need = Data.cost(type, team).duplicate()
		b.sent = {}
		b.arrived = {}
		b.builder = false
		b.builder_sent = false
	b.timer = 0.0
	b.made = 0
	b.level = 1
	b.team = team
	b.soldiers = 0
	b.units = {}                 # Truppenart -> Anzahl (Summe = soldiers)
	b.want = -1                  # gewünschte Besatzung (-1 = voll)
	b.train = "krieger"          # Kaserne: was ausgebildet wird
	b.sold_sent = 0
	b.queue = []
	b.duel = 0.0
	# Betrieb: Eingangslager, fertige Waren an der Fahne, Arbeiter
	b.input = {}
	b.in_sent = {}
	b.out = 0
	b.out_claimed = 0
	b.worker = false
	b.worker_sent = false
	b.state = "drinnen"
	b.wpos = Vector2(door(c))
	b.wtarget = NONE
	b.carry = ""
	b.note = ""
	buildings[id] = b
	for f in footprint(type, c):
		bmap[idx(f)] = id
	var d := door(c)
	road[idx(d)] = 1
	tree[idx(d)] = 0
	rock[idx(d)] = 0
	if instant:
		_recompute_land()
	_changed()
	return id


func road_path(a: Vector2i, b: Vector2i, team := 0) -> Array[Vector2i]:
	if team == 0:
		if not has_road_or_plan(a) or not road_plannable(b) or a == b:
			return []
	elif not is_road(a) or not road_passable(b, team) or a == b:
		return []
	var astar := _astar if team == 0 else _astar_enemy
	if team == 0 and _astar_dirty or team == 1:
		for y in H:
			for x in W:
				var c := Vector2i(x, y)
				if team == 0:
					# Wege haben Vorrang: Bäume, Felsen, Felder werden später geräumt, kosten aber Umweg-Punkte
					astar.set_point_solid(c, not road_plannable(c))
					astar.set_point_weight_scale(c, 1.0 if road_passable(c) or is_road(c) else 3.0)
				else:
					astar.set_point_solid(c, not road_passable(c, team))
		if team == 0:
			_astar_dirty = false
	return astar.get_id_path(a, b)


## Kachel, über die der Spieler einen Weg planen darf (Hindernisse werden geräumt).
func road_plannable(c: Vector2i) -> bool:
	if not inside(c):
		return false
	var i := idx(c)
	return land[i] == 1 and (terrain[i] == Data.WIESE or terrain[i] == Data.SAND) and bmap[i] == -1


func has_road_or_plan(c: Vector2i) -> bool:
	return inside(c) and road[idx(c)] != 0


## Legt den Weg an. Kacheln mit Baum, Fels oder Feld werden als „geplant“ (2) abgesteckt.
## Gibt die Zahl der Kacheln zurück, die erst geräumt werden müssen.
func build_road(path: Array[Vector2i]) -> int:
	var planned := 0
	for c in path:
		var i := idx(c)
		if road[i] == 1:
			continue
		if tree[i] != 0 or rock[i] != 0 or field[i] != 0:
			road[i] = 2
			planned += 1
		else:
			road[i] = 1
	_changed()
	return planned


## Reißt Gebäude oder Wegstück an der Kachel ab. Gibt eine Meldung zurück.
func remove_at(c: Vector2i, id := -1) -> String:
	if id == -1:
		id = building_at(c)
	if id == -1:
		id = door_owner(c)
	if id != -1:
		if id == hq_id:
			return "Die Burg kann nicht abgerissen werden."
		var b: Dictionary = buildings[id]
		if b.team != 0:
			return "Feindliche Gebäude kann man nur erobern."
		var hqb: Dictionary = buildings[hq_id]
		for u in b.units:
			for k in b.units[u]:
				add_unit(hqb, u)
		if b.done:
			var cost: Dictionary = Data.cost(b.type, b.team)
			for w in cost:
				stock[w] += cost[w] / 2
			for w in b.input:
				if w != "nahrung":
					stock[w] += b.input[w]
			if b.out > 0:
				stock[Data.BUILDINGS[b.type].makes] += b.out
			if b.worker:
				settlers += 1
			reserved.erase(b.wtarget)
		else:
			for w in b.arrived:
				stock[w] += b.arrived[w]
			if b.builder:
				settlers += 1
		for f in footprint(b.type, b.pos):
			bmap[idx(f)] = -1
		buildings.erase(id)
		_recall_carriers(id)
		var d := door(b.pos)
		var lonely := true
		for n in N8:
			if is_road(d + n):
				lonely = false
		if lonely:
			road[idx(d)] = 0
		for t in troops:
			if t.target == id and t.kind == "besetzen":
				_send_home(t)
		if b.done and Data.BUILDINGS[b.type].has("land"):
			_recompute_land()
		stock_changed.emit()
		_changed()
		return "%s abgerissen." % Data.BUILDINGS[b.type].name
	if has_road_or_plan(c):
		road[idx(c)] = 0
		_changed()
		return ""
	return "Hier gibt es nichts abzureißen."


func update(delta: float) -> bool:
	var visual := false
	if over:
		return false
	time += delta
	if ai and ai.tick(delta):
		visual = true
	_dispatch_timer -= delta
	if _dispatch_timer <= 0.0:
		_dispatch_timer = 0.35
		_dispatch()
	if _move_carriers(delta):
		visual = true
	if Production.grow_tick(self, delta):
		visual = true
	if _military(delta):
		visual = true
	for id in buildings:
		var b: Dictionary = buildings[id]
		var def: Dictionary = Data.BUILDINGS[b.type]
		if b.team != 0:
			continue
		if b.done:
			if Production.tick(self, b, delta):
				visual = true
			continue
		if not b.builder or not _materials_complete(b):
			continue
		var before := int(b.progress * 10.0)
		var t: float = def.time * (0.7 if b.type == "wachturm" and Data.has_skill("palisaden") else 1.0)
		b.progress = minf(1.0, b.progress + delta * bonus("build") / t)
		if int(b.progress * 10.0) != before:
			visual = true
		if b.progress >= 1.0:
			b.done = true
			message.emit("%s ist fertig gebaut." % def.name)
			# Bauarbeiter geht heim
			var home := path_from_storage(door(b.pos))
			if home.is_empty():
				settlers += 1
			else:
				home.reverse()
				_spawn("rueckweg", home, "", -1, false)
			if def.has("land"):
				_recompute_land()
				ground_changed.emit()
				_astar_dirty = true
	return visual


# --- Träger ----------------------------------------------------------------

func _materials_complete(b: Dictionary) -> bool:
	for w in b.need:
		if b.arrived.get(w, 0) < b.need[w]:
			return false
	return true


func population() -> int:
	return settlers + carriers.size() + buildings.values().filter(
		func(b: Dictionary) -> bool: return (not b.done and b.builder) or (b.done and b.worker)).size()


## Kürzester Weg über das Wegenetz vom nächsten Lager zur Kachel (leer, wenn keins erreichbar).
func path_from_storage(target: Vector2i) -> Array[Vector2i]:
	var stores := {}
	for id in buildings:
		var b: Dictionary = buildings[id]
		if b.done and b.team == 0 and Data.BUILDINGS[b.type].get("storage", false):
			stores[door(b.pos)] = true
	if stores.is_empty() or not is_road(target):
		return []
	var parent := {target: target}
	var queue: Array[Vector2i] = [target]
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		if stores.has(c):
			var path: Array[Vector2i] = [c]
			while c != target:
				c = parent[c]
				path.append(c)
			return path
		for n in N8:
			var o := c + n
			if is_road(o) and not parent.has(o):
				parent[o] = c
				queue.append(o)
	return []


# --- Arbeitsverteilung nach Engpässen ----------------------------------------
# Jede mögliche Aufgabe bekommt eine Dringlichkeit; freie Siedler übernehmen die dringendsten zuerst.
# Knappheit einer Ware = (Bedarf + 1) / (verfügbar + 1): > 1 heißt Engpass, egal in welchem Bereich.
# Fehlen Siedler für eine dringende Aufgabe, legt der Arbeiter mit der am wenigsten gebrauchten Ware
# seine Arbeit nieder.

const PRIO_BUILDER := 70.0     # Bauarbeiter für eine Baustelle
const PRIO_SITE := 60.0        # Material zur Baustelle
const PRIO_CLEAR := 55.0       # geplanten Weg freiräumen
const PRIO_FOOD := 25.0        # Nahrung ins Wohnhaus (× Siedlerknappheit)
const PRIO_PICKUP := 14.0      # fertige Ware abholen (× Knappheit)
const PRIO_HIRE := 16.0        # Arbeiter einstellen (× Knappheit seiner Ware)
const PRIO_INPUT := 12.0       # Rohstoff in einen Betrieb liefern (× Knappheit seines Erzeugnisses)
const URGENT := 30.0           # ab hier darf ein Arbeiter abgezogen werden
const RECALL_COOLDOWN := 60.0  # abgezogene Betriebe werden so lange nur zögerlich neu besetzt

var scarcity := {}             # Ware -> Knappheit (für Anzeige und Tests)

const CLEAR_TIME := 4.0      # Sekunden, um eine Wegkachel freizuräumen
const MAX_CLEARERS := 3
var clearing := {}            # Kachel-Index -> true, solange ein Siedler unterwegs ist


## Bedarf und Verfügbarkeit aller Waren -> Knappheit je Ware.
func _compute_scarcity() -> Dictionary:
	var need := {}
	var have := stock.duplicate()
	var food := 0
	for f in Data.FOODS:
		food += stock.get(f, 0)
	for c in carriers:  # schon unterwegs ins Lager
		if c.kind == "rueckweg" and c.ware != "":
			have[c.ware] = have.get(c.ware, 0) + 1
	for id in buildings:
		var b: Dictionary = buildings[id]
		if b.team != 0:
			continue
		var def: Dictionary = Data.BUILDINGS[b.type]
		if not b.done:
			for w in b.need:
				need[w] = need.get(w, 0.0) + 3.0 * (b.need[w] - b.sent.get(w, 0))
			continue
		var m: String = def.get("makes", "")
		if m != "":
			have[m] = have.get(m, 0) + b.out  # liegt schon an der Fahne
		if def.has("houses"):
			if b.made < Data.houses(b) and b.input.get("nahrung", 0) + b.in_sent.get("nahrung", 0) < 1:
				need["nahrung"] = need.get("nahrung", 0.0) + 2.0
			continue
		if def.get("worker", false) and not b.worker_sent and def.get("tool", false):
			need["werkzeug"] = need.get("werkzeug", 0.0) + 3.0
		if b.worker:
			for slot in input_slots(b):
				if b.input.get(slot, 0) + b.in_sent.get(slot, 0) < 1:
					need[slot] = need.get(slot, 0.0) + 1.0
	var sc := {}
	for w in Data.WARE_ORDER:
		sc[w] = (need.get(w, 0.0) + 1.0) / (have.get(w, 0) + 1.0)
	for f in Data.FOODS:
		have["nahrung"] = have.get("nahrung", 0) + have.get(f, 0) - stock.get(f, 0)
	sc["nahrung"] = (need.get("nahrung", 0.0) + 1.0) / (food + have.get("nahrung", 0) + 1.0)
	# Nahrung ist auch Rohstoff fürs Bevölkerungswachstum: Fisch/Brot so knapp wie Nahrung
	for f in Data.FOODS:
		sc[f] = maxf(sc[f], sc["nahrung"])
	sc["wissen"] = 1.0
	sc["soldat"] = 0.4
	return sc


## Wie wichtig der Arbeiter eines Betriebs gerade ist.
func _worker_value(b: Dictionary, sc: Dictionary) -> float:
	var m: String = Data.BUILDINGS[b.type].get("makes", "")
	if m == "soldat" and b.get("train", "krieger") == "aus":
		return 0.0
	return PRIO_HIRE * sc.get(m, 1.0)


## Alle Aufgaben, die gerade einen Siedler brauchen: [Dringlichkeit, Art, Gebäude/Kachel, Ware/Slot].
func _collect_jobs(sc: Dictionary, free_people: int) -> Array:
	var jobs := []
	# Siedlerknappheit: wie viele Aufgaben warten im Verhältnis zu freien Siedlern
	var waiting_people := 0
	for id in buildings:
		var b: Dictionary = buildings[id]
		if b.team == 0 and not b.done and not b.builder_sent:
			waiting_people += 1
	var people_sc := (waiting_people + 2.0) / (free_people + 1.0)
	for id in buildings:
		var b: Dictionary = buildings[id]
		if b.team != 0 or not has_road_link(b):
			continue
		var def: Dictionary = Data.BUILDINGS[b.type]
		if not b.done:
			if not b.builder_sent:
				jobs.append([PRIO_BUILDER, "bau", id, ""])
			for w in Data.WARE_ORDER:
				if b.need.has(w) and b.sent.get(w, 0) < b.need[w] and stock.get(w, 0) > 0:
					jobs.append([PRIO_SITE + sc.get(w, 1.0), "material", id, w])
					break  # je Baustelle eine Lieferung pro Runde
			continue
		var m: String = def.get("makes", "")
		# fertige Ware abholen; volle Fahne blockiert den Betrieb -> dringender
		if m != "" and m != "wissen" and m != "soldat" and b.out - b.out_claimed > 0:
			var full := 1.5 if b.out >= Production.MAX_OUT else 1.0
			jobs.append([PRIO_PICKUP * sc.get(m, 1.0) * full, "abholen", id, m])
		if def.has("houses"):
			if b.made >= Data.houses(b):
				continue
			if b.input.get("nahrung", 0) + b.in_sent.get("nahrung", 0) < 1 and _food_in_stock() != "":
				jobs.append([PRIO_FOOD * maxf(1.0, people_sc), "input", id, "nahrung"])
			if def.has("bonus_input") and Data.has_skill("met") and stock.get("met", 0) > 0 \
					and b.input.get("met", 0) + b.in_sent.get("met", 0) < 2:
				jobs.append([PRIO_FOOD * 0.8, "input", id, "met"])
			continue
		if def.get("worker", false) and not b.worker_sent:
			var v := _worker_value(b, sc)
			if b.get("recalled_at", -1e9) + RECALL_COOLDOWN > time:
				v *= 0.4
			if v > 0.0:
				jobs.append([v, "einstellen", id, ""])
			continue
		if not b.worker:
			continue
		for slot in input_slots(b):
			if b.input.get(slot, 0) + b.in_sent.get(slot, 0) >= 2 or stock.get(slot, 0) <= 0:
				continue
			jobs.append([PRIO_INPUT * sc.get(m, 1.0), "input", id, slot])
	# geplante Wege freiräumen
	var free_slots := MAX_CLEARERS - clearing.size()
	if free_slots > 0:
		for i in W * H:
			if road[i] != 2 or clearing.has(i):
				continue
			if tree[i] == 0 and rock[i] == 0 and field[i] == 0:
				continue  # wird in _finish_planned_roads zum Weg
			jobs.append([PRIO_CLEAR, "roden", i, ""])
			free_slots -= 1
			if free_slots <= 0:
				break
	jobs.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	return jobs


func _food_in_stock() -> String:
	for f in Data.FOODS:
		if stock.get(f, 0) > 0:
			return f
	return ""


## Frei gewordene geplante Wegstücke zu Wegen machen.
func _finish_planned_roads() -> void:
	var changed := false
	for i in W * H:
		if road[i] == 2 and tree[i] == 0 and rock[i] == 0 and field[i] == 0:
			road[i] = 1
			changed = true
	if changed:
		_changed()


## Führt eine Aufgabe aus; false, wenn sie gerade nicht geht (kein Weg, kein Werkzeug ...).
func _do_job(j: Array) -> bool:
	var kind: String = j[1]
	if kind == "roden":
		var i: int = j[2]
		var c := Vector2i(i % W, i / W)
		var path: Array[Vector2i] = []
		for n in N8:
			if is_road(c + n):
				path = path_from_storage(c + n)
				if not path.is_empty():
					break
		if path.is_empty():
			return false  # noch nicht angeschlossen: erst das Nachbarstück
		path.append(c)
		clearing[i] = true
		_spawn("roder", path, "", -1)
		carriers[-1].tile = i
		carriers[-1].t = 0.0
		return true
	var id: int = j[2]
	var b: Dictionary = buildings[id]
	var def: Dictionary = Data.BUILDINGS[b.type]
	if kind == "einstellen" and def.get("tool", false) and stock.werkzeug <= 0:
		b.note = "Kein Werkzeug für einen Arbeiter!"
		return false
	var ware: String = j[3]
	if kind == "input":
		ware = _food_in_stock() if j[3] == "nahrung" else j[3]
		if ware == "" or stock.get(ware, 0) <= 0:
			return false
	elif kind == "material" and stock.get(ware, 0) <= 0:
		return false
	var path := path_from_storage(door(b.pos))
	if path.is_empty():
		return false
	match kind:
		"bau":
			b.builder_sent = true
			_spawn("bauarbeiter", path, "", id)
		"material":
			b.sent[ware] = b.sent.get(ware, 0) + 1
			stock[ware] -= 1
			_spawn("traeger", path, ware, id)
		"abholen":
			b.out_claimed += 1
			_spawn("abholer", path, "", id)
		"einstellen":
			if def.get("tool", false):
				stock.werkzeug -= 1
			b.worker_sent = true
			b.note = ""
			_spawn("arbeiter", path, "werkzeug" if def.get("tool", false) else "", id)
		"input":
			stock[ware] -= 1
			b.in_sent[j[3]] = b.in_sent.get(j[3], 0) + 1
			_spawn("traeger", path, ware, id, true, j[3])
	return true


func _dispatch() -> void:
	_finish_planned_roads()
	var sc := _compute_scarcity()
	scarcity = sc
	var jobs := _collect_jobs(sc, settlers)
	var top_waiting := 0.0
	for j in jobs:
		if settlers <= 0:
			top_waiting = maxf(top_waiting, j[0])
			continue
		# einen Siedler fürs Tragen zurückhalten: Dauerstellen nur, wenn noch einer übrig bleibt
		if j[1] == "einstellen" and settlers <= 1 and j[0] < URGENT:
			continue
		_do_job(j)
	settler_shortage = top_waiting >= URGENT
	if settler_shortage:
		_free_worker(sc, top_waiting)


## Bei Siedlermangel: der Arbeiter, dessen Ware am wenigsten gebraucht wird, legt die Arbeit nieder –
## aber nur, wenn die wartende Aufgabe deutlich wichtiger ist als seine Arbeit.
func _free_worker(sc: Dictionary, waiting: float) -> void:
	for c in carriers:
		if c.kind == "rueckweg":
			return  # es kommen ohnehin gleich Siedler zurück
	var best := -1
	var best_v := 1e9
	for id in buildings:
		var b: Dictionary = buildings[id]
		if b.team != 0 or not b.done or not b.worker or b.state != "drinnen" or not has_road_link(b):
			continue
		var v := _worker_value(b, sc)
		if v < best_v:
			best_v = v
			best = id
	if best == -1 or waiting < best_v * 1.3 + 5.0:
		return
	var b: Dictionary = buildings[best]
	var path := path_from_storage(door(b.pos))
	if path.is_empty():
		return
	path.reverse()
	var def: Dictionary = Data.BUILDINGS[b.type]
	b.worker = false
	b.worker_sent = false
	b.timer = 0.0
	b.recalled_at = time
	var job: String = Data.WORKER_NAMES.get(b.type, "Arbeiter")
	b.note = "Der %s hilft an einem Engpass aus." % job
	_spawn("rueckweg", path, "werkzeug" if def.get("tool", false) else "", -1, false)
	message.emit("Engpass: Der %s legt die Arbeit nieder und hilft aus." % job)


func _spawn(kind: String, path: Array[Vector2i], ware: String, target: int, from_pool := true, slot := "") -> void:
	if from_pool:
		settlers -= 1
	carriers.append({"kind": kind, "path": path, "i": 0, "f": 0.0, "ware": ware, "target": target, "slot": slot})
	stock_changed.emit()


func _move_carriers(delta: float) -> bool:
	var visual := false
	for c in carriers.duplicate():
		var path: Array[Vector2i] = c.path
		var dt := delta
		while c.i < path.size() - 1:
			var step: Vector2i = path[c.i + 1] - path[c.i]
			var length := 1.41 if step.x != 0 and step.y != 0 else 1.0
			c.f += dt * CARRIER_SPEED * bonus("carrier") / length
			dt = 0.0
			if c.f < 1.0:
				break
			c.f -= 1.0
			c.i += 1
		if c.i < path.size() - 1:
			continue
		# angekommen
		var b: Dictionary = buildings.get(c.target, {})
		if c.kind == "roder":
			c.t += delta
			if c.t < CLEAR_TIME and road[c.tile] == 2:
				continue
			_finish_clearing(c)
			visual = true
			continue
		match c.kind:
			"traeger":
				if b.is_empty():
					stock[c.ware] += 1
				elif not b.done:
					b.arrived[c.ware] = b.arrived.get(c.ware, 0) + 1
					visual = true
				else:
					b.input[c.slot] = b.input.get(c.slot, 0) + 1
					b.in_sent[c.slot] = maxi(0, b.in_sent.get(c.slot, 0) - 1)
				_turn_back(c, path.size() - 2, 1.0)
			"bauarbeiter", "arbeiter":
				if b.is_empty():
					if c.ware != "":
						stock[c.ware] += 1
					_turn_back(c, path.size() - 2, 1.0)
				else:
					if c.kind == "bauarbeiter":
						b.builder = true
					else:
						b.worker = true
					carriers.erase(c)
			"abholer":
				var ware := ""
				if not b.is_empty():
					b.out_claimed = maxi(0, b.out_claimed - 1)
					if b.out > 0:
						b.out -= 1
						ware = Data.BUILDINGS[b.type].makes
						visual = true
				_turn_back(c, path.size() - 2, 1.0, ware)
			"rueckweg":
				if c.ware != "":
					stock[c.ware] += 1
				settlers += 1
				carriers.erase(c)
				stock_changed.emit()
	return visual


func _finish_clearing(c: Dictionary) -> void:
	var i: int = c.tile
	clearing.erase(i)
	var ware := ""
	if road[i] == 2:
		if tree[i] >= 1 and tree[i] <= 4:
			ware = "staemme"
		elif rock[i] > 0:
			ware = "stein"
		tree[i] = 0
		rock[i] = 0
		field[i] = 0
		grow.erase(i)
		reserved.erase(Vector2i(i % W, i / W))
		road[i] = 1
		_changed()
	var path: Array[Vector2i] = c.path
	_turn_back(c, path.size() - 2, 1.0, ware)


## Lässt einen Träger umkehren; i/f beschreiben seine Lage zwischen path[i] und path[i+1].
func _turn_back(c: Dictionary, i: int, f: float, ware := "") -> void:
	var path: Array[Vector2i] = c.path
	var back: Array[Vector2i] = path.slice(0, mini(i + 2, path.size()))
	back.reverse()
	c.kind = "rueckweg"
	c.ware = ware
	c.path = back
	c.i = 0
	c.f = 1.0 - f if back.size() > 1 else 0.0
	if back.size() < 2:
		c.f = 0.0


func _recall_carriers(id: int) -> void:
	for c in carriers:
		if c.target == id and c.kind != "rueckweg":
			_turn_back(c, c.i, c.f, c.ware)


func _changed() -> void:
	_astar_dirty = true
	_update_network()
	ground_changed.emit()
	objects_changed.emit()


func _update_network() -> void:
	connected.clear()
	if not buildings.has(hq_id):
		return
	var start := door(buildings[hq_id].pos)
	var todo: Array[Vector2i] = [start]
	connected[start] = true
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for n in N8:
			var o := c + n
			if is_road(o) and not connected.has(o):
				connected[o] = true
				todo.append(o)


## Gebiet neu berechnen. Bereits besessenes Land bleibt beim Besitzer, solange eines seiner Gebäude
## es noch abdeckt – neue Türme nehmen nur freies Land. conquered: frisch erobertes Gebäude, dessen
## Umkreis an den Eroberer fällt.
func _recompute_land(conquered := -1) -> void:
	if loading:
		return
	var prev := land.duplicate()
	land.fill(0)
	var best := PackedFloat32Array()
	best.resize(W * H)
	best.fill(1e9)
	var covers := [PackedByteArray(), PackedByteArray()]
	for k in 2:
		covers[k].resize(W * H)
	var forced := PackedByteArray()
	forced.resize(W * H)
	for id in buildings:
		var b: Dictionary = buildings[id]
		var r: int = Data.BUILDINGS[b.type].get("land", 0)
		if r == 0 or not b.done:
			continue
		if b.type != "burg" and b.soldiers <= 0:
			continue  # unbesetzte Türme halten kein Land
		if b.type == "wachturm":
			if b.team == 0:
				r += int(bonus("tower", 0.0))
			elif ai and ai.techs.has("befestigung"):
				r += 2
		var cov: PackedByteArray = covers[b.team]
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var o: Vector2i = b.pos + Vector2i(dx, dy)
				var d2 := dx * dx + dy * dy
				if not inside(o) or d2 > r * r + r:
					continue
				var i := idx(o)
				cov[i] = 1
				if id == conquered:
					forced[i] = 1
				var score := float(d2) / float(r * r)
				if score < best[i]:
					best[i] = score
					land[i] = b.team + 1
	for i in W * H:
		if forced[i] == 1:
			land[i] = buildings[conquered].team + 1
			continue
		var p: int = prev[i]
		if p != 0 and covers[p - 1][i] == 1:
			land[i] = p
	# zivile Gebäude in fremdem Land brennen ab
	for id in buildings.keys():
		var b: Dictionary = buildings[id]
		if id == hq_id or Data.BUILDINGS[b.type].has("military"):
			continue
		if land[idx(b.pos)] != b.team + 1:
			for f in footprint(b.type, b.pos):
				bmap[idx(f)] = -1
			buildings.erase(id)
			_recall_carriers(id)
			if b.team == 0:
				settlers += int(b.get("worker", false)) + int(not b.done and b.get("builder", false))
				message.emit("%s ist an den Feind gefallen." % Data.BUILDINGS[b.type].name)
	# Wege in fremdem Land verschwinden
	for i in W * H:
		if road[i] != 0 and land[i] != 1 and bmap[i] == -1:
			var keep := false
			for id in buildings:
				if idx(door(buildings[id].pos)) == i:
					keep = true
			if not keep:
				road[i] = 0


## Test-Abkürzung (#demo): kleine Siedlung mit Wegen anlegen.
func demo_setup() -> void:
	var hq: Vector2i = buildings[hq_id].pos
	var hd := door(hq)
	for t in ["holzfaeller", "saegewerk", "steinbruch", "foerster", "fischer", "gelehrtenhaus", "werkzeugmacher", "wohnhaus"]:
		var done := false
		for r in range(2, 9):
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var c := hq + Vector2i(dx, dy)
					if done or placement_error(t, c) != "":
						continue
					var id := place(t, c)
					var p := road_path(door(c), hd)
					if p.is_empty():
						remove_at(c, id)
						continue
					build_road(p)
					done = true


# --- Forschung -------------------------------------------------------------

func has_tech(id: String) -> bool:
	return id == "" or techs.has(id)


func building_unlocked(type: String) -> bool:
	return has_tech(Data.BUILDINGS[type].get("tech", ""))


## Leerer Text = erforschbar.
func research_error(id: String) -> String:
	var t: Dictionary = Data.TECHS[id]
	if techs.has(id):
		return "Schon erforscht."
	if t.epoch > epoch:
		return "Erst in der %s möglich." % Data.EPOCHS[t.epoch]
	for r in t.req:
		if not techs.has(r):
			return "Benötigt zuerst: %s." % Data.TECHS[r].name
	if knowledge < t.cost:
		return "Zu wenig Wissen (%d von %d)." % [knowledge, t.cost]
	return ""


func research(id: String) -> String:
	var err := research_error(id)
	if err != "":
		return err
	var t: Dictionary = Data.TECHS[id]
	knowledge -= t.cost
	techs[id] = true
	if t.has("epoch_up"):
		epoch = t.epoch_up
	if t.has("tower"):
		_recompute_land()
		_changed()
	research_changed.emit()
	stock_changed.emit()
	return "%s erforscht!" % t.name if not t.has("epoch_up") else "Die %s beginnt!" % Data.EPOCHS[epoch]


## Multiplikator aller erforschten Boni einer Art (carrier, build, fields) bzw. Summe (tower).
func bonus(kind: String, base := 1.0) -> float:
	var v := base
	for id in techs:
		var t: Dictionary = Data.TECHS[id]
		if t.has(kind):
			v = v + t[kind] if kind == "tower" else v * t[kind]
	return v


## Arbeitstempo eines Betriebs: Ausbaustufe × Forschung.
func work_speed(b: Dictionary) -> float:
	var f: float = Data.LEVEL_SPEED[b.get("level", 1) - 1]
	for id in techs:
		var boost: Dictionary = Data.TECHS[id].get("boost", {})
		if boost.has("types") and b.type in boost.types:
			f *= boost.f
	if b.type in ["holzfaeller", "foerster"] and Data.has_skill("waldvolk", b.team):
		f *= 1.25
	return f


func upgrade_error(b: Dictionary) -> String:
	var def: Dictionary = Data.BUILDINGS[b.type]
	if not b.done or not Data.upgradable(b.type) or b.team != 0:
		return "Dieses Gebäude kann nicht ausgebaut werden."
	if b.type == "wachturm" and b.soldiers <= 0:
		return "Erst besetzen, dann ausbauen."
	if b.level >= 3:
		return "Höchste Stufe erreicht."
	var up: Dictionary = Data.UPGRADES[b.level]
	if not techs.has(up.tech):
		return "Benötigt Forschung: %s." % Data.TECHS[up.tech].name
	for w in up.cost:
		if stock.get(w, 0) < up.cost[w]:
			return "Nicht genug %s." % Data.WARE_NAMES[w]
	return ""


func upgrade(id: int) -> String:
	var b: Dictionary = buildings.get(id, {})
	if b.is_empty():
		return ""
	var err := upgrade_error(b)
	if err != "":
		return err
	var up: Dictionary = Data.UPGRADES[b.level]
	for w in up.cost:
		stock[w] -= up.cost[w]
	var to := Data.level_name(b.type, b.level + 1, true)
	b.level += 1
	stock_changed.emit()
	objects_changed.emit()
	return "%s %s ausgebaut." % [Data.BUILDINGS[b.type].name, to]


# --- Militär ---------------------------------------------------------------

func _place_enemy(rng: RandomNumberGenerator, player: Vector2i) -> void:
	var best := NONE
	var best_score := -1.0
	for y in range(6, H - 6):
		for x in range(6, W - 6):
			var c := Vector2i(x, y)
			var d := Vector2(c).distance_to(Vector2(player))
			if d < 22.0:
				continue
			var ok := true
			var meadow := 0
			for dy in range(-4, 5):
				for dx in range(-4, 5):
					var t := terrain[idx(c + Vector2i(dx, dy))]
					if absi(dx) <= 2 and absi(dy) <= 2 and t != Data.WIESE:
						ok = false
					meadow += int(t == Data.WIESE)
			var score := meadow + d * 0.5
			if ok and score > best_score:
				best_score = score
				best = c
	if best == NONE:
		return
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			tree[idx(best + Vector2i(dx, dy))] = 0
			rock[idx(best + Vector2i(dx, dy))] = 0
	enemy_hq = place("burg", best, true, 1)
	set_units(buildings[enemy_hq], "krieger", Data.ENEMY_GARRISON.burg)
	# zwei Wachtürme Richtung Spieler, leicht versetzt
	var dir := (Vector2(player) - Vector2(best)).normalized()
	for ang in [-0.7, 0.7]:
		for dist in [7.0, 6.0, 8.0, 5.0]:
			var c := best + Vector2i((dir.rotated(ang) * dist).round())
			if _free_for_enemy(c):
				var id := place("wachturm", c, true, 1)
				set_units(buildings[id], "krieger", Data.ENEMY_GARRISON.wachturm)
				break
	_recompute_land()


func _free_for_enemy(c: Vector2i) -> bool:
	for t in [c, door(c)]:
		if not inside(t):
			return false
		var i := idx(t)
		if terrain[i] != Data.WIESE or bmap[i] != -1 or road[i] != 0:
			return false
		tree[i] = 0
		rock[i] = 0
	return true


func strength(team: int) -> float:
	if team == 0:
		var met := 1.15 if Data.has_skill("met") and stock.get("met", 0) > 0 else 1.0
		return bonus("soldier") * met
	return ai.soldier_strength() if ai else 1.0


func capacity(b: Dictionary) -> int:
	var n: int = Data.BUILDINGS[b.type].get("military", 0)
	if b.type == "wachturm":
		n += b.get("level", 1) - 1  # Steinturm 3, Bergfried 4 Soldaten
	return n


## Gewünschte Besatzung (Spieler kann sie im Infofenster mit − / + einstellen).
## Spieler stellt die gewünschte Besatzung ein (Differenz -1 / +1).
func change_want(id: int, d: int) -> void:
	var b: Dictionary = buildings.get(id, {})
	if b.is_empty() or b.team != 0 or id == hq_id or capacity(b) == 0:
		return
	b.want = clampi(wanted(b) + d, 0, capacity(b))
	b.want = wanted(b)


func set_train(id: int, unit: String) -> String:
	var b: Dictionary = buildings.get(id, {})
	if b.is_empty() or b.team != 0 or not (Data.UNITS.has(unit) or unit == "aus"):
		return ""
	if unit == "aus":
		b.train = "aus"
		return "Die Kaserne bildet vorerst niemanden aus."
	if not unit_allowed(unit):
		return "Erst erforschen: %s." % Data.TECHS[Data.UNITS[unit].tech].name
	b.train = unit
	return "Die Kaserne bildet jetzt %s aus." % {"krieger": "Speerträger", "bogen": "Bogenschützen",
		"schwert": "Schwertkämpfer"}[unit]


## Kurzbeschreibung der Truppen, z. B. "2 Speerträger, 1 Bogenschütze".
func units_text(b: Dictionary) -> String:
	var parts: Array[String] = []
	for u in Data.UNIT_ORDER:
		var n := unit_count(b, u)
		if n > 0:
			parts.append("%d %s" % [n, Data.UNITS[u].name])
	return ", ".join(parts) if not parts.is_empty() else "keine"


## Welche Waren ein Gebäude gerade anfordert (Kaserne: nur die Waffe der gewählten Truppenart).
func input_slots(b: Dictionary) -> Array:
	var def: Dictionary = Data.BUILDINGS[b.type]
	if def.get("makes", "") == "soldat":
		var t: String = b.get("train", "krieger")
		return [] if t == "aus" else [Data.UNITS[t].weapon]
	return def.get("inputs", {}).keys()


## Kann der Spieler diese Truppenart ausbilden (Forschung)?
func unit_allowed(unit: String) -> bool:
	var t: String = Data.UNITS[unit].get("tech", "")
	return t == "" or techs.has(t)


func wanted(b: Dictionary) -> int:
	var w: int = b.get("want", -1)
	var lo := 0 if b.type == "heerlager" else 1  # Türme halten mit mindestens einem Mann ihr Land
	return capacity(b) if w < 0 else clampi(w, lo, capacity(b))


# --- Truppen in Gebäuden ------------------------------------------------------

func set_units(b: Dictionary, unit: String, n: int) -> void:
	b.units = {unit: n} if n > 0 else {}
	b.soldiers = n


func add_unit(b: Dictionary, unit: String) -> void:
	b.units[unit] = b.units.get(unit, 0) + 1
	b.soldiers += 1


## Nimmt einen Soldaten heraus (bevorzugt in der Reihenfolge order) und gibt seine Art zurück ("" = keiner).
func take_unit(b: Dictionary, order: Array = Data.MELEE_FIRST) -> String:
	for u in order:
		if b.units.get(u, 0) > 0:
			b.units[u] -= 1
			if b.units[u] == 0:
				b.units.erase(u)
			b.soldiers -= 1
			return u
	return ""


func unit_count(b: Dictionary, unit: String) -> int:
	return b.units.get(unit, 0)


func _troop(kind: String, from: Vector2i, to: Vector2i, target: int, team: int, unit := "krieger") -> void:
	troops.append({"kind": kind, "pos": Vector2(from), "to": to, "target": target, "team": team,
		"state": "laufen", "unit": unit, "str": strength(team) * float(Data.UNITS[unit].str)})
	stock_changed.emit()


func hq_of(team: int) -> int:
	var id := hq_id if team == 0 else enemy_hq
	if id != -1 and buildings.has(id) and buildings[id].team == team:
		return id
	return -1


func _send_home(t: Dictionary) -> void:
	var home := hq_of(t.team)
	if home == -1:
		troops.erase(t)
		return
	t.kind = "heim"
	t.state = "laufen"
	t.to = door(buildings[home].pos)


func defenders(b: Dictionary) -> int:
	return b.soldiers


const DEFEND_RANGE := 9.0    # so weit eilen eigene Soldaten zu Hilfe
const ARCHER_RANGE := 6.0    # so weit schießen Bogenschützen
const ARCHER_HIT := 0.22     # Trefferchance je Bogenschütze und Kampfrunde


func _military(delta: float) -> bool:
	var visual := false
	if hq_of(0) == -1:
		return false
	var hq: Dictionary = buildings[hq_id]
	var hq_door := door(hq.pos)
	# eigene Gebäude auf die gewünschte Besatzung bringen (nicht während eines Kampfes dort)
	for id in buildings:
		var b: Dictionary = buildings[id]
		if b.team != 0 or not b.done or id == hq_id or capacity(b) == 0 or not b.queue.is_empty():
			continue
		var want := wanted(b)
		if b.soldiers + b.sold_sent < want:
			# Quelle: die Burg; ist sie leer, das nächste Heerlager (nicht für andere Heerlager).
			# Leere Türme/Festungen holen sich ihren ersten Mann immer vom nächsten Heerlager, falls näher.
			var src := hq if hq.soldiers > 0 else {}
			if b.type != "heerlager" and (src.is_empty() or b.soldiers + b.sold_sent == 0):
				var camp := _nearest_camp(b)
				if not camp.is_empty() and (src.is_empty()
						or Vector2(camp.pos).distance_to(Vector2(b.pos)) < Vector2(hq.pos).distance_to(Vector2(b.pos))):
					src = camp
			if not src.is_empty():
				var u := take_unit(src, ["krieger", "schwert", "bogen"])
				b.sold_sent += 1
				_troop("besetzen", door(src.pos), door(b.pos), id, 0, u)
		elif b.soldiers > want:
			var u := take_unit(b, ["bogen", "krieger", "schwert"])
			_troop("heim", door(b.pos), hq_door, -1, 0, u)
			if b.soldiers == 0:
				_recompute_land()
				_changed()
	# laufen
	for t in troops.duplicate():
		if t.state != "laufen":
			continue
		var to := Vector2(t.to)
		var step := TROOP_SPEED * delta
		if t.pos.distance_to(to) > step:
			t.pos += (to - t.pos).normalized() * step
			continue
		t.pos = to
		var b: Dictionary = buildings.get(t.target, {})
		match t.kind:
			"heim":
				var home := hq_of(t.team)
				if home != -1:
					add_unit(buildings[home], t.unit)
				troops.erase(t)
				stock_changed.emit()
			"besetzen", "hilfe":
				var room: bool = t.kind == "hilfe" or b.get("soldiers", 0) < capacity(b)
				if not b.is_empty() and b.team == t.team and room:
					add_unit(b, t.unit)
					if t.kind == "besetzen":
						b.sold_sent = maxi(0, b.sold_sent - 1)
					troops.erase(t)
					if b.soldiers == 1:
						_recompute_land()
						_changed()
				else:
					if not b.is_empty() and t.kind == "besetzen":
						b.sold_sent = maxi(0, b.sold_sent - 1)
					_send_home(t)
			"angriff":
				if b.is_empty():
					_send_home(t)
				elif b.team == t.team:
					if b.soldiers < capacity(b):
						add_unit(b, t.unit)
						troops.erase(t)
					else:
						_send_home(t)
				else:
					t.state = "kampf"
					b.queue.append(t)
					if b.team == 0:
						_call_help(b)
	# kämpfen
	for id in buildings.keys():
		if buildings.has(id) and not buildings[id].queue.is_empty():
			if _fight(buildings[id], delta):
				visual = true
	return visual


## Nächstes eigenes Heerlager mit Soldaten (das nicht selbst gerade kämpft).
func _nearest_camp(b: Dictionary) -> Dictionary:
	var best := {}
	var bd := 1e9
	for id in buildings:
		var o: Dictionary = buildings[id]
		if o.type != "heerlager" or o.team != b.team or not o.done or o.soldiers <= 0 or not o.queue.is_empty():
			continue
		var d := Vector2(o.pos).distance_to(Vector2(b.pos))
		if d < bd:
			bd = d
			best = o
	return best


## Ein eigenes Gebäude wird angegriffen: Soldaten aus nahen Gebäuden eilen zu Hilfe
## (Bogenschützen bleiben, wo sie sind – sie schießen aus der Nähe).
func _call_help(b: Dictionary) -> void:
	var attackers := 0
	for t in troops:
		if t.team != b.team and t.target == b.id and t.kind == "angriff":
			attackers += 1
	var coming := 0
	for t in troops:
		if t.team == b.team and t.target == b.id and t.kind == "hilfe":
			coming += 1
	var need: int = attackers + 1 - b.soldiers - coming
	if need <= 0:
		return
	# nächste Helfer zuerst, die Burg zuletzt
	var cands: Array = []
	for id in buildings:
		var o: Dictionary = buildings[id]
		if id == b.id or o.team != b.team or not o.done or capacity(o) == 0 or not o.queue.is_empty():
			continue
		var dist := Vector2(o.pos).distance_to(Vector2(b.pos))
		if dist <= DEFEND_RANGE:
			cands.append([dist + (100.0 if o.type == "burg" else 0.0), id])
	cands.sort()
	for cd in cands:
		var o: Dictionary = buildings[cd[1]]
		if need <= 0:
			break
		var keep := 0 if o.type == "heerlager" else (2 if o.type == "burg" else 1)
		while need > 0 and o.soldiers - unit_count(o, "bogen") > keep:
			var u := take_unit(o, ["schwert", "krieger"])
			if u == "":
				break
			_troop("hilfe", door(o.pos), door(b.pos), b.id, b.team, u)
			need -= 1
			if o.soldiers == 0:
				_recompute_land()
				_changed()


## Bogenschützen in der Nähe des Kampfes treffen hin und wieder einen wartenden Angreifer.
func _archers(b: Dictionary) -> void:
	if b.queue.size() < 1:
		return
	var team: int = b.team
	for id in buildings:
		var o: Dictionary = buildings[id]
		if o.team != team or unit_count(o, "bogen") == 0:
			continue
		if Vector2(o.pos).distance_to(Vector2(b.pos)) > ARCHER_RANGE:
			continue
		for k in unit_count(o, "bogen"):
			if b.queue.is_empty():
				return
			if randf() < ARCHER_HIT:
				var victim: Dictionary = b.queue.pop_back()
				troops.erase(victim)
				if b.queue.is_empty():
					message.emit("Deine Bogenschützen haben den Angriff abgewehrt!" if team == 0 else
						"Der Angriff auf %s ist gescheitert." % Data.BUILDINGS[b.type].name)
					return
	# angreifende Bogenschützen in der Warteschlange schießen auf die Verteidiger
	for k in range(1, b.queue.size()):
		var t: Dictionary = b.queue[k]
		if t.unit == "bogen" and b.soldiers > 1 and randf() < ARCHER_HIT:
			take_unit(b, ["bogen", "krieger", "schwert"])


func _fight(b: Dictionary, delta: float) -> bool:
	var d := Vector2(door(b.pos))
	for k in b.queue.size():
		b.queue[k].pos = d + Vector2(-0.45 - k * 0.35, 0.45 + k * 0.35)
	b.duel += delta
	if b.duel < 1.6:
		return false
	b.duel = 0.0
	_archers(b)
	if b.queue.is_empty():
		_after_fight(b)
		return true
	var t: Dictionary = b.queue[0]
	if defenders(b) <= 0:
		_capture(b, t)
		return true
	# der stärkste Nahkämpfer tritt vor
	var du := ""
	for u in Data.MELEE_FIRST:
		if unit_count(b, u) > 0:
			du = u
			break
	var sa: float = t.str
	var sd := strength(b.team) * float(Data.UNITS[du].str)
	if b.team == 0:
		sd *= Data.DIFFICULTIES[difficulty].defense  # Heimvorteil je nach Schwierigkeit
	if randf() < sa / (sa + sd):
		take_unit(b, [du])
		stock_changed.emit()
	else:
		b.queue.pop_front()
		troops.erase(t)
		if b.queue.is_empty():
			if t.team == 0:
				message.emit("Der Angriff auf %s ist gescheitert." % Data.BUILDINGS[b.type].name)
			else:
				message.emit("%s hat den Angriff abgewehrt!" % Data.your(b.type, false))
			_after_fight(b)
	return false


## Nach dem Kampf: Helfer über der Wunschbesatzung kehren heim (die Burg schickt sie dann wieder aus).
func _after_fight(b: Dictionary) -> void:
	if b.team != 0 or b.id == hq_id:
		return
	while b.soldiers > wanted(b) and b.soldiers > 0:
		var u := take_unit(b, ["bogen", "krieger", "schwert"])
		_troop("heim", door(b.pos), door(buildings[hq_id].pos), -1, 0, u)


func _capture(b: Dictionary, t: Dictionary) -> void:
	var name: String = Data.BUILDINGS[b.type].name
	b.team = t.team
	b.captured = t.team == 0
	set_units(b, t.unit, 1)
	b.want = -1
	b.sold_sent = 0
	troops.erase(t)
	b.queue.pop_front()
	for o in b.queue:
		if b.soldiers < capacity(b):
			add_unit(b, o.unit)
			troops.erase(o)
		else:
			o.state = "laufen"
			_send_home(o)
	b.queue.clear()
	# Helfer, die noch unterwegs sind, kehren um
	for o in troops:
		if o.target == b.id and o.kind == "hilfe":
			_send_home(o)
	if t.team == 0:
		message.emit("Sieg! Die feindliche Burg ist erobert!" if b.type == "burg" else "%s erobert!" % name)
	else:
		message.emit("Der Feind hat %s erobert!" % Data.your(b.type))
	if b.id == hq_id or b.id == enemy_hq:
		over = true
		game_ended.emit(t.team == 0)
	_recompute_land(b.id)
	_changed()
	stock_changed.emit()


## Wie viele eigene Soldaten einen Angriff auf das Gebäude starten könnten.
func attackers_for(target: int) -> int:
	return _gather_attackers(target, false, 0)


func attack(target: int) -> String:
	var b: Dictionary = buildings.get(target, {})
	if b.is_empty() or b.team == 0:
		return ""
	var n := _gather_attackers(target, true, 0)
	if n == 0:
		return "Keine Soldaten in Reichweite. Baue Wachtürme oder ein Heerlager näher heran."
	if not provoked and Data.DIFFICULTIES[difficulty].get("peaceful", false):
		message.emit("Der Gegner wird sich nun wehren und selbst angreifen.")
	provoked = true
	if Data.has_skill("met") and stock.get("met", 0) > 0:
		stock.met -= 1  # ein Gelage vor dem Kampf
		stock_changed.emit()
		return "%d Soldaten ziehen mit Met gestärkt in den Kampf!" % n
	return "%d Soldaten ziehen in den Kampf!" % n


## Sammelt Angreifer aus Burg (große Reichweite) und Militärgebäuden in der Nähe.
## Jedes Gebäude behält einen Mann (Heerlager und Burg des Spielers: keinen bzw. ebenfalls einen).
func _gather_attackers(target: int, send: bool, team: int) -> int:
	var b: Dictionary = buildings[target]
	var tdoor := door(b.pos)
	var n := 0
	var home := hq_of(team)
	if home == -1:
		return 0
	for id in buildings:
		var o: Dictionary = buildings[id]
		if n >= MAX_ATTACKERS or o.team != team or not o.done or capacity(o) == 0 and id != home:
			continue
		var reach := HQ_RANGE if id == home else ATTACK_RANGE
		if Vector2(o.pos).distance_to(Vector2(b.pos)) > reach:
			continue
		var keep := 0 if o.type == "heerlager" else (2 if id == home and team == 1 else (0 if id == home else 1))
		var k := mini(o.soldiers - keep, MAX_ATTACKERS - n)
		if k <= 0:
			continue
		n += k
		if send:
			for i in k:
				var u := take_unit(o)
				_troop("angriff", door(o.pos), tdoor, target, team, u)
			if o.soldiers == 0 and id != home:
				_recompute_land()
				_changed()
	return n


func army() -> int:
	var n := troops.filter(func(t: Dictionary) -> bool: return t.team == 0).size()
	for id in buildings:
		if buildings[id].team == 0:
			n += buildings[id].soldiers
	return n
