extends Node2D
## Baut die Szene, verarbeitet Maus/Touch/Tastatur und steuert die Werkzeuge.

enum Mode { NONE, PLACE, ROAD, DEMOLISH }

const ZOOM_MIN := 0.6
const ZOOM_MAX := 3.0
const PAN_KEYS_SPEED := 320.0

var world := World.new()
var cam := Camera2D.new()
var ground := GroundLayer.new()
var objects := ObjectLayer.new()
var overlay := Overlay.new()
var units := UnitLayer.new()
var hud := Hud.new()

var mode := Mode.NONE
var place_type := ""
var road_start := World.NONE
var road_preview: Array[Vector2i] = []
var hover := World.NONE
var selected := -1

var _pressed := false
var _dragging := false
var _press_pos := Vector2.ZERO
var _touches := {}
var _pinch_dist := 0.0
var started := false
var goal := 0
var speed := 1
var _goal_timer := 0.0
var _save_timer := 0.0

const AUTOSAVE := 60.0


func _ready() -> void:
	var hash_s := str(JavaScriptBridge.eval("location.hash", true)) if OS.has_feature("web") else ""
	if hash_s.begins_with("#galerie"):
		# Test-Abkürzung: alle Betriebe in allen Ausbaustufen
		var g := Gallery.new()
		g.page = maxi(0, int(hash_s.substr(8)) - 1)  # #galerie, #galerie2, #galerie3
		add_child(g)
		return
	var demo := hash_s.begins_with("#demo")  # #demo, #demo-info (Test: Kaserne ausgewählt)
	world.generate(20261218 if demo else _new_seed())
	for layer in [ground, objects, units, overlay]:
		layer.world = world
		add_child(layer)
	overlay.main = self
	add_child(cam)
	cam.zoom = Vector2.ONE * 1.6
	var hq: Dictionary = world.buildings[world.hq_id]
	cam.position = Iso.to_screen(Vector2(hq.pos))
	world.ground_changed.connect(ground.queue_redraw)
	world.objects_changed.connect(objects.refresh)
	world.objects_changed.connect(_refresh_markers)
	hud.world = world
	add_child(hud)
	hud.tool_chosen.connect(_on_tool)
	hud.building_chosen.connect(_on_building_chosen)
	hud.zoom_pressed.connect(func(f: float) -> void: _zoom_at(get_viewport_rect().size * 0.5, f))
	hud.start_chosen.connect(_on_start)
	hud.save_pressed.connect(func() -> void: hud.toast("Gespeichert." if _save() else "Speichern fehlgeschlagen."))
	hud.speed_pressed.connect(func() -> void:
		speed = speed % 3 + 1
		hud.set_speed(speed))
	world.game_ended.connect(func(_won: bool) -> void: SaveGame.delete())
	hud.set_goal(goal)
	if demo:
		world.demo_setup()
		world.knowledge = 90
		for k in 3000:
			world.update(0.1)
		started = true
		if hash_s == "#demo-info":
			world.techs["befestigung"] = true
			var h: Vector2i = world.buildings[world.hq_id].pos
			var bc := World.NONE
			for y in World.H:
				for x in World.W:
					var c := Vector2i(x, y)
					if world.placement_error("kaserne", c) == "" and (bc == World.NONE
							or Vector2(c).distance_to(Vector2(h)) < Vector2(bc).distance_to(Vector2(h))):
						bc = c
			selected = world.place("kaserne", bc, true)
			world.buildings[selected].level = 2
	else:
		hud.show_start(SaveGame.exists())


## Jede neue Partie mit anderer Karte und anderem Startplatz.
func _new_seed() -> int:
	randomize()
	return (randi() ^ int(Time.get_unix_time_from_system() * 1000.0)) % 1000000


func _on_start(resume: bool, difficulty := "") -> void:
	if difficulty != "":
		world.difficulty = difficulty
	if resume:
		var err: String = SaveGame.load_into(world)
		if err != "":
			hud.toast(err + " Neues Spiel gestartet.")
			world.generate(_new_seed())
			world._changed()
		else:
			goal = world.loaded_goal
			hud.toast("Willkommen zurück!")
		hud.set_goal(goal)
		hud.refresh_stock()
		var hq: Dictionary = world.buildings[world.hq_id]
		cam.position = Iso.to_screen(Vector2(hq.pos))
	else:
		hud.toast("Willkommen in Neuland (%s)! Baue einen Holzfäller und verbinde ihn per Weg mit der Burg."
			% Data.DIFFICULTIES[world.difficulty].name)
	ground.queue_redraw()
	objects.redraw_all()
	started = true


func _save() -> bool:
	if not started or world.over:
		return false
	return SaveGame.save(world, goal)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_CLOSE_REQUEST \
			or what == NOTIFICATION_APPLICATION_PAUSED:
		_save()


func _check_goal(delta: float) -> void:
	_goal_timer -= delta
	if _goal_timer > 0.0 or goal >= Goals.LIST.size():
		return
	_goal_timer = 1.0
	if Goals.done(world, goal):
		var r: Dictionary = Goals.LIST[goal].reward
		for k in r:
			world.stock[k] = world.stock.get(k, 0) + r[k]
		world.stock_changed.emit()
		var rt := Goals.reward_text(goal)
		hud.toast("Ziel erreicht: %s!%s" % [Goals.LIST[goal].text, "" if rt == "" else " Belohnung: " + rt])
		goal += 1
		hud.set_goal(goal)


func _process(delta: float) -> void:
	if not started or hud.is_portrait():
		return
	_check_goal(delta)
	_save_timer += delta
	if _save_timer >= AUTOSAVE:
		_save_timer = 0.0
		_save()
	var changed := false
	for k in speed:
		if world.update(delta):
			changed = true
	if changed:
		objects.refresh()
	if selected != -1:
		hud.show_info(world.buildings.get(selected, {}))
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if Input.is_physical_key_pressed(KEY_A): v.x -= 1
	if Input.is_physical_key_pressed(KEY_D): v.x += 1
	if Input.is_physical_key_pressed(KEY_W): v.y -= 1
	if Input.is_physical_key_pressed(KEY_S): v.y += 1
	if v != Vector2.ZERO:
		cam.position += v.limit_length(1.0) * PAN_KEYS_SPEED * delta / cam.zoom.x
		_clamp_cam()


# --- Eingabe ---------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_touches[e.index] = e.position
		else:
			_touches.erase(e.index)
		if _touches.size() == 2:
			_pinch_dist = _touch_spread()
			_dragging = true
	elif e is InputEventScreenDrag:
		_touches[e.index] = e.position
		if _touches.size() == 2:
			var dist := _touch_spread()
			if _pinch_dist > 0.0:
				_zoom_at(_touch_center(), dist / _pinch_dist)
			_pinch_dist = dist
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and _pressed:
		_pressed = false
		if not _dragging and _touches.size() < 2 and get_viewport().gui_get_hovered_control() == null:
			_tap(e.position)
		_dragging = false
	elif e is InputEventMouseMotion and _pressed:
		if not _dragging and e.position.distance_to(_press_pos) > 8.0:
			_dragging = true
		if _dragging and _touches.size() < 2:
			cam.position -= e.relative / cam.zoom.x
			_clamp_cam()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				_pressed = true
				_dragging = false
				_press_pos = e.position
				hud.show_build_menu(false)
			MOUSE_BUTTON_RIGHT:
				_cancel()
			MOUSE_BUTTON_WHEEL_UP:
				_zoom_at(e.position, 1.15)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom_at(e.position, 1.0 / 1.15)
	elif e is InputEventMouseMotion and not _pressed:
		_set_hover(_screen_to_tile(e.position))
	elif e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		_cancel()


func _touch_spread() -> float:
	var v: Array = _touches.values()
	return (v[0] as Vector2).distance_to(v[1])


func _touch_center() -> Vector2:
	var v: Array = _touches.values()
	return ((v[0] as Vector2) + (v[1] as Vector2)) * 0.5


func _screen_to_world(p: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * p


func _screen_to_tile(p: Vector2) -> Vector2i:
	return Iso.to_tile(_screen_to_world(p))


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var before := _screen_to_world(screen_pos)
	cam.zoom = Vector2.ONE * clampf(cam.zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
	cam.force_update_scroll()
	var after := _screen_to_world(screen_pos)
	cam.position += before - after
	_clamp_cam()


func _clamp_cam() -> void:
	var half_w := World.W * Iso.TW * 0.5
	cam.position.x = clampf(cam.position.x, -half_w, half_w)
	cam.position.y = clampf(cam.position.y, 0.0, World.H * Iso.TH)


func _set_hover(c: Vector2i) -> void:
	if c == hover:
		return
	hover = c
	road_preview = []
	if mode == Mode.ROAD and road_start != World.NONE:
		road_preview = world.road_path(road_start, c)


# --- Werkzeuge -------------------------------------------------------------

func _on_tool(tool: String) -> void:
	match tool:
		"bauen":
			var open := not hud.is_build_menu_open()
			_cancel()
			hud.show_build_menu(open)
		"weg":
			_cancel()
			mode = Mode.ROAD
			hud.set_mode_text("Weg bauen: Startpunkt auf einem Weg oder einer Fahne wählen")
		"abriss":
			_cancel()
			mode = Mode.DEMOLISH
			hud.set_mode_text("Abreißen: Gebäude oder Wegstück antippen")
		"abbrechen":
			_cancel()


func _on_building_chosen(type: String) -> void:
	hud.show_build_menu(false)
	if not world.building_unlocked(type):
		hud.toast("Erst erforschen: %s." % Data.TECHS[Data.BUILDINGS[type].tech].name)
		return
	_cancel()
	mode = Mode.PLACE
	place_type = type
	_refresh_markers()
	hud.set_mode_text("%s: gelben Bauplatz antippen" % Data.BUILDINGS[type].name)


func _cancel() -> void:
	mode = Mode.NONE
	road_start = World.NONE
	road_preview = []
	selected = -1
	hud.show_info({})
	hud.set_mode_text("")
	hud.show_build_menu(false)
	hud.show_research(false)


func _refresh_markers() -> void:
	overlay.markers.clear()
	if mode != Mode.PLACE:
		return
	for y in World.H:
		for x in World.W:
			var c := Vector2i(x, y)
			if world.placement_error(place_type, c) == "":
				overlay.markers.append(c)


func _start_road(c: Vector2i) -> void:
	mode = Mode.ROAD
	road_start = c
	road_preview = []
	hud.set_mode_text("Weg bauen: Ziel antippen – zur Burg oder an einen bestehenden Weg")


func _tap(pos: Vector2) -> void:
	if not started:
		return
	var c := _screen_to_tile(pos)
	_set_hover(c)
	match mode:
		Mode.PLACE:
			var err := world.placement_error(place_type, c)
			if err != "":
				hud.toast(err)
				return
			var id := world.place(place_type, c)
			if world.has_road_link(world.buildings[id]):
				_cancel()
				hud.toast("Baustelle angelegt.")
			else:
				_start_road(world.door(c))
				hud.toast("Baustelle angelegt – jetzt einen Weg zur Burg ziehen.")
		Mode.ROAD:
			if road_start == World.NONE:
				if world.has_road_or_plan(c):
					_start_road(c)
				else:
					hud.toast("Starte auf einem Weg oder einer Fahne.")
				return
			if c == road_start:
				return
			var path := world.road_path(road_start, c)
			if path.is_empty():
				hud.toast("Dorthin kann kein Weg führen.")
				return
			var was_connected := world.connected.has(road_start)
			if world.build_road(path) > 0:
				hud.toast("Bäume, Felsen und Felder auf dem Weg werden zuerst geräumt.")
			if not was_connected and world.connected.has(c):
				hud.toast("Verbunden! Der Bau beginnt.")
				_cancel()
			else:
				_start_road(c)
		Mode.DEMOLISH:
			# Boden zuerst: Gebäude/Baustelle auf dem Feld, dann Tür oder Weg; nur sonst das aufragende Bild
			var id := world.building_at(c)
			if id == -1 and world.door_owner(c) == -1 and (not world.inside(c) or world.road[world.idx(c)] == 0):
				id = _pick_building(pos)
			hud.toast(world.remove_at(c, id))
		Mode.NONE:
			# zuerst das Gebäude, auf dessen Boden getippt wurde (auch Baustellen);
			# nur sonst das Gebäude, dessen Bild (Dach, Turm) an dieser Stelle aufragt
			selected = world.building_at(c)
			if selected == -1:
				selected = _pick_building(pos)
			hud.show_info(world.buildings.get(selected, {}))


## Findet das vorderste Gebäude unter dem Punkt (auch wenn man aufs Dach tippt).
func _pick_building(pos: Vector2) -> int:
	var wp := _screen_to_world(pos)
	var best := -1
	var best_depth := -1
	for id in world.buildings:
		var b: Dictionary = world.buildings[id]
		var big: bool = Data.BUILDINGS[b.type].size == 2
		var p := Iso.to_screen(Vector2(b.pos)) + (Vector2(0, -8) if big else Vector2.ZERO)
		var hw := 22.0 if big else 11.0
		var height := 50.0 if b.type == "burg" else (40.0 if b.type == "wachturm" else hw * 1.8)
		var r := Rect2(p.x - hw, p.y - height, hw * 2.0, height + hw * 0.5)
		var depth: int = b.pos.x + b.pos.y
		if r.has_point(wp) and depth > best_depth:
			best = id
			best_depth = depth
	return best
