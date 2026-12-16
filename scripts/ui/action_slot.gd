class_name ActionSlot
extends Control
## Emplacement de la barre d'action, dessiné par code façon jeux « triple A » :
## alvéole sombre, cadre doré biseauté, recharge en balayage circulaire avec le temps restant,
## pastille de touche en bas, éclat doré quand la compétence redevient prête.

signal pressed
signal alt_pressed ## clic droit sur l'emplacement (choix de la compétence)

const GOLD := Color(0.86, 0.70, 0.38)
const GOLD_LIGHT := Color(1.0, 0.88, 0.58)
const GOLD_DARK := Color(0.36, 0.26, 0.13)
const RECESS := Color(0.03, 0.028, 0.03)

var key_text := ""
var cooldown_ratio := 0.0 ## 1 = vient d'être lancée, 0 = prête
var cooldown_text := ""
var locked_text := "" ## « Nv 5 » si la compétence n'est pas encore débloquée
var cost_text := "" ## mana
var dimmed := false ## pas assez de mana
var accent := GOLD ## couleur de l'éclat (couleur de la compétence)
var big := false ## Q W E : cadre plus riche

var icon: Control ## SkillIcon ou TextureRect
var _overlay: Control
var _ready_flash := 0.0
var _hover := false
var _press := 0.0


static func make(slot_size: float, key: String, skill_icon := true) -> ActionSlot:
	var slot := ActionSlot.new()
	slot.custom_minimum_size = Vector2(slot_size, slot_size)
	slot.size = Vector2(slot_size, slot_size)
	slot.key_text = key
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	if skill_icon:
		slot.icon = SkillIcon.new()
	else:
		var tex := TextureRect.new()
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot.icon = tex
	slot.icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var inset := 5.0 if slot_size > 50 else 4.0
	slot.icon.offset_left = inset
	slot.icon.offset_top = inset
	slot.icon.offset_right = -inset
	slot.icon.offset_bottom = -inset
	slot.icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(slot.icon)
	slot._overlay = Control.new()
	slot._overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	slot._overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot._overlay.draw.connect(slot._draw_overlay)
	slot.add_child(slot._overlay)
	slot.mouse_entered.connect(func(): slot._hover = true)
	slot.mouse_exited.connect(func(): slot._hover = false)
	return slot


## Mise à jour à chaque image : déclenche l'éclat quand la recharge se termine.
func set_cooldown(ratio: float, text: String) -> void:
	if cooldown_ratio > 0.0 and ratio <= 0.0:
		_ready_flash = 1.0
	cooldown_ratio = ratio
	cooldown_text = text


## Petit enfoncement visuel quand la compétence est lancée.
func punch() -> void:
	_press = 1.0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			punch()
			pressed.emit()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			alt_pressed.emit()


func _process(delta: float) -> void:
	_ready_flash = maxf(0.0, _ready_flash - delta * 2.2)
	_press = maxf(0.0, _press - delta * 6.0)
	if icon is SkillIcon:
		(icon as SkillIcon).set_dimmed(dimmed or locked_text != "")
	elif icon:
		icon.modulate = Color(0.45, 0.45, 0.5) if dimmed else Color.WHITE
	icon.scale = Vector2.ONE * (1.0 - _press * 0.08)
	icon.pivot_offset = icon.size * 0.5
	_overlay.queue_redraw()
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	# Ombre portée et alvéole
	draw_rect(r.grow(3), Color(0, 0, 0, 0.55))
	draw_rect(r, RECESS)


func _draw_overlay() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var inner := r.grow(-4.0)
	var c := size * 0.5
	# Recharge : balayage circulaire assombri
	if locked_text != "":
		_overlay.draw_rect(inner, Color(0, 0, 0, 0.62))
	elif cooldown_ratio > 0.0:
		var pts := PackedVector2Array([c])
		var steps := 32
		var start := -PI / 2.0
		var sweep := TAU * cooldown_ratio
		var radius := size.x
		for i in steps + 1:
			var a := start + sweep * i / steps
			pts.append(c + Vector2(cos(a), sin(a)) * radius)
		var clipped := Geometry2D.intersect_polygons(pts, PackedVector2Array([inner.position,
			Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]))
		for poly in clipped:
			_overlay.draw_colored_polygon(poly, Color(0.02, 0.02, 0.04, 0.72))
		# aiguille lumineuse au bord du balayage
		var edge := start + sweep
		_overlay.draw_line(c, c + Vector2(cos(edge), sin(edge)) * size.x * 0.48, Color(GOLD_LIGHT, 0.5), 1.5)
	elif dimmed:
		_overlay.draw_rect(inner, Color(0.05, 0.1, 0.35, 0.35))
	# Lumière intérieure en haut (verre)
	_overlay.draw_rect(Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.32)), Color(1, 1, 1, 0.05))
	# Cadre biseauté : liseré sombre, or, filet clair
	var frame_col := GOLD.lerp(GOLD_LIGHT, 0.6) if _hover else GOLD
	_overlay.draw_rect(r.grow(-0.5), Color(0, 0, 0, 0.9), false, 1.0)
	_overlay.draw_rect(r.grow(-2.0), GOLD_DARK, false, 3.0)
	_overlay.draw_rect(r.grow(-2.0), frame_col, false, 1.5 if not big else 2.0)
	_overlay.draw_rect(inner.grow(0.5), Color(0, 0, 0, 0.85), false, 1.0)
	if big:
		# Coins ornés
		for corner in [Vector2(0, 0), Vector2(size.x, 0), Vector2(0, size.y), Vector2(size.x, size.y)]:
			var dir := Vector2(1 if corner.x == 0 else -1, 1 if corner.y == 0 else -1)
			_overlay.draw_colored_polygon(PackedVector2Array([corner, corner + Vector2(dir.x * 11, 0), corner + Vector2(0, dir.y * 11)]), frame_col)
			_overlay.draw_circle(corner + dir * 3.0, 1.6, GOLD_LIGHT)
	# Éclat quand la compétence est de nouveau prête
	if _ready_flash > 0.0:
		var glow := Color(accent.lerp(GOLD_LIGHT, 0.5), _ready_flash)
		_overlay.draw_rect(r.grow(-2.0 + (1.0 - _ready_flash) * 4.0), glow, false, 3.0)
		_overlay.draw_rect(inner, Color(1, 1, 1, _ready_flash * 0.25))
	if _hover:
		_overlay.draw_rect(inner, Color(1, 0.95, 0.8, 0.07))
	var font := get_theme_default_font()
	# Temps de recharge ou niveau requis, au centre
	var center_text := locked_text if locked_text != "" else cooldown_text
	if center_text != "":
		var fs := 13 if locked_text != "" else (22 if size.x > 50 else 17)
		var y := c.y + fs * 0.36
		_overlay.draw_string_outline(font, Vector2(0, y), center_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, 5, Color.BLACK)
		_overlay.draw_string(font, Vector2(0, y), center_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs,
			Color(0.95, 0.6, 0.5) if locked_text != "" else Color.WHITE)
	# Coût en mana (haut droite)
	if cost_text != "" and locked_text == "":
		_overlay.draw_string_outline(font, Vector2(0, 14), cost_text, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 5, 11, 4, Color.BLACK)
		_overlay.draw_string(font, Vector2(0, 14), cost_text, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 5, 11, Color(0.6, 0.75, 1.0))
	# Pastille de la touche, à cheval sur le bas du cadre
	if key_text != "":
		var fs := 11
		var w := maxf(18.0, font.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 10.0)
		var badge := Rect2(Vector2(c.x - w * 0.5, size.y - 9), Vector2(w, 16))
		_overlay.draw_rect(badge, Color(0.06, 0.05, 0.05))
		_overlay.draw_rect(badge, GOLD_DARK.lightened(0.15), false, 1.0)
		_overlay.draw_string(font, Vector2(badge.position.x, badge.position.y + 12), key_text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, GOLD_LIGHT)
