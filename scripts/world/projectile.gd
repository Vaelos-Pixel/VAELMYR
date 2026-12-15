class_name Projectile
extends Node3D
## Projectile : flèche, éclair de givre, rayon sacré (joueur) ou orbe d'ombre (monstres).
## - launch() : à tête chercheuse, il suit sa cible et la touche à l'arrivée ;
## - launch_at() : il vole vers un point fixe (on peut l'esquiver en bougeant ou en roulant).
## effects : effets ajoutés au coup (ralentissement, étourdissement...), appliqués par le tireur.

var target: Node3D
var target_point := Vector3.ZERO
var homing := true
var source: Node
var damage := 10.0
var speed := 18.0
var kind := "arrow"
var effects := {}
var _life := 3.0

const COLORS := {"frost": Color(0.55, 0.85, 1.0), "holy": Color(1.0, 0.85, 0.45), "shadow": Color(0.62, 0.45, 1.0),
	"arrow": Color(0.95, 0.95, 0.95), "fire": Color(1.0, 0.5, 0.18), "arcane": Color(0.75, 0.5, 1.0)}


static func launch(parent: Node, from: Vector3, to_target: Node3D, by: Node, amount: float, projectile_kind: String, hit_effects := {}) -> Projectile:
	var p := Projectile.new()
	p.target = to_target
	p.source = by
	p.damage = amount
	p.kind = projectile_kind
	p.effects = hit_effects
	p.speed = 22.0 if projectile_kind == "arrow" else 15.0
	parent.add_child(p)
	p.global_position = from
	p._build()
	return p


## Tir vers un point du sol (attaque des monstres à distance) : touche les joueurs proches de ce point.
static func launch_at(parent: Node, from: Vector3, point: Vector3, by: Node, amount: float, projectile_kind: String) -> Projectile:
	var p := Projectile.new()
	p.homing = false
	p.target_point = point + Vector3(0, 0.6, 0)
	p.source = by
	p.damage = amount
	p.kind = projectile_kind
	p.speed = 11.0
	parent.add_child(p)
	p.global_position = from
	p._build()
	return p


func _build() -> void:
	if kind == "arrow":
		var shaft := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.035, 0.035, 0.75)
		var wood := StandardMaterial3D.new()
		wood.albedo_color = Color(0.55, 0.38, 0.22)
		box.material = wood
		shaft.mesh = box
		add_child(shaft)
		var tip := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.05
		cone.height = 0.14
		cone.radial_segments = 4
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color(0.8, 0.82, 0.86)
		steel.metallic = 0.6
		cone.material = steel
		tip.mesh = cone
		tip.rotation.x = -PI / 2
		tip.position.z = -0.42
		add_child(tip)
		var feather := MeshInstance3D.new()
		var fbox := BoxMesh.new()
		fbox.size = Vector3(0.12, 0.01, 0.16)
		var white := StandardMaterial3D.new()
		white.albedo_color = Color(0.95, 0.93, 0.88)
		fbox.material = white
		feather.mesh = fbox
		feather.position.z = 0.32
		add_child(feather)
		return
	var color: Color = COLORS.get(kind, Color.WHITE)
	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.17 if kind != "shadow" else 0.24
	sphere.height = sphere.radius * 2.0
	var glow := StandardMaterial3D.new()
	glow.albedo_color = color
	glow.emission_enabled = true
	glow.emission = color
	glow.emission_energy_multiplier = 3.0
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sphere.material = glow
	orb.mesh = sphere
	add_child(orb)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.5
	light.omni_range = 3.0
	add_child(light)
	# Traînée de particules lumineuses
	var trail := CPUParticles3D.new()
	trail.amount = 40
	trail.lifetime = 0.4
	trail.local_coords = false
	trail.direction = Vector3.ZERO
	trail.spread = 180.0
	trail.initial_velocity_min = 0.2
	trail.initial_velocity_max = 0.6
	trail.gravity = Vector3.ZERO
	trail.scale_amount_min = 0.3
	trail.scale_amount_max = 0.8
	var gradient := Gradient.new()
	gradient.set_color(0, Color(color, 1.0))
	gradient.set_color(1, Color(color, 0.0))
	trail.color_ramp = gradient
	var dot := SphereMesh.new()
	dot.radius = 0.07
	dot.height = 0.14
	dot.radial_segments = 6
	dot.rings = 3
	var dot_mat := StandardMaterial3D.new()
	dot_mat.vertex_color_use_as_albedo = true
	dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.material = dot_mat
	trail.mesh = dot
	add_child(trail)


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	var aim := target_point
	if homing:
		if not is_instance_valid(target) or (target.has_method("is_dead") and target.is_dead()):
			queue_free()
			return
		aim = target.global_position + Vector3(0, 0.55, 0)
	var to := aim - global_position
	var step := speed * delta
	if to.length() <= step + 0.2:
		_hit()
		return
	global_position += to.normalized() * step
	look_at(aim, Vector3.UP)


func _hit() -> void:
	if homing:
		if is_instance_valid(source) and source.has_method("apply_hit"):
			source.apply_hit(target, damage, effects, global_position)
		elif target.has_method("take_damage"):
			target.take_damage(damage, source)
		if kind == "arrow" and target.has_method("knockback"):
			target.knockback(-global_basis.z, 2.5)
	else:
		for player in get_tree().get_nodes_in_group("players"):
			var d := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z)
			if d.length() <= 1.25:
				player.take_damage(damage, source)
	_impact()
	queue_free()


func _impact() -> void:
	var color: Color = COLORS.get(kind, Color.WHITE)
	var burst := CPUParticles3D.new()
	burst.one_shot = true
	burst.emitting = true
	burst.amount = 16
	burst.lifetime = 0.45
	burst.explosiveness = 1.0
	burst.spread = 180.0
	burst.initial_velocity_min = 2.0
	burst.initial_velocity_max = 4.0
	burst.gravity = Vector3(0, -6, 0)
	var dot := BoxMesh.new()
	dot.size = Vector3.ONE * 0.07
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = kind != "arrow"
	mat.emission = color
	dot.material = mat
	burst.mesh = dot
	get_parent().add_child(burst)
	burst.global_position = global_position
	burst.get_tree().create_timer(1.0).timeout.connect(burst.queue_free)
