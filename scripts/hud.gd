class_name Hud
extends CanvasLayer
## Bedienoberfläche: Warenleiste, Werkzeugleiste, Baumenü, Infotafel, Meldungen.

signal tool_chosen(tool: String)      # "bauen", "weg", "abriss", "abbrechen"
signal building_chosen(type: String)
signal zoom_pressed(factor: float)

var world: World
var root := Control.new()
var _stock_labels := {}
var _settler_label: Label
var _build_panel: PanelContainer
var _mode_label: Label
var _mode_panel: PanelContainer
var _info_panel: PanelContainer
var _info_label: Label
var _toast: Label
var _toast_time := 0.0


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 10
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("ead9ad")
	panel.border_color = Color("6b4a2b")
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(4)
	panel.set_content_margin_all(5)
	panel.shadow_color = Color(0, 0, 0, 0.3)
	panel.shadow_size = 2
	t.set_stylebox("panel", "PanelContainer", panel)
	var shades := {"normal": "d9c18a", "hover": "e8d29c", "pressed": "b8995f", "disabled": "c9bea2"}
	for s in shades:
		var b := StyleBoxFlat.new()
		b.bg_color = Color(shades[s])
		b.border_color = Color("6b4a2b")
		b.set_border_width_all(1)
		b.border_width_bottom = 2 if s != "pressed" else 1
		b.set_corner_radius_all(3)
		b.content_margin_left = 6
		b.content_margin_right = 6
		b.content_margin_top = 3
		b.content_margin_bottom = 3
		t.set_stylebox(s, "Button", b)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(k, "Button", Color("3a2a18"))
	t.set_color("font_disabled_color", "Button", Color("8a7a60"))
	t.set_color("font_color", "Label", Color("3a2a18"))
	return t


func _ready() -> void:
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = make_theme()
	add_child(root)
	_build_top_bar()
	_build_toolbar()
	_build_menu()
	_build_mode_bar()
	_build_info()
	_toast = Label.new()
	_toast.add_theme_color_override("font_color", Color("fff4d8"))
	_toast.add_theme_color_override("font_outline_color", Color("2a1a0a"))
	_toast.add_theme_constant_override("outline_size", 4)
	_toast.add_theme_font_size_override("font_size", 11)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.position.y = 58
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toast)
	world.stock_changed.connect(refresh_stock)
	world.message.connect(toast)
	refresh_stock()


func _process(delta: float) -> void:
	if _toast_time > 0.0:
		_toast_time -= delta
		_toast.modulate.a = clampf(_toast_time, 0.0, 1.0)


func _build_top_bar() -> void:
	var pc := PanelContainer.new()
	pc.position = Vector2(4, 4)
	root.add_child(pc)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	pc.add_child(hb)
	for w in Data.WARE_ORDER:
		var icon := WareIcon.new()
		icon.ware = w
		hb.add_child(icon)
		var l := Label.new()
		l.tooltip_text = Data.WARE_NAMES[w]
		hb.add_child(l)
		_stock_labels[w] = l
	var si := WareIcon.new()
	si.ware = "siedler"
	hb.add_child(si)
	_settler_label = Label.new()
	_settler_label.tooltip_text = "Siedler: frei / gesamt"
	hb.add_child(_settler_label)
	var era := Label.new()
	era.text = "· Holzzeit"
	hb.add_child(era)
	var fs := Button.new()
	fs.text = "Vollbild"
	fs.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	fs.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	fs.position += Vector2(-4, 4)
	fs.pressed.connect(_toggle_fullscreen)
	root.add_child(fs)


func _build_toolbar() -> void:
	var pc := PanelContainer.new()
	pc.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pc.grow_vertical = Control.GROW_DIRECTION_BEGIN
	pc.position.y -= 4
	root.add_child(pc)
	var hb := HBoxContainer.new()
	pc.add_child(hb)
	for entry in [["Bauen", "bauen"], ["Weg", "weg"], ["Abreißen", "abriss"]]:
		var b := Button.new()
		b.text = entry[0]
		b.custom_minimum_size = Vector2(64, 24)
		b.pressed.connect(tool_chosen.emit.bind(entry[1]))
		hb.add_child(b)
	var r := Button.new()
	r.text = "Forschung"
	r.disabled = true
	r.tooltip_text = "Kommt in Meilenstein 4"
	r.custom_minimum_size = Vector2(64, 24)
	hb.add_child(r)
	var zoom := VBoxContainer.new()
	zoom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	zoom.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	zoom.grow_vertical = Control.GROW_DIRECTION_BOTH
	zoom.position.x -= 6
	root.add_child(zoom)
	for entry in [["+", 1.25], ["–", 0.8]]:
		var b := Button.new()
		b.text = entry[0]
		b.custom_minimum_size = Vector2(26, 26)
		b.pressed.connect(zoom_pressed.emit.bind(entry[1]))
		zoom.add_child(b)


func _build_menu() -> void:
	_build_panel = PanelContainer.new()
	_build_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_build_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_build_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_build_panel.position.y -= 40
	_build_panel.visible = false
	root.add_child(_build_panel)
	var grid := GridContainer.new()
	grid.columns = 4
	_build_panel.add_child(grid)
	for type in Data.BUILD_MENU:
		var b := BuildButton.new()
		b.type = type
		b.tooltip_text = Data.BUILDINGS[type].info
		b.pressed.connect(building_chosen.emit.bind(type))
		grid.add_child(b)


func _build_mode_bar() -> void:
	_mode_panel = PanelContainer.new()
	_mode_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_mode_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_mode_panel.position.y = 30
	_mode_panel.visible = false
	root.add_child(_mode_panel)
	var hb := HBoxContainer.new()
	_mode_panel.add_child(hb)
	_mode_label = Label.new()
	hb.add_child(_mode_label)
	var x := Button.new()
	x.text = "Fertig"
	x.pressed.connect(tool_chosen.emit.bind("abbrechen"))
	hb.add_child(x)


func _build_info() -> void:
	_info_panel = PanelContainer.new()
	_info_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_info_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_info_panel.position += Vector2(4, -4)
	_info_panel.custom_minimum_size = Vector2(150, 0)
	_info_panel.visible = false
	root.add_child(_info_panel)
	_info_label = Label.new()
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_info_label.custom_minimum_size = Vector2(150, 0)
	_info_panel.add_child(_info_label)


func _toggle_fullscreen() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("""
			if (document.fullscreenElement) { document.exitFullscreen(); }
			else {
				const p = document.documentElement.requestFullscreen({navigationUI: 'hide'});
				if (p && screen.orientation && screen.orientation.lock) {
					p.then(() => screen.orientation.lock('landscape')).catch(() => {});
				}
			}""", true)
	elif DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func refresh_stock() -> void:
	for w in _stock_labels:
		_stock_labels[w].text = str(world.stock.get(w, 0))
	if _settler_label:
		_settler_label.text = "%d / %d" % [world.settlers, world.population()]
	for b in get_tree().get_nodes_in_group("build_buttons"):
		b.queue_redraw()


func show_build_menu(on: bool) -> void:
	_build_panel.visible = on


func is_build_menu_open() -> bool:
	return _build_panel.visible


func set_mode_text(text: String) -> void:
	_mode_panel.visible = text != ""
	_mode_label.text = text
	_mode_panel.reset_size()


func show_info(b: Dictionary) -> void:
	if b.is_empty():
		_info_panel.visible = false
		return
	var def: Dictionary = Data.BUILDINGS[b.type]
	var status := ""
	if b.done:
		status = _done_status(b, def)
	elif not world.has_road_link(b):
		status = "Baustelle wartet: keine Wegverbindung zur Burg!"
	else:
		var parts: Array[String] = []
		for w in Data.WARE_ORDER:
			if b.need.has(w):
				parts.append("%s %d/%d" % [Data.WARE_NAMES[w], b.arrived.get(w, 0), b.need[w]])
		status = "Material: " + ", ".join(parts)
		if not b.builder:
			status += "\nBauarbeiter ist unterwegs." if b.builder_sent else "\nWartet auf einen freien Siedler."
		elif world._materials_complete(b):
			status += "\nIm Bau: %d %%" % int(b.progress * 100)
		else:
			status += "\nWartet auf Material."
	_info_label.text = "%s\n%s\n%s" % [def.name, def.info, status]
	_info_panel.visible = true
	_info_panel.reset_size()


func _done_status(b: Dictionary, def: Dictionary) -> String:
	if def.get("storage", false):
		return "Lager deiner Waren."
	var lines: Array[String] = []
	if def.has("houses"):
		lines.append("Neue Siedler: %d von %d" % [b.made, def.houses])
	elif def.get("worker", false):
		if not b.worker:
			lines.append("Arbeiter ist unterwegs." if b.worker_sent else "Wartet auf einen Arbeiter.")
		else:
			lines.append({"drinnen": "Arbeiter ist im Haus.", "hin": "Arbeiter geht los.", "arbeiten": "Arbeiter arbeitet.",
				"zurueck": "Arbeiter kommt zurück.", "verarbeiten": "In Arbeit ..."}.get(b.state, ""))
	var inputs: Dictionary = def.get("inputs", {})
	if not inputs.is_empty():
		var parts: Array[String] = []
		for k in inputs:
			parts.append("%s %d" % [Data.WARE_NAMES[k], b.input.get(k, 0)])
		lines.append("Vorrat: " + ", ".join(parts))
	if def.has("makes"):
		lines.append("Fertig an der Fahne: %d %s" % [b.out, Data.WARE_NAMES[def.makes]])
	if b.note != "":
		lines.append(b.note)
	return "\n".join(lines)


func toast(text: String) -> void:
	if text == "":
		return
	_toast.text = text
	_toast_time = 3.0
	_toast.modulate.a = 1.0


## Kleines Warensymbol für die Leiste.
class WareIcon extends Control:
	var ware := ""

	func _ready() -> void:
		custom_minimum_size = Vector2(14, 14)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		Art.ware_icon(self, ware, size * 0.5 + Vector2(0, 1))


## Knopf im Baumenü mit gezeichnetem Gebäude, Name und Kosten.
class BuildButton extends Button:
	var type := ""

	func _ready() -> void:
		custom_minimum_size = Vector2(96, 62)
		add_to_group("build_buttons")

	func _draw() -> void:
		var def: Dictionary = Data.BUILDINGS[type]
		var big: bool = def.size == 2
		var tall: bool = type == "wachturm"
		draw_set_transform(Vector2(size.x * 0.5, 34 if big else (38 if tall else 30)), 0.0,
			Vector2.ONE * (0.8 if big else (0.75 if tall else 1.1)))
		Art.building(self, type, Vector2.ZERO, 1.0, Data.TEAM_COLORS[0])
		draw_set_transform(Vector2.ZERO)
		var font := get_theme_default_font()
		draw_string(font, Vector2(0, 46), def.name, HORIZONTAL_ALIGNMENT_CENTER, size.x, 10, Color("3a2a18"))
		var main_loop := Engine.get_main_loop() as SceneTree
		var world: World = main_loop.current_scene.world
		var ok: bool = world.missing_cost(type) == ""
		draw_string(font, Vector2(0, 57), Data.cost_text(type), HORIZONTAL_ALIGNMENT_CENTER, size.x, 8,
			Color("4a6a2a") if ok else Color("a03020"))
