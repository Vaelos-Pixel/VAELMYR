class_name Sfx
extends RefCounted
## Raccourci pour jouer un bruitage depuis n'importe quel script (passe par l'autoload « Audio »).


static func play(sound: String, volume_db := 0.0) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var audio := tree.root.get_node_or_null("Audio")
	if audio:
		audio.play(sound, volume_db)
