class_name CombatFx
extends RefCounted
## Effets qui rendent les combats spectaculaires :
## - gel d'image (« hit-stop ») de quelques centièmes de seconde à chaque coup, plus long sur les critiques et les morts ;
## - gerbes d'étincelles à l'impact, éclair blanc et onde de choc sur les critiques ;
## - traînée de l'arme au corps à corps ;
## - explosion d'éclats et onde au sol quand un monstre meurt ;
## - cercle lumineux au sol quand on lance une compétence.

static var enabled := true
static var hitstop_enabled := true ## coupé par les tests automatiques
static var _stop_until := 0
static var _generation := 0


## Ralentit tout le jeu un court instant : le coup « pèse ».
static func hitstop(tree: SceneTree, duration: float, scale := 0.06) -> void:
	if not enabled or not hitstop_enabled or tree == null or not Settings.get_value("game/hitstop"):
		return
	var until := Time.get_ticks_msec() + int(duration * 1000.0)
	if until <= _stop_until:
		return
	_stop_until = until
	_generation += 1
	var generation := _generation
	Engine.time_scale = scale
	# Toujours revenir à la vitesse normale : le dernier gel lancé rétablit le temps.
	tree.create_timer(duration, true, false, true).timeout.connect(func():
		if generation == _generation:
			Engine.time_scale = 1.0)


## Filet de sécurité appelé à chaque image : si un gel a duré trop longtemps, on rétablit le temps.
static func watchdog() -> void:
	if Engine.time_scale < 1.0 and Time.get_ticks_msec() > _stop_until + 150:
		Engine.time_scale = 1.0


## Impact d'un coup du joueur sur un monstre.
static func hit(mob: Node3D, damage: float, crit: bool, color := Color(1.0, 0.85, 0.5)) -> void:
	if not enabled or not mob.is_inside_tree():
		return
	var at := mob.global_position + Vector3(0, 1.0, 0)
	Sfx.play("crit" if crit else "hit", -2.0)
	_sparks(mob, at, color, 14 if not crit else 30, 4.5 if not crit else 7.0, 0.09 if not crit else 0.13)
	_flash_light(mob, at, color, 0.8 if not crit else 1.8, 0.12)
	if crit:
		_shock_ring(mob, at, Color(1.0, 0.9, 0.6), 1.6, 0.25)
		hitstop(mob.get_tree(), 0.045, 0.15)
	else:
		hitstop(mob.get_tree(), 0.014 if damage > 0.0 else 0.0, 0.35)


## Mort d'un monstre : éclats, onde au sol, gel d'image plus long.
static func kill(mob: Node3D, big := false) -> void:
	if not enabled or not mob.is_inside_tree():
		return
	var at := mob.global_position + Vector3(0, 0.9, 0)
	Sfx.play("kill")
	_sparks(mob, at, Color(1.0, 0.75, 0.35), 40 if not big else 80, 8.0, 0.16)
	_sparks(mob, at, Color(1, 1, 1), 16, 5.0, 0.1)
	_shock_ring(mob, Vector3(at.x, 0.1, at.z), Color(1.0, 0.7, 0.35), 3.2 if not big else 6.0, 0.45, true)
	_flash_light(mob, at, Color(1.0, 0.7, 0.4), 2.5, 0.25)
	hitstop(mob.get_tree(), 0.05 if not big else 0.18, 0.12 if not big else 0.04)


## Lancement d'une compétence : cercle runique au sol de la couleur du sort.
static func cast_flash(caster: Node3D, color: Color) -> void:
	if not enabled or not caster.is_inside_tree():
		return
	var at := caster.global_position
	Sfx.play("cast", -4.0)
	_shock_ring(caster, Vector3(at.x, 0.06, at.z), color, 1.8, 0.35, true)
	_sparks(caster, at + Vector3(0, 0.3, 0), color, 16, 2.5, 0.08, Vector3.UP)
	_flash_light(caster, at + Vector3(0, 1.0, 0), color, 1.2, 0.2)


## Traînée de l'arme : arc lumineux devant le personnage.
static func swing(attacker: Node3D, forward: Vector3, color := Color(1.0, 0.95, 0.8), heavy := false) -> void:
	if not enabled or not attacker.is_inside_tree():
		return
	Sfx.play("swing", -6.0)
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	var radius := 1.6 if not heavy else 2.1
	var arc := 2.4 if not heavy else 3.2
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, mat)
	var steps := 18
	for i in steps + 1:
		var t := float(i) / steps
		var a := -arc * 0.5 + arc * t
		var dir := Vector3(sin(a), 0, -cos(a))
		var alpha := sin(t * PI) * (0.9 if heavy else 0.7)
		mesh.surface_set_color(Color(color, 0.0))
		mesh.surface_add_vertex(dir * radius * 0.45)
		mesh.surface_set_color(Color(color, alpha))
		mesh.surface_add_vertex(dir * radius)
	mesh.surface_end()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	attacker.get_tree().current_scene.add_child(node)
	node.global_position = attacker.global_position + Vector3(0, 1.0, 0)
	var flat := Vector3(forward.x, 0, forward.z)
	if flat.length() > 0.01:
		node.look_at(node.global_position + flat.normalized(), Vector3.UP)
	node.rotate_object_local(Vector3.FORWARD, deg_to_rad(randf_range(-25.0, 25.0)))
	var tween := node.create_tween()
	tween.set_parallel(true)
	tween.tween_property(node, "rotation:y", node.rotation.y - 0.5, 0.16)
	tween.tween_property(node, "scale", Vector3.ONE * 1.15, 0.16)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.18)
	tween.chain().tween_callback(node.queue_free)


static func _sparks(owner: Node3D, at: Vector3, color: Color, amount: int, speed: float, size: float, direction := Vector3.ZERO) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.45
	p.local_coords = false
	p.direction = direction if direction != Vector3.ZERO else Vector3.UP
	p.spread = 180.0 if direction == Vector3.ZERO else 35.0
	p.gravity = Vector3(0, -12, 0)
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size, size, size * 2.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mesh.material = mat
	p.mesh = mesh
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color.lightened(0.5), 1.0))
	ramp.set_color(1, Color(color, 0.0))
	p.color_ramp = ramp
	owner.get_tree().current_scene.add_child(p)
	p.global_position = at
	p.emitting = true
	owner.get_tree().create_timer(p.lifetime + 0.3, true, false, true).timeout.connect(p.queue_free)


## Petite bouffée de neige soulevée par les pas, une roulade ou un galop.
static func dust(owner: Node3D, at: Vector3, amount: int, size: float) -> void:
	if not enabled or not owner.is_inside_tree():
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = 0.55
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 70.0
	p.gravity = Vector3(0, -1.5, 0)
	p.initial_velocity_min = 0.6 * size
	p.initial_velocity_max = 1.4 * size
	p.damping_min = 2.5
	p.damping_max = 4.0
	p.scale_amount_min = 0.6 * size
	p.scale_amount_max = 1.0 * size
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(0.35, 1.0))
	curve.add_point(Vector2(1, 1.3))
	p.scale_amount_curve = curve
	var mesh := SphereMesh.new()
	mesh.radius = 0.11
	mesh.height = 0.2
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	mesh.material = mat
	p.mesh = mesh
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.96, 0.97, 1.0, 0.85))
	ramp.set_color(1, Color(0.9, 0.93, 1.0, 0.0))
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	owner.get_tree().current_scene.add_child(p)
	p.global_position = at + Vector3(0, 0.08, 0)
	p.emitting = true
	owner.get_tree().create_timer(p.lifetime + 0.3, true, false, true).timeout.connect(p.queue_free)


static func _shock_ring(owner: Node3D, at: Vector3, color: Color, radius: float, duration: float, flat := false) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color, 0.5)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	torus.material = mat
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	owner.get_tree().current_scene.add_child(ring)
	ring.global_position = at
	if not flat:
		# Onde face à la caméra (vue de dessus inclinée)
		ring.rotation.x = deg_to_rad(35.0)
	ring.scale = Vector3(0.2, 0.2, 0.2)
	var tween := ring.create_tween()
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(radius, 0.2, radius), duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tween.tween_property(mat, "albedo_color:a", 0.0, duration).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(ring.queue_free)


static func _flash_light(owner: Node3D, at: Vector3, color: Color, energy: float, duration: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = 3.5
	owner.get_tree().current_scene.add_child(light)
	light.global_position = at
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, duration)
	tween.tween_callback(light.queue_free)
