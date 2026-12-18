class_name Iso
extends RefCounted
## Umrechnung Kachel <-> Bildschirm (schräge Ansicht, Rauten-Kacheln).

const TW := 32.0
const TH := 16.0


static func to_screen(c: Vector2) -> Vector2:
	return Vector2((c.x - c.y) * TW * 0.5, (c.x + c.y) * TH * 0.5)


static func to_tile(p: Vector2) -> Vector2i:
	var fx := (p.x / (TW * 0.5) + p.y / (TH * 0.5)) * 0.5
	var fy := (p.y / (TH * 0.5) - p.x / (TW * 0.5)) * 0.5
	return Vector2i(roundi(fx), roundi(fy))


static func diamond(c: Vector2, inset := 0.0) -> PackedVector2Array:
	var p := to_screen(c)
	var hw := TW * 0.5 - inset
	var hh := TH * 0.5 - inset * 0.5
	return PackedVector2Array([p + Vector2(0, -hh), p + Vector2(hw, 0), p + Vector2(0, hh), p + Vector2(-hw, 0)])


## Fester Zufallswert je Kachel (0..255), damit die Karte ohne Speicher abwechslungsreich aussieht.
static func rnd(x: int, y: int) -> int:
	var h := (x * 73856093) ^ (y * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return (h >> 8) & 255
