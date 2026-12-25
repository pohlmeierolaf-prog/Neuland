class_name Art
extends RefCounted
## Alle Grafiken per Code: Bäume, Felsen, Berge, Gebäude, Warensymbole.

const OUTLINE := Color(0.16, 0.11, 0.07, 0.75)
const WALL := Color("eadcb8")
const TIMBER := Color("6b4528")
const THATCH := Color("c9a04a")
const TILE_ROOF := Color("b5523a")
const STONE := Color("a9a397")
const SLATE := Color("5d6b80")
const WOOD := Color("9a6a3a")

## Ausbaustufe des gerade gezeichneten Gebäudes (färbt Wände und Dach von house()).
static var level := 1
## Äußere Zeichen-Transformation (z. B. verkleinert im Baumenü), damit Symbole darin richtig sitzen.
static var xf := Transform2D.IDENTITY

## Zunftschild je Betrieb: welches Symbol hängt über der Tür.
const SIGNS := {"holzfaeller": "axt", "foerster": "setzling", "steinbruch": "spitzhacke", "fischer": "fisch",
	"bauernhof": "getreide", "saegewerk": "bretter", "muehle": "mehl", "baeckerei": "brot",
	"werkzeugmacher": "werkzeug", "gelehrtenhaus": "wissen", "erzmine": "erz", "kohlemine": "kohle",
	"schmelze": "eisen", "kaserne": "soldat", "waffenschmied": "waffe", "methalle": "met",
	"bogner": "bogen", "schwertschmiede": "schwert"}


## Vieleck nur zeichnen, wenn es gültig ist (fängt entartete Formen ab).
static func fill(ci: CanvasItem, pts: PackedVector2Array, col: Color, outline := true) -> void:
	if pts.size() < 3 or Geometry2D.triangulate_polygon(pts).is_empty():
		return
	ci.draw_colored_polygon(pts, col)
	if outline:
		var closed := pts.duplicate()
		closed.append(pts[0])
		ci.draw_polyline(closed, OUTLINE, 1.0)


static func ellipse(ci: CanvasItem, p: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 12:
		var a := TAU * i / 12.0
		pts.append(p + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, col)


static func shadow(ci: CanvasItem, p: Vector2, rx: float) -> void:
	ellipse(ci, p + Vector2(2, 1), rx, rx * 0.45, Color(0, 0, 0, 0.22))


# --- Natur -----------------------------------------------------------------

static func tree(ci: CanvasItem, p: Vector2, kind: int, seed_value: int) -> void:
	var off := Vector2((seed_value % 7) - 3, (seed_value / 7 % 5) - 2)
	p += off
	var s := 0.85 + (seed_value % 5) * 0.08
	if kind == 5:
		ci.draw_line(p, p + Vector2(0, -5), Color("5a3a20"), 1.0)
		ci.draw_circle(p + Vector2(0, -6), 2.5, Color("6a9a3c"))
		ci.draw_circle(p + Vector2(-0.8, -6.8), 1.2, Color("8aba5c"))
		return
	shadow(ci, p, 6 * s)
	ci.draw_rect(Rect2(p + Vector2(-1, -6 * s), Vector2(2.5, 6 * s)), Color("5a3a20"))
	if kind <= 2:
		var dark := Color("3f6e2a") if kind == 1 else Color("4d7a24")
		var light := Color("6a9a3c") if kind == 1 else Color("82a83a")
		var c := p + Vector2(0, -12 * s)
		ci.draw_circle(c, 7.5 * s, OUTLINE)
		ci.draw_circle(c, 6.5 * s, dark)
		ci.draw_circle(c + Vector2(-1.5, -1.5) * s, 4.5 * s, light)
		ci.draw_circle(c + Vector2(-2.5, -3) * s, 2 * s, light.lightened(0.2))
	else:
		var dark := Color("2c5a34") if kind == 3 else Color("335f2a")
		for k in 3:
			var y := -6.0 * s - k * 5.0 * s
			var w := (7.0 - k * 1.8) * s
			fill(ci, PackedVector2Array([p + Vector2(-w, y), p + Vector2(w, y), p + Vector2(0, y - 8 * s)]), dark)
			fill(ci, PackedVector2Array([p + Vector2(-w * 0.8, y - 1), p + Vector2(0, y - 1), p + Vector2(0, y - 7.5 * s)]),
				dark.lightened(0.18), false)


static func rock(ci: CanvasItem, p: Vector2, size: int, seed_value: int) -> void:
	shadow(ci, p, 4.0 + size * 2.5)
	for k in size:
		var q := p + Vector2((k - size * 0.5) * 5.0 + (seed_value % 3), -(k % 2) * 2.0)
		var r := 3.5 + size + ((seed_value >> k) % 3)
		var pts := PackedVector2Array([q + Vector2(-r, 1), q + Vector2(-r * 0.7, -r * 0.8), q + Vector2(0, -r * 1.1),
			q + Vector2(r * 0.8, -r * 0.6), q + Vector2(r, 1), q + Vector2(0, r * 0.4)])
		fill(ci, pts, Color("8d8a84"))
		fill(ci, PackedVector2Array([q + Vector2(-r * 0.6, -r * 0.6), q + Vector2(0, -r * 0.95), q + Vector2(r * 0.1, -r * 0.2)]),
			Color("b8b4ab"), false)


static func mountain(ci: CanvasItem, p: Vector2, seed_value: int) -> void:
	var h := 14.0 + (seed_value % 10)
	var w := 15.0 + (seed_value % 4)
	var top := p + Vector2((seed_value % 5) - 2, -h)
	fill(ci, PackedVector2Array([p + Vector2(-w, 5), top, p + Vector2(w, 5)]), Color("7c7366"))
	fill(ci, PackedVector2Array([p + Vector2(-w, 5), top, p + Vector2(top.x - p.x - 2, 5)]), Color("968c7c"), false)
	if h > 18.0:
		var k := 0.3
		fill(ci, PackedVector2Array([top, top.lerp(p + Vector2(w, 5), k), top + Vector2(0, h * k * 0.7),
			top.lerp(p + Vector2(-w, 5), k)]), Color("eef0f2"), false)


# --- Gebäude ---------------------------------------------------------------

## Fachwerkhaus mit Satteldach. p = Bodenmitte, hw = halbe Breite.
static func house(ci: CanvasItem, p: Vector2, hw: float, wh: float, rh: float, wall: Color, roof: Color,
		timber := true, door := true) -> void:
	var hh := hw * 0.5
	var L := p + Vector2(-hw, 0)
	var R := p + Vector2(hw, 0)
	var T := p + Vector2(0, -hh)
	var B := p + Vector2(0, hh)
	# Stufe 2 „Steinhaus“: Steinmauern, Ziegeldach, höher, Schornstein, Sockel.
	# Stufe 3: zweites Stockwerk mit Fensterreihe, Schieferdach, Dachgaube, goldene Fahne.
	if level >= 2:
		wall = wall.lerp(Color("c8c0b0"), 0.7)
		timber = false
		wh += 3.0
		if roof == THATCH:
			roof = TILE_ROOF
	if level >= 3:
		roof = SLATE.darkened(0.1)
		wh += 6.0
	var up := Vector2(0, -wh)
	fill(ci, PackedVector2Array([L, B, B + up, L + up]), wall)
	if level >= 2:
		for k in [0.25, 0.5, 0.75]:
			ci.draw_line(L + up * k, B + up * k, wall.darkened(0.15), 1.0)
	fill(ci, PackedVector2Array([B, R, R + up, B + up]), wall.darkened(0.25))
	if level >= 2:
		var sock := Vector2(0, -2.5)
		fill(ci, PackedVector2Array([L, B, B + sock, L + sock]), Color("7a7468"), false)
		fill(ci, PackedVector2Array([B, R, R + sock, B + sock]), Color("5e5950"), false)
	if level >= 3:
		var lit := Color("f0d070")
		for k in [0.22, 0.78]:
			var q := L.lerp(B, k) + up * 0.8
			ci.draw_rect(Rect2(q + Vector2(-1, -1.5), Vector2(2, 3)), lit)
		for k in [0.3, 0.7]:
			var q := B.lerp(R, k) + up * 0.8
			ci.draw_rect(Rect2(q + Vector2(-1, -1.5), Vector2(2, 3)), lit.darkened(0.2))
	if timber:
		for k in [0.33, 0.66]:
			var a := L.lerp(B, k)
			ci.draw_line(a, a + up, TIMBER, 1.0)
		ci.draw_line(L + up * 0.5, B + up * 0.5, TIMBER, 1.0)
	if door:
		var m := L.lerp(B, 0.5)
		var dir := (B - L).normalized() * 2.2
		fill(ci, PackedVector2Array([m - dir, m + dir, m + dir + Vector2(0, -minf(6, wh * 0.7)),
			m - dir + Vector2(0, -minf(6, wh * 0.7))]), Color("5a3a20"))
		var wm := B.lerp(R, 0.5) + up * 0.55
		var wd := (R - B).normalized() * 1.8
		fill(ci, PackedVector2Array([wm - wd, wm + wd, wm + wd + Vector2(0, -3), wm - wd + Vector2(0, -3)]), Color("e8c060"))
	if rh <= 0.0:
		return
	var lift := Vector2(0, -rh)
	var r1 := L.lerp(T, 0.5) + up + lift
	var r2 := B.lerp(R, 0.5) + up + lift
	var ov := Vector2(0, 1.5)
	fill(ci, PackedVector2Array([T + up, R + up + ov, r2, r1]), roof.darkened(0.3))
	fill(ci, PackedVector2Array([B + up, R + up, r2]), wall.darkened(0.15))
	fill(ci, PackedVector2Array([L + up + ov + Vector2(-1.5, 0), B + up + ov, r2, r1 + Vector2(-1.5, 0)]), roof)
	ci.draw_line(r1, r2, roof.lightened(0.3), 1.0)
	if roof == THATCH:
		for r in [r1, r2]:
			horse_gable(ci, r)
	if level >= 3:
		# Dachgaube mit Fenster
		var m := (L + up + B + up + r1 + r2) * 0.25 + Vector2(0, 1)
		fill(ci, PackedVector2Array([m + Vector2(-2.5, 2), m + Vector2(2.5, 2), m + Vector2(2.5, -2),
			m + Vector2(0, -4.5), m + Vector2(-2.5, -2)]), wall)
		ci.draw_rect(Rect2(m + Vector2(-1, -1.5), Vector2(2, 2.5)), Color("f0d070"))
	if level >= 2:
		var ch := r1.lerp(r2, 0.75) + Vector2(0, 1)
		ci.draw_rect(Rect2(ch + Vector2(-1.5, -6), Vector2(3, 6)), Color("8a4a3a"))
		ci.draw_rect(Rect2(ch + Vector2(-1.5, -6), Vector2(3, 6)), OUTLINE, false, 1.0)


## Germanische Giebelzier: zwei gekreuzte Bretter, die in Pferdeköpfen enden.
static func horse_gable(ci: CanvasItem, r: Vector2) -> void:
	var col := Color("6b4528")
	for side in [-1.0, 1.0]:
		var a: Vector2 = r + Vector2(-side * 2.0, 1.0)
		var tip: Vector2 = r + Vector2(side * 2.5, -4.0)
		ci.draw_line(a, tip, col, 1.2)
		ci.draw_line(tip, tip + Vector2(side * 1.8, 0.6), col, 1.4)  # Kopf mit Maul
		ci.draw_circle(tip + Vector2(side * 0.3, -0.4), 0.9, col)


## Palisade aus angespitzten Pfählen entlang der Punkte (für Tiefe: hintere und vordere Hälfte getrennt).
static func palisade(ci: CanvasItem, pts: Array, gate := -1.0) -> void:
	for k in pts.size() - 1:
		var a: Vector2 = pts[k]
		var b: Vector2 = pts[k + 1]
		var n := int(a.distance_to(b) / 2.6)
		for j in n + 1:
			var t := float(j) / maxf(1.0, n)
			if gate >= 0.0 and k == 0 and absf(t - gate) < 0.12:
				continue  # Tor
			var q := a.lerp(b, t)
			var h := 7.0 + float((j * 7 + k * 3) % 3)
			ci.draw_line(q + Vector2(0, 0.5), q + Vector2(0, -h), OUTLINE, 2.6)
			ci.draw_line(q, q + Vector2(0, -h + 0.5), Color("9a6a3a") if j % 2 == 0 else Color("8a5a30"), 1.8)
			ci.draw_colored_polygon(PackedVector2Array([q + Vector2(-0.9, -h + 0.5), q + Vector2(0.9, -h + 0.5),
				q + Vector2(0, -h - 1.8)]), Color("c89a60"))


## Runder Turm mit Spitzdach.
static func tower(ci: CanvasItem, p: Vector2, r: float, h: float, wall: Color, roof: Color, team := Color.TRANSPARENT) -> void:
	ellipse(ci, p, r + 0.8, r * 0.5 + 0.8, OUTLINE)
	ellipse(ci, p, r, r * 0.5, wall.darkened(0.2))
	fill(ci, PackedVector2Array([p + Vector2(-r, 0), p + Vector2(0, 0), p + Vector2(0, -h), p + Vector2(-r, -h)]), wall, false)
	fill(ci, PackedVector2Array([p + Vector2(0, 0), p + Vector2(r, 0), p + Vector2(r, -h), p + Vector2(0, -h)]),
		wall.darkened(0.25), false)
	ci.draw_line(p + Vector2(-r, 0), p + Vector2(-r, -h), OUTLINE)
	ci.draw_line(p + Vector2(r, 0), p + Vector2(r, -h), OUTLINE)
	ci.draw_rect(Rect2(p + Vector2(-1, -h * 0.6), Vector2(2, 3)), Color("2a1e14"))
	var top := p + Vector2(0, -h - r * 2.4)
	fill(ci, PackedVector2Array([p + Vector2(-r - 1.5, -h + 1), p + Vector2(r + 1.5, -h + 1), top]), roof)
	fill(ci, PackedVector2Array([p + Vector2(-r - 1.5, -h + 1), p + Vector2(-1, -h + 1), top]), roof.lightened(0.15), false)
	if team.a > 0:
		flag(ci, top, team)


static func flag(ci: CanvasItem, p: Vector2, team: Color, wave := 0.0) -> void:
	ci.draw_line(p, p + Vector2(0, -9), Color("3a2a18"), 1.0)
	var w := sin(wave) * 1.2
	fill(ci, PackedVector2Array([p + Vector2(0, -9), p + Vector2(6, -8 + w), p + Vector2(0, -5)]), team)


## Zunftschild am Ausleger: Symbol des Gewerks, Rahmen zeigt die Stufe (Holz, Silber, Gold).
static func trade_sign(ci: CanvasItem, type: String, p: Vector2, lvl := 1) -> void:
	var big: bool = Data.BUILDINGS[type].size == 2
	var a := p + (Vector2(-21, -14) if big else Vector2(-9, -9))
	if type in ["erzmine", "kohlemine"]:
		a = p + Vector2(-10, -4)
	elif type == "muehle":
		a = p + Vector2(-6, -5)
	ci.draw_line(a, a + Vector2(-6, 0), Color("3a2a18"), 1.2)
	ci.draw_line(a + Vector2(-2, 0), a + Vector2(0, 3), Color("3a2a18"), 1.0)
	var r := Rect2(a + Vector2(-12, 1), Vector2(10, 9))
	var frame: Color = [Color("5a3a20"), Color("c8ccd4"), Color("e8c040")][lvl - 1]
	ci.draw_line(r.position + Vector2(2, 0), r.position + Vector2(2, -1), Color("3a2a18"), 1.0)
	ci.draw_line(r.position + Vector2(8, 0), r.position + Vector2(8, -1), Color("3a2a18"), 1.0)
	ci.draw_rect(r.grow(1.0), OUTLINE)
	ci.draw_rect(r.grow(0.5), frame)
	ci.draw_rect(r, Color("f2e6c4"))
	icon_at(ci, SIGNS[type], r.get_center(), 0.62)


## Warensymbol verkleinert an eine Stelle zeichnen (berücksichtigt xf).
static func icon_at(ci: CanvasItem, ware: String, p: Vector2, sc: float) -> void:
	ci.draw_set_transform_matrix(xf * Transform2D(0.0, Vector2(sc, sc), 0.0, p))
	ware_icon(ci, ware, Vector2.ZERO)
	ci.draw_set_transform_matrix(xf)


static func woodpile(ci: CanvasItem, p: Vector2) -> void:
	for k in 3:
		var q := p + Vector2(k * 3 - 3, -(k % 2) * 2.0)
		ci.draw_circle(q, 1.9, OUTLINE)
		ci.draw_circle(q, 1.4, Color("c99a5a"))


static func building(ci: CanvasItem, type: String, p: Vector2, progress := 1.0, team := Color("2f6fd0"), t := 0.0,
		lvl := 1) -> void:
	level = lvl
	_building(ci, type, p, progress, team)
	if progress >= 1.0 and SIGNS.has(type):
		trade_sign(ci, type, p, lvl)
	if lvl >= 3 and progress >= 1.0:
		var big: bool = Data.BUILDINGS[type].size == 2
		flag(ci, p + Vector2(-6 if not big else -14, -18 if not big else -30), Color("d8b030"))
	level = 1


static func _building(ci: CanvasItem, type: String, p: Vector2, progress: float, team: Color) -> void:
	var big: bool = Data.BUILDINGS[type].size == 2
	var c := p + (Vector2(0, -8) if big else Vector2.ZERO)
	if progress < 1.0:
		_site(ci, c, 22.0 if big else 11.0, progress)
		return
	match type:
		"burg":
			# Fürstenhof: Palisade, hölzerner Wachturm, große Halle mit Pferdekopf-Giebeln
			shadow(ci, c, 28)
			var Lp := c + Vector2(-27, 2)
			var Tp := c + Vector2(0, -12)
			var Rp := c + Vector2(27, 2)
			var Bp := c + Vector2(0, 15)
			palisade(ci, [Lp, Tp, Rp])
			tower(ci, c + Vector2(0, -9), 5, 26, Color("9a6a3a"), THATCH, team)
			house(ci, c + Vector2(-1, 2), 17, 9, 14, Color("b08050"), THATCH)
			palisade(ci, [Bp, Lp])
			palisade(ci, [Bp, Rp], 0.0)
			# Torpfosten
			ci.draw_line(Bp + Vector2(1, 0), Bp + Vector2(1, -11), WOOD.darkened(0.3), 2.0)
			ci.draw_line(Bp + Vector2(4.5, 1.5), Bp + Vector2(4.5, -9.5), WOOD.darkened(0.3), 2.0)
		"holzfaeller":
			shadow(ci, c, 12)
			house(ci, c, 10, 9, 7, Color("b08050"), THATCH)  # Blockhütte aus Stämmen
			if level < 2:
				for k in [0.25, 0.5, 0.75]:
					ci.draw_line(c + Vector2(-10, -9 * k), c + Vector2(0, 5 - 9 * k), Color("7a5430"), 1.0)
			woodpile(ci, c + Vector2(-9, 5))
			# Hackklotz mit Axt
			ellipse(ci, c + Vector2(11, 5), 2.6, 1.3, Color("d9b07a"))
			ci.draw_rect(Rect2(c + Vector2(8.4, 5), Vector2(5.2, 2.5)), Color("7a5430"))
			ci.draw_line(c + Vector2(11, 5), c + Vector2(14, 0), Color("6b4528"), 1.2)
			ci.draw_line(c + Vector2(13, 0), c + Vector2(15, 1.5), Color("b0b6bc"), 1.5)
		"foerster":
			shadow(ci, c, 12)
			house(ci, c, 10, 9, 7, WALL, Color("5e8a3a"))
			# Pflanzgarten mit Zaun und Setzlingen
			for k in 4:
				var q := c + Vector2(6 + k * 2.5, 8 - k * 1.25)
				ci.draw_line(q, q + Vector2(0, -3), WOOD, 1.0)
			ci.draw_line(c + Vector2(6, 6), c + Vector2(13.5, 2.25), WOOD, 1.0)
			for q in [c + Vector2(9, 3), c + Vector2(12, 1.5), c + Vector2(10.5, 6)]:
				ci.draw_line(q, q + Vector2(0, -3), Color("5a7a2a"), 1.0)
				ci.draw_circle(q + Vector2(0, -3.5), 1.6, Color("6aa040"))
		"steinbruch":
			shadow(ci, c, 12)
			house(ci, c, 10, 8, 7, STONE.lightened(0.2), THATCH)
			rock(ci, c + Vector2(11, 5), 1, 1)
			# zugehauene Steinquader
			for q in [c + Vector2(-12, 5), c + Vector2(-8, 7), c + Vector2(-10, 2.5)]:
				ci.draw_rect(Rect2(q, Vector2(4, 2.5)), Color("c8c4ba"))
				ci.draw_rect(Rect2(q, Vector2(4, 2.5)), OUTLINE, false, 1.0)
		"saegewerk":
			shadow(ci, c, 24)
			house(ci, c, 20, 12, 10, WALL, TILE_ROOF)
			woodpile(ci, c + Vector2(-17, 7))
			var sw := c + Vector2(12, -3)
			ci.draw_circle(sw, 4.5, OUTLINE)
			ci.draw_circle(sw, 3.8, Color("c8ccd0"))
			ci.draw_circle(sw, 1.2, Color("6a6e72"))
		"fischer":
			shadow(ci, c, 12)
			house(ci, c, 10, 8, 7, Color("d8c8a0"), Color("6a8aa0"))
			# Netz zum Trocknen und hängende Fische
			ci.draw_line(c + Vector2(8, 6), c + Vector2(8, -4), WOOD, 1.0)
			ci.draw_line(c + Vector2(15, 2.5), c + Vector2(15, -7.5), WOOD, 1.0)
			ci.draw_line(c + Vector2(8, -4), c + Vector2(15, -7.5), WOOD, 1.0)
			for k in 4:
				var t := k / 3.0
				var top := c + Vector2(8, -4).lerp(Vector2(15, -7.5), t)
				ci.draw_line(top, top + Vector2(0, 6), Color(0.85, 0.85, 0.8, 0.8), 0.6)
			for k in 3:
				var q := c + Vector2(8, -2).lerp(Vector2(15, -5.5), k / 2.0) + Vector2(0, 2)
				ci.draw_line(q, q + Vector2(0.4, 2.8), Color("7a9ab0"), 1.2)
			# kleines Boot
			fill(ci, PackedVector2Array([c + Vector2(-15, 4), c + Vector2(-7, 8), c + Vector2(-8, 9.5), c + Vector2(-14, 6.5)]),
				Color("8a5a2e"))
		"bauernhof":
			shadow(ci, c, 24)
			house(ci, c + Vector2(-4, 0), 16, 10, 9, WALL, THATCH)
			ci.draw_rect(Rect2(c + Vector2(10, -6), Vector2(6, 9)), Color("b5523a"))
			ci.draw_rect(Rect2(c + Vector2(10, -8), Vector2(6, 2)), Color("8a3a2a"))
			ci.draw_rect(Rect2(c + Vector2(10, -6), Vector2(6, 9)), OUTLINE, false, 1.0)
		"muehle":
			shadow(ci, c, 10)
			var mh := 18.0 + 4.0 * (level - 1)
			tower(ci, c, 6 + (level - 1), mh, WALL if level < 2 else STONE.lightened(0.2),
				[THATCH, TILE_ROOF, SLATE][level - 1])
			var hub := c + Vector2(-3, 3 - mh)
			var a := 0.0
			for k in 4:
				var dir := Vector2.from_angle(a + k * PI * 0.5 + 0.4)
				ci.draw_line(hub, hub + dir * 11.0, Color("6b4528"), 1.5)
				ci.draw_line(hub + dir * 4.0 + dir.orthogonal() * 2.0, hub + dir * 11.0 + dir.orthogonal() * 2.0,
					Color("e8e0d0"), 2.5)
			ci.draw_circle(hub, 1.5, Color("3a2a18"))
		"baeckerei":
			shadow(ci, c, 12)
			house(ci, c, 10, 9, 7, Color("f0d8b0"), TILE_ROOF)
			# gemauerter Backofen mit Glut
			var ov := c + Vector2(11, 5)
			ellipse(ci, ov, 5.5, 4.2, OUTLINE)
			ellipse(ci, ov, 5, 3.8, Color("b0603a"))
			ellipse(ci, ov + Vector2(-1, -1.2), 3, 2, Color("c8784a"))
			ellipse(ci, ov + Vector2(-2.5, 1.5), 1.6, 1.2, Color("ff9030"))
			ci.draw_circle(c + Vector2(-9, 6), 2.2, Color("c08040"))
		"methalle":
			shadow(ci, c, 13)
			house(ci, c, 11, 7, 10, Color("b08050"), THATCH)
			# Fässer und Trinkhorn
			for q in [c + Vector2(-13, 5), c + Vector2(-9.5, 7)]:
				ellipse(ci, q, 2.4, 3, OUTLINE)
				ellipse(ci, q, 2, 2.6, Color("8a5a2e"))
				ci.draw_line(q + Vector2(-2, -0.8), q + Vector2(2, -0.8), Color("4a4e52"), 0.8)
				ci.draw_line(q + Vector2(-2, 0.9), q + Vector2(2, 0.9), Color("4a4e52"), 0.8)
			ci.draw_rect(Rect2(c + Vector2(9, 3), Vector2(6, 1.5)), WOOD)
			ci.draw_line(c + Vector2(10, 3), c + Vector2(10, 7), WOOD, 1.0)
			ci.draw_line(c + Vector2(14, 3), c + Vector2(14, 7), WOOD, 1.0)
		"werkzeugmacher":
			shadow(ci, c, 12)
			house(ci, c, 10, 9, 7, STONE.lightened(0.3), SLATE)
			# Amboss und Schleifstein
			var an := c + Vector2(11, 5)
			ci.draw_rect(Rect2(an + Vector2(-1.5, -2), Vector2(3, 3)), Color("4a4e52"))
			fill(ci, PackedVector2Array([an + Vector2(-4, -2), an + Vector2(4, -2), an + Vector2(3, -4), an + Vector2(-2.5, -4)]),
				Color("5a5e62"))
			ci.draw_circle(c + Vector2(-11, 3), 3.2, OUTLINE)
			ci.draw_circle(c + Vector2(-11, 3), 2.6, Color("a8a090"))
			ci.draw_line(c + Vector2(-11, 3), c + Vector2(-8, 7), WOOD, 1.0)
		"gelehrtenhaus":
			shadow(ci, c, 12)
			house(ci, c + Vector2(-2, 0), 9, 10, 7, Color("e8e0d0"), Color("6a5a8a"))
			tower(ci, c + Vector2(8, 3), 4, 16, Color("e8e0d0"), Color("6a5a8a"))
			ci.draw_circle(c + Vector2(8, -24), 1.2, Color("f0d040"))
		"erzmine", "kohlemine":
			shadow(ci, c, 12)
			var dark := Color("2a2420")
			fill(ci, PackedVector2Array([c + Vector2(-10, 2), c + Vector2(-6, -10), c + Vector2(6, -12), c + Vector2(10, 0),
				c + Vector2(0, 5)]), Color("7c7366"))
			fill(ci, PackedVector2Array([c + Vector2(-4, 2), c + Vector2(-4, -6), c + Vector2(0, -8), c + Vector2(4, -6),
				c + Vector2(4, 3)]), dark)
			ci.draw_line(c + Vector2(-5, 3), c + Vector2(-5, -7), WOOD, 1.5)
			ci.draw_line(c + Vector2(5, 3), c + Vector2(5, -7), WOOD, 1.5)
			ci.draw_line(c + Vector2(-6, -7), c + Vector2(6, -9), WOOD, 1.5)
			ci.draw_rect(Rect2(c + Vector2(6, 0), Vector2(6, 4)), Color("6a4a28"))
			var heap := Color("8a5a40") if type == "erzmine" else Color("1e1e22")
			ci.draw_circle(c + Vector2(9, -0.5), 2.2, heap)
			if level >= 2:
				ci.draw_rect(Rect2(c + Vector2(-12, -14), Vector2(5, 14)), Color("c8c0b0"))
				ci.draw_rect(Rect2(c + Vector2(-12, -14), Vector2(5, 14)), OUTLINE, false, 1.0)
			if level >= 3:
				# Förderrad auf dem Turm
				var wh := c + Vector2(-9.5, -18)
				ci.draw_line(c + Vector2(-12, -14), wh, WOOD, 1.2)
				ci.draw_line(c + Vector2(-7, -14), wh, WOOD, 1.2)
				ci.draw_arc(wh, 4.5, 0, TAU, 14, OUTLINE, 2.0)
				ci.draw_arc(wh, 4.5, 0, TAU, 14, Color("8a6a40"), 1.0)
				for k in 3:
					var d := Vector2.from_angle(k * PI / 3.0) * 4.5
					ci.draw_line(wh - d, wh + d, Color("8a6a40"), 0.8)
		"schmelze":
			shadow(ci, c, 12)
			house(ci, c, 10, 8, 6, STONE.darkened(0.1), SLATE)
			ci.draw_rect(Rect2(c + Vector2(3, -24), Vector2(5, 14)), Color("8a5a40"))
			ci.draw_rect(Rect2(c + Vector2(3, -24), Vector2(5, 14)), OUTLINE, false, 1.0)
			ci.draw_circle(c + Vector2(-5, 3), 1.6, Color("ff9030"))
		"kaserne":
			shadow(ci, c, 24)
			house(ci, c, 20, 11, 9, Color("d8c8a8"), Color("7a3a2a"))
			for k in 4:
				var q := c + Vector2(-20 + k * 3, 6 + k * 1.5)
				ci.draw_line(q, q + Vector2(0, -6), WOOD, 1.0)
			ci.draw_line(c + Vector2(-20, 2), c + Vector2(-11, 6.5), WOOD, 1.0)
			ci.draw_circle(c + Vector2(16, -2), 2.5, Color("d8b060"))
			ci.draw_circle(c + Vector2(16, -2), 1.2, Color("c03020"))
		"waffenschmied":
			shadow(ci, c, 12)
			house(ci, c, 10, 9, 7, STONE.lightened(0.15), Color("7a3a2a"))
			ci.draw_rect(Rect2(c + Vector2(-13, 2), Vector2(5, 2)), Color("4a4e52"))
			ci.draw_rect(Rect2(c + Vector2(-12, 4), Vector2(3, 3)), Color("4a4e52"))
			ci.draw_line(c + Vector2(10, 6), c + Vector2(12, -10), WOOD, 1.0)
			fill(ci, PackedVector2Array([c + Vector2(12, -10), c + Vector2(13.5, -13), c + Vector2(13, -9)]), Color("c0c4c8"))
		"bogner":
			shadow(ci, c, 12)
			house(ci, c, 10, 8, 7, Color("b89060"), THATCH)
			# Bogen und Pfeilbündel an der Wand
			ci.draw_arc(c + Vector2(-13, 0), 4.0, -PI * 0.5, PI * 0.5, 8, Color("6a4020"), 1.2)
			ci.draw_line(c + Vector2(-13, -4), c + Vector2(-13, 4), Color("e8e0c8"), 0.6)
			for k in 3:
				ci.draw_line(c + Vector2(11 + k, 6), c + Vector2(12 + k, -3), Color("8a6a40"), 0.8)
		"schwertschmiede":
			shadow(ci, c, 13)
			house(ci, c, 10, 9, 7, STONE.darkened(0.05), SLATE)
			ci.draw_rect(Rect2(c + Vector2(4, -22), Vector2(4, 10)), STONE.darkened(0.25))
			ci.draw_circle(c + Vector2(6, -24), 1.6, Color(0.5, 0.5, 0.5, 0.5))
			ci.draw_rect(Rect2(c + Vector2(-14, 3), Vector2(6, 2)), Color("3a3e42"))  # Amboss
			ci.draw_rect(Rect2(c + Vector2(-12.5, 5), Vector2(3, 3)), Color("3a3e42"))
			ci.draw_circle(c + Vector2(-4, 4), 1.5, Color("ff8a30"))  # Esse glüht
			ci.draw_line(c + Vector2(12, 7), c + Vector2(13, -8), Color("e0e4e8"), 1.4)
			ci.draw_line(c + Vector2(11, -5), c + Vector2(15, -5.5), Color("8a6a30"), 1.0)
		"heerlager":
			shadow(ci, c, 13)
			for q in [c + Vector2(-6, -1), c + Vector2(6, -1), c + Vector2(0, 4)]:
				fill(ci, PackedVector2Array([q + Vector2(-5, 2), q + Vector2(0, -7), q + Vector2(5, 2)]), Color("d8c8a0"))
				fill(ci, PackedVector2Array([q + Vector2(0, -7), q + Vector2(5, 2), q + Vector2(2, 2.5)]), Color("b8a880"))
				ci.draw_polyline(PackedVector2Array([q + Vector2(-5, 2), q + Vector2(0, -7), q + Vector2(5, 2)]), OUTLINE, 0.8)
				ci.draw_line(q + Vector2(0, -7), q + Vector2(0, 2), Color("6a5030"), 0.6)
			ci.draw_line(c + Vector2(0, -6), c + Vector2(0, -17), WOOD.darkened(0.3), 1.0)
			fill(ci, PackedVector2Array([c + Vector2(0, -17), c + Vector2(7, -15), c + Vector2(0, -13)]), team)
			ci.draw_circle(c + Vector2(-10, 6), 1.4, Color("ff9030"))
		"festung":
			shadow(ci, c, 28)
			house(ci, c + Vector2(0, -2), 21, 16, 0, STONE.darkened(0.05), SLATE, false)
			for k in 5:
				var q := c + Vector2(-21 + k * 5, -18 + k * 2.5)
				ci.draw_rect(Rect2(q + Vector2(-1.5, -3), Vector2(3, 3)), STONE.darkened(0.1))
			tower(ci, c + Vector2(-20, 1), 6, 26, STONE, SLATE)
			tower(ci, c + Vector2(20, 1), 6, 26, STONE, SLATE)
			tower(ci, c + Vector2(0, -6), 8, 34, STONE, SLATE, team)
		"lager":
			shadow(ci, c, 24)
			house(ci, c, 20, 13, 11, Color("c9a77a"), Color("8a5a3a"), true, false)
			var m := c + Vector2(-10, 5)
			fill(ci, PackedVector2Array([m + Vector2(-4, -2), m + Vector2(4, 2), m + Vector2(4, -8), m + Vector2(-4, -12)]),
				Color("5a3a20"))
			ci.draw_line(m + Vector2(-4, -2), m + Vector2(4, -8), Color("8a6a40"), 1.0)
			ci.draw_line(m + Vector2(-4, -12), m + Vector2(4, 2), Color("8a6a40"), 1.0)
			woodpile(ci, c + Vector2(14, 6))
		"wohnhaus":
			shadow(ci, c, 12)
			house(ci, c, 11 + (level - 1), 6, 11, WALL, THATCH)  # Langhaus: niedrige Wände, tiefes Dach
			if level >= 2:
				# Anbau mit eigenem Dach
				house(ci, c + Vector2(9, 3), 5, 7, 5, WALL, TILE_ROOF, false, false)
			ci.draw_rect(Rect2(c + Vector2(-8, -3), Vector2(4, 1.5)), Color("c84a6a"))
			ci.draw_circle(c + Vector2(-7, -4), 1.0, Color("f0d040"))
		"wachturm":
			shadow(ci, c, 9)
			var tall := 4.0 * (level - 1)
			tower(ci, c, 6 + (level - 1), 24 + tall, Color("9a6a3a") if level < 2 else STONE.lightened(0.15),
				[THATCH, TILE_ROOF, SLATE][level - 1], team)
			if level < 2:
				for k in 3:  # Holzbohlen
					ci.draw_line(c + Vector2(-6, -6 - k * 6), c + Vector2(6, -6 - k * 6), Color("6b4528"), 1.0)
			if level >= 2:
				for k in 3:  # Zinnen
					ci.draw_rect(Rect2(c + Vector2(-6 + k * 4.5, -26 - tall), Vector2(2.5, 2.5)), STONE.darkened(0.2))


## Baustelle: Fundament, wachsende Mauern, Gerüst.
static func _site(ci: CanvasItem, c: Vector2, hw: float, progress: float) -> void:
	var hh := hw * 0.5
	fill(ci, PackedVector2Array([c + Vector2(-hw, 0), c + Vector2(0, -hh), c + Vector2(hw, 0), c + Vector2(0, hh)]),
		Color("b5a582"))
	var wh := hw * 0.9 * progress
	if wh > 1.0:
		house(ci, c, hw * 0.92, wh, 0.0 if progress < 0.75 else hw * 0.7 * (progress - 0.75) * 4.0,
			WALL, THATCH, false, false)
	var ph := hw * 1.1
	for q in [c + Vector2(-hw, 0), c + Vector2(0, hh), c + Vector2(hw, 0)]:
		ci.draw_line(q, q + Vector2(0, -ph), WOOD, 1.0)
	ci.draw_line(c + Vector2(-hw, -ph * 0.6), c + Vector2(0, hh - ph * 0.6), WOOD, 1.0)
	ci.draw_line(c + Vector2(0, hh - ph * 0.6), c + Vector2(hw, -ph * 0.6), WOOD, 1.0)
	for k in 3:
		ci.draw_rect(Rect2(c + Vector2(-hw - 4 + k, hh - 2 - k * 1.5), Vector2(7, 1.5)), Color("d0a868"))


## Materialstapel auf der Baustelle.
static func site_materials(ci: CanvasItem, p: Vector2, big: bool, arrived: Dictionary) -> void:
	var c := p + (Vector2(0, -8) if big else Vector2.ZERO)
	var hw := 22.0 if big else 11.0
	var boards: int = arrived.get("bretter", 0)
	for k in boards:
		ci.draw_rect(Rect2(c + Vector2(hw - 4, 2 - k * 1.6), Vector2(8, 1.4)), Color("d9b07a").darkened((k % 2) * 0.15))
	var stones: int = arrived.get("stein", 0)
	for k in stones:
		var q := c + Vector2(-hw + 2 + (k % 3) * 3, 4 - (k / 3) * 2.5)
		ci.draw_circle(q, 1.9, OUTLINE)
		ci.draw_circle(q, 1.4, Color("a8a49c"))


## Acker in Wachstumsstufe 1..4.
static func field(ci: CanvasItem, p: Vector2, stage: int) -> void:
	var dia := PackedVector2Array([p + Vector2(0, -7), p + Vector2(14, 0), p + Vector2(0, 7), p + Vector2(-14, 0)])
	ci.draw_colored_polygon(dia, Color("8a6a40"))
	var col := Color("7aa040") if stage < 4 else Color("e0c050")
	for k in 4:
		var a := p + Vector2(-10 + k * 5, -2 + k * 2.5 - 3)
		var b := a + Vector2(8, 4)
		ci.draw_line(a, b, Color("6a4a28"), 1.0)
		if stage > 1:
			var h := (stage - 1) * 2.0
			for q in 3:
				var s := a.lerp(b, 0.2 + q * 0.3)
				ci.draw_line(s, s + Vector2(0, -h), col, 1.0)
				if stage == 4:
					ci.draw_circle(s + Vector2(0, -h), 0.8, col.lightened(0.2))


## Fertige Waren neben der Fahne.
static func out_pile(ci: CanvasItem, p: Vector2, ware: String, count: int) -> void:
	for k in count:
		ci.draw_set_transform(p + Vector2(-6 - (k % 2) * 5, 2 - (k / 2) * 4), 0.0, Vector2(0.55, 0.55))
		ware_icon(ci, ware, Vector2.ZERO)
	ci.draw_set_transform(Vector2.ZERO)


## Soldat mit Helm, Speer und Schild in Teamfarbe. swing > 0 lässt den Speer stoßen.
## Germanischer Krieger: Fellumhang, Helm, Speer und bemalter Rundschild in Teamfarbe.
## swing > 0 lässt den Speer stoßen.
static func soldier(ci: CanvasItem, p: Vector2, team: Color, phase: float, swing := 0.0, facing := 1.0,
		unit := "krieger") -> void:
	if unit == "bogen":
		_archer(ci, p, team, phase, swing, facing)
		return
	ellipse(ci, p + Vector2(0.5, 0.5), 3.0, 1.2, Color(0, 0, 0, 0.25))
	var s := sin(phase)
	ci.draw_line(p + Vector2(-0.8, -3), p + Vector2(-0.8 + s, 0), Color("5a4a3a"), 1.0)
	ci.draw_line(p + Vector2(0.8, -3), p + Vector2(0.8 - s, 0), Color("5a4a3a"), 1.0)
	# Fellumhang hinter dem Körper
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-2.4, -7.6), p + Vector2(2.4, -7.6),
		p + Vector2(facing * -1.0 + 2.2, -2.2), p + Vector2(facing * -1.0 - 2.6, -2.0)]), Color("7a5a3a"))
	ci.draw_rect(Rect2(p + Vector2(-1.7, -7), Vector2(3.4, 4.5)), team)
	ci.draw_line(p + Vector2(-1.7, -4.2), p + Vector2(1.7, -4.2), Color("5a3a20"), 0.8)  # Gürtel
	ci.draw_circle(p + Vector2(0, -8.5), 1.6, Color("e8c8a0"))
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-1.2, -8), p + Vector2(1.2, -8), p + Vector2(0, -6.4)]),
		Color("c8a060"))  # Bart
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-2, -9), p + Vector2(0, -11.2), p + Vector2(2, -9)]),
		Color("8a9098"))
	if unit == "schwert":
		# Schwertkämpfer: Kammhelm, breites Schwert, Langschild
		ci.draw_line(p + Vector2(-2, -10), p + Vector2(2, -10), Color("d8b030"), 1.0)
		var hand := p + Vector2(facing * 2.2, -4.5)
		var tip2 := hand + Vector2(facing * (3.5 + swing * 2.5), -5.0 + swing * 3.0)
		ci.draw_line(hand, tip2, Color("e0e4e8"), 1.6)
		ci.draw_line(hand + Vector2(-1, 0.6), hand + Vector2(1, -0.6), Color("8a6a30"), 1.0)
		var ks := p + Vector2(-facing * 2.6, -5)
		fill(ci, PackedVector2Array([ks + Vector2(-2.2, -3.2), ks + Vector2(2.2, -3.2), ks + Vector2(1.8, 2),
			ks + Vector2(0, 3.8), ks + Vector2(-1.8, 2)]), team.lightened(0.15))
		ci.draw_polyline(PackedVector2Array([ks + Vector2(-2.2, -3.2), ks + Vector2(2.2, -3.2), ks + Vector2(1.8, 2),
			ks + Vector2(0, 3.8), ks + Vector2(-1.8, 2), ks + Vector2(-2.2, -3.2)]), OUTLINE, 0.7)
		ci.draw_line(ks + Vector2(0, -3), ks + Vector2(0, 3.4), Color("d8b030"), 0.8)
		return
	var tip := p + Vector2(facing * (5.0 + swing * 3.0), -9.0 + swing)
	ci.draw_line(p + Vector2(facing * 1.5, -3), tip, Color("6b4528"), 1.0)
	ci.draw_line(tip, tip + Vector2(facing * 1.5, -1), Color("d0d4d8"), 1.2)
	# Rundschild mit Rand, Kreuzbemalung und Buckel
	var sh := p + Vector2(-facing * 2.4, -5)
	ci.draw_circle(sh, 2.8, OUTLINE)
	ci.draw_circle(sh, 2.4, team.lightened(0.15))
	ci.draw_line(sh + Vector2(-2.2, 0), sh + Vector2(2.2, 0), Color("e8d8b0"), 0.7)
	ci.draw_line(sh + Vector2(0, -2.2), sh + Vector2(0, 2.2), Color("e8d8b0"), 0.7)
	ci.draw_circle(sh, 0.9, Color("a8aeb4"))


## Bogenschütze: grüne Kapuze, Köcher, Langbogen.
static func _archer(ci: CanvasItem, p: Vector2, team: Color, phase: float, swing: float, facing: float) -> void:
	ellipse(ci, p + Vector2(0.5, 0.5), 2.8, 1.1, Color(0, 0, 0, 0.25))
	var s := sin(phase)
	ci.draw_line(p + Vector2(-0.8, -3), p + Vector2(-0.8 + s, 0), Color("4a4a2a"), 1.0)
	ci.draw_line(p + Vector2(0.8, -3), p + Vector2(0.8 - s, 0), Color("4a4a2a"), 1.0)
	ci.draw_rect(Rect2(p + Vector2(-facing * 2.6 - 0.7, -8), Vector2(1.4, 4)), Color("7a4a2a"))  # Köcher
	ci.draw_line(p + Vector2(-facing * 2.6, -8), p + Vector2(-facing * 2.2, -9.5), Color("e8e0c8"), 0.7)
	ci.draw_rect(Rect2(p + Vector2(-1.6, -7), Vector2(3.2, 4.5)), team)
	ci.draw_line(p + Vector2(-1.6, -4.2), p + Vector2(1.6, -4.2), Color("5a3a20"), 0.8)
	ci.draw_circle(p + Vector2(0, -8.4), 1.5, Color("e8c8a0"))
	fill(ci, PackedVector2Array([p + Vector2(-1.9, -8.2), p + Vector2(0, -11), p + Vector2(1.9, -8.2),
		p + Vector2(0, -9.3)]), Color("4a6a30"))  # Kapuze
	# Bogen (beim Kampf gespannt)
	var bx := p + Vector2(facing * 2.8, -5.5)
	var pull := swing * 1.5
	ci.draw_arc(bx, 3.6, -PI * 0.5 + (0.0 if facing > 0 else PI), PI * 0.5 + (0.0 if facing > 0 else PI), 8,
		Color("8a5a2e"), 1.0)
	ci.draw_line(bx + Vector2(0, -3.6), bx + Vector2(-facing * pull, 0), Color("e8e0c8"), 0.5)
	ci.draw_line(bx + Vector2(-facing * pull, 0), bx + Vector2(0, 3.6), Color("e8e0c8"), 0.5)


## Fliegender Pfeil von a nach b, f = 0..1.
static func arrow(ci: CanvasItem, a: Vector2, b: Vector2, f: float) -> void:
	var p := a.lerp(b, f) + Vector2(0, -sin(f * PI) * 10.0)
	var dir := (b - a).normalized()
	ci.draw_line(p - dir * 3.0, p, Color("5a3a20"), 1.0)
	ci.draw_line(p, p + dir * 1.2, Color("c0c4c8"), 1.0)


## Siedler-Figur im Kittel mit Gürtel, Haar und Bart. phase treibt die Laufbewegung,
## ware wird über dem Kopf getragen.
static func person(ci: CanvasItem, p: Vector2, shirt: Color, phase: float, ware := "", builder := false) -> void:
	ellipse(ci, p + Vector2(0.5, 0.5), 2.5, 1.1, Color(0, 0, 0, 0.25))
	var s := sin(phase)
	ci.draw_line(p + Vector2(-0.8, -2.5), p + Vector2(-0.8 + s, 0), Color("4a3a2a"), 1.0)
	ci.draw_line(p + Vector2(0.8, -2.5), p + Vector2(0.8 - s, 0), Color("4a3a2a"), 1.0)
	var bob := absf(s) * 0.5
	# Kittel (unten etwas weiter) mit Gürtel
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-1.6, -6.5 - bob), p + Vector2(1.6, -6.5 - bob),
		p + Vector2(2.1, -2.2 - bob), p + Vector2(-2.1, -2.2 - bob)]), shirt)
	ci.draw_line(p + Vector2(-1.8, -4.2 - bob), p + Vector2(1.8, -4.2 - bob), Color("5a3a20"), 0.8)
	ci.draw_circle(p + Vector2(0, -8 - bob), 1.5, Color("e8c8a0"))
	var hair := Color("d8b060") if not builder else Color("9a6a3a")
	ci.draw_rect(Rect2(p + Vector2(-1.6, -9.7 - bob), Vector2(3.2, 1.3)), hair)
	ci.draw_line(p + Vector2(-1.5, -9 - bob), p + Vector2(-1.9, -6.8 - bob), hair, 0.9)  # Zopf
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-1.1, -7.6 - bob), p + Vector2(1.1, -7.6 - bob),
		p + Vector2(0, -6.2 - bob)]), hair.darkened(0.15))  # Bart
	if builder:
		ci.draw_line(p + Vector2(1.5, -5 - bob), p + Vector2(3.5, -7 - bob), Color("5a3a20"), 1.0)
	if ware != "":
		icon_at(ci, ware, p + Vector2(0, -12.5 - bob), 0.5)


# --- Symbole ---------------------------------------------------------------

static func ware_icon(ci: CanvasItem, ware: String, p: Vector2) -> void:
	match ware:
		"met":
			fill(ci, PackedVector2Array([p + Vector2(-6, -4), p + Vector2(-2, -6), p + Vector2(3, -2), p + Vector2(6, 4),
				p + Vector2(4, 5), p + Vector2(0, 0), p + Vector2(-5, -1)]), Color("e8d8b0"))
			ci.draw_line(p + Vector2(-6, -4), p + Vector2(-5, -1), Color("d8b030"), 1.5)
			ci.draw_line(p + Vector2(-2, -6), p + Vector2(-6, -4), Color("e0a030"), 1.5)
			ci.draw_line(p + Vector2(4.5, 4.5), p + Vector2(6, 4), Color("d8b030"), 1.2)
		"axt":
			ci.draw_line(p + Vector2(-5, 6), p + Vector2(4, -5), Color("8a5a2e"), 2.0)
			fill(ci, PackedVector2Array([p + Vector2(1, -6), p + Vector2(7, -7), p + Vector2(6, 0), p + Vector2(3, -2)]),
				Color("a8aeb4"))
		"setzling":
			ci.draw_rect(Rect2(p + Vector2(-5, 3), Vector2(10, 3)), Color("7a5a3a"))
			ci.draw_line(p + Vector2(0, 3), p + Vector2(0, -4), Color("5a7a2a"), 1.5)
			ellipse(ci, p + Vector2(-3, -3), 3, 1.8, Color("6aa040"))
			ellipse(ci, p + Vector2(3, -5), 3, 1.8, Color("7ab850"))
		"spitzhacke":
			ci.draw_line(p + Vector2(-4, 7), p + Vector2(2, -4), Color("8a5a2e"), 2.0)
			ci.draw_arc(p + Vector2(2, 2), 7.0, -2.6, -0.4, 8, Color("9aa0a6"), 2.0)
		"staemme":
			ci.draw_rect(Rect2(p + Vector2(-5, -1), Vector2(10, 4)), Color("8a5a2e"))
			ci.draw_rect(Rect2(p + Vector2(-5, -5), Vector2(10, 4)), Color("9a6a3a"))
			ci.draw_circle(p + Vector2(5, 1), 2, Color("d9b07a"))
			ci.draw_circle(p + Vector2(5, -3), 2, Color("d9b07a"))
		"bretter":
			for k in 3:
				ci.draw_rect(Rect2(p + Vector2(-6, -5 + k * 3), Vector2(12, 2.2)), Color("d9b07a").darkened(k * 0.1))
		"fisch":
			fill(ci, PackedVector2Array([p + Vector2(-6, 0), p + Vector2(-1, -3), p + Vector2(4, 0), p + Vector2(-1, 3)]),
				Color("7a9ab0"))
			fill(ci, PackedVector2Array([p + Vector2(3, 0), p + Vector2(7, -3), p + Vector2(7, 3)]), Color("5a7a90"))
			ci.draw_circle(p + Vector2(-3.5, -0.5), 0.8, Color("1a1a1a"))
		"getreide":
			for k in 3:
				var q := p + Vector2(-3 + k * 3, 4)
				ci.draw_line(q, q + Vector2((k - 1) * 1.5, -9), Color("b89a40"), 1.0)
				ellipse(ci, q + Vector2((k - 1) * 1.5, -9), 1.3, 2.5, Color("e0c050"))
		"mehl":
			fill(ci, PackedVector2Array([p + Vector2(-5, 5), p + Vector2(-4, -3), p + Vector2(-2, -5), p + Vector2(2, -5),
				p + Vector2(4, -3), p + Vector2(5, 5)]), Color("f0ece0"))
			ci.draw_line(p + Vector2(-3, -3), p + Vector2(3, -3), Color("a09070"), 1.0)
		"brot":
			ellipse(ci, p + Vector2(0, 1), 6.5, 4, OUTLINE)
			ellipse(ci, p + Vector2(0, 1), 5.8, 3.4, Color("c08040"))
			for k in 3:
				ci.draw_line(p + Vector2(-3 + k * 2.5, -1), p + Vector2(-2 + k * 2.5, 3), Color("e8b070"), 1.0)
		"werkzeug":
			ci.draw_line(p + Vector2(-5, 5), p + Vector2(3, -3), Color("8a5a2e"), 2.0)
			fill(ci, PackedVector2Array([p + Vector2(0, -6), p + Vector2(6, 0), p + Vector2(4, 2), p + Vector2(-2, -4)]),
				Color("9aa0a6"))
		"erz":
			fill(ci, PackedVector2Array([p + Vector2(-6, 3), p + Vector2(-3, -4), p + Vector2(3, -5), p + Vector2(6, 1),
				p + Vector2(2, 4)]), Color("7a5a48"))
			ci.draw_circle(p + Vector2(-1, -1), 1.2, Color("d08a50"))
			ci.draw_circle(p + Vector2(3, 0), 1.0, Color("d08a50"))
		"kohle":
			fill(ci, PackedVector2Array([p + Vector2(-6, 3), p + Vector2(-4, -3), p + Vector2(2, -5), p + Vector2(6, 0),
				p + Vector2(3, 4)]), Color("26262a"))
			ci.draw_line(p + Vector2(-3, -2), p + Vector2(1, -4), Color("5a5a62"), 1.0)
		"eisen":
			fill(ci, PackedVector2Array([p + Vector2(-6, 2), p + Vector2(-3, -3), p + Vector2(6, -3), p + Vector2(3, 2)]),
				Color("aab0b8"))
			fill(ci, PackedVector2Array([p + Vector2(-6, 2), p + Vector2(3, 2), p + Vector2(3, 4), p + Vector2(-6, 4)]),
				Color("707880"))
		"wissen":
			fill(ci, PackedVector2Array([p + Vector2(-6, -4), p + Vector2(0, -2), p + Vector2(0, 5), p + Vector2(-6, 3)]),
				Color("f0e8d0"))
			fill(ci, PackedVector2Array([p + Vector2(0, -2), p + Vector2(6, -4), p + Vector2(6, 3), p + Vector2(0, 5)]),
				Color("e0d8c0"))
			ci.draw_line(p + Vector2(-4, -1), p + Vector2(-1, 0), Color("6a5a8a"), 1.0)
			ci.draw_line(p + Vector2(1, 0), p + Vector2(4, -1), Color("6a5a8a"), 1.0)
		"waffe":
			ci.draw_line(p + Vector2(-5, 6), p + Vector2(4, -5), Color("8a5a2e"), 1.5)
			fill(ci, PackedVector2Array([p + Vector2(4, -5), p + Vector2(6, -8), p + Vector2(5, -3.5)]), Color("c0c4c8"))
			ellipse(ci, p + Vector2(-2, 1), 3.5, 4.5, Color("b04030"))
			ellipse(ci, p + Vector2(-2, 1), 1.2, 1.5, Color("d8b030"))
		"bogen":
			ci.draw_arc(p + Vector2(-2, 0), 6.5, -PI * 0.45, PI * 0.45, 10, Color("8a5a2e"), 1.8)
			ci.draw_line(p + Vector2(-2 + 6.5 * cos(PI * 0.45), -6.5 * sin(PI * 0.45)),
				p + Vector2(-2 + 6.5 * cos(PI * 0.45), 6.5 * sin(PI * 0.45)), Color("e8e0c8"), 0.7)
			ci.draw_line(p + Vector2(-5, 0), p + Vector2(6, 0), Color("6b4528"), 0.9)
			fill(ci, PackedVector2Array([p + Vector2(6, -1.5), p + Vector2(8, 0), p + Vector2(6, 1.5)]), Color("c0c4c8"))
		"schwert":
			ci.draw_line(p + Vector2(-4, 5), p + Vector2(5, -6), Color("e0e4e8"), 2.2)
			ci.draw_line(p + Vector2(-4, 5), p + Vector2(5, -6), Color("8a9098"), 0.6)
			ci.draw_line(p + Vector2(-5.5, 2), p + Vector2(-1.5, 6), Color("a07a30"), 1.6)
			ci.draw_line(p + Vector2(-4, 5), p + Vector2(-6, 7.5), Color("5a3a20"), 1.6)
		"soldat":
			ci.draw_rect(Rect2(p + Vector2(-3, -1), Vector2(6, 6)), Color("2f6fd0"))
			ci.draw_circle(p + Vector2(0, -3), 2.5, Color("e8c8a0"))
			fill(ci, PackedVector2Array([p + Vector2(-3, -3.5), p + Vector2(0, -7), p + Vector2(3, -3.5)]), Color("8a9098"))
		"siedler":
			ci.draw_circle(p + Vector2(0, -4), 2.5, Color("e8c8a0"))
			ci.draw_rect(Rect2(p + Vector2(-3.5, -1.5), Vector2(7, 6)), Color("3a6ab0"))
		"stein":
			fill(ci, PackedVector2Array([p + Vector2(-6, 3), p + Vector2(-4, -3), p + Vector2(1, -5), p + Vector2(6, -1),
				p + Vector2(5, 3)]), Color("9a968e"))
