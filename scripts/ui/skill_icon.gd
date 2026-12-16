class_name SkillIcon
extends Control
## Icône de compétence dessinée par code : fond coloré en dégradé et symbole (épée, tourbillon,
## bouclier, flocon...). Pas besoin d'image : chaque compétence a son « glyph » et sa couleur.

var glyph := "sword"
var color := Color(1.0, 0.7, 0.3)
var dimmed := false


func setup(new_glyph: String, new_color: Color) -> void:
	glyph = new_glyph
	color = new_color
	queue_redraw()


func set_dimmed(value: bool) -> void:
	if value != dimmed:
		dimmed = value
		queue_redraw()


func _draw() -> void:
	var s := size
	var c := s / 2.0
	var r := minf(s.x, s.y) / 2.0
	var base := color.darkened(0.55) if not dimmed else Color(0.18, 0.18, 0.2)
	# Fond : dégradé radial en cercles concentriques
	for i in 8:
		var k := 1.0 - i / 8.0
		draw_rect(Rect2(c - s * 0.5 * k, s * k), base.lerp(color.darkened(0.15) if not dimmed else Color(0.3, 0.3, 0.32), i / 8.0 * 0.8))
	var fg := Color(1.0, 0.98, 0.92) if not dimmed else Color(0.55, 0.55, 0.58)
	var accent := color.lightened(0.35) if not dimmed else Color(0.45, 0.45, 0.48)
	var w := maxf(2.0, r * 0.12)
	match glyph:
		"sword":
			draw_line(c + Vector2(-r * 0.45, r * 0.45), c + Vector2(r * 0.5, -r * 0.5), fg, w * 1.4)
			draw_line(c + Vector2(-r * 0.5, r * 0.1), c + Vector2(-r * 0.1, r * 0.5), accent, w * 1.2)
			draw_line(c + Vector2(-r * 0.62, r * 0.62), c + Vector2(-r * 0.42, r * 0.42), accent, w * 1.6)
		"dagger":
			for side in [-1.0, 1.0]:
				var o := Vector2(side * r * 0.18, 0)
				draw_line(c + o + Vector2(-side * r * 0.35, r * 0.5), c + o + Vector2(side * r * 0.35, -r * 0.5), fg, w)
		"whirl":
			for i in 3:
				var a := TAU / 3.0 * i
				draw_arc(c, r * (0.35 + 0.15 * i), a, a + PI * 1.1, 16, fg if i != 1 else accent, w)
		"heart":
			var pts := PackedVector2Array()
			for i in 24:
				var t := TAU * i / 24.0
				pts.append(c + Vector2(16 * pow(sin(t), 3), -(13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t))) * r * 0.035)
			draw_colored_polygon(pts, fg)
		"shield":
			var pts := PackedVector2Array([c + Vector2(-r * 0.5, -r * 0.5), c + Vector2(r * 0.5, -r * 0.5),
				c + Vector2(r * 0.45, r * 0.1), c + Vector2(0, r * 0.6), c + Vector2(-r * 0.45, r * 0.1)])
			draw_colored_polygon(pts, fg)
			draw_line(c + Vector2(0, -r * 0.4), c + Vector2(0, r * 0.45), accent.darkened(0.3), w)
		"wall":
			for row in 3:
				for col in 3:
					var x := -r * 0.55 + col * r * 0.38 + (r * 0.19 if row == 1 else 0.0)
					draw_rect(Rect2(c + Vector2(x, -r * 0.5 + row * r * 0.36), Vector2(r * 0.32, r * 0.28)), fg if (row + col) % 2 == 0 else accent)
		"dash", "leap", "back":
			var dir := -1.0 if glyph == "back" else 1.0
			for i in 3:
				var y := (i - 1) * r * 0.32
				draw_line(c + Vector2(-r * 0.55 * dir, y), c + Vector2(r * 0.2 * dir, y), accent if i != 1 else fg, w)
			draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.6 * dir, 0), c + Vector2(r * 0.15 * dir, -r * 0.35),
				c + Vector2(r * 0.15 * dir, r * 0.35)]), fg)
			if glyph == "leap":
				draw_arc(c + Vector2(0, r * 0.35), r * 0.5, PI * 1.1, PI * 1.9, 12, accent, w * 0.8)
		"fire":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.65), c + Vector2(r * 0.42, r * 0.05),
				c + Vector2(r * 0.3, r * 0.5), c + Vector2(-r * 0.3, r * 0.5), c + Vector2(-r * 0.42, r * 0.05)]), fg)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.15), c + Vector2(r * 0.2, r * 0.3),
				c + Vector2(-r * 0.2, r * 0.3)]), accent)
		"drop":
			draw_circle(c + Vector2(0, r * 0.15), r * 0.36, fg)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.62), c + Vector2(r * 0.32, r * 0.0),
				c + Vector2(-r * 0.32, r * 0.0)]), fg)
			draw_circle(c + Vector2(-r * 0.12, r * 0.1), r * 0.1, accent)
		"arrow", "arrows":
			var count := 3 if glyph == "arrows" else 1
			for i in count:
				var o := Vector2((i - (count - 1) / 2.0) * r * 0.32, 0)
				draw_line(c + o + Vector2(-r * 0.4, r * 0.5), c + o + Vector2(r * 0.35, -r * 0.45), fg, w)
				draw_colored_polygon(PackedVector2Array([c + o + Vector2(r * 0.5, -r * 0.6), c + o + Vector2(r * 0.15, -r * 0.45),
					c + o + Vector2(r * 0.38, -r * 0.22)]), accent)
		"snow", "nova":
			for i in 6:
				var a := TAU / 6.0 * i
				var tip := c + Vector2(cos(a), sin(a)) * r * 0.6
				draw_line(c, tip, fg, w)
				draw_line(c + Vector2(cos(a), sin(a)) * r * 0.35, c + Vector2(cos(a + 0.5), sin(a + 0.5)) * r * 0.48, fg, w * 0.7)
			if glyph == "nova":
				draw_arc(c, r * 0.75, 0, TAU, 32, accent, w * 0.8)
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI / 2 + TAU / 10.0 * i
				pts.append(c + Vector2(cos(a), sin(a)) * r * (0.65 if i % 2 == 0 else 0.28))
			draw_colored_polygon(pts, fg)
			draw_line(c + Vector2(r * 0.2, -r * 0.7), c + Vector2(-r * 0.1, -r * 0.1), accent, w)
		"sun":
			draw_circle(c, r * 0.3, fg)
			for i in 8:
				var a := TAU / 8.0 * i
				draw_line(c + Vector2(cos(a), sin(a)) * r * 0.42, c + Vector2(cos(a), sin(a)) * r * 0.66, accent, w)
		"cross":
			draw_rect(Rect2(c - Vector2(r * 0.14, r * 0.58), Vector2(r * 0.28, r * 1.16)), fg)
			draw_rect(Rect2(c - Vector2(r * 0.5, r * 0.3), Vector2(r * 1.0, r * 0.28)), fg)
		"wings":
			for side in [-1.0, 1.0]:
				for i in 3:
					draw_line(c + Vector2(side * r * 0.1, -r * 0.1 + i * r * 0.15),
						c + Vector2(side * r * (0.65 - i * 0.12), -r * (0.45 - i * 0.12)), fg if i == 0 else accent, w)
			draw_circle(c + Vector2(0, -r * 0.05), r * 0.14, fg)
		"bolt":
			draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.12, -r * 0.68), c + Vector2(-r * 0.38, r * 0.08),
				c + Vector2(-r * 0.04, r * 0.08), c + Vector2(-r * 0.16, r * 0.68), c + Vector2(r * 0.4, -r * 0.12),
				c + Vector2(r * 0.04, -r * 0.12)]), fg)
			draw_line(c + Vector2(-r * 0.62, -r * 0.4), c + Vector2(-r * 0.4, -r * 0.55), accent, w * 0.7)
			draw_line(c + Vector2(r * 0.45, r * 0.5), c + Vector2(r * 0.62, r * 0.3), accent, w * 0.7)
		"wind":
			for i in 3:
				var y := (i - 1) * r * 0.32
				var ln := r * (0.9 - 0.2 * absf(i - 1))
				draw_line(c + Vector2(-ln * 0.6, y), c + Vector2(ln * 0.35, y), fg if i == 1 else accent, w)
				draw_arc(c + Vector2(ln * 0.35, y - r * 0.12), r * 0.12, -PI * 0.5, PI * 0.9, 10, fg if i == 1 else accent, w)
		"leaf":
			var pts := PackedVector2Array()
			for i in 17:
				var t := i / 16.0
				var a := lerpf(0.0, TAU, t)
				pts.append(c + Vector2(sin(a) * r * 0.32 * (1.0 if a < PI else -1.0) * absf(sin(a * 0.5)) * 1.6, -cos(a * 0.5) * r * 0.62))
			draw_colored_polygon(pts, fg)
			draw_line(c + Vector2(0, -r * 0.55), c + Vector2(0, r * 0.7), accent.darkened(0.3), w * 0.8)
		"moon":
			draw_circle(c, r * 0.55, fg)
			draw_circle(c + Vector2(r * 0.25, -r * 0.18), r * 0.48, color.darkened(0.45) if not dimmed else Color(0.25, 0.25, 0.27))
			draw_circle(c + Vector2(r * 0.42, r * 0.38), r * 0.06, accent)
		"rock":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.6, r * 0.45), c + Vector2(-r * 0.42, -r * 0.2),
				c + Vector2(-r * 0.08, -r * 0.55), c + Vector2(r * 0.4, -r * 0.35), c + Vector2(r * 0.62, r * 0.45)]), fg)
			draw_line(c + Vector2(-r * 0.08, -r * 0.55), c + Vector2(r * 0.05, r * 0.45), accent.darkened(0.3), w * 0.7)
			draw_line(c + Vector2(-r * 0.42, -r * 0.2), c + Vector2(r * 0.05, r * 0.05), accent.darkened(0.3), w * 0.6)
		"wave":
			for i in 2:
				var y := (i - 0.5) * r * 0.45
				var pts := PackedVector2Array()
				for k in 13:
					var t := k / 12.0
					pts.append(c + Vector2(lerpf(-r * 0.65, r * 0.65, t), y + sin(t * TAU * 1.5) * r * 0.16))
				draw_polyline(pts, fg if i == 0 else accent, w)
		"roll":
			draw_arc(c, r * 0.45, -PI * 0.2, PI * 1.4, 20, fg, w)
			draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.55, -r * 0.15), c + Vector2(r * 0.2, -r * 0.35),
				c + Vector2(r * 0.55, -r * 0.55)]), fg)
	# Liseré intérieur
	draw_rect(Rect2(Vector2.ONE, s - Vector2.ONE * 2), Color(1, 1, 1, 0.12) if not dimmed else Color(0, 0, 0, 0.2), false, 1.0)
