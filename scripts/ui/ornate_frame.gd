class_name OrnateFrame
extends Control
## Cadres en fer forgé sombre de la barre du bas, dessinés par code :
## - "orb" : anneau du globe, ailes de plumes sculptées sur le côté extérieur, socle,
##   et un arc de gemmes du côté du panneau (allumées par le bouclier) ;
## - "panel" : plaque des emplacements avec moulure, volutes et pilier à flèche.
## mirrored = true dessine la version de droite (le globe de mana et son panneau).

const IRON := Color(0.085, 0.08, 0.078)
const IRON_MID := Color(0.16, 0.15, 0.14)
const STEEL := Color(0.36, 0.34, 0.31)
const BRONZE := Color(0.62, 0.47, 0.26)
const BRONZE_DARK := Color(0.33, 0.24, 0.13)
const RECESS := Color(0.035, 0.032, 0.03, 0.96)
const GEM_ON := Color(0.38, 0.78, 1.0)
const GEM_OFF := Color(0.15, 0.25, 0.36)

## Rayon du globe et position de son centre dans le cadre (version de gauche).
const ORB_R := 80.0
const ORB_C := Vector2(140, 132)

var kind := "panel"
var mirrored := false
var gem_ratio := 0.0:
	set(value):
		if absf(value - gem_ratio) > 0.01:
			gem_ratio = value
			queue_redraw()


func _draw() -> void:
	if mirrored:
		draw_set_transform(Vector2(size.x, 0), 0.0, Vector2(-1, 1))
	if kind == "orb":
		_draw_orb()
	else:
		_draw_panel()


func _draw_orb() -> void:
	var c := ORB_C
	var r := ORB_R
	# Socle sous le globe
	var base_top := size.y - 22.0
	draw_colored_polygon(PackedVector2Array([Vector2(c.x - r - 34, size.y), Vector2(c.x - r - 14, base_top),
		Vector2(c.x + r + 22, base_top), Vector2(c.x + r + 44, size.y)]), IRON)
	draw_line(Vector2(c.x - r - 14, base_top), Vector2(c.x + r + 22, base_top), BRONZE_DARK, 3.0)
	draw_line(Vector2(c.x - r - 12, base_top + 1), Vector2(c.x + r + 20, base_top + 1), BRONZE, 1.0)
	# Ailes de plumes sculptées, du socle jusqu'au sommet (côté extérieur)
	for i in 9:
		var t := i / 8.0
		var angle := lerpf(PI * 0.86, PI * 1.56, t)
		var length := lerpf(34.0, 58.0, sin(t * PI)) + (6.0 if i % 2 == 0 else 0.0)
		_feather(c, angle, r + 6.0, length, lerpf(15.0, 11.0, t))
	# Petite couronne à pointes au sommet
	for k in [-1.0, 0.0, 1.0]:
		var a: float = -PI * 0.5 + k * 0.2
		var base := c + Vector2.from_angle(a) * (r + 10.0)
		var tip := c + Vector2.from_angle(a) * (r + (34.0 if k == 0.0 else 24.0))
		var side := Vector2.from_angle(a + PI * 0.5) * 6.0
		draw_colored_polygon(PackedVector2Array([base - side, tip, base + side]), IRON_MID)
		draw_polyline(PackedVector2Array([base - side, tip, base + side]), BRONZE_DARK, 1.5, true)
	draw_circle(c + Vector2(0, -(r + 14.0)), 5.0, BRONZE)
	draw_circle(c + Vector2(-1.5, -(r + 15.5)), 2.0, Color(1, 0.9, 0.7, 0.8))
	# Arc de gemmes du côté du panneau
	var first := -PI * 0.42
	var last := PI * 0.3
	draw_arc(c, r + 21.0, first - 0.06, last + 0.06, 32, IRON, 18.0, true)
	draw_arc(c, r + 30.0, first - 0.06, last + 0.06, 32, BRONZE_DARK, 2.0, true)
	var gems := 10
	for i in gems:
		var a := lerpf(first, last, (i + 0.5) / gems)
		var lit := (gems - 1 - i) < roundi(gem_ratio * gems)
		var dir := Vector2.from_angle(a)
		var tangent := Vector2.from_angle(a + PI * 0.5)
		var p := c + dir * (r + 21.0)
		var poly := PackedVector2Array([p - tangent * 6.5 - dir * 5.0, p + tangent * 6.5 - dir * 5.0,
			p + tangent * 5.5 + dir * 5.0, p - tangent * 5.5 + dir * 5.0])
		draw_colored_polygon(poly, GEM_ON if lit else GEM_OFF)
		if lit:
			draw_circle(p - tangent * 2.0 - dir * 1.5, 1.8, Color(1, 1, 1, 0.75))
	# Anneau du globe : fer épais, reflet, liseré de bronze
	draw_arc(c, r + 7.0, 0.0, TAU, 96, IRON, 16.0, true)
	draw_arc(c, r + 14.5, 0.0, TAU, 96, Color(0, 0, 0, 0.9), 2.0, true)
	draw_arc(c, r + 9.0, PI * 1.05, PI * 1.62, 32, STEEL, 2.0, true)
	draw_arc(c, r + 9.0, PI * 0.1, PI * 0.45, 24, Color(STEEL, 0.5), 1.5, true)
	draw_arc(c, r + 1.0, 0.0, TAU, 96, BRONZE, 2.5, true)
	draw_arc(c, r - 1.5, 0.0, TAU, 96, Color(0, 0, 0, 0.7), 2.0, true)
	# Rivets sur l'anneau
	for a: float in [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]:
		var p := c + Vector2.from_angle(a) * (r + 7.0)
		draw_circle(p, 3.2, BRONZE_DARK)
		draw_circle(p - Vector2(0.8, 0.8), 1.6, BRONZE)


## Une plume de métal : feuille effilée qui part de l'anneau vers l'extérieur.
func _feather(c: Vector2, angle: float, from_r: float, length: float, width: float) -> void:
	var dir := Vector2.from_angle(angle)
	var bend := Vector2.from_angle(angle - 0.35)
	var normal := Vector2.from_angle(angle + PI * 0.5)
	var base := c + dir * from_r
	var mid := base + dir * length * 0.55 + normal * width * 0.15
	var tip := base + bend * length
	var poly := PackedVector2Array([base - normal * width * 0.5, mid - normal * width * 0.45, tip,
		mid + normal * width * 0.5, base + normal * width * 0.5])
	draw_colored_polygon(poly, IRON_MID)
	var outline := poly.duplicate()
	outline.append(poly[0])
	draw_polyline(outline, Color(0, 0, 0, 0.85), 2.0, true)
	draw_line(base, tip.lerp(mid, 0.3), BRONZE_DARK, 1.5, true)
	draw_line(mid - normal * width * 0.4, tip, Color(STEEL, 0.6), 1.0, true)


func _draw_panel() -> void:
	var w := size.x
	var h := size.y
	var top := 26.0
	# Plaque
	var plate := PackedVector2Array([Vector2(0, top), Vector2(w - 46, top), Vector2(w - 32, 14), Vector2(w - 18, 14),
		Vector2(w - 18, h), Vector2(0, h)])
	draw_colored_polygon(plate, IRON)
	draw_rect(Rect2(0, top + 4, w - 18, 6), Color(IRON_MID, 0.8))
	# Moulure du haut
	var molding := PackedVector2Array([Vector2(0, top), Vector2(w - 46, top), Vector2(w - 32, 14), Vector2(w - 18, 14)])
	draw_polyline(molding, Color(0, 0, 0, 0.9), 7.0, true)
	draw_polyline(molding, BRONZE_DARK, 4.0, true)
	draw_polyline(molding, BRONZE, 1.3, true)
	# Volutes sur la moulure
	var x := 46.0
	while x < w - 70.0:
		_scroll(Vector2(x, top - 7), 1.0)
		_scroll(Vector2(x + 22, top - 7), -1.0)
		draw_circle(Vector2(x + 11, top - 3), 2.5, BRONZE)
		x += 78.0
	# Creux où se posent les emplacements
	var recess := Rect2(10, top + 10, w - 46, h - top - 16)
	draw_rect(recess, RECESS)
	draw_rect(recess, Color(0, 0, 0, 0.9), false, 3.0)
	draw_rect(recess.grow(2), BRONZE_DARK, false, 1.0)
	# Pilier à flèche du côté de l'écran
	var px := w - 18.0
	draw_rect(Rect2(px - 4, 0, 22, h), IRON)
	draw_rect(Rect2(px - 4, 0, 22, h), Color(0, 0, 0, 0.9), false, 2.0)
	draw_line(Vector2(px + 7, 6), Vector2(px + 7, h - 4), BRONZE_DARK, 2.0)
	var spire := PackedVector2Array([Vector2(px - 8, 2), Vector2(px + 7, -40), Vector2(px + 22, 2)])
	draw_colored_polygon(spire, IRON_MID)
	draw_polyline(PackedVector2Array([spire[0], spire[1], spire[2]]), BRONZE_DARK, 2.0, true)
	draw_line(Vector2(px + 7, -36), Vector2(px + 7, 0), Color(STEEL, 0.7), 1.0)
	draw_circle(Vector2(px + 7, -4), 6.0, BRONZE_DARK)
	draw_circle(Vector2(px + 6, -5), 3.0, BRONZE)
	for y: float in [h * 0.45, h * 0.78]:
		_scroll(Vector2(px - 10, y), 1.0)
	# Rivets
	for p: Vector2 in [Vector2(6, h - 6), Vector2(w * 0.5, h - 4), Vector2(px + 7, h * 0.3)]:
		draw_circle(p, 3.0, BRONZE_DARK)
		draw_circle(p - Vector2(0.7, 0.7), 1.4, BRONZE)


## Petite volute en bronze (spirale), orientée à gauche ou à droite.
func _scroll(at: Vector2, side: float) -> void:
	var points := PackedVector2Array()
	for i in 22:
		var t := i / 21.0
		var a := t * PI * 2.2
		var radius := lerpf(8.0, 1.5, t)
		points.append(at + Vector2(cos(a) * radius * side, sin(a) * radius * 0.8))
	draw_polyline(points, Color(0, 0, 0, 0.8), 3.0, true)
	draw_polyline(points, BRONZE, 1.4, true)
