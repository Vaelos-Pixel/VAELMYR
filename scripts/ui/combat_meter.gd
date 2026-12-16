class_name CombatMeter
extends PanelContainer
## Compteur de combat sous la mini-carte : dégâts par seconde en temps réel (avec une courbe des
## 30 dernières secondes), dégâts totaux, monstres tués et poussières récoltées.
## Il se remet à zéro en entrant dans un donjon ; dehors, il s'efface après un moment sans combat.

const WINDOW := 5.0 ## secondes prises en compte pour les dégâts par seconde
const HISTORY := 30 ## points de la courbe (un par seconde)
const FADE_AFTER := 25.0

var player: Player
var in_dungeon := false
var total := 0.0
var kills := 0
var dust := {}
var best_dps := 0.0
var _hits: Array = [] ## [temps, dégâts]
var _history: Array = []
var _sample_clock := 0.0
var _last_hit := -999.0
var _dps_label: Label
var _total_label: Label
var _kills_label: Label
var _best_label: Label
var _dust_row: HBoxContainer
var _dust_labels := {}
var _graph: Control

const GOLD := Color(0.95, 0.78, 0.42)
const DIM := Color(0.66, 0.6, 0.52)


func setup(p: Player) -> void:
	player = p
	custom_minimum_size = Vector2(238, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.045, 0.045, 0.82)
	style.border_color = Color(0.45, 0.34, 0.18, 0.9)
	style.set_border_width_all(1)
	style.border_width_left = 3
	style.set_corner_radius_all(4)
	style.set_content_margin_all(7)
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := _label("⚔ COMBAT", 11, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_best_label = _label("", 11, DIM)
	head.add_child(_best_label)
	box.add_child(head)
	var dps_row := HBoxContainer.new()
	dps_row.add_theme_constant_override("separation", 6)
	dps_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dps_label = _label("0", 24, Color(1.0, 0.86, 0.55))
	dps_row.add_child(_dps_label)
	var unit := _label("dégâts / s", 11, DIM)
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	dps_row.add_child(unit)
	box.add_child(dps_row)
	_graph = Control.new()
	_graph.custom_minimum_size = Vector2(0, 30)
	_graph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_graph.draw.connect(_draw_graph)
	box.add_child(_graph)
	var stats := GridContainer.new()
	stats.columns = 2
	stats.add_theme_constant_override("h_separation", 12)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_child(_label("Dégâts totaux", 12, DIM))
	_total_label = _label("0", 13, Color.WHITE)
	_total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_total_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(_total_label)
	stats.add_child(_label("Monstres tués", 12, DIM))
	_kills_label = _label("0", 13, Color.WHITE)
	_kills_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stats.add_child(_kills_label)
	box.add_child(stats)
	_dust_row = HBoxContainer.new()
	_dust_row.add_theme_constant_override("separation", 4)
	_dust_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_dust_row)
	for el in Content.GEM_ORDER:
		var icon := TextureRect.new()
		icon.texture = GameData.item_icon(Content.GEMS[el]["dust"])
		icon.custom_minimum_size = Vector2(18, 18)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dust_row.add_child(icon)
		var l := _label("0", 12, Color(Content.GEMS[el]["color"]).lightened(0.3))
		l.custom_minimum_size.x = 32
		_dust_row.add_child(l)
		_dust_labels[el] = l
	reset()
	player.hit_landed.connect(_on_hit)
	player.killed_mob.connect(_on_kill)
	player.loot_received.connect(_on_loot)


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func reset() -> void:
	total = 0.0
	kills = 0
	best_dps = 0.0
	dust = {}
	_hits.clear()
	_history.clear()
	for i in HISTORY:
		_history.append(0.0)
	_refresh()


func _now() -> float:
	return Time.get_ticks_msec() * 0.001


func _on_hit(amount: float, _crit: bool) -> void:
	total += amount
	_hits.append([_now(), amount])
	_last_hit = _now()
	_refresh()


func _on_kill(_mob: Node) -> void:
	kills += 1
	_last_hit = _now()
	_refresh()


func _on_loot(loot: Dictionary) -> void:
	for el in Content.GEM_ORDER:
		var id: String = Content.GEMS[el]["dust"]
		if loot.has(id):
			dust[el] = int(dust.get(el, 0)) + int(loot[id])
	_refresh()


func dps() -> float:
	var now := _now()
	var sum := 0.0
	var first := now
	for h in _hits:
		if now - float(h[0]) <= WINDOW:
			sum += float(h[1])
			first = minf(first, float(h[0]))
	if sum <= 0.0:
		return 0.0
	return sum / clampf(now - first + 1.0, 1.0, WINDOW)


func _process(delta: float) -> void:
	if player == null:
		return
	var now := _now()
	while not _hits.is_empty() and now - float(_hits[0][0]) > WINDOW:
		_hits.pop_front()
	_sample_clock += delta
	if _sample_clock >= 1.0:
		_sample_clock = 0.0
		_history.pop_front()
		_history.append(dps())
		_graph.queue_redraw()
	var current := dps()
	best_dps = maxf(best_dps, current)
	_dps_label.text = _short(current)
	var shown := in_dungeon or now - _last_hit < FADE_AFTER
	modulate.a = move_toward(modulate.a, 1.0 if shown else 0.0, delta * 2.0)
	visible = modulate.a > 0.01


func _refresh() -> void:
	if _total_label == null:
		return
	_total_label.text = _short(total)
	_kills_label.text = str(kills)
	_best_label.text = "record %s/s" % _short(best_dps) if best_dps > 0.0 else ""
	for el in _dust_labels:
		(_dust_labels[el] as Label).text = str(int(dust.get(el, 0)))


func _short(v: float) -> String:
	if v >= 1000000.0:
		return "%.1f M" % (v / 1000000.0)
	if v >= 10000.0:
		return "%.1f k" % (v / 1000.0)
	return str(roundi(v))


func _draw_graph() -> void:
	var g := _graph
	var w := g.size.x
	var h := g.size.y
	g.draw_rect(Rect2(Vector2.ZERO, g.size), Color(0, 0, 0, 0.35))
	var top := 1.0
	for v in _history:
		top = maxf(top, v)
	var step := w / float(HISTORY - 1)
	var pts := PackedVector2Array()
	for i in _history.size():
		pts.append(Vector2(i * step, h - 2.0 - (h - 4.0) * float(_history[i]) / top))
	var fill := PackedVector2Array(pts)
	fill.append(Vector2(w, h))
	fill.append(Vector2(0, h))
	g.draw_colored_polygon(fill, Color(1.0, 0.7, 0.3, 0.18))
	g.draw_polyline(pts, Color(1.0, 0.78, 0.4), 1.5, true)
