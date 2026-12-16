class_name Npc
extends StaticBody3D
## Habitant de la ville. On clique dessus pour lui parler.
## Ses données (modèle, titre, atelier, rôle, répliques) viennent de GameData.NPCS[npc_name].
## Au-dessus de sa tête : « ! » quand il a une quête à proposer, « ? » quand on peut la lui rendre.

@export var npc_name := "Brann"
@export var interact_range := 2.4

var data: Dictionary = {}
var display_name := ""
var title := ""
var station := "" ## atelier tenu par ce PNJ (forge, scierie...)
var role := "" ## merchant, bank, guard
var lines: PackedStringArray = []
var anim: AnimationPlayer
var _line := 0
var _look_target: Node3D
var _base_yaw := 0.0
var _marker: Label3D
var _marker_timer := 0.0


static func create(id: String) -> Npc:
	var npc := Npc.new()
	npc.npc_name = id
	npc.name = "Npc_%s" % id
	return npc


func _ready() -> void:
	add_to_group("npcs")
	data = GameData.NPCS.get(npc_name, {})
	display_name = npc_name
	title = data.get("title", "")
	station = data.get("station", "")
	role = data.get("role", "")
	lines = PackedStringArray(data.get("lines", []))
	collision_layer = 8
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.9
	shape.shape = capsule
	shape.position.y = 0.95
	add_child(shape)
	var scene := load("res://assets/models/npcs/%s.glb" % data.get("model", "garde")) as PackedScene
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
	label.modulate = Color(1.0, 0.88, 0.45) if station != "" or role == "bank" or role == "jeweler" or role == "auction" else Color(0.92, 0.95, 1.0)
	label.no_depth_test = true
	add_child(label)
	_base_yaw = rotation.y
	_marker = Label3D.new()
	_marker.font_size = 110
	_marker.pixel_size = 0.008
	_marker.outline_size = 20
	_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker.no_depth_test = true
	_marker.position.y = 3.05
	_marker.visible = false
	add_child(_marker)


func talk(player: Node) -> void:
	_look_target = player
	var quest_id: String = player.quest_to_turn_in(npc_name)
	if quest_id != "":
		player.npc_dialog.emit(self, quest_id, "turn_in")
		return
	quest_id = player.quest_to_offer(npc_name)
	if quest_id != "":
		player.npc_dialog.emit(self, quest_id, "offer")
		return
	if station != "":
		if not lines.is_empty():
			player.message.emit("%s : « %s »" % [display_name, lines[_line % lines.size()]])
			_line += 1
		player.station_opened.emit(station)
		return
	if role == "stable":
		player.message.emit("%s : « %s »" % [display_name, lines[_line % lines.size()]])
		_line += 1
		player.stable_opened.emit()
		return
	if role in ["island", "island_manage"]:
		player.island_npc.emit(self)
		return
	if role == "auction":
		player.message.emit("%s : « %s »" % [display_name, lines[_line % lines.size()]])
		_line += 1
		player.auction_opened.emit()
		return
	if role == "jeweler":
		player.message.emit("%s : « %s »" % [display_name, lines[_line % lines.size()]])
		_line += 1
		player.jeweler_opened.emit()
		return
	if role == "bank":
		player.message.emit("%s : « %s »" % [display_name, lines[0] if not lines.is_empty() else "Bienvenue."])
		player.bank_opened.emit()
		return
	if lines.is_empty():
		return
	player.message.emit("%s : « %s »" % [display_name, lines[_line % lines.size()]])
	_line += 1


func _process(delta: float) -> void:
	# Se tourne vers le joueur quand il lui parle, puis reprend sa place face à la place.
	var yaw := _base_yaw
	if is_instance_valid(_look_target):
		var d := _look_target.global_position - global_position
		if Vector2(d.x, d.z).length() < 5.0:
			yaw = atan2(-d.x, -d.z)  # le modèle regarde vers -Z
		else:
			_look_target = null
	rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, delta * 4.0))
	_marker_timer -= delta
	if _marker_timer <= 0.0:
		_marker_timer = 0.3
		var mark := ""
		for player in get_tree().get_nodes_in_group("players"):
			mark = player.npc_marker(npc_name)
		_marker.visible = mark != ""
		_marker.text = mark
		_marker.modulate = Color(1.0, 0.82, 0.25) if mark != "…" else Color(0.75, 0.75, 0.8)
	if _marker.visible:
		_marker.position.y = 3.05 + sin(Time.get_ticks_msec() * 0.004) * 0.08
