class_name AdventBoard
extends Control
## Calendrier de l'Avent : une grande maison en pain d'épices sous la neige, avec 24 petites portes.
## Les portes du jour et des jours passés brillent ; un clic les ouvre et donne la récompense.
## Les portes déjà ouvertes montrent leur cadeau, les portes à venir restent verrouillées.

signal hovered(text: String)
signal opened(day: int)

const COLS := 6
const ROWS := 4
const WOOD := Color(0.42, 0.24, 0.13)
const WOOD_DARK := Color(0.27, 0.15, 0.08)
const ICING := Color(0.97, 0.96, 0.92)
const GOLD := Color(0.95, 0.78, 0.38)
const RED := Color(0.78, 0.13, 0.16)
const GREEN := Color(0.16, 0.45, 0.25)
## Ordre mélangé des numéros, comme sur un vrai calendrier.
const LAYOUT := [7, 15, 2, 21, 11, 18, 4, 23, 13, 1, 9, 16, 19, 6, 24, 12, 3, 20, 10, 14, 22, 5, 17, 8]

var player: Player
var date := {} ## date forcée (tests) ; vide = date du système
var _hover := -1
var _anim := {} ## day -> temps d'ouverture
var _font: Font
var _flakes: Array = []
var _time := 0.0
var _icons := {} ## textures gardées en mémoire (sinon elles sont libérées après le dessin)


func _init() -> void:
	custom_minimum_size = Vector2(820, 560)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = ThemeDB.fallback_font
	var rng := RandomNumberGenerator.new()
	rng.seed = 24
	for i in 90:
		_flakes.append([rng.randf(), rng.randf(), rng.randf_range(1.0, 3.0), rng.randf_range(0.02, 0.06)])


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	for day in _anim.keys():
		_anim[day] = minf(1.0, _anim[day] + delta * 2.5)
	queue_redraw()


func _today() -> Dictionary:
	return date if not date.is_empty() else Time.get_date_dict_from_system()


func _door_rect(index: int) -> Rect2:
	var area := Rect2(Vector2(60, 150), size - Vector2(120, 190))
	var cell := Vector2(area.size.x / COLS, area.size.y / ROWS)
	var col := index % COLS
	var row := index / COLS
	return Rect2(area.position + Vector2(col, row) * cell + Vector2(8, 8), cell - Vector2(16, 16))


func _draw() -> void:
	if player == null:
		return
	var w := size.x
	var h := size.y
	# Ciel de nuit et flocons
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.09, 0.17))
	draw_circle(Vector2(w - 90, 60), 26.0, Color(0.98, 0.95, 0.8, 0.9))
	draw_circle(Vector2(w - 80, 54), 24.0, Color(0.07, 0.09, 0.17))
	# Toit en pain d'épices avec glaçage
	var roof := PackedVector2Array([Vector2(20, 150), Vector2(w * 0.5, 22), Vector2(w - 20, 150)])
	draw_colored_polygon(roof, WOOD_DARK)
	var roof_in := PackedVector2Array([Vector2(44, 146), Vector2(w * 0.5, 36), Vector2(w - 44, 146)])
	draw_colored_polygon(roof_in, WOOD)
	for k in 14:
		var x := 30.0 + k * (w - 60) / 13.0
		draw_circle(Vector2(x, 150), 12.0, ICING)
	draw_polyline(PackedVector2Array([Vector2(20, 150), Vector2(w * 0.5, 22), Vector2(w - 20, 150)]), ICING, 8.0, true)
	var title := "Calendrier de l'Avent"
	draw_string_outline(_font, Vector2(0, 112), title, HORIZONTAL_ALIGNMENT_CENTER, w, 34, 8, WOOD_DARK)
	draw_string(_font, Vector2(0, 112), title, HORIZONTAL_ALIGNMENT_CENTER, w, 34, GOLD)
	# Façade
	draw_rect(Rect2(Vector2(36, 146), Vector2(w - 72, h - 170)), WOOD)
	draw_rect(Rect2(Vector2(36, 146), Vector2(w - 72, h - 170)), WOOD_DARK, false, 4.0)
	# Guirlande de houx avec lumières
	for k in 22:
		var x := 50.0 + k * (w - 100) / 21.0
		var y := 150.0 + 8.0 * sin(k * 0.9)
		draw_circle(Vector2(x, y), 7.0, GREEN)
		var on := int(_time * 3.0 + k) % 3 == 0
		draw_circle(Vector2(x, y + 7), 3.5, [RED, GOLD, Color(0.4, 0.7, 1.0)][k % 3].lightened(0.3 if on else 0.0))
	var today := _today()
	for i in LAYOUT.size():
		_draw_door(i, LAYOUT[i], today)
	# Neige au sol
	for k in 30:
		var x := k * w / 29.0
		draw_circle(Vector2(x, h - 18), 18.0 + 6.0 * sin(k * 1.7), ICING)
	for f in _flakes:
		var x: float = fmod(f[0] * w + sin(_time + f[1] * 9.0) * 12.0, w)
		var y: float = fmod(f[1] * h + _time * f[3] * h, h)
		draw_circle(Vector2(x, y), f[2], Color(1, 1, 1, 0.75))
	if int(today["month"]) != 12:
		var msg := "Les portes s'ouvrent du 1er au 24 décembre !"
		draw_rect(Rect2(Vector2(w * 0.5 - 250, h * 0.5 - 24), Vector2(500, 48)), Color(0, 0, 0, 0.75))
		draw_string(_font, Vector2(0, h * 0.5 + 8), msg, HORIZONTAL_ALIGNMENT_CENTER, w, 20, GOLD)


func _draw_door(index: int, day: int, today: Dictionary) -> void:
	var r := _door_rect(index)
	var opened: bool = player.advent_opened.has(day)
	var ready := Content.advent_unlocked(day, today) and not opened
	var is_today := int(today["month"]) == 12 and int(today["day"]) == day
	var reward: Dictionary = Content.ADVENT[day - 1]
	var big := reward.has("mount")
	# Cadre de la fenêtre
	draw_rect(r.grow(4), WOOD_DARK)
	if opened:
		# Intérieur : lumière chaude et le cadeau
		var t: float = _anim.get(day, 1.0)
		draw_rect(r, Color(0.98, 0.82, 0.48).darkened(0.1))
		_draw_gift(r, reward)
		# Volet ouvert sur le côté (s'ouvre en glissant)
		var door := Rect2(r.position, Vector2(r.size.x * (1.0 - t) + 8, r.size.y))
		draw_rect(door, Color(0.62, 0.15, 0.17).darkened(0.25))
		draw_string(_font, r.position + Vector2(4, 18), str(day), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, WOOD_DARK)
	else:
		var base := RED if (day % 3 == 0) else (GREEN if day % 3 == 1 else Color(0.25, 0.35, 0.65))
		if big:
			base = Color(0.75, 0.55, 0.15)
		if not ready:
			base = base.darkened(0.45)
		draw_rect(r, base)
		# Glaçage autour et motif
		draw_rect(r.grow(-5), ICING if ready else ICING.darkened(0.4), false, 2.0)
		draw_line(r.position + Vector2(r.size.x * 0.5, 6), r.position + Vector2(r.size.x * 0.5, r.size.y - 6), Color(1, 1, 1, 0.25), 2.0)
		var num := str(day)
		var fs := 34 if not big else 40
		draw_string_outline(_font, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + fs * 0.35), num, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, 6, Color(0, 0, 0, 0.6))
		draw_string(_font, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + fs * 0.35), num, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, GOLD if ready else ICING.darkened(0.45))
		if not ready:
			# petit cadenas
			var c := r.position + Vector2(r.size.x - 16, 16)
			draw_arc(c + Vector2(0, -3), 5.0, PI, TAU, 10, Color(0.75, 0.75, 0.8), 2.0)
			draw_rect(Rect2(c + Vector2(-6, -2), Vector2(12, 9)), Color(0.75, 0.75, 0.8))
		if ready:
			var pulse := 0.5 + 0.5 * sin(_time * 4.0 + day)
			draw_rect(r.grow(3 + pulse * 3), Color(GOLD, 0.35 + pulse * 0.4), false, 3.0)
	if is_today:
		draw_string(_font, Vector2(r.position.x, r.end.y + 15), "Aujourd'hui", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, GOLD)
	if index == _hover:
		draw_rect(r.grow(6), Color(1, 1, 1, 0.8), false, 2.0)


func _draw_gift(r: Rect2, reward: Dictionary) -> void:
	var c := r.get_center()
	if reward.has("mount"):
		# silhouette de renne dorée
		draw_rect(Rect2(c + Vector2(-20, -4), Vector2(36, 16)), WOOD_DARK)
		for x in [-16, -10, 8, 14]:
			draw_line(c + Vector2(x, 12), c + Vector2(x, 26), WOOD_DARK, 3.0)
		draw_line(c + Vector2(14, -2), c + Vector2(22, -16), WOOD_DARK, 5.0)
		draw_circle(c + Vector2(24, -18), 6.0, WOOD_DARK)
		draw_circle(c + Vector2(29, -17), 2.5, RED)
		draw_line(c + Vector2(22, -22), c + Vector2(16, -34), Color(0.95, 0.88, 0.7), 2.0)
		draw_line(c + Vector2(25, -22), c + Vector2(30, -34), Color(0.95, 0.88, 0.7), 2.0)
		return
	if reward.has("items"):
		var id: String = reward["items"].keys()[0]
		if not _icons.has(id):
			_icons[id] = GameData.item_icon(id)
		var tex: Texture2D = _icons[id]
		if tex:
			draw_texture_rect(tex, Rect2(c - Vector2(22, 26), Vector2(44, 44)), false)
		draw_string(_font, Vector2(r.position.x, r.end.y - 6), "×%d" % reward["items"][id], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, WOOD_DARK)
		return
	# pièces d'argent empilées
	for k in 4:
		var p := c + Vector2(-8 + (k % 2) * 14, 8 - k * 7)
		draw_circle(p, 11.0, Color(0.55, 0.58, 0.66))
		draw_circle(p, 9.0, Color(0.86, 0.89, 0.96))
	draw_string(_font, Vector2(r.position.x, r.end.y - 6), "%d" % reward["silver"], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, WOOD_DARK)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var found := -1
		for i in LAYOUT.size():
			if _door_rect(i).grow(4).has_point(event.position):
				found = i
				break
		if found != _hover:
			_hover = found
			hovered.emit(_door_text(LAYOUT[found]) if found >= 0 else "")
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _hover >= 0:
		var day: int = LAYOUT[_hover]
		if player.open_advent(day, _today()):
			_anim[day] = 0.0
			Sfx.play("level")
			opened.emit(day)
			hovered.emit(_door_text(day))
		else:
			Sfx.play("click")
		accept_event()


func _door_text(day: int) -> String:
	var opened: bool = player.advent_opened.has(day)
	var status := ""
	if opened:
		status = "[color=#9ee07a]Ouverte : %s[/color]" % Content.advent_text(day)
	elif Content.advent_unlocked(day, _today()):
		status = "[color=#f2c862]Clique pour ouvrir ![/color]"
	else:
		status = "[color=#a0a0a0]S'ouvre le %d décembre[/color]" % day
	return "[font_size=18][color=#f2c862]%d décembre[/color][/font_size]\n%s" % [day, status]
