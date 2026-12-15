class_name HudFrame
extends Control
## Cadre de la barre centrale, dessiné par code : plaque de métal sombre aux bords dorés,
## coins biseautés et rivets. Les globes de vie et de mana viennent se poser à ses deux bouts.

const GOLD := Color(0.86, 0.70, 0.38)
const GOLD_DARK := Color(0.42, 0.31, 0.16)
const PLATE := Color(0.10, 0.085, 0.072, 0.97)
const PLATE_LIGHT := Color(0.17, 0.14, 0.11, 0.97)



func _draw() -> void:
	var w := size.x
	var h := size.y
	var bevel := 18.0
	# Plaque principale à bords biseautés
	var plate := PackedVector2Array([
		Vector2(bevel, 0), Vector2(w - bevel, 0), Vector2(w, bevel), Vector2(w, h), Vector2(0, h), Vector2(0, bevel)])
	draw_colored_polygon(plate, PLATE)
	# Bandeau plus clair en haut (relief)
	draw_colored_polygon(PackedVector2Array([Vector2(bevel, 3), Vector2(w - bevel, 3), Vector2(w - 6, bevel * 0.7),
		Vector2(6, bevel * 0.7)]), PLATE_LIGHT)
	# Motif discret : losanges gravés
	var step := 34.0
	var x := step
	while x < w - step * 0.5:
		var cy := h * 0.58
		draw_colored_polygon(PackedVector2Array([Vector2(x, cy - 5), Vector2(x + 5, cy), Vector2(x, cy + 5), Vector2(x - 5, cy)]),
			Color(1, 1, 1, 0.025))
		x += step
	# Bordure dorée double
	var outline := plate.duplicate()
	outline.append(plate[0])
	draw_polyline(outline, GOLD_DARK, 5.0, true)
	draw_polyline(outline, GOLD, 2.0, true)
	draw_line(Vector2(bevel + 6, 8), Vector2(w - bevel - 6, 8), Color(GOLD, 0.35), 1.0)
	# Rivets
	for p in [Vector2(bevel + 10, h - 12), Vector2(w - bevel - 10, h - 12), Vector2(w * 0.5, 14)]:
		draw_circle(p, 4.0, GOLD_DARK)
		draw_circle(p - Vector2(1, 1), 2.2, GOLD)
	# Emblème central : petit losange doré au sommet
	var top := Vector2(w * 0.5, 0)
	draw_colored_polygon(PackedVector2Array([top + Vector2(0, -12), top + Vector2(14, 0), top + Vector2(0, 12), top + Vector2(-14, 0)]), GOLD_DARK)
	draw_colored_polygon(PackedVector2Array([top + Vector2(0, -8), top + Vector2(9, 0), top + Vector2(0, 8), top + Vector2(-9, 0)]), GOLD)
