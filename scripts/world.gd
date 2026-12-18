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
var rock := PackedByteArray()   # 0 = kein Fels, sonst Größe 1..3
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
var _astar_dirty := true
var settlers := 0
var techs := {}        # erforschte Techniken
var epoch := 0
var knowledge := 0     # Wissen zum Erforschen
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
	carriers.clear()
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
				rock[i] = rng.randi_range(1, 3)
	_place_start(rng)
	_astar.region = Rect2i(0, 0, W, H)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	_astar_dirty = true


func _near(c: Vector2i, t: int, r: int) -> bool:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var o := c + Vector2i(dx, dy)
			if inside(o) and terrain[idx(o)] == t:
				return true
	return false


func _place_start(rng: RandomNumberGenerator) -> void:
	var best := Vector2i(W / 2, H / 2)
	var best_score := -1
	for y in range(H / 2 - 14, H / 2 + 15):
		for x in range(W / 2 - 14, W / 2 + 15):
			var score := 0
			var ok := true
			for dy in range(-6, 7):
				for dx in range(-6, 7):
					var o := Vector2i(x + dx, y + dy)
					if not inside(o):
						ok = false
						continue
					var t := terrain[idx(o)]
					if absi(dx) <= 2 and absi(dy) <= 2 and t != Data.WIESE:
						ok = false
					if t == Data.WIESE:
						score += 1
			if ok and score > best_score:
				best_score = score
				best = Vector2i(x, y)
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
	while (trees < 25 or rocks < 6) and tries < 2000:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(4.5, 8.5)
		var o := best + Vector2i(roundi(cos(a) * r), roundi(sin(a) * r))
		if not inside(o) or terrain[idx(o)] != Data.WIESE or tree[idx(o)] or rock[idx(o)]:
			continue
		if rocks < 6:
			rock[idx(o)] = rng.randi_range(2, 3)
			rocks += 1
		else:
			tree[idx(o)] = rng.randi_range(1, 4)
			trees += 1
	hq_id = place("burg", best, true)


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


func _buildable(c: Vector2i) -> bool:
	if not inside(c):
		return false
	var i := idx(c)
	return land[i] == 1 and terrain[i] == Data.WIESE and tree[i] == 0 and rock[i] == 0 \
		and bmap[i] == -1 and road[i] == 0 and field[i] == 0


func road_passable(c: Vector2i) -> bool:
	if not inside(c):
		return false
	var i := idx(c)
	return land[i] == 1 and (terrain[i] == Data.WIESE or terrain[i] == Data.SAND) \
		and tree[i] == 0 and rock[i] == 0 and bmap[i] == -1 and field[i] == 0


## Leerer Text = Bauplatz geeignet (Kosten werden getrennt geprüft).
func placement_error(type: String, c: Vector2i) -> String:
	for f in footprint(type, c):
		if not _buildable(f):
			return "Hier ist kein Platz." if inside(f) and land[idx(f)] == 1 else "Das liegt nicht in deinem Land."
	var d := door(c)
	if not road_passable(d):
		return "Vor der Tür ist kein Platz für die Fahne."
	if Data.BUILDINGS[type].get("mine", false) and not _near(c, Data.BERG, 1):
		return "Eine Mine muss direkt am Berg stehen."
	if Data.BUILDINGS[type].get("water", false) and not _near(c, Data.WASSER, 2):
		return "Der Fischer muss nah am Wasser stehen."
	return ""


func missing_cost(type: String) -> String:
	var cost: Dictionary = Data.BUILDINGS[type].cost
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

func place(type: String, c: Vector2i, instant := false) -> int:
	var id := _next_id
	_next_id += 1
	var b := {"id": id, "type": type, "pos": c, "done": instant, "progress": 1.0 if instant else 0.0}
	if not instant:
		# Baustelle: Material wird von Trägern gebracht, ein Bauarbeiter baut.
		b.need = (Data.BUILDINGS[type].cost as Dictionary).duplicate()
		b.sent = {}
		b.arrived = {}
		b.builder = false
		b.builder_sent = false
	b.timer = 0.0
	b.made = 0
	b.level = 1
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


func road_path(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	if not is_road(a) or not road_passable(b) or a == b:
		return []
	if _astar_dirty:
		for y in H:
			for x in W:
				var c := Vector2i(x, y)
				_astar.set_point_solid(c, not road_passable(c))
		_astar_dirty = false
	return _astar.get_id_path(a, b)


func build_road(path: Array[Vector2i]) -> void:
	for c in path:
		road[idx(c)] = 1
	_changed()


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
		if b.done:
			var cost: Dictionary = Data.BUILDINGS[b.type].cost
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
		if b.done and Data.BUILDINGS[b.type].has("land"):
			_recompute_land()
		stock_changed.emit()
		_changed()
		return "%s abgerissen." % Data.BUILDINGS[b.type].name
	if is_road(c):
		road[idx(c)] = 0
		_changed()
		return ""
	return "Hier gibt es nichts abzureißen."


func update(delta: float) -> bool:
	var visual := false
	_dispatch_timer -= delta
	if _dispatch_timer <= 0.0:
		_dispatch_timer = 0.35
		_dispatch()
	if _move_carriers(delta):
		visual = true
	if Production.grow_tick(self, delta):
		visual = true
	for id in buildings:
		var b: Dictionary = buildings[id]
		var def: Dictionary = Data.BUILDINGS[b.type]
		if b.done:
			if Production.tick(self, b, delta):
				visual = true
			continue
		if not b.builder or not _materials_complete(b):
			continue
		var before := int(b.progress * 10.0)
		b.progress = minf(1.0, b.progress + delta * bonus("build") / def.time)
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
		if b.done and Data.BUILDINGS[b.type].get("storage", false):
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


func _dispatch() -> void:
	var ids := buildings.keys()
	ids.sort()
	for id in ids:
		if settlers <= 0:
			return
		var b: Dictionary = buildings[id]
		if not has_road_link(b):
			continue
		var def: Dictionary = Data.BUILDINGS[b.type]
		var path: Array[Vector2i] = []
		if not b.done:
			var ware := ""
			if not b.builder_sent:
				ware = "*"
			else:
				for w in Data.WARE_ORDER:
					if b.need.has(w) and b.sent.get(w, 0) < b.need[w] and stock.get(w, 0) > 0:
						ware = w
						break
			if ware == "":
				continue
			path = path_from_storage(door(b.pos))
			if path.is_empty():
				continue
			if ware == "*":
				b.builder_sent = true
				_spawn("bauarbeiter", path, "", id)
			else:
				b.sent[ware] = b.sent.get(ware, 0) + 1
				stock[ware] -= 1
				_spawn("traeger", path, ware, id)
			continue
		# Arbeiter einstellen
		if def.get("worker", false) and not b.worker_sent:
			if def.get("tool", false) and stock.werkzeug <= 0:
				b.note = "Kein Werkzeug für einen Arbeiter!"
				continue
			path = path_from_storage(door(b.pos))
			if path.is_empty():
				continue
			if def.get("tool", false):
				stock.werkzeug -= 1
			b.worker_sent = true
			b.note = ""
			_spawn("arbeiter", path, "werkzeug" if def.get("tool", false) else "", id)
			continue
		# fertige Waren abholen
		if b.out - b.out_claimed > 0:
			path = path_from_storage(door(b.pos))
			if not path.is_empty():
				b.out_claimed += 1
				_spawn("abholer", path, "", id)
				continue
		# Rohstoffe anliefern (bis zu 2 je Sorte vorrätig)
		var inputs: Dictionary = def.get("inputs", {})
		for slot in inputs:
			if b.input.get(slot, 0) + b.in_sent.get(slot, 0) >= 2:
				continue
			var ware := ""
			for w in (Data.FOODS if slot == "nahrung" else [slot]):
				if stock.get(w, 0) > 0:
					ware = w
					break
			if ware == "":
				continue
			path = path_from_storage(door(b.pos))
			if path.is_empty():
				break
			stock[ware] -= 1
			b.in_sent[slot] = b.in_sent.get(slot, 0) + 1
			_spawn("traeger", path, ware, id, true, slot)
			break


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


func _recompute_land() -> void:
	land.fill(0)
	for id in buildings:
		var b: Dictionary = buildings[id]
		var r: int = Data.BUILDINGS[b.type].get("land", 0)
		if b.type == "wachturm":
			r += int(bonus("tower", 0.0))
		if r == 0 or not b.done:
			continue
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var o: Vector2i = b.pos + Vector2i(dx, dy)
				if inside(o) and dx * dx + dy * dy <= r * r + r:
					land[idx(o)] = 1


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
	return f


func upgrade_error(b: Dictionary) -> String:
	var def: Dictionary = Data.BUILDINGS[b.type]
	if not b.done or not def.get("worker", false):
		return "Dieses Gebäude kann nicht ausgebaut werden."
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
	b.level += 1
	stock_changed.emit()
	objects_changed.emit()
	return "%s %s ausgebaut." % [Data.BUILDINGS[b.type].name, up.to]
