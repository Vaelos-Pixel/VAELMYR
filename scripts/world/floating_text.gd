class_name FloatingText
extends RefCounted
## Fait apparaître un texte (dégâts, butin...) qui monte puis disparaît.
## size : 1 = normal, plus grand pour les coups critiques.


## Chiffre de dégâts : jaillit, rebondit en arc sur le côté puis s'efface. Les critiques sont énormes et orange.
static func damage(origin: Node3D, amount: float, crit: bool) -> void:
	if origin == null or not origin.is_inside_tree() or not Settings.get_value("game/damage_numbers"):
		return
	var label := Label3D.new()
	label.text = ("%d" % roundi(amount)) + ("!" if crit else "")
	label.modulate = Color(1.0, 0.62, 0.12) if crit else Color(1.0, 0.95, 0.82)
	label.outline_modulate = Color(0.25, 0.05, 0.0, 0.95) if crit else Color(0, 0, 0, 0.85)
	label.font_size = 104 if crit else 64
	label.outline_size = 22 if crit else 14
	label.pixel_size = 0.006
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 10 if crit else 5
	origin.get_tree().current_scene.add_child(label)
	var side := randf_range(-1.0, 1.0)
	var start := origin.global_position + Vector3(side * 0.3, 2.0, 0.0)
	label.global_position = start
	label.scale = Vector3.ONE * (0.2 if crit else 0.4)
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "scale", Vector3.ONE * (1.35 if crit else 1.1), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_property(label, "scale", Vector3.ONE * (1.0 if crit else 0.85), 0.18)
	var drift := Vector3(side * 1.1, 0, 0)
	tween.parallel().tween_method(func(t: float):
		if is_instance_valid(label):
			label.global_position = start + drift * t + Vector3(0, sin(t * PI * 0.85) * 1.3, 0), 0.0, 1.0, 0.85)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.35).set_delay(0.55)
	tween.chain().tween_callback(label.queue_free)


static func spawn(origin: Node3D, text: String, color: Color = Color.WHITE, size := 1.0) -> void:
	if origin == null or not origin.is_inside_tree():
		return
	var label := Label3D.new()
	label.text = text
	label.modulate = color
	label.outline_modulate = Color(0, 0, 0, 0.8)
	label.font_size = int(64 * size)
	label.outline_size = int(12 * size)
	label.pixel_size = 0.006
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	origin.get_tree().current_scene.add_child(label)
	label.global_position = origin.global_position + Vector3(randf_range(-0.3, 0.3), 2.2, 0.0)
	var tween := label.create_tween()
	tween.set_parallel(true)
	if size > 1.2:
		label.scale = Vector3.ONE * 0.4
		tween.tween_property(label, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "position:y", label.position.y + 1.2, 0.9)
	tween.tween_property(label, "modulate:a", 0.0, 0.9).set_delay(0.3)
	tween.chain().tween_callback(label.queue_free)
