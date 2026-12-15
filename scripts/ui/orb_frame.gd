class_name OrbFrame
extends Control
## Anneau ciselé autour d'un globe (vie ou mana) : métal sombre, double liseré doré,
## runes gravées, couronne au sommet et arc de gemmes (bouclier) côté intérieur.

const GOLD := Color(0.86, 0.70, 0.38)
const GOLD_LIGHT := Color(1.0, 0.88, 0.58)
const GOLD_DARK := Color(0.36, 0.26, 0.13)
const METAL := Color(0.09, 0.083, 0.085)

var radius := 74.0
var right := false
var accent := Color(0.95, 0.2, 0.15)
var gem_ratio := 0.0:
	set(value):
		if absf(value - gem_ratio) > 0.01:
			gem_ratio = value
			queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := radius
	draw_circle(c + Vector2(0, 4), r + 17, Color(0, 0, 0, 0.45))
	# Anneau de métal
	draw_arc(c, r + 8, 0, TAU, 64, METAL, 16.0, true)
	draw_arc(c, r + 16, 0, TAU, 64, Color(0, 0, 0, 0.9), 2.0, true)
	draw_arc(c, r + 15, 0, TAU, 64, GOLD_DARK, 2.5, true)
	draw_arc(c, r + 14.5, 0, TAU, 64, GOLD, 1.2, true)
	draw_arc(c, r + 1, 0, TAU, 64, GOLD_DARK, 3.0, true)
	draw_arc(c, r + 1.5, 0, TAU, 64, GOLD, 1.2, true)
	# Runes gravées (petits traits) sur l'anneau
	for i in 24:
		var a := TAU * i / 24.0
		var dir := Vector2.from_angle(a)
		var len := 4.0 if i % 3 == 0 else 2.0
		draw_line(c + dir * (r + 8 - len), c + dir * (r + 8 + len), Color(accent, 0.35) if i % 3 == 0 else Color(1, 1, 1, 0.08), 1.5)
	# Couronne au sommet
	var top := c + Vector2(0, -r - 14)
	draw_colored_polygon(PackedVector2Array([top + Vector2(-18, 6), top + Vector2(-8, -6), top + Vector2(0, -16), top + Vector2(8, -6), top + Vector2(18, 6)]), METAL)
	draw_polyline(PackedVector2Array([top + Vector2(-18, 6), top + Vector2(-8, -6), top + Vector2(0, -16), top + Vector2(8, -6), top + Vector2(18, 6)]), GOLD, 1.5, true)
	draw_circle(top + Vector2(0, -4), 4.5, accent.darkened(0.2))
	draw_circle(top + Vector2(-1, -5.5), 1.6, Color(1, 1, 1, 0.7))
	# Arc de gemmes côté barre (bouclier)
	var side := 1.0 if not right else -1.0
	var count := 7
	for i in count:
		var t := (i + 0.5) / count
		var a := lerpf(-0.75, 0.75, t) + (0.0 if side > 0 else PI)
		var p := c + Vector2.from_angle(a) * (r + 8)
		var on := t <= gem_ratio + 0.001 and gem_ratio > 0.0
		draw_circle(p, 4.6, Color(0, 0, 0, 0.9))
		draw_circle(p, 3.6, Color(0.38, 0.78, 1.0) if on else Color(0.13, 0.17, 0.24))
		if on:
			draw_circle(p, 7.0, Color(0.4, 0.8, 1.0, 0.18))
