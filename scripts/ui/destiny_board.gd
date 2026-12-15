class_name DestinyBoard
extends Control
## Table de destinée (façon Albion Online), présentée comme une constellation :
## fond de nuit étoilée, médaillon de l'aventurier au centre gauche, trois branches lumineuses
## (Récolte, Artisanat, Combat). Chaque métier est une ligne de quatre maîtrises (gemmes)
## qui s'allument avec son niveau ; l'énergie circule le long des liens débloqués.
## Combat : les trois emplacements Q W E et leurs deux compétences au choix (clic pour équiper).
## Le survol d'un nœud envoie sa description (signal hovered) à l'interface.

signal hovered(text: String)

const GOLD := Color(0.86, 0.70, 0.38)
const GOLD_LIGHT := Color(1.0, 0.88, 0.58)
const DIM := Color(0.3, 0.3, 0.38)
const TEXT := Color(0.93, 0.9, 0.84)
const TEXT_DIM := Color(0.6, 0.6, 0.66)
const NIGHT := Color(0.035, 0.04, 0.075)
const ROOT := Vector2(70, 300)
const BRANCH_X := 196.0
const ICON_X := 300.0
const BAR_X := 332.0
const MASTERY_X := [596.0, 694.0, 792.0, 890.0]
const GATHER_Y := 42.0
const CRAFT_Y := 256.0
const ROW := 37.0
const COMBAT_Y := 580.0
const BRANCH_NAMES := ["RÉCOLTE", "ARTISANAT", "COMBAT"]
const BRANCH_COLORS := [Color(0.5, 0.9, 0.45), Color(1.0, 0.66, 0.3), Color(1.0, 0.38, 0.32)]

var player: Player
var _nodes: Array[Dictionary] = [] ## {pos, r, text, action}
var _hover := -1
var _font: Font
var _stars: Array = []
var _time := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(980, 630)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_font = ThemeDB.fallback_font
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 140:
		_stars.append([Vector2(rng.randf() * 980, rng.randf() * 630), rng.randf_range(0.5, 1.6), rng.randf() * TAU])


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_time += delta
		queue_redraw()


func refresh() -> void:
	for child in get_children():
		child.queue_free()
	_nodes.clear()
	if player == null:
		return
	# Icônes des métiers (objets du jeu) au centre de leur hexagone
	for row in _rows():
		var icon := TextureRect.new()
		icon.texture = GameData.item_icon(Professions.LIST[row["id"]]["icon"])
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size = Vector2(24, 24)
		icon.position = Vector2(ICON_X - 12, row["y"] - 12)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
	# Compétences de la classe : deux au choix par emplacement
	for slot in 3:
		var options := ClassData.slot_options(GameData.selected_hero, slot)
		for option in 2:
			var skill: Dictionary = ClassData.SKILLS[options[option]]
			var icon := SkillIcon.new()
			icon.size = Vector2(34, 34)
			icon.position = _combat_pos(slot, option) - Vector2(17, 17)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.setup(skill["glyph"], skill["color"])
			icon.set_dimmed(player.level < _unlock(slot, option))
			add_child(icon)
	queue_redraw()


func _unlock(slot: int, option: int) -> int:
	return 1 if option == 0 else ClassData.ALT_UNLOCK[slot]


func _rows() -> Array:
	var rows := []
	for i in Professions.GATHER_ORDER.size():
		rows.append({"id": Professions.GATHER_ORDER[i], "y": GATHER_Y + i * ROW, "branch": 0})
	for i in Professions.CRAFT_ORDER.size():
		rows.append({"id": Professions.CRAFT_ORDER[i], "y": CRAFT_Y + i * ROW, "branch": 1})
	return rows


func _branch_pos(branch: int) -> Vector2:
	return [Vector2(BRANCH_X, GATHER_Y + 2 * ROW), Vector2(BRANCH_X, CRAFT_Y + 3.5 * ROW), Vector2(BRANCH_X, COMBAT_Y)][branch]


func _combat_pos(slot: int, option: int) -> Vector2:
	return Vector2(ICON_X + 150 + slot * 200 + option * 70, COMBAT_Y)


# --- Dessin ---------------------------------------------------------------------

func _draw() -> void:
	if player == null:
		return
	_nodes.clear()
	_draw_background()
	# Liens racine -> branches
	for b in 3:
		_link(ROOT, _branch_pos(b), BRANCH_COLORS[b], true)
	for row in _rows():
		_draw_profession(row)
	_draw_combat()
	# Branches et racine par-dessus les liens
	for b in 3:
		_draw_branch(b)
	_draw_root()


func _draw_background() -> void:
	var s := size
	draw_rect(Rect2(Vector2.ZERO, s), NIGHT)
	# Halo bleuté autour de la racine et lueur des branches
	for i in 14:
		var t := i / 13.0
		draw_circle(ROOT, lerpf(520.0, 40.0, t), Color(0.14, 0.12, 0.3, 0.05))
	for b in 3:
		draw_circle(_branch_pos(b), 90.0, Color(BRANCH_COLORS[b], 0.025))
	# Étoiles qui scintillent
	for star in _stars:
		var a: float = 0.25 + 0.35 * (0.5 + 0.5 * sin(_time * 1.3 + star[2]))
		draw_circle(star[0], star[1], Color(0.85, 0.88, 1.0, a))
	# Grands cercles runiques derrière la racine
	for k in 3:
		var r := 120.0 + k * 95.0
		draw_arc(ROOT, r, -PI * 0.5, PI * 0.5, 64, Color(GOLD, 0.06 - k * 0.012), 1.5, true)
		for i in 12:
			var a := -PI * 0.5 + PI * i / 11.0 + _time * 0.03 * (1 if k % 2 == 0 else -1)
			draw_circle(ROOT + Vector2.from_angle(a) * r, 1.6, Color(GOLD, 0.15))
	# Séparations entre les sections
	for b in 2:
		var y := (GATHER_Y + 4.5 * ROW + CRAFT_Y - ROW * 0.5) * 0.5 if b == 0 else (CRAFT_Y + 7.5 * ROW + COMBAT_Y - 40.0) * 0.5
		draw_line(Vector2(ICON_X - 30, y), Vector2(s.x - 30, y), Color(GOLD, 0.12), 1.0)
		draw_colored_polygon(_diamond(Vector2(ICON_X - 34, y), 4.0), Color(GOLD, 0.4))
	# Cadre intérieur doré
	draw_rect(Rect2(Vector2(3, 3), s - Vector2(6, 6)), Color(GOLD, 0.35), false, 1.0)


func _draw_profession(row: Dictionary) -> void:
	var info: Dictionary = Professions.LIST[row["id"]]
	var color: Color = info["color"]
	var lvl := player.profession_level(row["id"])
	var y: float = row["y"]
	var start := Vector2(ICON_X, y)
	_link(_branch_pos(row["branch"]), start, BRANCH_COLORS[row["branch"]], lvl > 1)
	# Rail des maîtrises, rempli selon le niveau
	draw_line(Vector2(MASTERY_X[0], y), Vector2(MASTERY_X[3], y), Color(0, 0, 0, 0.6), 5.0)
	draw_line(Vector2(MASTERY_X[0], y), Vector2(MASTERY_X[3], y), DIM, 2.0)
	for m in 3:
		var need: int = Professions.MASTERIES[m]["level"]
		var next_need: int = Professions.MASTERIES[m + 1]["level"]
		if lvl >= need:
			var t := clampf(float(lvl - need) / float(next_need - need), 0.0, 1.0)
			var to := Vector2(lerpf(MASTERY_X[m], MASTERY_X[m + 1], t), y)
			draw_line(Vector2(MASTERY_X[m], y), to, Color(color, 0.25), 8.0)
			draw_line(Vector2(MASTERY_X[m], y), to, color, 2.5)
	# Hexagone du métier
	var hovered_node := _nodes.size() == _hover
	_hexagon(start, 19.0, Color(0.06, 0.06, 0.1), color if lvl > 1 else color.darkened(0.45), hovered_node)
	_nodes.append({"pos": start, "r": 19.0, "text": _profession_text(row["id"])})
	# Nom, niveau, barre d'expérience
	draw_string(_font, Vector2(BAR_X, y - 3), info["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, TEXT)
	var badge := Rect2(Vector2(BAR_X + 156, y - 17), Vector2(40, 17))
	draw_rect(badge, Color(0.05, 0.05, 0.08))
	draw_rect(badge, Color(GOLD, 0.6), false, 1.0)
	draw_string(_font, badge.position + Vector2(0, 13), str(lvl), HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 12, GOLD_LIGHT)
	var ratio := float(player.profession_xp(row["id"])) / float(Professions.xp_needed(lvl)) if lvl < Professions.MAX_LEVEL else 1.0
	var bar := Rect2(BAR_X, y + 4, 196, 6)
	draw_rect(bar.grow(1), Color(0, 0, 0, 0.8))
	draw_rect(bar, Color(0.07, 0.07, 0.11))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), color.darkened(0.15))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, 2)), Color(color.lightened(0.4), 0.8))
	# Maîtrises : gemmes en losange, halo pulsé si débloquées
	for m in 4:
		var mastery: Dictionary = Professions.MASTERIES[m]
		var p := Vector2(MASTERY_X[m], y)
		var on: bool = lvl >= mastery["level"]
		var hot := _nodes.size() == _hover
		if on:
			var pulse := 0.5 + 0.5 * sin(_time * 2.2 + m + y * 0.05)
			draw_circle(p, 15.0 + pulse * 2.0, Color(color, 0.12 + 0.06 * pulse))
		draw_colored_polygon(_diamond(p, 13.0), Color(0, 0, 0, 0.85))
		draw_colored_polygon(_diamond(p, 11.0), GOLD if on else DIM.darkened(0.2))
		draw_colored_polygon(_diamond(p, 8.5), color if on else Color(0.08, 0.08, 0.12))
		if on:
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -8.5), p + Vector2(8.5, 0), p]), Color(1, 1, 1, 0.3))
		if hot:
			draw_polyline(_closed(_diamond(p, 14.0)), GOLD_LIGHT, 1.5, true)
		_nodes.append({"pos": p, "r": 13.0, "text": "[font_size=18][color=#%s]%s %s[/color][/font_size]\n%s\n[color=#%s]%s niveau %d %s[/color]" % [
			color.to_html(false), info["name"], mastery["name"].to_lower(), mastery["desc"],
			TEXT_DIM.to_html(false), info["name"], mastery["level"], "(débloquée)" if on else "requis"]})
		if y == GATHER_Y:
			draw_string(_font, p + Vector2(-50, -20), mastery["name"].to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 100, 11, Color(GOLD, 0.8))


func _draw_combat() -> void:
	var center := Vector2(ICON_X, COMBAT_Y)
	_link(_branch_pos(2), center, BRANCH_COLORS[2], true)
	_hexagon(center, 19.0, Color(0.06, 0.06, 0.1), BRANCH_COLORS[2], _nodes.size() == _hover)
	_sword(center)
	_nodes.append({"pos": center, "r": 19.0, "text": _class_text()})
	for slot in 3:
		var key: String = ClassData.SKILL_KEYS[slot].to_upper()
		var a := _combat_pos(slot, 0)
		var b := _combat_pos(slot, 1)
		_link(center if slot == 0 else _combat_pos(slot - 1, 1), a, BRANCH_COLORS[2], true)
		draw_line(a, b, Color(0, 0, 0, 0.6), 5.0)
		draw_line(a, b, Color(BRANCH_COLORS[2], 0.5), 2.0)
		# Étiquette de l'emplacement
		var mid := (a + b) * 0.5 + Vector2(0, -34)
		draw_colored_polygon(_diamond(mid, 11.0), Color(0.05, 0.05, 0.08))
		draw_polyline(_closed(_diamond(mid, 11.0)), GOLD, 1.5, true)
		draw_string(_font, mid + Vector2(-10, 5), key, HORIZONTAL_ALIGNMENT_CENTER, 20, 13, GOLD_LIGHT)
		var options := ClassData.slot_options(GameData.selected_hero, slot)
		for option in 2:
			var p := _combat_pos(slot, option)
			var unlock := _unlock(slot, option)
			var unlocked: bool = player.level >= unlock
			var chosen: bool = player.skill_choice[slot] == option
			var skill: Dictionary = ClassData.SKILLS[options[option]]
			if chosen:
				var pulse := 0.5 + 0.5 * sin(_time * 2.5)
				draw_circle(p, 27.0 + pulse * 2.0, Color(skill["color"], 0.16))
			var frame := Rect2(p - Vector2(20, 20), Vector2(40, 40))
			draw_rect(frame.grow(2), Color(0, 0, 0, 0.85))
			draw_rect(frame, GOLD_LIGHT if chosen else (GOLD if unlocked else DIM), false, 2.5 if chosen else 1.5)
			if _nodes.size() == _hover:
				draw_rect(frame.grow(3), Color(GOLD_LIGHT, 0.6), false, 1.0)
			var tag := "équipée" if chosen else ("niv %d" % unlock if not unlocked else "")
			if tag != "":
				draw_string(_font, p + Vector2(-35, 36), tag, HORIZONTAL_ALIGNMENT_CENTER, 70, 11, GOLD_LIGHT if chosen else Color(0.9, 0.5, 0.45))
			var status := "Équipée sur %s" % key if chosen else ("Clic : équiper sur %s" % key if unlocked else "Se débloque au niveau %d du héros" % unlock)
			_nodes.append({"pos": p, "r": 21.0, "action": [slot, option],
				"text": "[font_size=18][color=#%s]%s[/color][/font_size]  [color=#%s](%s)[/color]\n%s\n[color=#%s]Mana %d · recharge %.0f s[/color]\n[color=#%s]%s[/color]" % [
				skill["color"].lightened(0.2).to_html(false), skill["name"], TEXT_DIM.to_html(false), key, skill["desc"],
				Color(0.55, 0.7, 1.0).to_html(false), skill["mana"], skill["cooldown"],
				("9ee07a" if chosen else (GOLD.to_html(false) if unlocked else "e06050")), status]})


func _draw_branch(b: int) -> void:
	var p := _branch_pos(b)
	var color: Color = BRANCH_COLORS[b]
	draw_circle(p, 34.0, Color(color, 0.08))
	_hexagon(p, 26.0, Color(0.05, 0.05, 0.09), GOLD, false)
	_hexagon(p, 18.0, color.darkened(0.55), color, false)
	draw_circle(p, 5.0, color.lightened(0.3))
	draw_string_outline(_font, p + Vector2(-60, 46), BRANCH_NAMES[b], HORIZONTAL_ALIGNMENT_CENTER, 120, 13, 4, Color.BLACK)
	draw_string(_font, p + Vector2(-60, 46), BRANCH_NAMES[b], HORIZONTAL_ALIGNMENT_CENTER, 120, 13, GOLD_LIGHT)


func _draw_root() -> void:
	var r := 38.0
	draw_circle(ROOT, r + 16, Color(0.5, 0.35, 0.9, 0.1))
	draw_circle(ROOT, r + 6, Color(0, 0, 0, 0.8))
	# Anneau runique qui tourne lentement
	for i in 16:
		var a := TAU * i / 16.0 + _time * 0.25
		draw_line(ROOT + Vector2.from_angle(a) * (r + 1), ROOT + Vector2.from_angle(a) * (r + 5), Color(GOLD, 0.7), 1.5)
	draw_arc(ROOT, r + 5, 0, TAU, 64, GOLD_LIGHT, 1.0, true)
	draw_circle(ROOT, r, Color(0.08, 0.06, 0.13))
	draw_circle(ROOT, r - 6, Color(0.28, 0.16, 0.42))
	draw_arc(ROOT, r, 0, TAU, 64, GOLD, 3.0, true)
	draw_arc(ROOT, r - 6, 0, TAU, 64, Color(GOLD, 0.5), 1.0, true)
	draw_string_outline(_font, ROOT + Vector2(-36, 10), str(player.level), HORIZONTAL_ALIGNMENT_CENTER, 72, 28, 5, Color.BLACK)
	draw_string(_font, ROOT + Vector2(-36, 10), str(player.level), HORIZONTAL_ALIGNMENT_CENTER, 72, 28, GOLD_LIGHT)
	draw_string_outline(_font, ROOT + Vector2(-60, r + 26), "AVENTURIER", HORIZONTAL_ALIGNMENT_CENTER, 120, 13, 4, Color.BLACK)
	draw_string(_font, ROOT + Vector2(-60, r + 26), "AVENTURIER", HORIZONTAL_ALIGNMENT_CENTER, 120, 13, GOLD_LIGHT)
	_nodes.append({"pos": ROOT, "r": r, "text": "[font_size=18][color=#%s]%s[/color][/font_size]\n%s · niveau %d\nChaque métier progresse quand tu l'exerces : récolter, dépecer, fabriquer. Les maîtrises ouvrent les tiers 3 et 4." % [
		GOLD.to_html(false), GameData.player_name, GameData.hero_name(GameData.selected_hero), player.level]})


## Lien lumineux en courbe ; l'énergie circule (points) le long des liens actifs.
func _link(a: Vector2, b: Vector2, color: Color, active: bool) -> void:
	var points := PackedVector2Array()
	var mid := (a.x + b.x) * 0.5
	for i in 21:
		var t := i / 20.0
		var p0 := a.lerp(Vector2(mid, a.y), t)
		var p1 := Vector2(mid, a.y).lerp(Vector2(mid, b.y), t)
		var p2 := Vector2(mid, b.y).lerp(b, t)
		points.append(p0.lerp(p1, t).lerp(p1.lerp(p2, t), t))
	draw_polyline(points, Color(0, 0, 0, 0.6), 5.0, true)
	if not active:
		draw_polyline(points, DIM, 1.5, true)
		return
	draw_polyline(points, Color(color, 0.18), 7.0, true)
	draw_polyline(points, color.darkened(0.15), 2.0, true)
	var flow := fmod(_time * 0.45 + a.y * 0.003 + b.y * 0.002, 1.0)
	for k in 2:
		var t := fmod(flow + k * 0.5, 1.0)
		var idx := int(t * 20.0)
		var p := points[idx].lerp(points[mini(idx + 1, 20)], t * 20.0 - idx)
		draw_circle(p, 2.6, Color(color.lightened(0.5), 0.9))
		draw_circle(p, 6.0, Color(color, 0.2))


func _hexagon(c: Vector2, r: float, fill: Color, border: Color, hot: bool) -> void:
	var pts := PackedVector2Array()
	for i in 6:
		pts.append(c + Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * r)
	var shadow := PackedVector2Array()
	for p in pts:
		shadow.append(c + (p - c) * 1.12)
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.8))
	draw_colored_polygon(pts, fill)
	draw_polyline(_closed(pts), border, 2.0, true)
	if hot:
		var outer := PackedVector2Array()
		for p in pts:
			outer.append(c + (p - c) * 1.2)
		draw_polyline(_closed(outer), GOLD_LIGHT, 1.5, true)


func _sword(c: Vector2) -> void:
	for side: float in [-1.0, 1.0]:
		var dir := Vector2(side * 0.7, -0.7)
		var across := Vector2(-dir.y, dir.x)
		draw_line(c - dir * 10.0, c + dir * 10.0, Color(0.85, 0.85, 0.9), 2.5)
		draw_line(c - dir * 6.0 + across * 4.0, c - dir * 6.0 - across * 4.0, GOLD, 2.0)


func _diamond(c: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out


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
	for t in range(1, 5):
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


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var found := -1
		for i in _nodes.size():
			if event.position.distance_to(_nodes[i]["pos"]) <= _nodes[i]["r"] + 2.0:
				found = i
				break
		if found != _hover:
			_hover = found
			hovered.emit(_nodes[found]["text"] if found >= 0 else "")
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _hover >= 0 and _hover < _nodes.size() and _nodes[_hover].has("action"):
			var action: Array = _nodes[_hover]["action"]
			if player.choose_skill(action[0], action[1]):
				refresh()
