class_name GroundLayer
extends Node2D
## Boden: Gelände-Rauten, Wege, Grenzsteine. Wird nur bei Änderungen neu gezeichnet.

const ROAD_DARK := Color("8a6a40")
const ROAD_LIGHT := Color("c4a470")
const ROAD_LINKS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]

var world: World


func _draw() -> void:
	var w := world
	for y in World.H:
		for x in World.W:
			var i := y * World.W + x
			var t: int = w.terrain[i]
			var h := Iso.rnd(x, y)
			var col: Color = Data.TERRAIN_COLORS[t]
			col = col.lightened((h % 16) / 300.0) if h & 1 else col.darkened((h % 16) / 300.0)
			var dia := Iso.diamond(Vector2(x, y))
			# leicht überlappen, damit keine Lücken zwischen den Rauten entstehen
			var p := Iso.to_screen(Vector2(x, y))
			for k in 4:
				dia[k] = p + (dia[k] - p) * 1.04
			draw_colored_polygon(dia, col)
			if t == Data.WIESE and h % 4 == 0:
				var q := p + Vector2((h % 13) - 6, (h % 7) - 3)
				draw_line(q, q + Vector2(-1, -3), col.darkened(0.25), 1.0)
				draw_line(q + Vector2(2, 0), q + Vector2(3, -3), col.darkened(0.2), 1.0)
			elif t == Data.WASSER and h % 3 == 0:
				var q := p + Vector2((h % 11) - 5, (h % 5) - 2)
				draw_line(q, q + Vector2(5, 0), col.lightened(0.25), 1.0)
			elif t == Data.SAND and h % 3 == 0:
				draw_circle(p + Vector2((h % 9) - 4, (h % 5) - 2), 0.8, col.darkened(0.2))
	_draw_roads()
	_draw_border()


func _draw_roads() -> void:
	var w := world
	for pass_i in 2:
		var col := ROAD_DARK if pass_i == 0 else ROAD_LIGHT
		var width := 6.0 if pass_i == 0 else 3.5
		for y in World.H:
			for x in World.W:
				var c := Vector2i(x, y)
				if not w.is_road(c):
					continue
				var p := Iso.to_screen(Vector2(c))
				draw_circle(p, width * 0.5, col)
				for d in ROAD_LINKS:
					var o := c + d
					if not w.is_road(o):
						continue
					# Diagonale nur, wenn sie nicht schon über zwei gerade Stücke läuft
					if d.x != 0 and d.y != 0 and (w.is_road(c + Vector2i(d.x, 0)) or w.is_road(c + Vector2i(0, d.y))):
						continue
					draw_line(p, Iso.to_screen(Vector2(o)), col, width)
	# Geplante Wegstücke (noch Baum, Fels oder Feld): gestrichelt mit Pflöcken
	for y in World.H:
		for x in World.W:
			var c := Vector2i(x, y)
			if w.road[w.idx(c)] != 2:
				continue
			var p := Iso.to_screen(Vector2(c))
			for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(0, -1)]:
				var o: Vector2i = c + d
				if w.inside(o) and w.road[w.idx(o)] != 0:
					var q := Iso.to_screen(Vector2(o))
					for k in 3:
						draw_line(p.lerp(q, k / 3.0 * 0.5), p.lerp(q, (k + 0.5) / 3.0 * 0.5), ROAD_LIGHT, 1.5)
			draw_line(p + Vector2(-3, 1), p + Vector2(-3, -4), Color("6b4528"), 1.5)
			draw_line(p + Vector2(3, 1), p + Vector2(3, -4), Color("6b4528"), 1.5)
			draw_line(p + Vector2(-3, -4), p + Vector2(3, -4), Color("e8e0d0"), 1.0)


func _draw_border() -> void:
	var w := world
	var sides := {Vector2i(1, 0): [Vector2(16, 0), Vector2(0, 8)], Vector2i(-1, 0): [Vector2(-16, 0), Vector2(0, -8)],
		Vector2i(0, 1): [Vector2(0, 8), Vector2(-16, 0)], Vector2i(0, -1): [Vector2(0, -8), Vector2(16, 0)]}
	for y in World.H:
		for x in World.W:
			var own: int = w.land[y * World.W + x]
			if own == 0:
				continue
			var team: Color = Data.TEAM_COLORS[own - 1]
			var c := Vector2i(x, y)
			var p := Iso.to_screen(Vector2(c))
			for d in sides:
				var o: Vector2i = c + d
				if w.inside(o) and w.land[w.idx(o)] == own:
					continue
				var m: Vector2 = p + (sides[d][0] + sides[d][1]) * 0.5
				draw_circle(m, 2.2, Color(0, 0, 0, 0.4))
				draw_circle(m + Vector2(0, -1), 1.7, team)
