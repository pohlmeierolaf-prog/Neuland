class_name UnitLayer
extends Node2D
## Laufende Figuren: Träger, Bauarbeiter, heimkehrende Siedler und arbeitende Bauarbeiter auf Baustellen.

const CARRIER_SHIRT := Color("3a6ab0")
const BUILDER_SHIRT := Color("8a8a80")
const WORKER_SHIRT := Color("4a7a3a")

var world: World
var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var w := world
	# Figuren nach Tiefe sortiert, damit vordere über hinteren stehen
	var items: Array = []
	for c in w.carriers:
		var path: Array[Vector2i] = c.path
		var a := Iso.to_screen(Vector2(path[c.i]))
		var b := Iso.to_screen(Vector2(path[mini(c.i + 1, path.size() - 1)]))
		var p := a.lerp(b, c.f)
		items.append([p.y, p, c])
	for t in w.troops:
		var p := Iso.to_screen(t.pos)
		items.append([p.y, p, t])
	items.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for it in items:
		var c: Dictionary = it[2]
		if c.has("team"):
			var fighting: bool = c.state == "kampf"
			var swing := absf(sin(_t * 7.0)) if fighting else 0.0
			Art.soldier(self, it[1], Data.TEAM_COLORS[c.team], 0.0 if fighting else _t * 9.0 + it[1].x, swing, 1.0,
				c.get("unit", "krieger"))
			continue
		var builder: bool = c.kind == "bauarbeiter" or c.kind == "roder"
		var path_c: Array[Vector2i] = c.path
		if c.kind == "roder" and c.i >= path_c.size() - 1:
			# räumt: steht still und schwingt die Axt
			Art.person(self, it[1], BUILDER_SHIRT, 0.0, "", true)
			var swing := absf(sin(_t * 6.0 + it[1].x)) * 3.0
			draw_line(it[1] + Vector2(1.5, -5), it[1] + Vector2(4, -8 + swing), Color("5a3a20"), 1.2)
			continue
		Art.person(self, it[1], BUILDER_SHIRT if builder else CARRIER_SHIRT, _t * 9.0 + it[1].x, c.ware, builder)
	for id in w.buildings:
		var b: Dictionary = w.buildings[id]
		if not b.queue.is_empty() and b.soldiers > 0:
			# Verteidiger tritt vor die Tür
			var dp := Iso.to_screen(Vector2(w.door(b.pos))) + Vector2(5, -1)
			var du := "krieger"
			for u in Data.MELEE_FIRST:
				if w.unit_count(b, u) > 0:
					du = u
					break
			Art.soldier(self, dp, Data.TEAM_COLORS[b.team], 0.0, absf(cos(_t * 7.0)), -1.0, du)
			# Pfeile der Bogenschützen aus nahen Gebäuden
			var tgt := Iso.to_screen(Vector2(w.door(b.pos))) + Vector2(-6, -4)
			for oid in w.buildings:
				var o: Dictionary = w.buildings[oid]
				if o.team == b.team and w.unit_count(o, "bogen") > 0 \
						and Vector2(o.pos).distance_to(Vector2(b.pos)) <= World.ARCHER_RANGE:
					var src := Iso.to_screen(Vector2(o.pos)) + Vector2(0, -14)
					Art.arrow(self, src, tgt, fmod(_t * 1.3 + oid * 0.37, 1.0))
			if fmod(_t, 0.8) < 0.15:
				draw_circle(dp + Vector2(-4, -8), 2.0, Color(1, 1, 0.8, 0.8))
		if b.done and b.worker and b.state in ["hin", "arbeiten", "zurueck"]:
			var wp := Iso.to_screen(b.wpos)
			var moving: bool = b.state != "arbeiten"
			Art.person(self, wp, WORKER_SHIRT, _t * 9.0 if moving else 0.0, b.carry)
			if not moving:
				var swing := absf(sin(_t * 5.0 + id)) * 3.0
				draw_line(wp + Vector2(1.5, -5), wp + Vector2(4, -8 + swing), Color("5a3a20"), 1.2)
			continue
		if b.done or not b.builder:
			continue
		var big: bool = Data.BUILDINGS[b.type].size == 2
		var p := Iso.to_screen(Vector2(b.pos)) + Vector2(-(16.0 if big else 9.0), 4)
		var working := w._materials_complete(b)
		Art.person(self, p, BUILDER_SHIRT, 0.0, "", true)
		if working:
			var swing := absf(sin(_t * 6.0 + id)) * 3.0
			draw_line(p + Vector2(1.5, -5), p + Vector2(3.5, -9 + swing), Color("5a3a20"), 1.2)
