class_name Hud
extends CanvasLayer
## Bedienoberfläche: Warenleiste, Werkzeugleiste, Baumenü, Infotafel, Meldungen.

signal tool_chosen(tool: String)      # "bauen", "weg", "abriss", "abbrechen"
signal building_chosen(type: String)
signal zoom_pressed(factor: float)
signal start_chosen(resume: bool, difficulty: String)
signal save_pressed
signal speed_pressed

var world: World
var root := Control.new()
var _stock_labels := {}
var _settler_label: Label
var _era_label: Label
var _knowledge_label: Label
var _iron_nodes: Array[Control] = []
var _met_nodes: Array[Control] = []
var _upgrade_btn: Button
var _garrison_row: HBoxContainer
var _garrison_label: Label
var _train_row: HBoxContainer
var _train_btns := {}
var _goal_label: Label
var _speed_btn: Button
var _start_panel: PanelContainer
var _attack_btn: Button
var _soldier_label: Label
var _info_id := -1
var _research_panel: PanelContainer
var _research_title: Label
var _tech_desc: Label
var _tech_go: Button
var _tech_selected := ""
var _build_panel: PanelContainer
var _mode_label: Label
var _mode_panel: PanelContainer
var _info_panel: PanelContainer
var _info_scroll: ScrollContainer
var _info_vb: VBoxContainer
const INFO_W := 176.0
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
	_build_research()
	_build_rotate_hint()
	world.research_changed.connect(_on_research_changed)
	world.game_ended.connect(_on_game_ended)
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
	world.stock_changed.connect(func() -> void: _stock_dirty = true)
	world.message.connect(toast)
	refresh_stock()


func _process(delta: float) -> void:
	_stock_wait -= delta
	if _stock_dirty and _stock_wait <= 0.0:
		_stock_dirty = false
		_stock_wait = 0.2
		refresh_stock()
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
		if w in Data.IRON_WARES:
			_iron_nodes.append(icon)
			_iron_nodes.append(l)
		elif w == "met":
			_met_nodes.append(icon)
			_met_nodes.append(l)
	var si := WareIcon.new()
	si.ware = "siedler"
	hb.add_child(si)
	_settler_label = Label.new()
	_settler_label.tooltip_text = "Siedler: frei / gesamt"
	hb.add_child(_settler_label)
	var so := WareIcon.new()
	so.ware = "soldat"
	hb.add_child(so)
	_soldier_label = Label.new()
	_soldier_label.tooltip_text = "Soldaten: frei in der Burg / gesamt"
	hb.add_child(_soldier_label)
	var ki := WareIcon.new()
	ki.ware = "wissen"
	hb.add_child(ki)
	_knowledge_label = Label.new()
	_knowledge_label.tooltip_text = "Wissen zum Erforschen"
	hb.add_child(_knowledge_label)
	_era_label = Label.new()
	hb.add_child(_era_label)
	var fs := Button.new()
	fs.text = "Vollbild"
	fs.pressed.connect(_toggle_fullscreen)
	var right := VBoxContainer.new()
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.position += Vector2(-4, 4)
	root.add_child(right)
	right.add_child(fs)
	var sv := Button.new()
	sv.text = "Speichern"
	sv.pressed.connect(save_pressed.emit)
	right.add_child(sv)
	_speed_btn = Button.new()
	_speed_btn.text = "Tempo 1×"
	_speed_btn.pressed.connect(speed_pressed.emit)
	right.add_child(_speed_btn)
	var gp := PanelContainer.new()
	gp.position = Vector2(4, 30)
	root.add_child(gp)
	_goal_label = Label.new()
	_goal_label.add_theme_font_size_override("font_size", 9)
	gp.add_child(_goal_label)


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
	r.custom_minimum_size = Vector2(64, 24)
	r.pressed.connect(func() -> void:
		var open := not _research_panel.visible
		tool_chosen.emit("abbrechen")
		show_research(open))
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
	grid.columns = 7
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
	_info_panel.visible = false
	root.add_child(_info_panel)
	# scrollbar, damit lange Texte auch auf flachen Handy-Bildschirmen ganz lesbar sind
	_info_scroll = ScrollContainer.new()
	_info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_info_panel.add_child(_info_scroll)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_vb = vb
	_info_scroll.add_child(vb)
	_info_label = Label.new()
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_info_label.custom_minimum_size = Vector2(INFO_W - 16, 0)
	vb.add_child(_info_label)
	_garrison_row = HBoxContainer.new()
	vb.add_child(_garrison_row)
	var minus := Button.new()
	minus.text = " − "
	minus.pressed.connect(func() -> void:
		world.change_want(_info_id, -1)
		_reshow())
	_garrison_row.add_child(minus)
	_garrison_label = Label.new()
	_garrison_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_garrison_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_garrison_row.add_child(_garrison_label)
	var plus := Button.new()
	plus.text = " + "
	plus.pressed.connect(func() -> void:
		world.change_want(_info_id, 1)
		_reshow())
	_garrison_row.add_child(plus)
	_train_row = HBoxContainer.new()
	vb.add_child(_train_row)
	for u in Data.UNIT_ORDER + ["aus"]:
		var tb := Button.new()
		tb.text = {"krieger": "Speer", "bogen": "Bogen", "schwert": "Schwert", "aus": "Aus"}[u]
		tb.tooltip_text = Data.UNITS[u].name if u != "aus" else "Keine Soldaten ausbilden"
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.toggle_mode = true
		tb.pressed.connect(func() -> void:
			toast(world.set_train(_info_id, u))
			_reshow())
		_train_row.add_child(tb)
		_train_btns[u] = tb
	_upgrade_btn = Button.new()
	_upgrade_btn.autowrap_mode = TextServer.AUTOWRAP_WORD
	_upgrade_btn.pressed.connect(func() -> void: toast(world.upgrade(_info_id)))
	vb.add_child(_upgrade_btn)
	_attack_btn = Button.new()
	_attack_btn.autowrap_mode = TextServer.AUTOWRAP_WORD
	_attack_btn.pressed.connect(func() -> void: toast(world.attack(_info_id)))
	vb.add_child(_attack_btn)


## Hochformat auf dem Handy: Hinweis zum Drehen, Spiel pausiert solange.
var rotate_hint: Control


func _build_rotate_hint() -> void:
	rotate_hint = RotateHint.new()
	rotate_hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rotate_hint.mouse_filter = Control.MOUSE_FILTER_STOP
	rotate_hint.visible = false
	add_child(rotate_hint)  # über allem anderen
	get_viewport().size_changed.connect(_check_orientation)
	_check_orientation()


func _check_orientation() -> void:
	var s := get_viewport().get_visible_rect().size
	rotate_hint.visible = s.y > s.x * 1.05
	rotate_hint.queue_redraw()


func is_portrait() -> bool:
	return rotate_hint != null and rotate_hint.visible


class RotateHint extends Control:
	func _draw() -> void:
		var s := size
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.10, 0.08, 0.05, 0.92))
		var c := s * 0.5 + Vector2(0, -60)
		var t := Time.get_ticks_msec() / 1000.0
		var ang := -PI * 0.5 * clampf(fmod(t, 2.4) - 0.6, 0.0, 1.0)  # Handy kippt in die Waagerechte
		draw_set_transform(c, ang)
		draw_rect(Rect2(-38, -66, 76, 132), Color("e8d8b0"))
		draw_rect(Rect2(-32, -56, 64, 104), Color("2f6fd0"))
		draw_rect(Rect2(-38, -66, 76, 132), Color("4a3018"), false, 3.0)
		draw_circle(Vector2(0, 57), 4, Color("4a3018"))
		draw_set_transform(Vector2.ZERO)
		var f := get_theme_default_font()
		var lines := ["Bitte das Handy quer halten", "Neuland wird im Querformat gespielt.", "Das Spiel ist so lange angehalten."]
		for i in lines.size():
			var fs := 44 if i == 0 else 30
			draw_string(f, Vector2(0, c.y + 150 + i * 56), lines[i], HORIZONTAL_ALIGNMENT_CENTER, s.x, fs,
				Color("f0e0b8") if i == 0 else Color("c8b890"))

	func _process(_d: float) -> void:
		if visible:
			queue_redraw()


func _build_research() -> void:
	_research_panel = PanelContainer.new()
	_research_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_research_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_research_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_research_panel.visible = false
	root.add_child(_research_panel)
	var vb := VBoxContainer.new()
	_research_panel.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	_research_title = Label.new()
	_research_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_research_title)
	var close := Button.new()
	close.text = "Schließen"
	close.pressed.connect(show_research.bind(false))
	head.add_child(close)
	vb.add_child(_people_box(false))
	var cols := HBoxContainer.new()
	vb.add_child(cols)
	for e in Data.EPOCHS.size():
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		cols.add_child(col)
		var title := Label.new()
		title.text = Data.EPOCHS[e]
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(title)
		for id in Data.TECHS:
			if Data.TECHS[id].epoch != e:
				continue
			var tb := TechButton.new()
			tb.tech = id
			tb.hud = self
			tb.pressed.connect(func() -> void:
				_tech_selected = tb.tech
				refresh_research())
			col.add_child(tb)
	var foot := HBoxContainer.new()
	vb.add_child(foot)
	_tech_desc = Label.new()
	_tech_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	_tech_desc.custom_minimum_size = Vector2(440, 28)
	_tech_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_tech_desc)
	_tech_go = Button.new()
	_tech_go.text = "Erforschen"
	_tech_go.pressed.connect(func() -> void:
		toast(world.research(_tech_selected))
		refresh_research())
	foot.add_child(_tech_go)


func set_goal(i: int) -> void:
	if i >= Goals.LIST.size():
		_goal_label.text = "Alle Ziele erfüllt!"
	else:
		var r := Goals.reward_text(i)
		_goal_label.text = "Ziel %d/%d: %s%s" % [i + 1, Goals.LIST.size(), Goals.LIST[i].text,
			"" if r == "" else "  (Belohnung: %s)" % r]
	_goal_label.get_parent().reset_size()


func set_speed(f: int) -> void:
	_speed_btn.text = "Tempo %d×" % f


func show_start(has_save: bool) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.08, 0.05, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	_start_panel = PanelContainer.new()
	_start_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_start_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_start_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(_start_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_start_panel.add_child(vb)
	var title := Label.new()
	title.text = "Neuland"
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color("4a3018"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var sub := Label.new()
	sub.text = "Gründe eine Siedlung, forsche dich durch vier Zeitalter\nund behaupte dich gegen das rote Volk."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	vb.add_child(_people_box(true))
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 10)
	vb.add_child(hb)
	if has_save:
		var go := Button.new()
		go.text = "Weiterspielen"
		go.custom_minimum_size = Vector2(110, 28)
		go.pressed.connect(func() -> void:
			_start_panel.queue_free()
			dim.queue_free()
			start_chosen.emit(true, ""))
		hb.add_child(go)
	var nl := Label.new()
	nl.text = "Neues Spiel:"
	nl.add_theme_color_override("font_color", Color("4a3018"))
	hb.add_child(nl)
	for key in Data.DIFFICULTY_ORDER:
		var new := Button.new()
		new.text = Data.DIFFICULTIES[key].name
		new.tooltip_text = {"gemuetlich": "Gegner greift nie von sich aus an – erst nachdem du ihn angegriffen hast.",
			"normal": "Angriffe ab 20 Minuten, Gegner hält Abstand.",
			"hart": "Angriffe ab 15 Minuten, Gegner baut Türme in deine Richtung."}[key]
		new.custom_minimum_size = Vector2(84, 28)
		new.pressed.connect(func() -> void:
			_start_panel.queue_free()
			dim.queue_free()
			start_chosen.emit(false, key))
		hb.add_child(new)


## Wappen und Fähigkeiten des eigenen Volks (im Startbild ausführlich, im Forschungsfenster kurz).
func _people_box(long: bool) -> Control:
	var p: Dictionary = Data.PEOPLES[Data.PLAYER_PEOPLE]
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var crest := PeopleCrest.new()
	crest.custom_minimum_size = Vector2(44, 52) if long else Vector2(26, 30)
	hb.add_child(crest)
	var l := Label.new()
	var lines: Array[String] = ["Volk: %s%s" % [p.name, (" – " + p.desc) if long else ""]]
	for s in p.skills:
		lines.append("• %s: %s" % [s.name, s.desc] if long else "• %s" % s.name)
	l.text = "\n".join(lines) if long else lines[0] + "   " + "   ".join(lines.slice(1))
	l.add_theme_font_size_override("font_size", 10 if long else 9)
	l.add_theme_color_override("font_color", Color("4a3018"))
	if long:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(380, 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(l)
	return hb


func _on_game_ended(won: bool) -> void:
	var pc := PanelContainer.new()
	pc.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pc.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	pc.add_child(vb)
	var title := Label.new()
	title.text = "Sieg!" if won else "Niederlage"
	title.add_theme_font_size_override("font_size", 22)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var text := Label.new()
	text.text = "Die feindliche Burg ist gefallen. Neuland gehört dir!" if won \
		else "Deine Burg wurde erobert. Versuch es noch einmal!"
	vb.add_child(text)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(hb)
	if won:
		var go := Button.new()
		go.text = "Weiterspielen"
		go.pressed.connect(func() -> void:
			world.over = false
			pc.queue_free())
		hb.add_child(go)
	var again := Button.new()
	again.text = "Neues Spiel"
	again.pressed.connect(func() -> void: get_tree().reload_current_scene())
	hb.add_child(again)


func show_research(on: bool) -> void:
	_research_panel.visible = on
	if on:
		refresh_research()


func refresh_research() -> void:
	_research_title.text = "Forschung  ·  Wissen: %d  ·  %s" % [world.knowledge, Data.EPOCHS[world.epoch]]
	if _tech_selected == "":
		_tech_desc.text = "Tippe eine Forschung an. Wissen erzeugen Gelehrte im Gelehrtenhaus."
		_tech_go.disabled = true
	else:
		var t: Dictionary = Data.TECHS[_tech_selected]
		var err := world.research_error(_tech_selected)
		_tech_desc.text = "%s (%d Wissen): %s%s" % [t.name, t.cost, t.desc, "" if err == "" else "\n" + err]
		_tech_go.disabled = err != ""
	for b in get_tree().get_nodes_in_group("tech_buttons"):
		b.queue_redraw()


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


func _on_research_changed() -> void:
	refresh_stock()
	if _research_panel.visible:
		refresh_research()


# Leiste höchstens 5× pro Sekunde auffrischen, auch wenn viele Träger gleichzeitig losgehen.
var _stock_dirty := false
var _stock_wait := 0.0


static func _set_text(l: Label, t: String) -> void:
	if l.text != t:
		l.text = t


func refresh_stock() -> void:
	for w in _stock_labels:
		var l: Label = _stock_labels[w]
		_set_text(l, str(world.stock.get(w, 0)))
		# Engpass: Bedarf deutlich größer als Vorrat -> rot
		var tight: bool = world.scarcity.get(w, 0.0) >= 2.0
		if l.get_meta("tight", false) != tight:
			l.set_meta("tight", tight)
			if tight:
				l.add_theme_color_override("font_color", Color("c0281c"))
				l.tooltip_text = Data.WARE_NAMES[w] + " – Engpass! Wird bevorzugt beschafft."
			else:
				l.remove_theme_color_override("font_color")
				l.tooltip_text = Data.WARE_NAMES[w]
	if _settler_label:
		_set_text(_settler_label, "%d / %d" % [world.settlers, world.population()])
	_set_text(_knowledge_label, str(world.knowledge))
	_set_text(_soldier_label, "%d / %d" % [world.soldiers, world.army()])
	_set_text(_era_label, "· " + Data.EPOCHS[world.epoch])
	for n in _iron_nodes:
		n.visible = world.epoch >= 2
	for n in _met_nodes:
		n.visible = world.techs.has("ackerbau")
	_refresh_build_buttons()


func _refresh_build_buttons() -> void:
	if not _build_panel.visible:
		return
	for b in get_tree().get_nodes_in_group("build_buttons"):
		b.disabled = not world.building_unlocked(b.type)
		b.queue_redraw()


func show_build_menu(on: bool) -> void:
	_build_panel.visible = on
	_refresh_build_buttons()


func is_build_menu_open() -> bool:
	return _build_panel.visible


func set_mode_text(text: String) -> void:
	_mode_panel.visible = text != ""
	_mode_label.text = text
	_mode_panel.reset_size()


## Infofenster links unten einpassen: feste Breite, höchstens so hoch wie Platz unter der Zielzeile ist.
func _fit_info() -> void:
	_info_panel.visible = true
	var vs := root.size
	var top := 52.0  # unter Vorratsleiste und Ziel
	var content := _info_vb.get_combined_minimum_size().y
	var max_h := maxf(80.0, vs.y - top - 4.0)
	var pad := _info_panel.get_theme_stylebox("panel").get_minimum_size()
	var h := minf(content + pad.y, max_h)
	_info_scroll.custom_minimum_size = Vector2(INFO_W, h - pad.y)
	_info_panel.size = Vector2(INFO_W + pad.x + (8.0 if content + pad.y > max_h else 0.0), h)
	_info_panel.reset_size()
	_info_panel.position = Vector2(4, vs.y - _info_panel.size.y - 4)


func _reshow() -> void:
	show_info(world.buildings.get(_info_id, {}))


func show_info(b: Dictionary) -> void:
	if b.is_empty():
		_info_panel.visible = false
		_info_id = -1
		return
	_info_id = b.id
	var def: Dictionary = Data.BUILDINGS[b.type]
	var status := ""
	_attack_btn.visible = false
	_garrison_row.visible = b.team == 0 and b.done and b.id != world.hq_id and world.capacity(b) > 0
	if _garrison_row.visible:
		_garrison_label.text = "Soll-Besatzung: %d" % world.wanted(b)
	_train_row.visible = b.team == 0 and b.done and def.get("makes", "") == "soldat"
	for u in _train_btns:
		_train_btns[u].button_pressed = b.get("train", "krieger") == u
		_train_btns[u].disabled = u != "aus" and not world.unit_allowed(u)
	if b.team != 0:
		_upgrade_btn.visible = false
		var n := world.attackers_for(b.id)
		_info_label.text = "Feindlich: %s\nBesatzung: %s" % [def.name, world.units_text(b)]
		if b.id == world.enemy_hq and world.ai:
			_info_label.text += "\nDer Feind ist in der %s." % Data.EPOCHS[world.ai.epoch]
		if not b.queue.is_empty():
			_info_label.text += "\nKampf tobt!"
		_attack_btn.visible = true
		_attack_btn.text = "Angreifen (%d Soldaten bereit)" % n if n > 0 else "Keine Soldaten in Reichweite"
		_attack_btn.disabled = n == 0
		_fit_info()
		return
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
	var title: String = def.name
	if b.get("level", 1) > 1:
		title = "%s (%s)" % [Data.level_name(b.type, b.level), def.name] if Data.LEVEL_NAMES.has(b.type) \
			else title + " – %s" % Data.level_name(b.type, b.level)
	_info_label.text = "%s\n%s\n%s" % [title, def.info, status]
	_upgrade_btn.visible = b.done and b.team == 0 and Data.upgradable(b.type) and b.level < 3 \
		and world.has_tech(Data.UPGRADES[b.level].tech)
	if _upgrade_btn.visible:
		var up: Dictionary = Data.UPGRADES[b.level]
		var parts: Array[String] = []
		for w in up.cost:
			parts.append("%d %s" % [up.cost[w], Data.WARE_NAMES[w]])
		_upgrade_btn.text = "Ausbau %s (%s)" % [Data.level_name(b.type, b.level + 1, true), ", ".join(parts)]
		_upgrade_btn.disabled = world.upgrade_error(b) != ""
	_fit_info()


func _done_status(b: Dictionary, def: Dictionary) -> String:
	if b.id == world.hq_id:
		return "Lager deiner Waren.\nFreie Soldaten: %s" % world.units_text(b)
	if world.capacity(b) > 0:
		return "Besatzung (%d von %d): %s%s" % [b.soldiers, world.capacity(b), world.units_text(b),
			"" if b.soldiers > 0 or b.type == "heerlager" else "\nOhne Besatzung hält er kein Land."]
	if def.get("storage", false):
		return "Lager deiner Waren."
	var lines: Array[String] = []
	if def.has("houses"):
		lines.append("Neue Siedler: %d von %d" % [b.made, Data.houses(b)])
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
	if def.get("worker", false):
		lines.append("Tempo: %d %%" % roundi(world.work_speed(b) * 100))
	if def.has("makes") and def.makes != "wissen" and def.makes != "soldat":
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
		custom_minimum_size = Vector2(84, 56)
		add_to_group("build_buttons")

	func _draw() -> void:
		var def: Dictionary = Data.BUILDINGS[type]
		var big: bool = def.size == 2
		var tall: bool = type == "wachturm" or type == "festung"
		var sc := 0.7 if big else 0.95
		if tall:
			sc *= 0.75
		Art.xf = Transform2D(0.0, Vector2.ONE * sc, 0.0, Vector2(size.x * 0.5, 32 if tall else 28))
		draw_set_transform_matrix(Art.xf)
		Art.building(self, type, Vector2.ZERO, 1.0, Data.TEAM_COLORS[0])
		Art.xf = Transform2D.IDENTITY
		draw_set_transform(Vector2.ZERO)
		var font := get_theme_default_font()
		draw_string(font, Vector2(0, 42), def.name, HORIZONTAL_ALIGNMENT_CENTER, size.x, 9, Color("3a2a18"))
		var main_loop := Engine.get_main_loop() as SceneTree
		var world: World = main_loop.current_scene.world
		if not world.building_unlocked(type):
			draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(0.85, 0.8, 0.7, 0.6))
			draw_string(font, Vector2(0, 52), "erforsche " + Data.TECHS[def.tech].name, HORIZONTAL_ALIGNMENT_CENTER,
				size.x, 7, Color("6a5a40"))
			return
		var ok: bool = world.missing_cost(type) == ""
		draw_string(font, Vector2(0, 52), Data.cost_text(type), HORIZONTAL_ALIGNMENT_CENTER, size.x, 7,
			Color("4a6a2a") if ok else Color("a03020"))


## Knopf im Forschungsbaum.
class TechButton extends Button:
	var tech := ""
	var hud: Hud

	func _ready() -> void:
		custom_minimum_size = Vector2(138, 30)
		add_to_group("tech_buttons")

	func _draw() -> void:
		var w: World = hud.world
		var t: Dictionary = Data.TECHS[tech]
		var col := Color(0, 0, 0, 0)
		var sub := "%d Wissen" % t.cost
		if w.techs.has(tech):
			col = Color(0.35, 0.65, 0.3, 0.35)
			sub = "erforscht"
		elif w.research_error(tech) == "":
			col = Color(1.0, 0.85, 0.3, 0.35)
		elif t.epoch > w.epoch:
			col = Color(0.4, 0.35, 0.3, 0.3)
		draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 5)), col)
		if hud._tech_selected == tech:
			draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 3)), Color("3a2a18"), false, 1.5)
		var font := get_theme_default_font()
		draw_string(font, Vector2(0, 13), t.name, HORIZONTAL_ALIGNMENT_CENTER, size.x, 10, Color("3a2a18"))
		draw_string(font, Vector2(0, 24), sub, HORIZONTAL_ALIGNMENT_CENTER, size.x, 8, Color("5a4a30"))


## Wappen der Germanen: Rundschild mit Eiche und zwei Pferdeköpfen.
class PeopleCrest extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.46
		draw_circle(c, r + 1.5, Color("3a2a18"))
		draw_circle(c, r, Color("2f6fd0"))
		draw_arc(c, r - 1.5, 0, TAU, 32, Color("d8b030"), 1.5)
		var s := r / 20.0
		# Eiche
		draw_rect(Rect2(c + Vector2(-1.5, 2) * s, Vector2(3, 10) * s), Color("6b4528"))
		for q in [Vector2(0, -6), Vector2(-6, -2), Vector2(6, -2), Vector2(-3, -9), Vector2(3, -9)]:
			draw_circle(c + q * s, 5.0 * s, Color("5e9a3a"))
		# Pferdeköpfe links und rechts
		for side in [-1.0, 1.0]:
			var b := c + Vector2(side * 10, 10) * s
			draw_line(b, b + Vector2(side * 3, -9) * s, Color("e8d8b0"), 2.0 * s)
			draw_circle(b + Vector2(side * 4.5, -9.5) * s, 2.2 * s, Color("e8d8b0"))
