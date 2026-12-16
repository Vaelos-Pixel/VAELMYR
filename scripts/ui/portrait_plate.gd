class_name PortraitPlate
extends Control
## Cadre du personnage en haut à gauche, dessiné par code :
## plaque sombre biseautée avec liseré de bronze, médaillon rond (buste 3D du héros dedans),
## anneau d'expérience autour du médaillon, et blason du niveau en bas du médaillon.

const BRONZE := Color(0.72, 0.55, 0.3)
const BRONZE_DARK := Color(0.33, 0.24, 0.13)
const IRON := Color(0.07, 0.062, 0.058, 0.94)
const MEDAL_R := 46.0
const MEDAL_C := Vector2(58, 58)

var accent := Color(0.55, 0.4, 0.9) ## couleur de la classe
var xp_ratio := 0.0:
	set(v):
		xp_ratio = v
		queue_redraw()
var vip_level := 0:
	set(v):
		vip_level = v
		queue_redraw()
var vip_color := Color.WHITE


func _draw() -> void:
	var w := size.x
	var h := size.y
	# Plaque : biseau à droite, ombre portée
	var plate := PackedVector2Array([Vector2(40, 14), Vector2(w - 26, 14), Vector2(w, 40), Vector2(w - 18, h - 8),
		Vector2(40, h - 8)])
	var shadow := PackedVector2Array()
	for p in plate:
		shadow.append(p + Vector2(3, 5))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.45))
	draw_colored_polygon(plate, IRON)
	# Dégradé de la couleur de classe le long de la plaque
	var band := PackedVector2Array([Vector2(40, 14), Vector2(w * 0.75, 14), Vector2(w * 0.55, h - 8), Vector2(40, h - 8)])
	var cols := PackedColorArray([Color(accent, 0.28), Color(accent, 0.0), Color(accent, 0.0), Color(accent, 0.18)])
	draw_polygon(band, cols)
	var closed := plate.duplicate()
	closed.append(plate[0])
	draw_polyline(closed, BRONZE_DARK, 4.0, true)
	draw_polyline(closed, BRONZE, 1.5, true)
	# Filet doré sous le nom
	draw_line(Vector2(118, 46), Vector2(w - 40, 46), Color(BRONZE, 0.55), 1.0, true)
	draw_circle(Vector2(w - 36, 46), 2.5, BRONZE)
	# Médaillon : anneau de bronze, fond sombre, anneau d'expérience
	draw_circle(MEDAL_C + Vector2(2, 4), MEDAL_R + 10, Color(0, 0, 0, 0.5))
	draw_circle(MEDAL_C, MEDAL_R + 9, BRONZE_DARK)
	draw_circle(MEDAL_C, MEDAL_R + 7, Color(0.1, 0.085, 0.07))
	draw_arc(MEDAL_C, MEDAL_R + 4.5, -PI / 2, -PI / 2 + TAU, 64, Color(0.2, 0.16, 0.24), 4.0, true)
	if xp_ratio > 0.0:
		draw_arc(MEDAL_C, MEDAL_R + 4.5, -PI / 2, -PI / 2 + TAU * clampf(xp_ratio, 0.0, 1.0), 64,
			Color(0.72, 0.52, 1.0), 4.0, true)
	draw_arc(MEDAL_C, MEDAL_R + 9, 0, TAU, 64, BRONZE, 2.0, true)
	draw_arc(MEDAL_C, MEDAL_R + 1, 0, TAU, 64, BRONZE, 1.5, true)
	draw_circle(MEDAL_C, MEDAL_R, Color(accent.darkened(0.7), 1.0))
	# Petits rivets autour du médaillon
	for k in 8:
		var a := k / 8.0 * TAU + PI / 8
		draw_circle(MEDAL_C + Vector2(cos(a), sin(a)) * (MEDAL_R + 9), 2.2, BRONZE.lightened(0.2))
	# Blason du niveau (écu sous le médaillon)
	var c := MEDAL_C + Vector2(0, MEDAL_R + 6)
	var shield := PackedVector2Array([c + Vector2(-17, -12), c + Vector2(17, -12), c + Vector2(17, 4), c + Vector2(0, 16),
		c + Vector2(-17, 4)])
	draw_colored_polygon(shield, Color(0.13, 0.1, 0.08))
	var sc := shield.duplicate()
	sc.append(shield[0])
	draw_polyline(sc, BRONZE, 2.0, true)
	# Badge VIP
	if vip_level > 0:
		var vc := Vector2(MEDAL_C.x + MEDAL_R - 2, MEDAL_C.y - MEDAL_R + 4)
		draw_circle(vc, 13, Color(0.08, 0.07, 0.06))
		draw_arc(vc, 13, 0, TAU, 32, vip_color, 2.0, true)
