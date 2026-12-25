class_name SaveGame
extends RefCounted
## Spielstand als JSON (nur einfache Daten). Beim Laden wird jeder Wert geprüft; nichts wird als Objekt
## eingelesen. Laufende Träger und Soldaten werden beim Speichern „heimgeschickt“ (Waren zurück ins Lager).

const PATH := "user://spielstand.json"
const VERSION := 1
const MAX_SIZE := 2_000_000


static func exists() -> bool:
	return FileAccess.file_exists(PATH)


static func delete() -> void:
	if exists():
		DirAccess.remove_absolute(PATH)


static func save(w: World, goal: int) -> bool:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict(w, goal)))
	f.close()
	return true


## Lädt in die Welt. Gibt "" zurück oder eine Fehlermeldung (dann ist die Welt unverändert neu zu erzeugen).
static func load_into(w: World) -> Variant:
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return "Kein Spielstand gefunden."
	if f.get_length() > MAX_SIZE:
		return "Spielstand ist zu groß."
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) != TYPE_DICTIONARY:
		return "Spielstand ist beschädigt."
	return from_dict(w, data)


# --- Speichern -------------------------------------------------------------

static func to_dict(w: World, goal: int) -> Dictionary:
	var stock: Dictionary = w.stock.duplicate()
	var settlers := w.settlers
	var extra := {}  # Gebäude-ID -> Truppen unterwegs (kehren beim Laden in die Burg zurück)
	var sent_back := {}  # Gebäude-ID -> zurückgerufene Arbeiter
	for c in w.carriers:
		settlers += 1
		if c.ware != "" and stock.has(c.ware):
			stock[c.ware] += 1
	for t in w.troops:
		var home := w.hq_of(t.team)
		if home != -1:
			var u: Dictionary = extra.get(home, {})
			u[t.unit] = u.get(t.unit, 0) + 1
			extra[home] = u
	var list := []
	for id in w.buildings:
		var b: Dictionary = w.buildings[id]
		var e := {"id": id, "type": b.type, "x": b.pos.x, "y": b.pos.y, "done": b.done, "progress": b.progress,
			"team": b.team, "level": b.level, "soldiers": b.soldiers, "made": b.made, "out": b.out,
			"input": b.input, "worker": b.worker, "units": b.units.duplicate(), "want": b.want, "train": b.train}
		for u in extra.get(id, {}):
			e.units[u] = e.units.get(u, 0) + extra[id][u]
			e.soldiers += extra[id][u]
		if not b.done:
			e.arrived = b.arrived
			e.builder = b.builder
		list.append(e)
	var grow := {}
	for i in w.grow:
		grow[str(i)] = w.grow[i]
	var d := {"version": VERSION, "seed": w.map_seed, "time": w.time, "goal": goal, "difficulty": w.difficulty, "provoked": w.provoked,
		"stock": stock, "settlers": settlers, "soldiers": 0, "knowledge": w.knowledge, "epoch": w.epoch,
		"techs": w.techs.keys(), "hq": w.hq_id, "enemy_hq": w.enemy_hq, "buildings": list,
		"tree": Marshalls.raw_to_base64(w.tree), "rock": Marshalls.raw_to_base64(w.rock),
		"field": Marshalls.raw_to_base64(w.field), "road": Marshalls.raw_to_base64(w.road), "grow": grow,
		"land": Marshalls.raw_to_base64(w.land)}
	if w.ai:
		d.ai = {"stock": w.ai.stock, "techs": w.ai.techs.keys(), "epoch": w.ai.epoch, "knowledge": w.ai.knowledge,
			"plan": w.ai._plan_i}
	return d


# --- Laden mit Prüfung -----------------------------------------------------

static func _num(d: Dictionary, key: String, lo: float, hi: float) -> Variant:
	var v = d.get(key)
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return null
	if is_nan(float(v)) or float(v) < lo or float(v) > hi:
		return null
	return v


static func _wares(v: Variant, allowed: Array) -> Variant:
	if typeof(v) != TYPE_DICTIONARY:
		return null
	var out := {}
	for k in v:
		if typeof(k) != TYPE_STRING or not k in allowed:
			return null
		var n = v[k]
		if (typeof(n) != TYPE_INT and typeof(n) != TYPE_FLOAT) or n < 0 or n > 100000:
			return null
		out[k] = int(n)
	return out


static func _bytes(v: Variant, max_value: int) -> Variant:
	if typeof(v) != TYPE_STRING:
		return null
	var raw := Marshalls.base64_to_raw(v)
	if raw.size() != World.W * World.H:
		return null
	for x in raw:
		if x > max_value:
			return null
	return raw


static func _techs(v: Variant) -> Variant:
	if typeof(v) != TYPE_ARRAY:
		return null
	var out := {}
	for t in v:
		if typeof(t) != TYPE_STRING or not Data.TECHS.has(t):
			return null
		out[t] = true
	return out


static func from_dict(w: World, d: Dictionary) -> String:
	if _num(d, "version", VERSION, VERSION) == null:
		return "Spielstand stammt aus einer anderen Version."
	var seed_v = _num(d, "seed", -2147483648, 2147483647)
	var time_v = _num(d, "time", 0, 1e8)
	var goal_v = _num(d, "goal", 0, 100)
	var settlers_v = _num(d, "settlers", 0, 100000)
	var soldiers_v = _num(d, "soldiers", 0, 100000)
	var know_v = _num(d, "knowledge", 0, 1e6)
	var epoch_v = _num(d, "epoch", 0, Data.EPOCHS.size() - 1)
	var stock_v = _wares(d.get("stock"), Data.WARE_ORDER)
	var techs_v = _techs(d.get("techs"))
	var tree_v = _bytes(d.get("tree"), 5)
	var rock_v = _bytes(d.get("rock"), 9)
	var field_v = _bytes(d.get("field"), 4)
	var road_v = _bytes(d.get("road"), 2)
	for v in [seed_v, time_v, goal_v, settlers_v, soldiers_v, know_v, epoch_v, stock_v, techs_v, tree_v, rock_v,
			field_v, road_v]:
		if v == null:
			return "Spielstand ist beschädigt."
	if typeof(d.get("buildings")) != TYPE_ARRAY or d.buildings.size() > 2000:
		return "Spielstand ist beschädigt."
	# Gebäude vorab prüfen: bekannter Typ, Werte im Rahmen, ganz auf der Karte, keine Überlappung
	var blist := []
	var used := {}
	var seen_ids := {}
	for e in d.buildings:
		if typeof(e) != TYPE_DICTIONARY or typeof(e.get("type")) != TYPE_STRING or not Data.BUILDINGS.has(e.type):
			return "Spielstand enthält ein unbekanntes Gebäude."
		var vals := {}
		for spec in [["id", 0, 1e7], ["x", 0, World.W - 1], ["y", 0, World.H - 1], ["progress", 0, 1],
				["team", 0, 1], ["level", 1, 3], ["soldiers", 0, 1000], ["made", 0, 100], ["out", 0, 100]]:
			var v = _num(e, spec[0], spec[1], spec[2])
			if v == null:
				return "Spielstand ist beschädigt (Gebäude)."
			vals[spec[0]] = v
		var input = _wares(e.get("input", {}), Data.WARE_ORDER + ["nahrung"])
		var units = _wares(e.get("units", {}), Data.UNIT_ORDER)
		var want = _num(e, "want", -1, 100) if e.has("want") else -1
		var train = e.get("train", "krieger")
		if units == null or want == null or typeof(train) != TYPE_STRING or not (Data.UNITS.has(train) or train == "aus"):
			return "Spielstand ist beschädigt (Truppen)."
		var usum := 0
		for u in units:
			usum += int(units[u])
		if e.has("units") and usum != int(vals.soldiers):
			return "Spielstand ist beschädigt (Truppen)."
		vals.units = units if e.has("units") else {"krieger": int(vals.soldiers)}
		vals.want = int(want)
		vals.train = train
		var arrived = _wares(e.get("arrived", {}), Data.WARE_ORDER)
		if input == null or arrived == null or typeof(e.get("done")) != TYPE_BOOL or typeof(e.get("worker")) != TYPE_BOOL:
			return "Spielstand ist beschädigt (Gebäude)."
		var pos := Vector2i(int(vals.x), int(vals.y))
		var tiles: Array[Vector2i] = [pos + Vector2i(1, 1)]
		tiles.append(pos)
		if Data.BUILDINGS[e.type].size == 2:
			tiles.append_array([pos + Vector2i(-1, 0), pos + Vector2i(0, -1), pos + Vector2i(-1, -1)])
		for t in tiles:
			var is_door := t == pos + Vector2i(1, 1)
			if t.x < 0 or t.y < 0 or t.x >= World.W or t.y >= World.H:
				return "Spielstand ist beschädigt (Gebäude außerhalb der Karte)."
			if not is_door:
				if used.has(t):
					return "Spielstand ist beschädigt (Gebäude überlappen)."
				used[t] = true
		if seen_ids.has(int(vals.id)):
			return "Spielstand ist beschädigt (doppelte Gebäude-Nummer)."
		seen_ids[int(vals.id)] = true
		vals.type = e.type
		vals.done = e.done
		vals.worker = e.worker
		vals.builder = e.get("builder", false) == true
		vals.input = input
		vals.arrived = arrived
		blist.append(vals)
	var ai_d = d.get("ai")
	var ai_vals := {}
	if ai_d != null:
		if typeof(ai_d) != TYPE_DICTIONARY:
			return "Spielstand ist beschädigt (Gegner)."
		ai_vals.stock = _wares(ai_d.get("stock"), Data.WARE_ORDER)
		ai_vals.techs = _techs(ai_d.get("techs"))
		ai_vals.epoch = _num(ai_d, "epoch", 0, Data.EPOCHS.size() - 1)
		ai_vals.knowledge = _num(ai_d, "knowledge", 0, 1e6)
		ai_vals.plan = _num(ai_d, "plan", 0, 1000)
		for k in ai_vals:
			if ai_vals[k] == null:
				return "Spielstand ist beschädigt (Gegner)."
	# --- alles gültig: Welt aufbauen ---
	w.generate(int(seed_v))
	w.buildings.clear()
	w.bmap.fill(-1)
	w.carriers.clear()
	w.troops.clear()
	w.tree = tree_v
	w.rock = rock_v
	w.field = field_v
	w.road = road_v
	w.grow.clear()
	if typeof(d.get("grow")) == TYPE_DICTIONARY:
		for k in d.grow:
			if typeof(k) == TYPE_STRING and k.is_valid_int() and int(k) >= 0 and int(k) < World.W * World.H:
				var t = d.grow[k]
				if typeof(t) == TYPE_FLOAT or typeof(t) == TYPE_INT:
					w.grow[int(k)] = clampf(t, 0.0, 600.0)
	var ids := {}
	w.techs = techs_v
	w.epoch = int(epoch_v)
	w.loading = true
	for v in blist:
		var nid := w.place(v.type, Vector2i(int(v.x), int(v.y)), v.done, int(v.team))
		ids[int(v.id)] = nid
		var b: Dictionary = w.buildings[nid]
		b.progress = 1.0 if v.done else float(v.progress)
		b.level = int(v.level)
		b.units = {}
		b.soldiers = 0
		for u in v.units:
			if int(v.units[u]) > 0:
				b.units[u] = int(v.units[u])
				b.soldiers += int(v.units[u])
		b.want = v.want
		b.train = v.train
		b.made = int(v.made)
		b.out = int(v.out)
		b.input = v.input
		b.worker = v.worker and v.done
		b.worker_sent = b.worker
		if not v.done:
			b.arrived = v.arrived
			b.sent = v.arrived.duplicate()
			b.builder = v.builder
			b.builder_sent = v.builder
	var hq_old = _num(d, "hq", 0, 1e7)
	var enemy_old = _num(d, "enemy_hq", -1, 1e7)
	w.hq_id = ids.get(int(hq_old), -1) if hq_old != null else -1
	w.enemy_hq = ids.get(int(enemy_old), -1) if enemy_old != null else -1
	w.loading = false
	if w.hq_id == -1 or w.buildings[w.hq_id].type != "burg" or w.buildings[w.hq_id].team != 0:
		return "Spielstand ist beschädigt (keine Burg)."
	if w.enemy_hq != -1 and w.buildings[w.enemy_hq].type != "burg":
		return "Spielstand ist beschädigt (feindliche Burg)."
	w.road = road_v
	w.stock = Data.START_STOCK.duplicate()
	for k in stock_v:
		w.stock[k] = stock_v[k]
	w.settlers = int(settlers_v)
	for k in int(soldiers_v):  # ältere Spielstände: freie Soldaten lagen außerhalb der Burg
		w.add_unit(w.buildings[w.hq_id], "krieger")
	w.knowledge = int(know_v)
	w.time = float(time_v)
	w.over = false
	# Schwierigkeit (ältere Spielstände: gemütlich)
	var diff = d.get("difficulty", "gemuetlich")
	w.difficulty = diff if typeof(diff) == TYPE_STRING and Data.DIFFICULTIES.has(diff) else "gemuetlich"
	w.provoked = d.get("provoked", false) == true
	w.ai = null
	if w.enemy_hq != -1 and not ai_vals.is_empty():
		w.ai = Ai.new(w)
		for k in ai_vals.stock:
			w.ai.stock[k] = ai_vals.stock[k]
		w.ai.techs = ai_vals.techs
		w.ai.epoch = int(ai_vals.epoch)
		w.ai.knowledge = float(ai_vals.knowledge)
		w.ai._plan_i = mini(int(ai_vals.plan), Ai.PLAN.size())
	# Gebietsgrenzen wie beim Speichern (ältere Spielstände ohne Feld: neu berechnen)
	if d.has("land"):
		var land_v = _bytes(d.get("land"), 2)
		if land_v == null:
			return "Spielstand ist beschädigt (Gebiet)."
		w.land = land_v
	w._recompute_land()
	w._changed()
	w.stock_changed.emit()
	w.research_changed.emit()
	w.loaded_goal = int(goal_v)
	return ""
