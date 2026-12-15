class_name Minimap
extends Control
## Carte du monde dessinée par code, façon parchemin enneigé :
## zones teintées et leur tier, forêts et rochers (symboles), routes, lac, ville fortifiée avec ses ateliers,
## monstres proches, quêtes (« ! » « ? »), dépouilles à dépecer et le joueur (flèche + cône de vue).
## centered = true : petite carte ronde centrée sur le joueur (en haut à droite) ;
## centered = false : grande carte de tout le monde (touche M).

const WORLD_HALF := 100.0
const PAPER := Color(0.86, 0.88, 0.9)
const INK := Color(0.16, 0.13, 0.1)

var player: Player
var centered := true
var view_radius := 42.0 ## mètres visibles du centre au bord (petite carte)
var _timer := 0.0
var _features := [] ## [position 2D, famille] des ressources (calculé une fois)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.1
		queue_redraw()


func _scale() -> float:
	return (size.x * 0.5) / (view_radius if centered else WORLD_HALF)


func _origin() -> Vector2:
	if centered and player:
		return Vector2(player.global_position.x, player.global_position.z)
	return Vector2.ZERO


func to_map(p: Vector3) -> Vector2:
	return size * 0.5 + (Vector2(p.x, p.z) - _origin()) * _scale()


func _w(v: Vector2) -> Vector2:
	return size * 0.5 + (v - _origin()) * _scale()


func _gather_features() -> void:
	_features.clear()
	for node in get_tree().get_nodes_in_group("resources"):
		if node is Node3D:
			_features.append([Vector2(node.global_position.x, node.global_position.z), str(node.get("family"))])


func _draw() -> void:
	if _features.is_empty() and is_inside_tree():
		_gather_features()
	var s := size
	var k := _scale()
	draw_rect(Rect2(Vector2.ZERO, s), PAPER)
	var center := _w(Vector2.ZERO)
	# Grandes zones : quatre quartiers au-delà de l'anneau T1
	for entry in [["pierregel", -45.0], ["lac", 45.0], ["murmures", 135.0], ["crocs", 225.0]]:
		var zone := GameData.zone_by_id(entry[0])
		var pts := PackedVector2Array()
		for i in 25:
			var a := deg_to_rad(entry[1] + 90.0 * i / 24.0)
			pts.append(center + Vector2(cos(a), sin(a)) * GameData.INNER_RING * k)
		for i in 25:
			var a := deg_to_rad(entry[1] + 90.0 - 90.0 * i / 24.0)
			pts.append(center + Vector2(cos(a), sin(a)) * WORLD_HALF * 1.6 * k)
		draw_colored_polygon(pts, Color(zone["color"], 0.38))
	# Anneau T1 (Bois de Givrebranche)
	draw_circle(center, GameData.INNER_RING * k, Color(0.8, 0.9, 0.8, 0.7))
	draw_arc(center, GameData.INNER_RING * k, 0, TAU, 64, Color(INK, 0.25), 1.5, true)
	# Frontières entre les grandes zones
	for a: float in [-45.0, 45.0, 135.0, 225.0]:
		var dir := Vector2.from_angle(deg_to_rad(a))
		_dashed(center + dir * GameData.INNER_RING * k, center + dir * WORLD_HALF * 1.5 * k, Color(INK, 0.25))
	# Lac
	var lake := _w(Vector2(0, 80))
	draw_circle(lake, 17.0 * k, Color(0.42, 0.62, 0.82))
	draw_circle(lake, 15.0 * k, Color(0.55, 0.75, 0.92))
	draw_arc(lake, 12.0 * k, PI * 1.1, PI * 1.6, 12, Color(1, 1, 1, 0.5), 1.5)
	# Forêts, rochers, champs : petits symboles
	for f in _features:
		var p := _w(f[0])
		if p.x < -6 or p.y < -6 or p.x > s.x + 6 or p.y > s.y + 6:
			continue
		match f[1]:
			"wood":
				var r := maxf(2.2, 0.9 * k)
				draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r * 1.4), p + Vector2(r, r * 0.6), p + Vector2(-r, r * 0.6)]), Color(0.22, 0.42, 0.3, 0.85))
			"stone":
				draw_circle(p, maxf(1.6, 0.6 * k), Color(0.45, 0.43, 0.42, 0.9))
			"fish":
				pass
			_:
				draw_circle(p, maxf(1.2, 0.4 * k), Color(0.7, 0.62, 0.35, 0.8))
	# Routes depuis les portes de la ville
	for dir: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var a := center + dir * GameData.HUB_RADIUS * k
		var b := center + dir * WORLD_HALF * 1.5 * k
		draw_line(a, b, Color(0.55, 0.45, 0.35, 0.9), maxf(2.0, 1.4 * k))
		draw_line(a, b, Color(0.78, 0.7, 0.58, 0.9), maxf(1.0, 0.7 * k))
	# Ville fortifiée
	var town_r := GameData.HUB_RADIUS * k
	draw_circle(center, town_r, Color(0.66, 0.56, 0.44))
	draw_circle(center, town_r * 0.55, Color(0.76, 0.68, 0.56))
	draw_arc(center, town_r, 0, TAU, 48, INK.lightened(0.15), maxf(2.0, 0.5 * k), true)
	for i in 12:
		var a := TAU * i / 12.0
		draw_circle(center + Vector2.from_angle(a) * town_r, maxf(1.5, 0.45 * k), INK.lightened(0.2))
	if k > 2.0:
		for station in get_tree().get_nodes_in_group("crafting_stations"):
			var sp := to_map(station.global_position)
			draw_rect(Rect2(sp - Vector2(3, 3), Vector2(6, 6)), Color(0.45, 0.3, 0.18))
	var font := get_theme_default_font()
	# Noms (grande carte) ou tiers (petite carte)
	if not centered:
		for zone_entry in [["pierregel", Vector3(78, 0, -10)], ["lac", Vector3(0, 0, 62)], ["murmures", Vector3(-78, 0, 6)],
				["crocs", Vector3(0, 0, -78)], ["givrebranche", Vector3(36, 0, 30)], ["town", Vector3(0, 0, -26)]]:
			var zone := GameData.zone_by_id(zone_entry[0])
			var pos := to_map(zone_entry[1])
			var title: String = zone["name"]
			var tier_text := "" if zone["tier"] == 0 else ("T%d" % zone["tier"] if zone["id"] != "lac" else "T2-T3")
			_label(font, pos, title, 15, INK, Color(1, 1, 1, 0.7))
			if tier_text != "":
				_label(font, pos + Vector2(0, 16), tier_text, 12, Color(0.35, 0.25, 0.1), Color(1, 1, 1, 0.6))
	else:
		for entry in [["T2", Vector3(75, 0, 0)], ["T3", Vector3(-75, 0, 0)], ["T4", Vector3(0, 0, -75)], ["T2-3", Vector3(0, 0, 58)]]:
			_label(font, to_map(entry[1]), entry[0], 12, Color.WHITE, Color(0, 0, 0, 0.6))
	if player == null:
		return
	var range_m := 45.0 if centered else 70.0
	# Dépouilles à dépecer
	for carcass in get_tree().get_nodes_in_group("carcasses"):
		var cp := to_map(carcass.global_position)
		draw_line(cp + Vector2(-3, -3), cp + Vector2(3, 3), Color(0.55, 0.3, 0.15), 2.0)
		draw_line(cp + Vector2(-3, 3), cp + Vector2(3, -3), Color(0.55, 0.3, 0.15), 2.0)
	# Monstres proches (points rouges cerclés, plus gros pour les tiers élevés et les boss)
	for mob in get_tree().get_nodes_in_group("mobs"):
		if mob.is_dead() or mob.global_position.distance_to(player.global_position) > range_m:
			continue
		var mp := to_map(mob.global_position)
		var r := 2.6 if mob.tier < 3 else 3.6
		if mob.is_boss():
			r = 5.0
		draw_circle(mp, r + 1.2, Color(0.1, 0.0, 0.0, 0.8))
		draw_circle(mp, r, Color(0.95, 0.2, 0.15) if mob.is_in_combat() else Color(0.8, 0.32, 0.25))
	# Quêtes chez les habitants
	for npc in get_tree().get_nodes_in_group("npcs"):
		var mark: String = player.npc_marker(npc.npc_name)
		var np := to_map(npc.global_position)
		if mark != "":
			draw_circle(np, 6.5, Color(0.1, 0.07, 0.03, 0.85))
			draw_string(font, np + Vector2(-3, 5), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.82, 0.25))
		elif k > 2.0:
			draw_circle(np, 2.0, Color(0.95, 0.85, 0.5))
	# Joueur : cône de vue, puis flèche
	var p := to_map(player.global_position)
	var forward := -player.model.global_basis.z
	var f := Vector2(forward.x, forward.z).normalized()
	if f.length() < 0.1:
		f = Vector2.UP
	var cone := PackedVector2Array([p])
	for i in 9:
		cone.append(p + f.rotated(lerpf(-0.5, 0.5, i / 8.0)) * 34.0)
	draw_colored_polygon(cone, Color(1.0, 0.95, 0.7, 0.18))
	var side := Vector2(-f.y, f.x)
	var arrow := PackedVector2Array([p + f * 10.0, p - f * 6.0 + side * 6.5, p - f * 3.0, p - f * 6.0 - side * 6.5])
	draw_colored_polygon(arrow, INK)
	draw_colored_polygon(PackedVector2Array([p + f * 7.5, p - f * 4.0 + side * 4.5, p - f * 1.8, p - f * 4.0 - side * 4.5]), Color(1.0, 0.92, 0.55))


func _label(font: Font, pos: Vector2, text: String, size_px: int, color: Color, outline: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	draw_string_outline(font, pos + Vector2(-w * 0.5, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 4, outline)
	draw_string(font, pos + Vector2(-w * 0.5, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)


func _dashed(a: Vector2, b: Vector2, color: Color) -> void:
	var length := a.distance_to(b)
	var dir := (b - a) / maxf(0.001, length)
	var t := 0.0
	while t < length:
		draw_line(a + dir * t, a + dir * minf(t + 6.0, length), color, 1.2)
		t += 11.0
