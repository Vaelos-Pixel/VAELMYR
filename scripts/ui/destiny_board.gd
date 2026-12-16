class_name DestinyBoard
extends Control
## Panneau du destin (inspiré d'Albion Online, dessin original) :
## un médaillon central d'où rayonnent les branches. Combat vers le haut (Q W E et leurs deux
## compétences, puis les passifs), Récolte à gauche, Artisanat à droite. Chaque métier est un rayon :
## le nœud du métier, puis ses quatre maîtrises, puis un éventail de tiers (T1 à T4).
## Les chemins débloqués sont tracés en couleur vive, les autres en chaînes grises.
## Glisser (clic gauche ou droit) pour déplacer, molette pour zoomer, clic sur une compétence pour l'équiper.

signal hovered(text: String)

const GOLD := Color(0.86, 0.70, 0.38)
const GOLD_LIGHT := Color(1.0, 0.88, 0.58)
const STEEL := Color(0.42, 0.42, 0.44)
const DIM := Color(0.36, 0.35, 0.33)
const TEXT := Color(0.93, 0.9, 0.84)
const TEXT_DIM := Color(0.62, 0.6, 0.56)
const SLATE := Color(0.16, 0.155, 0.15)
const ACTIVE := Color(0.86, 0.16, 0.14) ## chemin débloqué (rouge vif comme dans Albion)
const COMBAT := Color(0.95, 0.35, 0.3)
const GATHER := Color(0.55, 0.82, 0.42)
const CRAFT := Color(0.96, 0.68, 0.28)
const PROF_R := 235.0
const MASTERY_R := [335.0, 420.0, 505.0, 590.0]
const FAN_R := 680.0

var player: Player
var zoom := 0.5
var offset := Vector2.ZERO
var _nodes: Array[Dictionary] = [] ## {pos (monde), r, text, action}
var _icons: Array = [] ## [Control, position monde, taille]
var _hover := -1
var _font: Font
var _speckles: Array = []
var _time := 0.0
var _dragging := false
var _drag_moved := 0.0
var _centered := false


func _init() -> void:
	custom_minimum_size = Vector2(1210, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_font = ThemeDB.fallback_font
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 900:
		_speckles.append([Vector2(rng.randf_range(-1200, 1200), rng.randf_range(-1000, 1000)), rng.randf_range(1.0, 5.0), rng.randf_range(-0.05, 0.05)])


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not _centered and size.x > 0:
		offset = size * 0.5 + Vector2(0, 40)
		_centered = true
	_time += delta
	_place_icons()
	queue_redraw()


# --- Géométrie --------------------------------------------------------------------

func _gather_angles() -> Array:
	var out := []
	var n := Professions.GATHER_ORDER.size()
	for i in n:
		out.append(deg_to_rad(lerpf(150.0, 222.0, float(i) / maxf(1, n - 1))))
	return out


func _craft_angles() -> Array:
	var out := []
	var n := Professions.CRAFT_ORDER.size()
	for i in n:
		out.append(deg_to_rad(lerpf(-52.0, 112.0, float(i) / maxf(1, n - 1))))
	return out


func _combat_angle(slot: int) -> float:
	return deg_to_rad(-90.0 + (slot - 1) * 18.0)


func _rows() -> Array:
	var rows := []
	var ga := _gather_angles()
	for i in Professions.GATHER_ORDER.size():
		rows.append({"id": Professions.GATHER_ORDER[i], "angle": ga[i], "branch": GATHER})
	var ca := _craft_angles()
	for i in Professions.CRAFT_ORDER.size():
		rows.append({"id": Professions.CRAFT_ORDER[i], "angle": ca[i], "branch": CRAFT})
	return rows


func _at(angle: float, radius: float) -> Vector2:
	return Vector2.from_angle(angle) * radius


func _to_world(screen: Vector2) -> Vector2:
	return (screen - offset) / zoom


func _unlock(slot: int, option: int) -> int:
	return 1 if option == 0 else ClassData.ALT_UNLOCK[slot]


# --- Icônes (contrôles enfants qui suivent le déplacement et le zoom) ----------------

func refresh() -> void:
	for child in get_children():
		child.queue_free()
	_icons.clear()
	_nodes.clear()
	if player == null:
		return
	for row in _rows():
		var icon := TextureRect.new()
		icon.texture = GameData.item_icon(Professions.LIST[row["id"]]["icon"])
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
		_icons.append([icon, _at(row["angle"], PROF_R), 34.0])
	for slot in 3:
		var options := ClassData.slot_options(GameData.selected_hero, slot)
		for option in 2:
			var skill: Dictionary = ClassData.SKILLS[options[option]]
			var icon := SkillIcon.new()
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.setup(skill["glyph"], skill["color"])
			icon.set_dimmed(player.level < _unlock(slot, option))
			add_child(icon)
			_icons.append([icon, _at(_combat_angle(slot), 330.0 + option * 110.0), 40.0])
	_place_icons()
	queue_redraw()


func _place_icons() -> void:
	for entry in _icons:
		var control: Control = entry[0]
		var s: float = entry[2]
		control.size = Vector2(s, s)
		control.pivot_offset = Vector2.ZERO
		control.scale = Vector2.ONE * zoom
		control.position = offset + (entry[1] - Vector2(s, s) * 0.5) * zoom


# --- Dessin -------------------------------------------------------------------------

func _draw() -> void:
	if player == null:
		return
	_nodes.clear()
	# Fond : ardoise sombre texturée
	draw_rect(Rect2(Vector2.ZERO, size), SLATE)
	draw_set_transform(offset, 0.0, Vector2(zoom, zoom))
	for s in _speckles:
		draw_circle(s[0], s[1], Color(1, 1, 1, 0.025) if s[2] > 0 else Color(0, 0, 0, 0.09))
	for k in 6:
		draw_arc(Vector2.ZERO, 150.0 + k * 110.0, 0, TAU, 96, Color(0, 0, 0, 0.12), 2.0, true)
	# Colonne centrale verticale (comme l'axe du panneau d'Albion)
	draw_rect(Rect2(Vector2(-14, -900), Vector2(28, 1800)), Color(0.11, 0.11, 0.115))
	draw_line(Vector2(-14, -900), Vector2(-14, 900), Color(0, 0, 0, 0.6), 2.0)
	draw_line(Vector2(14, -900), Vector2(14, 900), Color(0, 0, 0, 0.6), 2.0)
	draw_line(Vector2(-6, -900), Vector2(-6, 900), Color(STEEL, 0.35), 1.5)
	draw_line(Vector2(6, -900), Vector2(6, 900), Color(STEEL, 0.35), 1.5)
	var y := -880.0
	while y < 880.0:
		draw_rect(Rect2(Vector2(-10, y), Vector2(20, 6)), Color(0.2, 0.2, 0.21))
		y += 40.0
	# Métiers
	for row in _rows():
		_draw_profession(row)
	_draw_combat()
	_draw_hub()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Vignette et bandeau d'aide
	for i in 8:
		draw_rect(Rect2(Vector2.ZERO, size).grow(-i * 6), Color(0, 0, 0, 0.06), false, 6.0)
	var bar := Rect2(Vector2(0, size.y - 26), Vector2(size.x, 26))
	draw_rect(bar, Color(0.05, 0.05, 0.05, 0.85))
	draw_line(bar.position, Vector2(bar.end.x, bar.position.y), Color(GOLD, 0.5), 1.0)
	draw_string(_font, Vector2(14, size.y - 8), "Glisser pour déplacer · molette pour zoomer · clic sur une compétence pour l'équiper sur Q, W ou E",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT_DIM)
	_legend()


func _legend() -> void:
	var x := size.x - 300.0
	for entry in [["Combat", COMBAT], ["Récolte", GATHER], ["Artisanat", CRAFT]]:
		draw_circle(Vector2(x, size.y - 13), 5.0, entry[1])
		draw_string(_font, Vector2(x + 10, size.y - 8), entry[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
		x += 95.0


func _draw_profession(row: Dictionary) -> void:
	var info: Dictionary = Professions.LIST[row["id"]]
	var color: Color = info["color"]
	var branch: Color = row["branch"]
	var lvl := player.profession_level(row["id"])
	var angle: float = row["angle"]
	var node := _at(angle, PROF_R)
	# Lien centre -> métier, puis le long des maîtrises
	_path(_at(angle, 52.0), node, ACTIVE if lvl > 1 else branch.darkened(0.25), lvl > 1)
	var prev := node
	for m in 4:
		var p := _at(angle, MASTERY_R[m])
		var on: bool = lvl >= Professions.MASTERIES[m]["level"]
		_path(prev, p, ACTIVE, on)
		prev = p
	# Éventail final : les quatre tiers que le métier permet
	var tip := _at(angle, MASTERY_R[3])
	for t in 4:
		var fan_angle := angle + deg_to_rad((t - 1.5) * 5.5)
		var end := _at(fan_angle, FAN_R)
		var open := lvl >= Professions.tier_level(t + 1)
		if open:
			draw_line(tip, end, Color(branch, 0.55), 2.0, true)
		else:
			_chain(tip, end)
		draw_circle(end, 9.0, Color(0, 0, 0, 0.75))
		draw_circle(end, 7.0, branch if open else DIM.darkened(0.3))
		draw_string(_font, end + Vector2(-14, 4), "T%d" % (t + 1), HORIZONTAL_ALIGNMENT_CENTER, 28, 9, Color.BLACK if open else TEXT_DIM)
		_nodes.append({"pos": end, "r": 9.0, "text": "[color=#%s]%s · tier %d[/color]\n%s" % [color.to_html(false), info["name"], t + 1,
			"Accessible" if open else "Demande %s niveau %d" % [info["name"], Professions.tier_level(t + 1)]]})
	# Maîtrises (blasons)
	for m in 4:
		var mastery: Dictionary = Professions.MASTERIES[m]
		var p := _at(angle, MASTERY_R[m])
		var on: bool = lvl >= mastery["level"]
		_crest(p, 15.0, color if on else DIM, on, _nodes.size() == _hover)
		_nodes.append({"pos": p, "r": 16.0, "text": "[font_size=18][color=#%s]%s %s[/color][/font_size]\n%s\n[color=#%s]%s niveau %d %s[/color]" % [
			color.to_html(false), info["name"], mastery["name"].to_lower(), mastery["desc"],
			TEXT_DIM.to_html(false), info["name"], mastery["level"], "(débloquée)" if on else "requis"]})
	# Nœud du métier (gros blason avec l'icône) et son nom
	_crest(node, 26.0, color, lvl > 1, _nodes.size() == _hover, true)
	_nodes.append({"pos": node, "r": 26.0, "text": _profession_text(row["id"])})
	var label_at := _at(angle, PROF_R) + Vector2(0, 44)
	var title := "%s %d" % [info["name"], lvl]
	var w := _font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_rect(Rect2(label_at - Vector2(w * 0.5 + 6, 12), Vector2(w + 12, 18)), Color(0, 0, 0, 0.55))
	draw_string(_font, label_at + Vector2(-w * 0.5, 2), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, GOLD_LIGHT if lvl > 1 else TEXT)


func _draw_combat() -> void:
	for slot in 3:
		var angle := _combat_angle(slot)
		var key: String = ClassData.SKILL_KEYS[slot].to_upper()
		var key_pos := _at(angle, 220.0)
		_path(_at(angle, 52.0), key_pos, ACTIVE, true)
		var options := ClassData.slot_options(GameData.selected_hero, slot)
		var prev := key_pos
		for option in 2:
			var p := _at(angle, 330.0 + option * 110.0)
			var unlock := _unlock(slot, option)
			var unlocked: bool = player.level >= unlock
			var chosen: bool = player.skill_choice[slot] == option
			var skill: Dictionary = ClassData.SKILLS[options[option]]
			_path(prev, p, ACTIVE, unlocked)
			prev = p
			if chosen:
				draw_circle(p, 34.0 + 2.0 * sin(_time * 3.0), Color(skill["color"], 0.18))
			var frame := Rect2(p - Vector2(24, 24), Vector2(48, 48))
			draw_rect(frame.grow(3), Color(0, 0, 0, 0.85))
			draw_rect(frame.grow(1), GOLD_LIGHT if chosen else (GOLD if unlocked else DIM), false, 3.0 if chosen else 2.0)
			if _nodes.size() == _hover:
				draw_rect(frame.grow(6), Color(GOLD_LIGHT, 0.7), false, 1.5)
			var tag := "ÉQUIPÉE" if chosen else ("niv %d" % unlock if not unlocked else "")
			if tag != "":
				draw_string(_font, p + Vector2(-40, 42), tag, HORIZONTAL_ALIGNMENT_CENTER, 80, 12, GOLD_LIGHT if chosen else Color(0.95, 0.5, 0.45))
			var status := "Équipée sur %s" % key if chosen else ("Clic : équiper sur %s" % key if unlocked else "Se débloque au niveau %d du héros" % unlock)
			_nodes.append({"pos": p, "r": 26.0, "action": [slot, option],
				"text": "[font_size=18][color=#%s]%s[/color][/font_size]  [color=#%s](%s)[/color]\n%s\n[color=#%s]Mana %d · recharge %.0f s[/color]\n[color=#%s]%s[/color]" % [
				skill["color"].lightened(0.2).to_html(false), skill["name"], TEXT_DIM.to_html(false), key, skill["desc"],
				Color(0.55, 0.7, 1.0).to_html(false), skill["mana"], skill["cooldown"],
				("9ee07a" if chosen else (GOLD.to_html(false) if unlocked else "e06050")), status]})
		# Passif de la classe au bout du rayon
		var passives: Array = ClassData.PASSIVES.get(GameData.selected_hero, [])
		if slot < passives.size():
			var pp := _at(angle, 580.0)
			_path(prev, pp, Color(GOLD, 0.8), true)
			_star(pp, 17.0)
			var passive: Dictionary = passives[slot]
			_nodes.append({"pos": pp, "r": 18.0, "text": "[font_size=18][color=#%s]✦ %s[/color][/font_size]\nPassif de classe (toujours actif)\n%s" % [
				GOLD.to_html(false), passive["name"], passive["desc"]]})
		# Losange de la touche
		_crest(key_pos, 20.0, COMBAT, true, _nodes.size() == _hover)
		draw_string(_font, key_pos + Vector2(-12, 7), key, HORIZONTAL_ALIGNMENT_CENTER, 24, 20, GOLD_LIGHT)
		_nodes.append({"pos": key_pos, "r": 20.0, "text": "[font_size=18][color=#%s]Emplacement %s[/color][/font_size]\nDeux compétences au choix : clique sur celle que tu veux jouer." % [
			GOLD.to_html(false), key]})


func _draw_hub() -> void:
	var r := 46.0
	# Anneaux d'acier et rouage
	draw_circle(Vector2.ZERO, r + 26, Color(0, 0, 0, 0.5))
	for i in 24:
		var a := TAU * i / 24.0 + _time * 0.1
		draw_colored_polygon(PackedVector2Array([Vector2.from_angle(a - 0.06) * (r + 14), Vector2.from_angle(a + 0.06) * (r + 14),
			Vector2.from_angle(a + 0.04) * (r + 22), Vector2.from_angle(a - 0.04) * (r + 22)]), Color(0.24, 0.24, 0.25))
	draw_circle(Vector2.ZERO, r + 14, Color(0.13, 0.13, 0.14))
	draw_arc(Vector2.ZERO, r + 14, 0, TAU, 64, STEEL, 2.0, true)
	draw_circle(Vector2.ZERO, r + 4, Color(0.06, 0.06, 0.065))
	draw_arc(Vector2.ZERO, r + 4, 0, TAU, 64, ACTIVE, 3.0, true)
	draw_circle(Vector2.ZERO, r - 4, Color(0.32, 0.22, 0.1))
	draw_arc(Vector2.ZERO, r - 4, 0, TAU, 64, GOLD, 2.5, true)
	draw_circle(Vector2(-12, -14), r * 0.35, Color(1, 1, 1, 0.07))
	var lvl := str(player.level)
	draw_string_outline(_font, Vector2(-40, 12), lvl, HORIZONTAL_ALIGNMENT_CENTER, 80, 34, 6, Color.BLACK)
	draw_string(_font, Vector2(-40, 12), lvl, HORIZONTAL_ALIGNMENT_CENTER, 80, 34, GOLD_LIGHT)
	draw_string_outline(_font, Vector2(-80, r + 44), "AVENTURIER", HORIZONTAL_ALIGNMENT_CENTER, 160, 15, 5, Color.BLACK)
	draw_string(_font, Vector2(-80, r + 44), "AVENTURIER", HORIZONTAL_ALIGNMENT_CENTER, 160, 15, GOLD_LIGHT)
	_nodes.append({"pos": Vector2.ZERO, "r": r, "text": "[font_size=18][color=#%s]%s[/color][/font_size]\n%s · niveau %d\nChaque métier progresse quand tu l'exerces : récolter, dépecer, fabriquer. Les maîtrises ouvrent les tiers 3 et 4." % [
		GOLD.to_html(false), GameData.player_name, GameData.hero_name(GameData.selected_hero), player.level]})


## Chemin débloqué : trait épais et lumineux, énergie qui circule.
func _path(a: Vector2, b: Vector2, color: Color, active: bool) -> void:
	if not active:
		_chain(a, b)
		return
	draw_line(a, b, Color(0, 0, 0, 0.6), 9.0, true)
	draw_line(a, b, Color(color, 0.35), 8.0, true)
	draw_line(a, b, color, 4.0, true)
	draw_line(a, b, Color(color.lightened(0.45), 0.8), 1.2, true)
	var t := fmod(_time * 0.6 + (a.x + b.y) * 0.002, 1.0)
	draw_circle(a.lerp(b, t), 3.2, Color(1, 0.9, 0.8, 0.85))


## Chemin verrouillé : chaînette grise.
func _chain(a: Vector2, b: Vector2) -> void:
	var length := a.distance_to(b)
	var dir := (b - a) / maxf(0.001, length)
	draw_line(a, b, Color(0, 0, 0, 0.35), 4.0, true)
	var t := 0.0
	while t < length:
		var p := a + dir * t
		draw_line(p, p + dir * 5.0, Color(0.55, 0.55, 0.55, 0.55), 2.0, true)
		t += 9.0


## Blason : écu à bords dorés, rempli de la couleur de la branche s'il est débloqué.
func _crest(c: Vector2, r: float, color: Color, on: bool, hot: bool, big := false) -> void:
	var pts := PackedVector2Array([c + Vector2(-r, -r * 0.8), c + Vector2(r, -r * 0.8), c + Vector2(r, r * 0.1),
		c + Vector2(0, r * 1.05), c + Vector2(-r, r * 0.1)])
	var shadow := PackedVector2Array()
	for p in pts:
		shadow.append(c + (p - c) * 1.18 + Vector2(0, 2))
	if on:
		draw_circle(c, r * 1.6, Color(color, 0.12 + 0.05 * sin(_time * 2.0 + c.x * 0.01)))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.8))
	draw_colored_polygon(pts, Color(0.09, 0.085, 0.08) if big else (color.darkened(0.35) if on else Color(0.12, 0.12, 0.12)))
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, GOLD if on else DIM, 3.0 if big else 2.0, true)
	if on and not big:
		draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.5, -r * 0.45), c + Vector2(r * 0.5, -r * 0.45), c + Vector2(0, r * 0.45)]), color.lightened(0.2))
	if big:
		draw_line(c + Vector2(-r, -r * 0.8), c + Vector2(r, -r * 0.8), color, 4.0)
	if hot:
		var ring := PackedVector2Array()
		for p in outline:
			ring.append(c + (p - c) * 1.3)
		draw_polyline(ring, GOLD_LIGHT, 2.0, true)


func _star(c: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(c + Vector2.from_angle(-PI / 2 + TAU * i / 10.0) * (r if i % 2 == 0 else r * 0.45))
	draw_circle(c, r * 1.5, Color(GOLD, 0.15))
	draw_colored_polygon(pts, GOLD)
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, Color(0.3, 0.2, 0.05), 1.5, true)


# --- Textes ------------------------------------------------------------------------

func _profession_text(id: String) -> String:
	var info: Dictionary = Professions.LIST[id]
	var lvl := player.profession_level(id)
	var lines := ["[font_size=19][color=#%s]%s[/color][/font_size]  [color=#%s]niveau %d / %d[/color]" % [
		info["color"].to_html(false), info["name"], GOLD.to_html(false), lvl, Professions.MAX_LEVEL], info["desc"]]
	if lvl < Professions.MAX_LEVEL:
		lines.append("[color=#%s]Expérience : %d / %d[/color]" % [TEXT_DIM.to_html(false), player.profession_xp(id), Professions.xp_needed(lvl)])
	lines.append("[color=#9ee07a]Vitesse +%d %% · double : %d %%[/color]" % [roundi((Professions.speed_bonus(lvl) - 1.0) * 100),
		roundi(Professions.double_chance(lvl) * 100)])
	var tiers := []
	for t in range(1, GameData.MAX_TIER + 1):
		if lvl >= Professions.tier_level(t):
			tiers.append("T%d" % t)
	lines.append("[color=#%s]Tiers accessibles : %s[/color]" % [TEXT_DIM.to_html(false), ", ".join(tiers)])
	return "\n".join(lines)


func _class_text() -> String:
	var parts := ["[font_size=19][color=#%s]%s[/color][/font_size]" % [GOLD.to_html(false), GameData.hero_name(GameData.selected_hero)]]
	parts.append("Trois compétences jouables : pour Q, W et E, choisis l'une des deux (clic sur une compétence).")
	for p in ClassData.PASSIVES.get(GameData.selected_hero, []):
		parts.append("[color=#%s]✦ %s[/color] : %s" % [GOLD.to_html(false), p["name"], p["desc"]])
	return "\n".join(parts)


# --- Entrées --------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				var before := _to_world(event.position)
				zoom = clampf(zoom * (1.12 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12), 0.4, 1.6)
				offset = event.position - before * zoom
				accept_event()
			return
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if event.pressed:
				_dragging = true
				_drag_moved = 0.0
			else:
				_dragging = false
				if event.button_index == MOUSE_BUTTON_LEFT and _drag_moved < 6.0:
					_click()
			accept_event()
	elif event is InputEventMouseMotion:
		if _dragging:
			offset += event.relative
			_drag_moved += event.relative.length()
		var world := _to_world(event.position)
		var found := -1
		for i in _nodes.size():
			if world.distance_to(_nodes[i]["pos"]) <= _nodes[i]["r"] + 3.0:
				found = i
				break
		if found != _hover:
			_hover = found
			hovered.emit(_nodes[found]["text"] if found >= 0 else "")


func _click() -> void:
	if _hover >= 0 and _hover < _nodes.size() and _nodes[_hover].has("action"):
		var action: Array = _nodes[_hover]["action"]
		if player.choose_skill(action[0], action[1]):
			refresh()
