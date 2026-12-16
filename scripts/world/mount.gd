class_name Mount
extends Node3D
## Monture sous le joueur : modèle Blender en pièces (Body, Neck, Head, Tail, LegFL...) animé par code.
## Au pas, les pattes se balancent en diagonale ; au galop, le corps tangue et la tête hoche.

var mount_id := ""
var _model: Node3D
var _parts := {}
var _rest := {}
var _phase := 0.0
var _saddle_y := 1.2


static func create(id: String) -> Mount:
	var mount := Mount.new()
	mount.mount_id = id
	mount.name = "Mount"
	return mount


func _ready() -> void:
	var info: Dictionary = Content.MOUNTS.get(mount_id, {})
	var scene: PackedScene = load(info.get("model", "")) if ResourceLoader.exists(info.get("model", "")) else null
	if scene:
		_model = scene.instantiate()
		add_child(_model)
		for part in ["Body", "Neck", "Head", "Tail", "LegFL", "LegFR", "LegBL", "LegBR", "Pack", "Halter", "Tack",
				"Bridle", "Antlers", "Collar", "Fangs"]:
			var node := _model.find_child(part, true, false) as Node3D
			if node:
				_parts[part] = node
				_rest[part] = node.transform
		var saddle := _model.find_child("Saddle", true, false) as Node3D
		if saddle:
			_saddle_y = saddle.position.y
	_puff()


## Où poser le héros : les hanches du héros (vers 0,9 m) sur la selle.
func seat_offset() -> Vector3:
	return Vector3(0, _saddle_y - 0.78, 0)


func animate(ratio: float, delta: float) -> void:
	var stride := clampf(ratio, 0.0, 1.6)
	_phase += delta * (2.5 + stride * 7.0)
	var swing := sin(_phase) * 0.55 * minf(1.0, stride)
	_rot("LegFL", swing)
	_rot("LegBR", swing)
	_rot("LegFR", -swing)
	_rot("LegBL", -swing)
	var bob := absf(sin(_phase)) * 0.06 * minf(1.0, stride)
	var t := Time.get_ticks_msec() * 0.001
	position.y = bob
	_rot("Neck", 0.12 * sin(_phase * 2.0) * minf(1.0, stride) + 0.03 * sin(t * 1.5))
	_rot("Tail", 0.25 * sin(t * 2.0 + 1.0) + swing * 0.3, true)
	for follower in ["Head", "Halter", "Bridle", "Antlers", "Fangs"]:
		_rot(follower, 0.08 * sin(_phase * 2.0 + 0.6) * minf(1.0, stride) + 0.04 * sin(t * 1.2))
	for rider in ["Body", "Pack", "Tack"]:
		_rot(rider, 0.03 * sin(_phase * 2.0) * minf(1.0, stride))


func _rot(part: String, angle: float, sideways := false) -> void:
	if not _parts.has(part):
		return
	var node: Node3D = _parts[part]
	var rest: Transform3D = _rest[part]
	node.transform = Transform3D(rest.basis * Basis(Vector3.UP if sideways else Vector3.RIGHT, angle), rest.origin)


func _puff() -> void:
	var puff := CPUParticles3D.new()
	puff.one_shot = true
	puff.emitting = true
	puff.amount = 30
	puff.lifetime = 0.7
	puff.explosiveness = 0.9
	puff.direction = Vector3.UP
	puff.spread = 80.0
	puff.initial_velocity_min = 1.5
	puff.initial_velocity_max = 3.0
	puff.gravity = Vector3(0, -2, 0)
	puff.scale_amount_min = 0.12
	puff.scale_amount_max = 0.25
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	puff.mesh = mesh
	puff.position.y = 0.6
	add_child(puff)
	get_tree().create_timer(1.2).timeout.connect(puff.queue_free)
