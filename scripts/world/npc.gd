class_name Npc
extends StaticBody3D
## Habitant de la ville. On clique dessus pour lui parler.
## L'artisan ouvre la fenêtre d'artisanat (il compte comme un poste de fabrication).

@export var npc_id := "artisan"
@export var display_name := "Artisan"
@export var title := ""
@export var lines: PackedStringArray = []
@export var interact_range := 2.2

var anim: AnimationPlayer
var _line := 0
var _look_target: Node3D
var _base_yaw := 0.0
var _marker: Label3D ## « ! » au-dessus de l'artisan quand une arme de quête attend d'être forgée


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.9
	shape.shape = capsule
	shape.position.y = 0.95
	add_child(shape)
	var scene := load("res://assets/models/npcs/%s.glb" % npc_id) as PackedScene
	if scene:
		var model: Node3D = scene.instantiate()
		model.name = "Model"
		add_child(model)
		anim = model.find_child("AnimationPlayer", true, false)
		if anim and anim.has_animation("idle"):
			anim.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
			anim.play("idle")
			anim.seek(randf() * 2.0)
	var label := Label3D.new()
	label.text = display_name if title == "" else "%s\n<%s>" % [display_name, title]
	label.position.y = 2.35
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 40
	label.pixel_size = 0.006
	label.outline_size = 10
	label.modulate = Color(1.0, 0.88, 0.45) if npc_id == "artisan" else Color(0.92, 0.95, 1.0)
	label.no_depth_test = true
	add_child(label)
	_base_yaw = rotation.y
	if npc_id == "artisan":
		add_to_group("crafting_stations")
		_marker = Label3D.new()
		_marker.text = "!"
		_marker.font_size = 96
		_marker.pixel_size = 0.008
		_marker.outline_size = 18
		_marker.modulate = Color(1.0, 0.82, 0.25)
		_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_marker.no_depth_test = true
		_marker.position.y = 2.95
		add_child(_marker)


func talk(player: Node) -> void:
	_look_target = player
	if npc_id == "artisan":
		if player.quest_status().get("type", "") == "craft":
			player.message.emit("%s : « Tu as tout ? Montre-moi ça, je vais forger ton arme ! »" % display_name)
			player.station_opened.emit(self)
			return
		player.message.emit("%s : « Montre-moi ce que tu as, je vais t'apprendre à le travailler. »" % display_name)
		player.station_opened.emit(self)
		return
	if lines.is_empty():
		return
	player.message.emit("%s : « %s »" % [display_name, lines[_line % lines.size()]])
	_line += 1


func _process(delta: float) -> void:
	# Se tourne vers le joueur quand il est proche, puis reprend sa position.
	var yaw := _base_yaw
	if is_instance_valid(_look_target):
		var d := _look_target.global_position - global_position
		if Vector2(d.x, d.z).length() < 5.0:
			yaw = atan2(d.x, d.z)
		else:
			_look_target = null
	rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, delta * 4.0))
	if _marker:
		var show := false
		for player in get_tree().get_nodes_in_group("players"):
			var status: Dictionary = player.quest_status()
			show = show or status.get("type", "") == "craft"
		_marker.visible = show
		_marker.position.y = 2.95 + sin(Time.get_ticks_msec() * 0.004) * 0.08
