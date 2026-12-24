class_name ObjectLayer
extends Node2D
## Alles mit Höhe (Bäume, Felsen, Berge, Gebäude, Fahnen), von hinten nach vorne gezeichnet.
## Die Karte ist in schmale Diagonal-Streifen geteilt (gleiche Zeichenreihenfolge wie vorher):
## Bei Änderungen wird nur der Streifen neu gezeichnet, in dem sich wirklich etwas geändert hat.

const BAND := 4               # Diagonalen je Streifen
const MIN_INTERVAL := 0.1     # höchstens 10 Prüfungen pro Sekunde

var world: World
var _bands: Array[ObjectBand] = []
var _sig := PackedInt64Array()
var _dirty := true
var _wait := 0.0


func _ready() -> void:
	var count := ceili(float(World.W + World.H - 1) / BAND)
	_sig.resize(count)
	_sig.fill(-1)
	for k in count:
		var band := ObjectBand.new()
		band.world = world
		band.d0 = k * BAND
		band.d1 = mini((k + 1) * BAND, World.W + World.H - 1)
		add_child(band)
		_bands.append(band)


## Statt alles neu zu zeichnen: beim nächsten Durchlauf geänderte Streifen suchen.
func refresh() -> void:
	_dirty = true


## Alles neu zeichnen (z. B. nach dem Laden).
func redraw_all() -> void:
	_sig.fill(-1)
	_dirty = true


func _process(delta: float) -> void:
	_wait -= delta
	if not _dirty or _wait > 0.0:
		return
	_dirty = false
	_wait = MIN_INTERVAL
	var w := world
	var sig := PackedInt64Array()
	sig.resize(_bands.size())
	# Gelände-Objekte je Kachel
	for y in World.H:
		for x in World.W:
			var i := y * World.W + x
			var v: int = w.tree[i] | (w.rock[i] << 3) | (w.field[i] << 7)
			if v != 0:
				var k := (x + y) / BAND
				sig[k] = sig[k] * 31 + v * 4099 + i
	# Gebäude, Baustellen, Fahnen und Warenhaufen
	for id in w.buildings:
		var b: Dictionary = w.buildings[id]
		var mat := 0
		var arrived: Dictionary = b.get("arrived", {})  # nur Baustellen haben das Feld
		for m in arrived:
			mat = mat * 7 + int(arrived[m])
		var v: int = hash([id, b.type, b.team, b.level, b.done, int(b.progress * 20.0), b.out, mat])
		var k: int = (b.pos.x + b.pos.y) / BAND
		sig[k] = sig[k] * 31 + v
		var dk: int = (b.pos.x + b.pos.y + 2) / BAND  # Fahne an der Tür
		sig[dk] = sig[dk] * 31 + v + 1
	for k in _bands.size():
		if sig[k] != _sig[k]:
			_sig[k] = sig[k]
			_bands[k].queue_redraw()
