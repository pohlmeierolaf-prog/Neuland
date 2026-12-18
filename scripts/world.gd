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
var land := PackedByteArray()   # Gebietsbesitzer: 0 = niemand, 1 = Spieler
var bmap := PackedInt32Array()  # Gebäude-ID je Kachel oder -1
var buildings := {}             # ID -> {id, type, pos, done, progress}
var stock := {}
var connected := {}             # Wegkacheln, die mit der Burg verbunden sind
var hq_id := -1
var _next_id := 1
var _astar := AStarGrid2D.new()
var _astar_dirty := true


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
	land.resize(n)
	tree.fill(0)
	rock.fill(0)
	road.fill(0)
	land.fill(0)
	bmap.resize(n)
	bmap.fill(-1)
	buildings.clear()
	stock = Data.START_STOCK.duplicate()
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
		and bmap[i] == -1 and road[i] == 0


func road_passable(c: Vector2i) -> bool:
	if not inside(c):
		return false
	var i := idx(c)
	return land[i] == 1 and (terrain[i] == Data.WIESE or terrain[i] == Data.SAND) \
		and tree[i] == 0 and rock[i] == 0 and bmap[i] == -1


## Leerer Text = Bauplatz geeignet (Kosten werden getrennt geprüft).
func placement_error(type: String, c: Vector2i) -> String:
	for f in footprint(type, c):
		if not _buildable(f):
			return "Hier ist kein Platz." if inside(f) and land[idx(f)] == 1 else "Das liegt nicht in deinem Land."
	var d := door(c)
	if not road_passable(d):
		return "Vor der Tür ist kein Platz für die Fahne."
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
	buildings[id] = {"id": id, "type": type, "pos": c, "done": instant, "progress": 1.0 if instant else 0.0}
	for f in footprint(type, c):
		bmap[idx(f)] = id
	var d := door(c)
	road[idx(d)] = 1
	tree[idx(d)] = 0
	rock[idx(d)] = 0
	if not instant:
		var cost: Dictionary = Data.BUILDINGS[type].cost
		for w in cost:
			stock[w] -= cost[w]
		stock_changed.emit()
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
		var cost: Dictionary = Data.BUILDINGS[b.type].cost
		for w in cost:
			stock[w] += cost[w] if not b.done else cost[w] / 2
		for f in footprint(b.type, b.pos):
			bmap[idx(f)] = -1
		buildings.erase(id)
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
	for id in buildings:
		var b: Dictionary = buildings[id]
		if b.done or not has_road_link(b):
			continue
		var before := int(b.progress * 10.0)
		b.progress = minf(1.0, b.progress + delta / Data.BUILDINGS[b.type].time)
		if int(b.progress * 10.0) != before:
			visual = true
		if b.progress >= 1.0:
			b.done = true
			message.emit("%s ist fertig gebaut." % Data.BUILDINGS[b.type].name)
			if Data.BUILDINGS[b.type].has("land"):
				_recompute_land()
				ground_changed.emit()
				_astar_dirty = true
	return visual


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
		if r == 0 or not b.done:
			continue
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var o: Vector2i = b.pos + Vector2i(dx, dy)
				if inside(o) and dx * dx + dy * dy <= r * r + r:
					land[idx(o)] = 1
