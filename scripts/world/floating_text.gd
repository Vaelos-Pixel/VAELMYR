class_name FloatingText
extends RefCounted
## Fait apparaître un texte (dégâts, butin...) qui monte puis disparaît.
## size : 1 = normal, plus grand pour les coups critiques.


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
