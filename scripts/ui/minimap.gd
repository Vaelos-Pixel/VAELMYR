class_name Minimap
extends Control
## Petite carte du monde (en haut à droite) : les zones et leur tier, la ville, le lac,
## les chemins, les monstres proches (points rouges), les quêtes (« ! » « ? ») et le joueur (flèche).

const WORLD_HALF := 100.0

var player: Player
var _timer := 0.0


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.15
		queue_redraw()


func _to_map(p: Vector3) -> Vector2:
	return size / 2.0 + Vector2(p.x, p.z) / WORLD_HALF * (size.x / 2.0)


func _draw() -> void:
	var s := size
	var c := s / 2.0
	var k := s.x / 2.0 / WORLD_HALF
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.83, 0.87, 0.93))
	# Grandes zones : quatre quartiers au-delà de l'anneau T1
	var zones := [["pierregel", -45.0], ["lac", 45.0], ["murmures", 135.0], ["crocs", 225.0]]
	for entry in zones:
		var zone := GameData.zone_by_id(entry[0])
		var pts := PackedVector2Array([c])
		for i in 13:
			var a := deg_to_rad(entry[1] + 90.0 * i / 12.0)
			pts.append(c + Vector2(cos(a), sin(a)) * s.x * 0.75)
		draw_colored_polygon(pts, Color(zone["color"], 0.42))
	draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0), false)
	draw_circle(c, GameData.INNER_RING * k, Color(0.86, 0.92, 0.84))
	# Chemins
	for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + dir * GameData.HUB_RADIUS * k, c + dir * s.x * 0.5, Color(0.6, 0.55, 0.5, 0.8), 2.0)
	# Lac
	draw_circle(_to_map(Vector3(0, 0, 80)), 16.0 * k, Color(0.55, 0.75, 0.92))
	# Ville
	draw_circle(c, GameData.HUB_RADIUS * k, Color(0.55, 0.42, 0.3))
	draw_arc(c, GameData.HUB_RADIUS * k, 0, TAU, 24, Color(0.95, 0.8, 0.45), 1.5)
	# Noms des tiers
	var font := get_theme_default_font()
	for entry in [["T2", Vector3(75, 0, 0)], ["T3", Vector3(-75, 0, 0)], ["T4", Vector3(0, 0, -75)], ["T2-3", Vector3(0, 0, 58)]]:
		var text: String = entry[0]
		var pos := _to_map(entry[1])
		draw_string_outline(font, pos + Vector2(-10, 5), text, HORIZONTAL_ALIGNMENT_CENTER, 20, 12, 3, Color(0, 0, 0, 0.6))
		draw_string(font, pos + Vector2(-10, 5), text, HORIZONTAL_ALIGNMENT_CENTER, 20, 12, Color.WHITE)
	if player == null:
		return
	# Monstres proches
	for mob in get_tree().get_nodes_in_group("mobs"):
		if mob.is_dead() or mob.global_position.distance_to(player.global_position) > 45.0:
			continue
		draw_circle(_to_map(mob.global_position), 2.5 if mob.tier < 3 else 3.5, Color(0.9, 0.2, 0.15) if mob.is_in_combat() else Color(0.75, 0.3, 0.25, 0.85))
	# Quêtes chez les habitants
	for npc in get_tree().get_nodes_in_group("npcs"):
		var mark: String = player.npc_marker(npc.npc_name)
		if mark != "":
			var pos := _to_map(npc.global_position)
			draw_string_outline(font, pos + Vector2(-4, 5), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, Color(0, 0, 0))
			draw_string(font, pos + Vector2(-4, 5), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.82, 0.25))
	# Joueur : flèche dans la direction où il regarde
	var p := _to_map(player.global_position)
	var forward := -player.model.global_basis.z
	var f := Vector2(forward.x, forward.z).normalized()
	if f.length() < 0.1:
		f = Vector2.UP
	var side := Vector2(-f.y, f.x)
	var arrow := PackedVector2Array([p + f * 8.0, p - f * 5.0 + side * 5.0, p - f * 2.5, p - f * 5.0 - side * 5.0])
	draw_colored_polygon(arrow, Color(0.1, 0.08, 0.05))
	draw_colored_polygon(PackedVector2Array([p + f * 6.0, p - f * 3.5 + side * 3.5, p - f * 1.5, p - f * 3.5 - side * 3.5]), Color(1.0, 0.92, 0.6))
	# Nord
	draw_string_outline(font, Vector2(c.x - 4, 13), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0))
	draw_string(font, Vector2(c.x - 4, 13), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
