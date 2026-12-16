class_name SpellFx
extends RefCounted
## Effets des sorts : orbes élémentaires (feu, givre, arcane, lumière, ombre), explosions à l'impact,
## nova, météore du Cataclysme, éclat au bout du bâton. Tout est construit en code (pas d'asset).

const COLORS := {"frost": Color(0.55, 0.85, 1.0), "holy": Color(1.0, 0.85, 0.45), "shadow": Color(0.62, 0.45, 1.0),
	"fire": Color(1.0, 0.5, 0.18), "arcane": Color(0.75, 0.5, 1.0), "water": Color(0.35, 0.75, 1.0),
	"wind": Color(0.6, 1.0, 0.85), "cosmic": Color(0.85, 0.5, 1.0), "storm": Color(0.55, 0.8, 1.0),
	"earth": Color(0.85, 0.6, 0.3), "nature": Color(0.5, 0.95, 0.4), "arrow": Color(0.95, 0.95, 0.95)}

static var _glow_tex: Texture2D


## Halo rond et doux (dégradé radial), partagé par tous les effets.
static func glow_texture() -> Texture2D:
	if _glow_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.25, Color(1, 1, 1, 0.75))
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		tex.width = 64
		tex.height = 64
		_glow_tex = tex
	return _glow_tex


## Matériau lumineux. add = mélange additif (halo) ; sinon mélange normal, qui garde des
## couleurs saturées même sur la neige blanche.
static func _additive(color: Color, billboard := false, add := true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	mat.vertex_color_use_as_albedo = true
	if billboard:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_texture = glow_texture()
	return mat


static func _halo(size: float, color: Color) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = _additive(color, true)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _particles(color_a: Color, color_b: Color, amount: int, lifetime: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = _additive(Color.WHITE, true, false)
	p.mesh = quad
	var ramp := Gradient.new()
	ramp.set_color(0, color_a)
	ramp.set_color(1, Color(color_b, 0.0))
	p.color_ramp = ramp
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0.2))
	p.scale_amount_curve = curve
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Habille un projectile de sort (le nœud avance tout seul : on n'ajoute que le visuel).
static func decorate(node: Node3D, kind: String) -> void:
	var color: Color = COLORS.get(kind, Color.WHITE)
	var radius := 0.2 if kind != "shadow" else 0.26
	# Cœur blanc brûlant + enveloppe colorée + grand halo
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius * 0.55
	sphere.height = radius * 1.1
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = color.lerp(Color.WHITE, 0.75)
	sphere.material = core_mat
	core.mesh = sphere
	node.add_child(core)
	var shell := MeshInstance3D.new()
	var shell_mesh := SphereMesh.new()
	shell_mesh.radius = radius
	shell_mesh.height = radius * 2.0
	shell_mesh.material = _additive(Color(color.darkened(0.1), 0.7), false, false)
	shell.mesh = shell_mesh
	node.add_child(shell)
	node.add_child(_halo(radius * 7.0, Color(color, 0.85)))
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 2.2
	light.omni_range = 4.0
	node.add_child(light)
	# Pulsation du halo
	var pulse := shell.create_tween().set_loops()
	pulse.tween_property(shell, "scale", Vector3.ONE * 1.25, 0.12)
	pulse.tween_property(shell, "scale", Vector3.ONE, 0.12)
	match kind:
		"fire":
			var flames := _particles(Color(1.0, 0.62, 0.12), Color(0.85, 0.1, 0.02), 60, 0.45, 0.42)
			flames.direction = Vector3.UP
			flames.spread = 30.0
			flames.gravity = Vector3(0, 2.5, 0)
			flames.initial_velocity_min = 0.3
			flames.initial_velocity_max = 1.0
			flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			flames.emission_sphere_radius = radius * 0.6
			node.add_child(flames)
			var embers := _particles(Color(1.0, 0.75, 0.3), Color(1.0, 0.3, 0.05), 24, 0.7, 0.08)
			embers.spread = 180.0
			embers.initial_velocity_min = 0.8
			embers.initial_velocity_max = 2.0
			embers.gravity = Vector3(0, -2, 0)
			node.add_child(embers)
		"frost":
			var spinner := Node3D.new()
			node.add_child(spinner)
			for i in 4:
				var shard := MeshInstance3D.new()
				var prism := PrismMesh.new()
				prism.size = Vector3(0.09, 0.32, 0.09)
				var ice := StandardMaterial3D.new()
				ice.albedo_color = Color(0.8, 0.95, 1.0, 0.85)
				ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				ice.emission_enabled = true
				ice.emission = Color(0.5, 0.85, 1.0)
				ice.emission_energy_multiplier = 1.5
				ice.metallic_specular = 1.0
				ice.roughness = 0.1
				prism.material = ice
				shard.mesh = prism
				var a := TAU * i / 4.0
				shard.position = Vector3(cos(a), 0, sin(a)) * radius * 1.4
				shard.rotation = Vector3(PI / 2, -a, 0)
				spinner.add_child(shard)
			var spin := spinner.create_tween().set_loops()
			spin.tween_property(spinner, "rotation:z", TAU, 0.45).as_relative()
			var flakes := _particles(Color(0.9, 0.97, 1.0), Color(0.5, 0.8, 1.0), 40, 0.6, 0.12)
			flakes.spread = 180.0
			flakes.initial_velocity_min = 0.2
			flakes.initial_velocity_max = 0.7
			flakes.gravity = Vector3(0, -1.0, 0)
			node.add_child(flakes)
		"arcane":
			var orbit := Node3D.new()
			node.add_child(orbit)
			for i in 3:
				var mote := _halo(0.26, Color(0.9, 0.7, 1.0))
				var a := TAU * i / 3.0
				mote.position = Vector3(cos(a), sin(a) * 0.4, sin(a)) * radius * 2.0
				orbit.add_child(mote)
			var spin := orbit.create_tween().set_loops()
			spin.tween_property(orbit, "rotation:z", TAU, 0.35).as_relative()
			var trail := _particles(Color(0.85, 0.6, 1.0), Color(0.4, 0.2, 0.9), 50, 0.5, 0.2)
			trail.spread = 180.0
			trail.initial_velocity_min = 0.1
			trail.initial_velocity_max = 0.4
			trail.gravity = Vector3.ZERO
			node.add_child(trail)
		"holy":
			var streak := MeshInstance3D.new()
			var beam := CylinderMesh.new()
			beam.top_radius = 0.0
			beam.bottom_radius = radius * 0.7
			beam.height = 1.3
			beam.radial_segments = 8
			beam.material = _additive(Color(1.0, 0.9, 0.6, 0.6))
			streak.mesh = beam
			streak.rotation.x = -PI / 2
			streak.position.z = 0.6
			node.add_child(streak)
			var sparks := _particles(Color(1.0, 0.97, 0.75), Color(1.0, 0.75, 0.3), 40, 0.5, 0.13)
			sparks.spread = 180.0
			sparks.initial_velocity_min = 0.3
			sparks.initial_velocity_max = 1.0
			sparks.gravity = Vector3(0, 0.6, 0)
			node.add_child(sparks)
		_:
			var smoke := _particles(Color(0.7, 0.5, 1.0), Color(0.15, 0.05, 0.25), 40, 0.6, 0.3)
			smoke.spread = 180.0
			smoke.initial_velocity_min = 0.1
			smoke.initial_velocity_max = 0.5
			smoke.gravity = Vector3.ZERO
			node.add_child(smoke)


## Explosion d'un sort à l'impact.
static func impact(parent: Node, at: Vector3, kind: String, big := false) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var color: Color = COLORS.get(kind, Color.WHITE)
	var scale := 1.6 if big else 1.0
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = at
	# Boule de lumière qui gonfle puis s'efface
	var blast := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	var mat := _additive(Color(color, 0.75), false, false)
	sphere.material = mat
	blast.mesh = sphere
	blast.scale = Vector3.ONE * 0.3
	root.add_child(blast)
	var tw := blast.create_tween().set_parallel(true)
	tw.tween_property(blast, "scale", Vector3.ONE * 2.2 * scale, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.3)
	var halo := _halo(3.5 * scale, Color(color, 1.0))
	root.add_child(halo)
	var hmat: StandardMaterial3D = halo.material_override
	halo.create_tween().tween_property(hmat, "albedo_color:a", 0.0, 0.35)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 5.0 * scale
	light.omni_range = 6.0 * scale
	root.add_child(light)
	light.create_tween().tween_property(light, "light_energy", 0.0, 0.4)
	# Onde au sol
	_ground_ring(parent, Vector3(at.x, 0.08, at.z), color, 2.4 * scale, 0.4)
	var burst := _particles(color.lerp(Color.WHITE, 0.2), color.darkened(0.2), 30 if not big else 60, 0.55, 0.18)
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.spread = 180.0
	burst.initial_velocity_min = 3.0 * scale
	burst.initial_velocity_max = 6.0 * scale
	burst.damping_min = 4.0
	burst.damping_max = 6.0
	burst.gravity = Vector3(0, -4, 0)
	root.add_child(burst)
	burst.emitting = true
	match kind:
		"fire":
			var embers := _particles(Color(1.0, 0.85, 0.4), Color(0.8, 0.1, 0.0), 40, 1.0, 0.1)
			embers.one_shot = true
			embers.explosiveness = 0.95
			embers.spread = 70.0
			embers.direction = Vector3.UP
			embers.initial_velocity_min = 3.0
			embers.initial_velocity_max = 7.0
			embers.gravity = Vector3(0, -9, 0)
			root.add_child(embers)
			embers.emitting = true
			var smoke := CPUParticles3D.new()
			smoke.one_shot = true
			smoke.explosiveness = 0.8
			smoke.amount = 12
			smoke.lifetime = 1.2
			smoke.local_coords = false
			smoke.direction = Vector3.UP
			smoke.spread = 50.0
			smoke.initial_velocity_min = 0.6
			smoke.initial_velocity_max = 1.6
			smoke.gravity = Vector3(0, 0.8, 0)
			var puff := SphereMesh.new()
			puff.radius = 0.35
			puff.height = 0.7
			puff.radial_segments = 8
			puff.rings = 4
			var smoke_mat := StandardMaterial3D.new()
			smoke_mat.vertex_color_use_as_albedo = true
			smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			puff.material = smoke_mat
			smoke.mesh = puff
			var ramp := Gradient.new()
			ramp.set_color(0, Color(0.3, 0.28, 0.27, 0.7))
			ramp.set_color(1, Color(0.5, 0.5, 0.5, 0.0))
			smoke.color_ramp = ramp
			root.add_child(smoke)
			smoke.emitting = true
		"frost":
			for i in 7:
				var spike := MeshInstance3D.new()
				var cone := CylinderMesh.new()
				cone.top_radius = 0.0
				cone.bottom_radius = 0.13
				cone.height = 0.8
				cone.radial_segments = 5
				var ice := StandardMaterial3D.new()
				ice.albedo_color = Color(0.75, 0.93, 1.0, 0.9)
				ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				ice.emission_enabled = true
				ice.emission = Color(0.45, 0.8, 1.0)
				ice.roughness = 0.05
				cone.material = ice
				spike.mesh = cone
				parent.add_child(spike)
				var a := TAU * i / 7.0 + randf() * 0.4
				var d := randf_range(0.4, 1.1) * scale
				spike.global_position = Vector3(at.x + cos(a) * d, 0.0, at.z + sin(a) * d)
				spike.rotation = Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5)
				spike.scale = Vector3(1, 0.05, 1)
				var grow := spike.create_tween()
				grow.tween_property(spike, "scale", Vector3(1, randf_range(0.9, 1.5) * scale, 1), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				grow.tween_interval(0.6)
				grow.tween_property(spike, "scale", Vector3(0.4, 0.01, 0.4), 0.3)
				grow.tween_callback(spike.queue_free)
			_ground_ring(parent, Vector3(at.x, 0.06, at.z), Color(0.7, 0.92, 1.0), 2.0 * scale, 0.9)
		"arcane":
			var implode := _halo(5.0 * scale, Color(0.8, 0.55, 1.0))
			root.add_child(implode)
			var imat: StandardMaterial3D = implode.material_override
			var t := implode.create_tween().set_parallel(true)
			t.tween_property(implode, "scale", Vector3.ONE * 0.1, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			t.tween_property(imat, "albedo_color:a", 0.0, 0.38)
		"holy":
			light_column(parent, at, Color(1.0, 0.9, 0.55), 0.7 * scale, 0.5)
	root.get_tree().create_timer(1.6, true, false, true).timeout.connect(root.queue_free)


## Anneau lumineux qui s'élargit au sol.
static func _ground_ring(parent: Node, at: Vector3, color: Color, radius: float, duration: float) -> void:
	var ring := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	quad.orientation = PlaneMesh.FACE_Y
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 color : source_color;
uniform float fade = 1.0;
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float band = smoothstep(0.72, 0.92, d) * (1.0 - smoothstep(0.92, 1.0, d));
	float inner = (1.0 - smoothstep(0.0, 0.9, d)) * 0.18;
	ALBEDO = color.rgb;
	ALPHA = (band + inner) * fade * color.a;
}
"""
	mat.shader = shader
	mat.set_shader_parameter("color", color)
	ring.mesh = quad
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	ring.global_position = at
	ring.scale = Vector3.ONE * 0.2
	var t := ring.create_tween().set_parallel(true)
	t.tween_property(ring, "scale", Vector3.ONE * radius, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_method(func(v: float): mat.set_shader_parameter("fade", v), 1.0, 0.0, duration)
	t.chain().tween_callback(ring.queue_free)


## Colonne de lumière (sorts sacrés, arrivée du météore).
static func light_column(parent: Node, at: Vector3, color: Color, radius: float, duration: float) -> void:
	var col := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.6
	cyl.bottom_radius = radius
	cyl.height = 9.0
	cyl.radial_segments = 12
	cyl.cap_top = false
	cyl.cap_bottom = false
	var mat := _additive(Color(color, 0.55))
	cyl.material = mat
	col.mesh = cyl
	col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(col)
	col.global_position = Vector3(at.x, 4.5, at.z)
	col.scale = Vector3(0.3, 1, 0.3)
	var t := col.create_tween()
	t.tween_property(col, "scale", Vector3.ONE, 0.08)
	t.tween_property(mat, "albedo_color:a", 0.0, duration)
	t.tween_callback(col.queue_free)


## Nova : dôme d'énergie qui s'étend autour du lanceur.
static func nova(parent: Node, at: Vector3, color: Color, radius: float) -> void:
	var dome := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 1.0
	sphere.is_hemisphere = true
	var mat := _additive(Color(color, 0.4), false, false)
	sphere.material = mat
	dome.mesh = sphere
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(dome)
	dome.global_position = Vector3(at.x, 0.05, at.z)
	dome.scale = Vector3.ONE * 0.3
	var t := dome.create_tween().set_parallel(true)
	t.tween_property(dome, "scale", Vector3(radius, radius * 0.6, radius), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.4)
	t.chain().tween_callback(dome.queue_free)
	_ground_ring(parent, Vector3(at.x, 0.07, at.z), color, radius * 1.05, 0.45)
	var burst := _particles(color.lerp(Color.WHITE, 0.4), color, 70, 0.5, 0.2)
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.direction = Vector3(1, 0.15, 0)
	burst.spread = 180.0
	burst.flatness = 0.85
	burst.initial_velocity_min = radius * 1.6
	burst.initial_velocity_max = radius * 2.2
	burst.damping_min = radius
	burst.damping_max = radius * 1.4
	burst.gravity = Vector3.ZERO
	parent.add_child(burst)
	burst.global_position = at + Vector3(0, 0.6, 0)
	burst.emitting = true
	parent.get_tree().create_timer(1.0, true, false, true).timeout.connect(burst.queue_free)


## Météore : tombe du ciel et s'écrase au point visé après « delay » secondes.
static func meteor(parent: Node, point: Vector3, color: Color, radius: float, delay: float) -> void:
	var star := Node3D.new()
	parent.add_child(star)
	var start := point + Vector3(-6.0, 16.0, 4.0)
	star.global_position = start
	decorate(star, "arcane")
	star.scale = Vector3.ONE * 2.2
	var tail := _particles(Color(1.0, 0.9, 1.0), color, 90, 0.5, 0.35)
	tail.spread = 15.0
	tail.direction = (start - point).normalized()
	tail.initial_velocity_min = 1.0
	tail.initial_velocity_max = 3.0
	tail.gravity = Vector3.ZERO
	star.add_child(tail)
	var t := star.create_tween()
	t.tween_property(star, "global_position", point + Vector3(0, 0.4, 0), maxf(0.2, delay)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func():
		impact(parent, point + Vector3(0, 0.5, 0), "arcane", true)
		light_column(parent, point, color, radius * 0.35, 0.45)
		_ground_ring(parent, Vector3(point.x, 0.06, point.z), color, radius * 1.1, 0.6)
		star.queue_free())


## Éclat au bout du bâton quand le sort part.
static func muzzle(parent: Node, at: Vector3, kind: String) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var color: Color = COLORS.get(kind, Color.WHITE)
	var flash := _halo(1.6, Color(color.lerp(Color.WHITE, 0.4), 1.0))
	parent.add_child(flash)
	flash.global_position = at
	var mat: StandardMaterial3D = flash.material_override
	var t := flash.create_tween().set_parallel(true)
	t.tween_property(flash, "scale", Vector3.ONE * 0.2, 0.2)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.2)
	t.chain().tween_callback(flash.queue_free)
