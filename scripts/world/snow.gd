class_name Snow
extends RefCounted
## Neige qui tombe : un système de particules à placer au-dessus de la caméra.


static func create(extent := 26.0, amount := 2500) -> GPUParticles3D:
	var snow := GPUParticles3D.new()
	snow.name = "Snow"
	snow.amount = amount
	snow.lifetime = 7.0
	snow.preprocess = 7.0
	snow.visibility_aabb = AABB(Vector3(-extent - 4, -20, -extent - 4), Vector3(extent * 2 + 8, 40, extent * 2 + 8))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(extent, 0.5, extent)
	process.direction = Vector3(0.15, -1, 0)
	process.spread = 12.0
	process.initial_velocity_min = 1.6
	process.initial_velocity_max = 2.6
	process.gravity = Vector3(0, -0.4, 0)
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.6
	process.turbulence_noise_scale = 4.0
	process.scale_min = 0.6
	process.scale_max = 1.3
	snow.process_material = process
	var flake := QuadMesh.new()
	flake.size = Vector2(0.09, 0.09)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1, 1, 1, 0.9)
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	mat.albedo_texture = tex
	flake.material = mat
	snow.draw_pass_1 = flake
	return snow


## Matériau de sol enneigé (bruit doux blanc-bleuté).
static func ground_material() -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.05
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.78, 0.84, 0.93))
	ramp.set_color(1, Color(0.97, 0.98, 1.0))
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = ramp
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.85
	mat.uv1_scale = Vector3(6, 6, 6)
	return mat
