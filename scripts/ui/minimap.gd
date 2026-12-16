class_name Minimap
extends Control
## Carte du monde dessinée par code, façon parchemin enneigé :
## zones teintées et leur tier, forêts et rochers (symboles), routes, lac, ville fortifiée avec ses ateliers,
## monstres proches, quêtes (« ! » « ? »), dépouilles à dépecer et le joueur (flèche + cône de vue).
## centered = true : petite carte ronde centrée sur le joueur (en haut à droite) ;
## centered = false : grande carte de tout le monde (touche M).

const WORLD_HALF := 90.0
const PAPER := Color(0.86, 0.88, 0.9)
const INK := Color(0.16, 0.13, 0.1)

var player: Player
var centered := true
var view_radius := 42.0 ## mètres visibles du centre au bord (petite carte)
var _timer := 0.0
var _features := [] ## [position 2D, famille] des ressources de la zone affichée
var _features_zone := ""


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.1
		queue_redraw()


func _area_origin() -> Vector2:
	if WorldMap.active == "town":
		return Vector2.ZERO
	if WorldMap.active == "island":
		return Vector2(Island.ORIGIN.x, Island.ORIGIN.z)
	return Vector2(WorldMap.ORIGIN.x, WorldMap.ORIGIN.z)


func _area_half() -> float:
	if WorldMap.active == "island":
		return 42.0
	return WORLD_HALF if WorldMap.active == "town" else WorldMap.ZONE_SIZE / 2.0 + 6.0


func _scale() -> float:
	return (size.x * 0.5) / (view_radius if centered else _area_half())


func _origin() -> Vector2:
	if centered and player:
		return Vector2(player.global_position.x, player.global_position.z)
	return _area_origin()


func to_map(p: Vector3) -> Vector2:
	return size * 0.5 + (Vector2(p.x, p.z) - _origin()) * _scale()


func _w(v: Vector2) -> Vector2:
	return size * 0.5 + (v - _origin()) * _scale()


func _gather_features() -> void:
	_features.clear()
	_features_zone = WorldMap.active
	for node in get_tree().get_nodes_in_group("resources"):
		if node is Node3D and is_instance_valid(node):
			_features.append([Vector2(node.global_position.x, node.global_position.z), str(node.get("family"))])


func _draw() -> void:
	if is_inside_tree() and _features_zone != WorldMap.active:
		_gather_features()
	var s := size
	var k := _scale()
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, s), PAPER)
	var here := WorldMap.zone(WorldMap.active)
	var o := _area_origin()
	if WorldMap.active == "town":
		_draw_town(k, font)
	elif WorldMap.active == "island":
		_draw_island(k, o)
	else:
		var half := WorldMap.ZONE_SIZE / 2.0
		var rect := Rect2(_w(o - Vector2(half, half)), Vector2(half * 2.0, half * 2.0) * k)
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.28, 0.36, 0.3)) # forêt hors de la zone
		draw_rect(rect, PAPER)
		draw_rect(rect, Color(here["color"], 0.22))
		draw_rect(rect, Color(INK, 0.5), false, 2.0)
		var zone_node: Zone = get_tree().current_scene.get("zone") if get_tree().current_scene else null
		if zone_node and zone_node.lake_center != Vector3.INF:
			var lake := to_map(zone_node.global_position + zone_node.lake_center)
			draw_circle(lake, (zone_node.lake_radius + 1.5) * k, Color(0.42, 0.62, 0.82))
			draw_circle(lake, zone_node.lake_radius * k, Color(0.55, 0.75, 0.92))
		if zone_node:
			for dir in zone_node.zone_exits:
				var d: Vector2i = WorldMap.DIRS[dir]
				var gate := _w(o + Vector2(d.x, d.y) * half)
				var mid := _w(o)
				draw_line(mid, gate, Color(0.55, 0.45, 0.35, 0.8), maxf(2.0, 1.6 * k))
				var target := WorldMap.zone(zone_node.zone_exits[dir])
				draw_circle(gate, 6.0, Color(target["color"]))
				draw_arc(gate, 6.0, 0, TAU, 16, INK, 1.5)
				if not centered:
					var lp := (gate - Vector2(d.x, d.y) * 26.0).clamp(Vector2(90, 40), size - Vector2(90, 30))
					_label(font, lp, "%s %s" % [target["name"], WorldMap.tier_text(target)], 13, INK, Color(1, 1, 1, 0.7))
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
				draw_circle(p, maxf(1.6, 0.5 * k), Color(0.25, 0.45, 0.75, 0.9))
			_:
				draw_circle(p, maxf(1.2, 0.4 * k), Color(0.7, 0.62, 0.35, 0.8))
	if not centered:
		_label(font, Vector2(s.x * 0.5, 18), "%s  %s" % [here["name"], WorldMap.tier_text(here)], 17, INK, Color(1, 1, 1, 0.8))
		_draw_world_inset(font)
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


func _draw_town(k: float, font: Font) -> void:
	var center := _w(Vector2.ZERO)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.28, 0.36, 0.3)) # forêt autour des remparts
	draw_circle(center, (GameData.HUB_RADIUS + 3.0) * k, PAPER)
	for dir in WorldMap.TOWN_GATES:
		var d: Vector2i = WorldMap.DIRS[dir]
		var dv := Vector2(d.x, d.y)
		var a := center + dv * GameData.HUB_RADIUS * k
		var b := center + dv * (GameData.HUB_RADIUS + 5.0) * k
		draw_line(a, b, Color(0.55, 0.45, 0.35, 0.9), maxf(2.0, 1.4 * k))
		var target := WorldMap.zone(WorldMap.cell_id(d))
		draw_circle(b, 6.0, Color(target["color"]))
		draw_arc(b, 6.0, 0, TAU, 16, INK, 1.5)
		if not centered:
			_label(font, b + dv * 26.0, "%s %s" % [target["name"], WorldMap.tier_text(target)], 13, INK, Color(1, 1, 1, 0.7))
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


func _draw_island(k: float, o: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.3, 0.52, 0.66))
	var level: int = player.island_level if player else 1
	var centre := _w(o)
	draw_line(centre, _w(o + Vector2(0, Island.DOCK_END)), Color(0.55, 0.42, 0.28), maxf(2.0, 2.6 * k))
	for i in clampi(level - 1, 0, Island.ISLETS.size()):
		var d: Vector2 = Island.ISLETS[i]["dir"]
		var c := _w(o + d * Island.ISLET_DIST)
		draw_line(centre, c, Color(0.55, 0.42, 0.28), maxf(2.0, 2.0 * k))
		draw_circle(c, (Island.ISLET_R + 0.6) * k, Color(0.82, 0.9, 0.95))
		draw_circle(c, Island.ISLET_R * k, Color(0.4, 0.62, 0.36))
	draw_circle(centre, (Island.MAIN_R + 0.8) * k, Color(0.82, 0.9, 0.95))
	draw_circle(centre, Island.MAIN_R * k, Color(0.4, 0.62, 0.36))
	var house := _w(o + Vector2(0, -7))
	draw_rect(Rect2(house - Vector2(3.2, 2.5) * k, Vector2(6.4, 5.0) * k), Color(0.62, 0.42, 0.3))


## Grande carte : la grille des 62 zones en bas à droite, la zone actuelle entourée.
func _draw_world_inset(font: Font) -> void:
	var cell := 22.0
	var w := (WorldMap.GRID_X * 2 + 1) * cell
	var h := (WorldMap.GRID_Y * 2 + 1) * cell
	var top_left := size - Vector2(w, h) - Vector2(12, 12)
	draw_rect(Rect2(top_left - Vector2(4, 4), Vector2(w, h) + Vector2(8, 8)), Color(0.1, 0.08, 0.06, 0.85))
	var here: Vector2i = WorldMap.zone(WorldMap.active).get("cell", Vector2i.ZERO)
	for y in range(-WorldMap.GRID_Y, WorldMap.GRID_Y + 1):
		for x in range(-WorldMap.GRID_X, WorldMap.GRID_X + 1):
			var info := WorldMap.zone(WorldMap.cell_id(Vector2i(x, y)))
			var r := Rect2(top_left + Vector2(x + WorldMap.GRID_X, y + WorldMap.GRID_Y) * cell, Vector2(cell - 2, cell - 2))
			draw_rect(r, Color(info["color"], 0.9))
			if Vector2i(x, y) == here:
				draw_rect(r.grow(1.5), Color.WHITE, false, 2.5)
			var t := WorldMap.tier_text(info)
			draw_string(font, r.position + Vector2(3, 14), t if t != "" else "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, INK)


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
