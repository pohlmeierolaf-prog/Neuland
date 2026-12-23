class_name Gallery
extends Node2D
## Test-Abkürzung (#galerie, #galerie2): Gebäude in den Stufen 1–3 untereinander.

var page := 0


func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 360), Color("79a94a"))
	var types: Array = Data.BUILD_MENU.slice(page * 10, page * 10 + 10)
	for i in types.size():
		var t: String = types[i]
		for lvl in 3:
			var p := Vector2(64 + (i % 5) * 128, 52 + (i / 5) * 175 + lvl * 56)
			Art.building(self, t, p, 1.0, Data.TEAM_COLORS[0], 0.0, lvl + 1)
