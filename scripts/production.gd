class_name Production
extends RefCounted
## Arbeit in fertigen Gebäuden: Sammler gehen hinaus, Werkstätten verarbeiten, Wohnhäuser bringen Siedler.
## Zustände eines Arbeiters (b.state): drinnen, hin, arbeiten, zurueck, verarbeiten.

const WALK := 1.4         # Kacheln pro Sekunde abseits der Wege
const MAX_OUT := 4        # so viele fertige Waren dürfen an der Fahne warten
const TREE_GROW := 45.0   # Setzling -> Baum
const FIELD_STEP := 12.0  # Feld wächst eine Stufe
const MOUNTAIN_SLOWER := 1.6  # Steinbruch am Berg statt an Felsen


static func tick(w: World, b: Dictionary, delta: float) -> bool:
	var def: Dictionary = Data.BUILDINGS[b.type]
	if def.has("houses"):
		return _house(w, b, def, delta)
	if not def.get("worker", false) or not b.worker:
		return false
	if def.has("gather"):
		return _gather(w, b, def, delta)
	if def.has("inputs"):
		if b.state != "verarbeiten" and def.has("limit") and w.stock.get(def.makes, 0) + b.out >= def.limit:
			b.note = "Genug %s im Lager – Pause." % Data.WARE_NAMES[def.makes]
			return false
		return _process(w, b, def, delta)
	return false


static func _house(w: World, b: Dictionary, def: Dictionary, delta: float) -> bool:
	if b.made >= Data.houses(b) or not w.has_road_link(b):
		return false
	if b.input.get("nahrung", 0) <= 0:
		b.note = "Wartet auf Nahrung (Brot oder Fisch)."
		return false
	b.note = ""
	var met: bool = b.input.get("met", 0) > 0
	b.timer += delta * (2.0 if met else 1.0)
	if b.timer < 10.0:
		return false
	var path := w.path_from_storage(w.door(b.pos))
	if path.is_empty():
		return false
	b.timer = 0.0
	b.made += 1
	b.input.nahrung -= 1
	if met:
		b.input.met -= 1
	path.reverse()
	w._spawn("rueckweg", path, "", -1, false)
	if b.made >= Data.houses(b):
		w.message.emit("Ein Wohnhaus ist voll belegt. Für mehr Siedler ein neues bauen oder es ausbauen.")
	else:
		w.message.emit("Ein neuer Siedler ist eingezogen.")
	return false


static func _process(w: World, b: Dictionary, def: Dictionary, delta: float) -> bool:
	var inputs: Dictionary = def.inputs
	if b.state == "verarbeiten":
		b.timer += delta * w.work_speed(b)
		if b.timer >= def.work:
			if def.makes == "soldat":
				var hq: Dictionary = w.buildings[w.hq_id]
				var u: String = b.get("training", "krieger")
				w._troop("heim", w.door(b.pos), w.door(hq.pos), -1, 0, u)
				w.message.emit("Ein neuer %s ist ausgebildet." % Data.UNITS[u].name)
			elif def.makes == "wissen":
				w.knowledge += 1
				w.stock_changed.emit()
				w.research_changed.emit()
			else:
				b.out += 1
			b.state = "drinnen"
			return true
		return false
	if b.out >= MAX_OUT:
		b.note = "Fertige Waren warten auf Träger."
		return false
	var slots := w.input_slots(b)
	for k in slots:
		if b.input.get(k, 0) < inputs[k]:
			b.note = "Wartet auf %s." % Data.WARE_NAMES[k]
			return false
	if def.makes == "soldat":
		if b.get("train", "krieger") == "aus":
			b.note = "Ausbildung ist ausgeschaltet."
			return false
		if w.settler_shortage or w.settlers < World.KASERNE_RESERVE:
			b.note = "Wartet: Siedler werden zum Bauen und Tragen gebraucht (bildet erst ab %d freien aus)." % World.KASERNE_RESERVE
			return false
		w.settlers -= 1
		b.training = b.get("train", "krieger")
	for k in slots:
		b.input[k] -= inputs[k]
	b.note = ""
	b.state = "verarbeiten"
	b.timer = 0.0
	return false


static func _gather(w: World, b: Dictionary, def: Dictionary, delta: float) -> bool:
	var home := Vector2(w.door(b.pos))
	match b.state:
		"drinnen":
			b.timer += delta
			if b.timer < 2.0:
				return false
			if b.out >= MAX_OUT:
				b.note = "Fertige Waren warten auf Träger."
				return false
			var t := _find_target(w, b, def)
			if t == World.NONE:
				b.timer = 0.0
				return false
			b.note = ""
			b.wtarget = t
			w.reserved[t] = b.id
			b.wpos = home
			b.state = "hin"
		"hin":
			if _walk(b, Vector2(b.wtarget), delta * w.work_speed(b)):
				b.state = "arbeiten"
				b.timer = 0.0
		"arbeiten":
			b.timer += delta * w.work_speed(b)
			var need: float = def.work
			if def.gather == "rock" and w.rock[w.idx(b.wtarget)] == 0:
				need *= MOUNTAIN_SLOWER  # Stein direkt aus dem Berg schlagen dauert länger
			if b.timer >= need:
				b.carry = _finish_work(w, def.gather, b.wtarget)
				w.reserved.erase(b.wtarget)
				b.state = "zurueck"
				return true
		"zurueck":
			if _walk(b, home, delta * w.work_speed(b)):
				if b.carry != "":
					b.out += 1
					b.carry = ""
				b.state = "drinnen"
				b.timer = 0.0
				return true
	return false


static func _walk(b: Dictionary, to: Vector2, delta: float) -> bool:
	var p: Vector2 = b.wpos
	var step := WALK * delta
	if p.distance_to(to) <= step:
		b.wpos = to
		return true
	b.wpos = p + (to - p).normalized() * step
	return false


static func _find_target(w: World, b: Dictionary, def: Dictionary) -> Vector2i:
	var kind: String = def.gather
	var r: int = def.radius
	var center: Vector2i = b.pos
	var best := World.NONE
	var best_d := 1e9
	var free_field := World.NONE
	var free_d := 1e9
	var hill := World.NONE  # Platz am Berghang: Stein geht dort nie aus
	var hill_d := 1e9
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := center + Vector2i(dx, dy)
			if not w.inside(c) or w.reserved.has(c):
				continue
			var i := w.idx(c)
			var d := float(dx * dx + dy * dy)
			if d > r * r + r:
				continue
			var ok := false
			match kind:
				"tree":
					ok = w.tree[i] >= 1 and w.tree[i] <= 4
				"rock":
					ok = w.rock[i] > 0
					if not ok and d < hill_d and w.terrain[i] != Data.BERG and w.terrain[i] != Data.WASSER \
							and w.bmap[i] == -1 and w._near(c, Data.BERG, 1):
						hill_d = d
						hill = c
				"fish":
					ok = w.terrain[i] != Data.WASSER and w.terrain[i] != Data.BERG and w.bmap[i] == -1 \
						and w._near(c, Data.WASSER, 1)
				"plant":
					ok = _free_ground(w, c) and (dx != 0 or dy != 0)
				"field":
					ok = w.field[i] == 4
					if not ok and d <= 4.5 and _free_ground(w, c) and d < free_d:
						free_d = d
						free_field = c
			if ok and d < best_d:
				best_d = d
				best = c
	if best == World.NONE and kind == "field":
		best = free_field
	if best == World.NONE and kind == "rock":
		best = hill
	if best == World.NONE:
		b.note = {"tree": "Keine Bäume in der Nähe.", "rock": "Keine Felsen und kein Berg in der Nähe.",
			"fish": "Kein Ufer in der Nähe.", "plant": "Kein Platz zum Pflanzen.",
			"field": "Kein Platz für Felder."}[kind]
	return best


static func _free_ground(w: World, c: Vector2i) -> bool:
	var i := w.idx(c)
	return w.terrain[i] == Data.WIESE and w.tree[i] == 0 and w.rock[i] == 0 and w.bmap[i] == -1 \
		and w.road[i] == 0 and w.field[i] == 0


## Wirkung der Arbeit am Ziel; gibt die getragene Ware zurück.
static func _finish_work(w: World, kind: String, c: Vector2i) -> String:
	var i := w.idx(c)
	match kind:
		"tree":
			if w.tree[i] >= 1 and w.tree[i] <= 4:
				w.tree[i] = 0
				w._astar_dirty = true
				return "staemme"
		"rock":
			if w.rock[i] > 0:
				w.rock[i] -= 1
				w._astar_dirty = true
				return "stein"
			if w._near(c, Data.BERG, 1):
				return "stein"
		"fish":
			return "fisch"
		"plant":
			if _free_ground(w, c):
				w.tree[i] = 5
				w.grow[i] = TREE_GROW * (0.5 if Data.has_skill("waldvolk") else 1.0)
				w._astar_dirty = true
		"field":
			if w.field[i] == 4:
				w.field[i] = 0
				w._astar_dirty = true
				return "getreide"
			if _free_ground(w, c):
				w.field[i] = 1
				w.grow[i] = FIELD_STEP / w.bonus("fields")
				w._astar_dirty = true
	return ""


## Setzlinge und Felder wachsen.
static func grow_tick(w: World, delta: float) -> bool:
	var changed := false
	for i in w.grow.keys():
		w.grow[i] -= delta
		if w.grow[i] > 0.0:
			continue
		w.grow.erase(i)
		changed = true
		if w.tree[i] == 5:
			w.tree[i] = 1 + Iso.rnd(i % World.W, i / World.W) % 4
		elif w.field[i] > 0 and w.field[i] < 4:
			w.field[i] += 1
			if w.field[i] < 4:
				w.grow[i] = FIELD_STEP / w.bonus("fields")
	return changed
