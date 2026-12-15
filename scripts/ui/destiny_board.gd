class_name DestinyBoard
extends Control
## Table de destinée (façon Albion Online) : un arbre qui part de l'aventurier et se divise en trois
## branches (Récolte, Artisanat, Combat). Chaque métier est une ligne de quatre maîtrises
## (Novice, Compagnon, Adepte, Expert) qui s'allument avec son niveau.
## Le survol d'un nœud envoie sa description (signal hovered) à l'interface.

signal hovered(text: String)

const GOLD := Color(0.86, 0.70, 0.38)
const DIM := Color(0.36, 0.32, 0.27)
const TEXT := Color(0.93, 0.89, 0.80)
const TEXT_DIM := Color(0.62, 0.58, 0.50)
const ROOT := Vector2(64, 300)
const BRANCH_X := 190.0
const ICON_X := 300.0
const BAR_X := 330.0
const MASTERY_X := [590.0, 690.0, 790.0, 890.0]
const GATHER_Y := 42.0
const CRAFT_Y := 262.0
const ROW := 38.0
const COMBAT_Y := 586.0

var player: Player
var _nodes: Array[Dictionary] = [] ## {pos, r, text}
var _hover := -1
var _font: Font


func _init() -> void:
	custom_minimum_size = Vector2(980, 620)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = ThemeDB.fallback_font


func refresh() -> void:
	for child in get_children():
		child.queue_free()
	_nodes.clear()
	if player == null:
		return
	# Icônes des métiers (objets du jeu)
	var rows := _rows()
	for row in rows:
		var icon := TextureRect.new()
		icon.texture = GameData.item_icon(Professions.LIST[row["id"]]["icon"])
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size = Vector2(26, 26)
		icon.position = Vector2(ICON_X - 13, row["y"] - 13)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
	# Compétences de la classe sur la branche Combat
	var kit := ClassData.kit(GameData.selected_hero)
	for i in 6:
		var skill: Dictionary = ClassData.SKILLS[kit["skills"][i]]
		var icon := SkillIcon.new()
		icon.size = Vector2(30, 30)
		icon.position = _combat_pos(i) - Vector2(15, 15)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.setup(skill["glyph"], skill["color"])
		icon.set_dimmed(player.level < ClassData.UNLOCK_LEVELS[i])
		add_child(icon)
	queue_redraw()


func _rows() -> Array:
	var rows := []
	for i in Professions.GATHER_ORDER.size():
		rows.append({"id": Professions.GATHER_ORDER[i], "y": GATHER_Y + i * ROW, "branch": 0})
	for i in Professions.CRAFT_ORDER.size():
		rows.append({"id": Professions.CRAFT_ORDER[i], "y": CRAFT_Y + i * ROW, "branch": 1})
	return rows


func _branch_pos(branch: int) -> Vector2:
	return [Vector2(BRANCH_X, GATHER_Y + 2 * ROW), Vector2(BRANCH_X, CRAFT_Y + 3.5 * ROW), Vector2(BRANCH_X, COMBAT_Y)][branch]


func _combat_pos(i: int) -> Vector2:
	return Vector2(ICON_X + 120 + i * 82, COMBAT_Y)


func _draw() -> void:
	if player == null:
		return
	_nodes.clear()
	var branch_names := ["Récolte", "Artisanat", "Combat"]
	var branch_colors := [Color(0.55, 0.85, 0.45), Color(1.0, 0.65, 0.35), Color(0.9, 0.35, 0.3)]
	# Liens racine -> branches
	for b in 3:
		_curve(ROOT, _branch_pos(b), GOLD.darkened(0.35), 3.0)
	var rows := _rows()
	for row in rows:
		var info: Dictionary = Professions.LIST[row["id"]]
		var lvl := player.profession_level(row["id"])
		var y: float = row["y"]
		var start := Vector2(ICON_X, y)
		_curve(_branch_pos(row["branch"]), start, branch_colors[row["branch"]].darkened(0.4), 2.0)
		# Ligne des maîtrises, remplie selon le niveau
		draw_line(Vector2(BAR_X + 200, y), Vector2(MASTERY_X[3], y), DIM, 3.0)
		for m in 4:
			var need: int = Professions.MASTERIES[m]["level"]
			var next_need: int = Professions.MASTERIES[m + 1]["level"] if m < 3 else Professions.MAX_LEVEL
			if lvl >= need and m < 3:
				var t := clampf(float(lvl - need) / float(next_need - need), 0.0, 1.0)
				draw_line(Vector2(MASTERY_X[m], y), Vector2(lerpf(MASTERY_X[m], MASTERY_X[m + 1], t), y), info["color"], 3.0)
		# Nœud du métier
		draw_circle(start, 17.0, Color(0.08, 0.065, 0.05))
		draw_arc(start, 17.0, 0, TAU, 28, info["color"], 2.0, true)
		_nodes.append({"pos": start, "r": 17.0, "text": _profession_text(row["id"])})
		# Nom, niveau, barre d'expérience
		draw_string(_font, Vector2(BAR_X, y - 3), info["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, TEXT)
		draw_string(_font, Vector2(BAR_X + 150, y - 3), "niv %d" % lvl, HORIZONTAL_ALIGNMENT_RIGHT, 40, 13, GOLD)
		var ratio := float(player.profession_xp(row["id"])) / float(Professions.xp_needed(lvl)) if lvl < Professions.MAX_LEVEL else 1.0
		draw_rect(Rect2(BAR_X, y + 4, 190, 5), Color(0.04, 0.035, 0.03))
		draw_rect(Rect2(BAR_X, y + 4, 190 * ratio, 5), info["color"].darkened(0.1))
		# Maîtrises
		for m in 4:
			var mastery: Dictionary = Professions.MASTERIES[m]
			var p := Vector2(MASTERY_X[m], y)
			var on: bool = lvl >= mastery["level"]
			draw_circle(p, 11.0, Color(0.08, 0.065, 0.05))
			if on:
				draw_circle(p, 8.0, info["color"])
				draw_circle(p + Vector2(-2.5, -2.5), 3.0, Color(1, 1, 1, 0.35))
			draw_arc(p, 11.0, 0, TAU, 24, GOLD if on else DIM, 2.0, true)
			_nodes.append({"pos": p, "r": 12.0, "text": "[font_size=18][color=#%s]%s %s[/color][/font_size]\n%s\n[color=#%s]%s niveau %d %s[/color]" % [
				info["color"].to_html(false), info["name"], mastery["name"].to_lower(), mastery["desc"],
				TEXT_DIM.to_html(false), info["name"], mastery["level"], "(débloquée)" if on else "requis"]})
	# Branche Combat : les compétences de la classe, débloquées avec le niveau du héros
	var kit := ClassData.kit(GameData.selected_hero)
	_curve(_branch_pos(2), Vector2(ICON_X, COMBAT_Y), branch_colors[2].darkened(0.4), 2.0)
	draw_circle(Vector2(ICON_X, COMBAT_Y), 17.0, Color(0.08, 0.065, 0.05))
	draw_arc(Vector2(ICON_X, COMBAT_Y), 17.0, 0, TAU, 28, branch_colors[2], 2.0, true)
	draw_string(_font, Vector2(ICON_X - 9, COMBAT_Y + 6), "⚔", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GOLD)
	_nodes.append({"pos": Vector2(ICON_X, COMBAT_Y), "r": 17.0, "text": _class_text()})
	draw_line(Vector2(ICON_X + 18, COMBAT_Y), _combat_pos(5), DIM, 3.0)
	for i in 6:
		var p := _combat_pos(i)
		var unlocked: bool = player.level >= ClassData.UNLOCK_LEVELS[i]
		if unlocked and i > 0:
			draw_line(_combat_pos(i - 1), p, branch_colors[2], 3.0)
		draw_rect(Rect2(p - Vector2(18, 18), Vector2(36, 36)), GOLD if unlocked else DIM, false, 2.0)
		var key: String = ClassData.SKILL_KEYS[i].to_upper()
		draw_string(_font, p + Vector2(-17, 33), "%s · niv %d" % [key, ClassData.UNLOCK_LEVELS[i]], HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			GOLD if unlocked else TEXT_DIM)
		var skill: Dictionary = ClassData.SKILLS[kit["skills"][i]]
		_nodes.append({"pos": p, "r": 18.0, "text": "[font_size=18][color=#%s]%s[/color][/font_size]  [color=#%s](%s)[/color]\n%s\n[color=#%s]Se débloque au niveau %d du héros%s[/color]" % [
			skill["color"].lightened(0.2).to_html(false), skill["name"], TEXT_DIM.to_html(false), key, skill["desc"],
			TEXT_DIM.to_html(false), ClassData.UNLOCK_LEVELS[i], " (débloquée)" if unlocked else ""]})
	# Branches et racine par-dessus les liens
	for b in 3:
		var p := _branch_pos(b)
		draw_circle(p, 24.0, Color(0.08, 0.065, 0.05))
		draw_circle(p, 18.0, branch_colors[b].darkened(0.45))
		draw_arc(p, 24.0, 0, TAU, 32, GOLD, 2.5, true)
		draw_string(_font, p + Vector2(-50, 42), branch_names[b], HORIZONTAL_ALIGNMENT_CENTER, 100, 14, GOLD)
	draw_circle(ROOT, 36.0, Color(0.08, 0.065, 0.05))
	draw_circle(ROOT, 29.0, Color(0.32, 0.2, 0.45))
	draw_arc(ROOT, 36.0, 0, TAU, 40, GOLD, 3.0, true)
	draw_string(_font, ROOT + Vector2(-36, 9), "%d" % player.level, HORIZONTAL_ALIGNMENT_CENTER, 72, 26, TEXT)
	draw_string(_font, ROOT + Vector2(-50, 56), "Aventurier", HORIZONTAL_ALIGNMENT_CENTER, 100, 14, GOLD)
	_nodes.append({"pos": ROOT, "r": 36.0, "text": "[font_size=18][color=#%s]%s[/color][/font_size]\n%s · niveau %d\nChaque métier progresse quand tu l'exerces : récolter, dépecer, fabriquer. Les maîtrises ouvrent les tiers 3 et 4." % [
		GOLD.to_html(false), GameData.player_name, GameData.hero_name(GameData.selected_hero), player.level]})


func _curve(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	var mid := (a.x + b.x) * 0.5
	for i in 17:
		var t := i / 16.0
		var p0 := a.lerp(Vector2(mid, a.y), t)
		var p1 := Vector2(mid, a.y).lerp(Vector2(mid, b.y), t)
		var p2 := Vector2(mid, b.y).lerp(b, t)
		points.append(p0.lerp(p1, t).lerp(p1.lerp(p2, t), t))
	draw_polyline(points, color, width, true)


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
	parts.append("Compétences débloquées avec le niveau du héros.")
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
