class_name ActionBar
extends Control
## Plaque de la barre d'action (bas de l'écran), dessinée par code :
## métal sombre à double liseré doré, partie centrale surélevée pour Q W E,
## filigrane gravé, gemmes séparatrices et barre d'expérience sertie sur le dessus.

const GOLD := Color(0.86, 0.70, 0.38)
const GOLD_LIGHT := Color(1.0, 0.88, 0.58)
const GOLD_DARK := Color(0.36, 0.26, 0.13)
const PLATE := Color(0.075, 0.068, 0.07, 0.97)
const PLATE_EDGE := Color(0.14, 0.12, 0.11, 0.97)

var center_width := 290.0 ## partie centrale surélevée
var raise := 16.0
var dividers: PackedFloat32Array = [] ## x des séparateurs (gemmes)
var xp_ratio := 0.0:
	set(value):
		xp_ratio = value
		queue_redraw()
var level := 1:
	set(value):
		level = value
		queue_redraw()


func _plate_points(inset: float) -> PackedVector2Array:
	var w := size.x
	var h := size.y
	var cx := w * 0.5
	var half := center_width * 0.5
	var top := raise + inset
	var mid := raise * 2.0 + 6.0 + inset
	return PackedVector2Array([
		Vector2(inset + 26, h), Vector2(inset, h - 22), Vector2(inset, mid + 14), Vector2(inset + 20, mid),
		Vector2(cx - half - 20, mid), Vector2(cx - half, top + 10), Vector2(cx - half + 14, top),
		Vector2(cx + half - 14, top), Vector2(cx + half, top + 10), Vector2(cx + half + 20, mid),
		Vector2(w - inset - 20, mid), Vector2(w - inset, mid + 14), Vector2(w - inset, h - 22), Vector2(w - inset - 26, h)])


func _draw() -> void:
	var w := size.x
	var h := size.y
	var outer := _plate_points(0.0)
	# Ombre portée
	var shadow := PackedVector2Array()
	for p in outer:
		shadow.append(p + Vector2(0, 4))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.45))
	draw_colored_polygon(outer, PLATE_EDGE)
	var inner := _plate_points(5.0)
	draw_colored_polygon(inner, PLATE)
	# Reflet du métal (bandeau supérieur plus clair)
	var cx := w * 0.5
	draw_rect(Rect2(Vector2(cx - center_width * 0.5 + 10, raise + 6), Vector2(center_width - 20, 3)), Color(1, 1, 1, 0.05))
	# Filigrane gravé : arabesques discrètes
	var y := h * 0.62
	var x := 40.0
	while x < w - 40.0:
		if absf(x - cx) > center_width * 0.5 + 10:
			draw_arc(Vector2(x, y), 9.0, PI * 0.15, PI * 0.85, 8, Color(1, 1, 1, 0.035), 1.5)
			draw_arc(Vector2(x + 14, y), 9.0, PI * 1.15, PI * 1.85, 8, Color(1, 1, 1, 0.035), 1.5)
		x += 28.0
	# Double liseré doré
	var line := outer.duplicate()
	line.append(outer[0])
	draw_polyline(line, Color(0, 0, 0, 0.9), 4.0, true)
	draw_polyline(line, GOLD_DARK, 3.0, true)
	draw_polyline(line, GOLD, 1.4, true)
	var line2 := inner.duplicate()
	line2.append(inner[0])
	draw_polyline(line2, Color(GOLD, 0.25), 1.0, true)
	# Séparateurs : filet vertical et gemme
	for dx in dividers:
		draw_line(Vector2(dx, raise * 2.0 + 18), Vector2(dx, h - 14), Color(0, 0, 0, 0.6), 3.0)
		draw_line(Vector2(dx + 1, raise * 2.0 + 18), Vector2(dx + 1, h - 14), Color(GOLD, 0.22), 1.0)
		_gem(Vector2(dx, h * 0.5 + 8), 4.5, Color(0.85, 0.3, 0.2))
	# Barre d'expérience sertie sur le dessus de la partie centrale
	var bar := Rect2(Vector2(cx - center_width * 0.5 + 18, raise - 3), Vector2(center_width - 36, 7))
	draw_rect(bar.grow(2), Color(0, 0, 0, 0.95))
	draw_rect(bar, Color(0.06, 0.04, 0.09))
	var fill := Rect2(bar.position, Vector2(bar.size.x * clampf(xp_ratio, 0.0, 1.0), bar.size.y))
	draw_rect(fill, Color(0.55, 0.32, 0.9))
	draw_rect(Rect2(fill.position, Vector2(fill.size.x, 2)), Color(0.85, 0.7, 1.0, 0.8))
	for i in range(1, 10):
		var tx := bar.position.x + bar.size.x * i / 10.0
		draw_line(Vector2(tx, bar.position.y), Vector2(tx, bar.end.y), Color(0, 0, 0, 0.7), 1.0)
	draw_rect(bar.grow(2), GOLD_DARK, false, 1.0)
	# Médaillon du niveau au centre
	var medal := Vector2(cx, raise - 1)
	draw_circle(medal, 17.0, Color(0, 0, 0, 0.9))
	draw_circle(medal, 15.5, GOLD_DARK)
	draw_circle(medal, 13.5, Color(0.1, 0.07, 0.12))
	draw_arc(medal, 14.5, 0, TAU, 32, GOLD, 1.5, true)
	var font := get_theme_default_font()
	var text := str(level)
	draw_string_outline(font, medal + Vector2(-20, 6), text, HORIZONTAL_ALIGNMENT_CENTER, 40, 16, 4, Color.BLACK)
	draw_string(font, medal + Vector2(-20, 6), text, HORIZONTAL_ALIGNMENT_CENTER, 40, 16, GOLD_LIGHT)
	# Bouts : petites volutes
	for side in [-1.0, 1.0]:
		var end := Vector2(cx + side * (center_width * 0.5 + 6), raise + 8)
		draw_arc(end + Vector2(side * 8, 0), 6.0, 0, TAU, 12, GOLD, 1.5, true)
		draw_circle(end + Vector2(side * 8, 0), 2.0, GOLD_LIGHT)


func _gem(c: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r - 2), c + Vector2(r + 2, 0), c + Vector2(0, r + 2), c + Vector2(-r - 2, 0)]), GOLD_DARK)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), color)
	draw_circle(c + Vector2(-1, -1.5), r * 0.35, Color(1, 1, 1, 0.6))
