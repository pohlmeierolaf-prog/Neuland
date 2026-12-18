class_name Overlay
extends Node2D
## Hinweise über der Karte: Bauplätze, Wegvorschau, Auswahl, sowie kleine Animationen (Rauch, Bauarbeiter).

var world: World
var main: Node
var markers: Array[Vector2i] = []
var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var m = main
	var w := world
	# Rauch aus fertigen Häusern, Hämmern auf Baustellen
	for id in w.buildings:
		var b: Dictionary = w.buildings[id]
		var p := Iso.to_screen(Vector2(b.pos))
		if Data.BUILDINGS[b.type].size == 2:
			p.y -= 8
		if b.done and b.worker and b.type != "muehle":
			var ch := p + Vector2(6, -22 if b.type == "saegewerk" else -17)
			for k in 3:
				var f := fmod(_t * 0.4 + k / 3.0 + id * 0.13, 1.0)
				draw_circle(ch + Vector2(sin(f * 5.0 + id) * 2.0 + f * 4.0, -f * 14.0), 1.5 + f * 2.5,
					Color(0.85, 0.85, 0.85, 0.5 * (1.0 - f)))

	# Besatzung als kleine Schilde über Militärgebäuden
	for id in w.buildings:
		var b: Dictionary = w.buildings[id]
		var cap := w.capacity(b)
		if cap == 0 or not b.done or id == w.hq_id:
			continue
		var big: bool = Data.BUILDINGS[b.type].size == 2
		var top := Iso.to_screen(Vector2(b.pos)) + Vector2(0, -58 if big else -44)
		for k in cap:
			var q := top + Vector2((k - (cap - 1) * 0.5) * 5.0, 0)
			draw_circle(q, 2.2, Color(0, 0, 0, 0.5))
			draw_circle(q, 1.7, Data.TEAM_COLORS[b.team] if k < b.soldiers else Color(0.8, 0.8, 0.8, 0.6))
	if m.mode == m.Mode.PLACE:
		for c in markers:
			var dia := Iso.diamond(Vector2(c), 5)
			draw_colored_polygon(dia, Color(1, 0.95, 0.4, 0.3 + 0.12 * sin(_t * 4.0)))
		if markers.has(m.hover):
			var b_type: String = m.place_type
			var p := Iso.to_screen(Vector2(m.hover))
			modulate_ghost(b_type, p)
	elif m.mode == m.Mode.ROAD:
		for c in w.connected:
			draw_circle(Iso.to_screen(Vector2(c)), 2.0, Color(1, 1, 1, 0.5))
		if m.road_start != World.NONE:
			var s := Iso.to_screen(Vector2(m.road_start))
			draw_arc(s, 6.0 + sin(_t * 5.0), 0, TAU, 16, Color.WHITE, 1.5)
			var prev := s
			for c in m.road_preview:
				var q := Iso.to_screen(Vector2(c))
				draw_line(prev, q, Color(1, 1, 0.6, 0.9), 2.0)
				prev = q
	if w.inside(m.hover):
		var col := Color(1, 1, 1, 0.7)
		if m.mode == m.Mode.DEMOLISH:
			col = Color(1, 0.3, 0.2, 0.9)
		var dia := Iso.diamond(Vector2(m.hover))
		dia.append(dia[0])
		draw_polyline(dia, col, 1.0)
	if m.selected != -1 and w.buildings.has(m.selected):
		var b: Dictionary = w.buildings[m.selected]
		var dia := Iso.diamond(Vector2(w.door(b.pos)))
		dia.append(dia[0])
		draw_polyline(dia, Color(1, 1, 0.5, 0.9), 1.0)


func modulate_ghost(type: String, p: Vector2) -> void:
	draw_set_transform(Vector2.ZERO)
	Art.building(self, type, p, 1.0, Data.TEAM_COLORS[0])
