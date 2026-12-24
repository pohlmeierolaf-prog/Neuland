class_name ObjectBand
extends Node2D
## Ein Diagonal-Streifen der Objektebene (Kacheln mit d0 <= x+y < d1).

var world: World
var d0 := 0
var d1 := 0


func _draw() -> void:
	var w := world
	var doors := {}
	for id in w.buildings:
		var dc := w.door(w.buildings[id].pos)
		if dc.x + dc.y >= d0 and dc.x + dc.y < d1:
			doors[dc] = id
	for d in range(d0, d1):
		for x in range(maxi(0, d - World.H + 1), mini(World.W - 1, d) + 1):
			var y := d - x
			var c := Vector2i(x, y)
			var i := y * World.W + x
			var p := Iso.to_screen(Vector2(c))
			var h := Iso.rnd(x, y)
			if w.terrain[i] == Data.BERG:
				Art.mountain(self, p, h)
			elif w.tree[i] > 0:
				Art.tree(self, p, w.tree[i], h)
			elif w.rock[i] > 0:
				Art.rock(self, p, (w.rock[i] + 2) / 3, h)
			elif w.field[i] > 0:
				Art.field(self, p, w.field[i])
			var id: int = w.bmap[i]
			if id != -1 and w.buildings[id].pos == c:
				var b: Dictionary = w.buildings[id]
				Art.building(self, b.type, p, b.progress, Data.TEAM_COLORS[b.team], 0.0, b.level)
				if not b.done:
					Art.site_materials(self, p, Data.BUILDINGS[b.type].size == 2, b.arrived)
			if doors.has(c):
				var ob: Dictionary = w.buildings[doors[c]]
				Art.flag(self, p + Vector2(2, 1), Data.TEAM_COLORS[ob.team])
				if ob.done and ob.out > 0:
					Art.out_pile(self, p, Data.BUILDINGS[ob.type].makes, ob.out)
