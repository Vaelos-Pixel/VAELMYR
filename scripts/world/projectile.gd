class_name Projectile
extends Node3D
## Projectile : flèche, éclair de givre, rayon sacré (joueur) ou orbe d'ombre (monstres).
## - launch() : à tête chercheuse, il suit sa cible et la touche à l'arrivée ;
## - launch_at() : il vole vers un point fixe (on peut l'esquiver en bougeant ou en roulant).
## effects : effets ajoutés au coup (ralentissement, étourdissement...), appliqués par le tireur.

var target: Node3D
var target_point := Vector3.ZERO
var homing := true
var hits_mobs := false ## tir libre du joueur : touche le premier monstre croisé
var source: Node
var damage := 10.0
var speed := 18.0
var kind := "arrow"
var effects := {}
var _life := 3.0

const COLORS := {"frost": Color(0.55, 0.85, 1.0), "holy": Color(1.0, 0.85, 0.45), "shadow": Color(0.62, 0.45, 1.0),
	"arrow": Color(0.95, 0.95, 0.95), "fire": Color(1.0, 0.5, 0.18), "arcane": Color(0.75, 0.5, 1.0),
	"water": Color(0.35, 0.75, 1.0), "wind": Color(0.6, 1.0, 0.85), "cosmic": Color(0.85, 0.5, 1.0),
	"storm": Color(0.55, 0.8, 1.0), "earth": Color(0.85, 0.6, 0.3), "nature": Color(0.5, 0.95, 0.4)}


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


## Tir libre du joueur vers un point (sans cible) : file tout droit et touche le premier monstre croisé.
static func launch_free(parent: Node, from: Vector3, point: Vector3, by: Node, amount: float, projectile_kind: String, hit_effects := {}) -> Projectile:
	var p := Projectile.new()
	p.homing = false
	p.hits_mobs = true
	p.target_point = Vector3(point.x, from.y - 0.3, point.z)
	p.source = by
	p.damage = amount
	p.kind = projectile_kind
	p.effects = hit_effects
	p.speed = 24.0 if projectile_kind == "arrow" else 17.0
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
	SpellFx.decorate(self, kind)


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
	if hits_mobs:
		for mob in get_tree().get_nodes_in_group("mobs"):
			if mob.is_dead():
				continue
			var dm := Vector2(mob.global_position.x - global_position.x, mob.global_position.z - global_position.z)
			if dm.length() <= 0.95:
				target = mob
				homing = true
				_hit()
				return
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
	elif hits_mobs:
		pass  # arrivé au bout sans rien toucher
	else:
		for player in get_tree().get_nodes_in_group("players"):
			var d := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z)
			if d.length() <= 1.25:
				player.take_damage(damage, source)
	_impact()
	queue_free()


func _impact() -> void:
	if kind != "arrow":
		SpellFx.impact(get_parent(), global_position, kind, effects.has("explode"))
		return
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
	dot.material = mat
	burst.mesh = dot
	get_parent().add_child(burst)
	burst.global_position = global_position
	burst.get_tree().create_timer(1.0).timeout.connect(burst.queue_free)
