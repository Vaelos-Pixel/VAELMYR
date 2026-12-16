class_name Snow
extends RefCounted
## Tout ce qui fait l'hiver :
## - create() : neige qui tombe (plusieurs couches : fins flocons nombreux + gros flocons lents) ;
## - apply_cover() : neige qui se dépose sur le dessus des objets (toits, bancs, rochers...) ;
## - ground_material() : sol enneigé doux qui scintille au soleil.

## Bruit et paillettes partagés par les shaders de neige.
const NOISE_GLSL := """
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.13 + 7.1) * 0.3 + vnoise(p * 4.7 - 3.3) * 0.15;
}
// Paillettes : quelques points très brillants qui clignotent selon l'angle de vue.
float sparkle(vec3 world_pos, vec3 view_dir, float density) {
	vec3 cell = floor(world_pos * density);
	float h = hash12(cell.xz + cell.y * 17.0);
	float twinkle = hash12(cell.xz * 1.7 + floor(dot(view_dir, vec3(13.0, 7.0, 5.0)) * 3.0));
	return step(0.992, h) * step(0.5, twinkle);
}
"""

const COVER_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform bool has_texture = true;
uniform float snow_amount = 0.85;
uniform vec3 snow_color : source_color = vec3(0.92, 0.95, 1.0);
varying vec3 world_n;
varying vec3 world_p;
%s
void vertex() {
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 base = albedo_color.rgb;
	if (has_texture) { base *= texture(albedo_tex, UV).rgb; }
	float n = fbm(world_p.xz * 1.6 + world_p.y * 0.7);
	float cover = smoothstep(0.68, 0.9, world_n.y + (n - 0.5) * 0.4) * snow_amount;
	vec3 view_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	ALBEDO = mix(base, snow_color * (0.9 + 0.1 * n), cover);
	ROUGHNESS = mix(1.0, 0.72, cover);
	SPECULAR = mix(0.3, 0.5, cover);
	EMISSION = vec3(1.0) * sparkle(world_p, view_world, 28.0) * cover * 1.5;
}
"""

const GROUND_SHADER := """
shader_type spatial;
uniform vec3 snow_light : source_color = vec3(0.97, 0.98, 1.0);
uniform vec3 snow_shadow : source_color = vec3(0.80, 0.86, 0.95);
uniform vec3 trodden : source_color = vec3(0.86, 0.88, 0.92);
varying vec3 world_p;
%s
void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_p.xz;
	float large = fbm(p * 0.045);
	float mid = fbm(p * 0.25);
	float fine = vnoise(p * 3.0);
	vec3 col = mix(snow_shadow, snow_light, smoothstep(0.25, 0.75, large * 0.6 + mid * 0.4));
	col = mix(col, trodden, smoothstep(0.62, 0.8, mid) * 0.35);
	col *= 0.97 + fine * 0.05;
	// Teinte des grandes zones autour de la ville (comme les biomes d'Albion)
	float d = length(p);
	vec2 dir = p / max(d, 0.001);
	float outer = smoothstep(54.0, 64.0, d);
	float east = smoothstep(0.62, 0.8, dir.x) * outer;
	float south = smoothstep(0.62, 0.8, dir.y) * outer;
	float west = smoothstep(0.62, 0.8, -dir.x) * outer;
	float north = smoothstep(0.62, 0.8, -dir.y) * outer;
	// Est (collines) : rochers et terre qui percent la neige
	float rock = smoothstep(0.56, 0.68, fbm(p * 0.09 + 11.0) * 0.7 + mid * 0.3);
	col = mix(col, col * vec3(0.9, 0.86, 0.8), east * 0.9);
	col = mix(col, vec3(0.5, 0.45, 0.41) * (0.85 + fine * 0.2), east * rock * 0.85);
	// Sud (lac) : neige bleutée
	col = mix(col, col * vec3(0.88, 0.95, 1.04), south * 0.8);
	// Ouest (forêt) : sous-bois sombre, aiguilles de sapin
	float needles = smoothstep(0.55, 0.7, fbm(p * 0.12 - 4.0));
	col = mix(col, col * vec3(0.72, 0.8, 0.9), west * 0.9);
	col = mix(col, vec3(0.35, 0.42, 0.4), west * needles * 0.45);
	// Nord (crocs) : glace violette et plaques de givre
	float ice = smoothstep(0.58, 0.66, fbm(p * 0.07 + 30.0));
	col = mix(col, col * vec3(0.92, 0.9, 1.08), north * 0.9);
	col = mix(col, vec3(0.62, 0.72, 0.95), north * ice * 0.7);
	// Chemins de terre battue qui partent des portes de la ville
	float wob = (vnoise(p * 0.7) - 0.5) * 0.9;
	float path_x = (1.0 - smoothstep(1.1, 1.9, abs(p.y) + wob)) * smoothstep(19.0, 23.0, abs(p.x));
	float path_z = (1.0 - smoothstep(1.1, 1.9, abs(p.x) + wob)) * smoothstep(19.0, 23.0, abs(p.y));
	float path = max(path_x, path_z) * (0.75 + fine * 0.25);
	col = mix(col, vec3(0.74, 0.71, 0.69) * (0.92 + mid * 0.12), path * 0.6);
	ALBEDO = col;
	ROUGHNESS = 0.78 + fine * 0.15;
	SPECULAR = 0.45;
	// Relief doux : on perturbe la normale avec le bruit
	float e = 0.08;
	float hx = fbm((p + vec2(e, 0.0)) * 0.6) - fbm((p - vec2(e, 0.0)) * 0.6);
	float hz = fbm((p + vec2(0.0, e)) * 0.6) - fbm((p - vec2(0.0, e)) * 0.6);
	vec3 n_world = normalize(vec3(-hx * 2.5, 1.0, -hz * 2.5));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	vec3 view_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	EMISSION = vec3(1.0) * sparkle(world_p, view_world, 22.0) * 2.0;
}
"""

static var _cover_shader: Shader
static var _ground_shader: Shader
static var _flake_textures := {}


## Une couche de neige qui tombe. size : taille des flocons ; speed : vitesse de chute.
static func create(extent := 26.0, amount := 2500, size := 0.09, speed := 2.0, sway := 0.6) -> GPUParticles3D:
	var snow := GPUParticles3D.new()
	snow.name = "Snow"
	snow.amount = amount
	snow.lifetime = 16.0 / speed
	snow.preprocess = snow.lifetime
	snow.visibility_aabb = AABB(Vector3(-extent - 4, -20, -extent - 4), Vector3(extent * 2 + 8, 40, extent * 2 + 8))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(extent, 1.0, extent)
	process.direction = Vector3(0.2, -1, 0.05)
	process.spread = 10.0
	process.initial_velocity_min = speed * 0.8
	process.initial_velocity_max = speed * 1.2
	process.gravity = Vector3(0, -0.3, 0)
	process.damping_min = 0.0
	process.damping_max = 0.2
	process.turbulence_enabled = true
	process.turbulence_noise_strength = sway
	process.turbulence_noise_scale = 6.0
	process.turbulence_noise_speed_random = 0.4
	process.turbulence_influence_min = 0.05
	process.turbulence_influence_max = 0.18
	process.scale_min = 0.55
	process.scale_max = 1.35
	# Les flocons apparaissent et disparaissent en douceur
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.08, 0.85, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	process.color_ramp = fade_tex
	snow.process_material = process
	var flake := QuadMesh.new()
	flake.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1, 1, 1, 0.92)
	mat.albedo_texture = _flake_texture(size > 0.12)
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.5
	flake.material = mat
	snow.draw_pass_1 = flake
	return snow


## Flocon doux : disque flou (les gros flocons sont plus diffus).
static func _flake_texture(soft: bool) -> Texture2D:
	if _flake_textures.has(soft):
		return _flake_textures[soft]
	var gradient := Gradient.new()
	if soft:
		gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		gradient.colors = PackedColorArray([Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	else:
		gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	_flake_textures[soft] = tex
	return tex


## Sol enneigé (variations douces, relief, paillettes).
static func ground_material() -> ShaderMaterial:
	if _ground_shader == null:
		_ground_shader = Shader.new()
		_ground_shader.code = GROUND_SHADER % NOISE_GLSL
	var mat := ShaderMaterial.new()
	mat.shader = _ground_shader
	return mat


## Neige déposée : remplace les matériaux des modèles sous root par une version enneigée.
## skip : préfixes de noms de nœuds à laisser tels quels.
## amount : 0 = rien, 1 = tout le dessus des objets est blanc.
## tint : teinte multipliée à la couleur du modèle (ressources de tiers différents).
static func apply_cover(root: Node, amount := 0.85, skip := PackedStringArray(), tint := Color.WHITE) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or _is_skipped(mi, root, skip):
			continue
		for i in mi.mesh.get_surface_count():
			var source := mi.get_active_material(i)
			if source is ShaderMaterial and _cover_sources.has(source):
				source = _cover_sources[source]
			if not (source is StandardMaterial3D):
				continue
			var key := "%d|%.2f|%s" % [source.get_instance_id(), amount, tint.to_html()]
			if not _cover_cache.has(key):
				_cover_cache[key] = cover_material(source as StandardMaterial3D, amount, tint)
				_cover_sources[_cover_cache[key]] = source
			mi.set_surface_override_material(i, _cover_cache[key])


## Les matériaux enneigés sont partagés entre tous les objets identiques (moins de matériaux = plus rapide).
static var _cover_cache := {}
static var _cover_sources := {}


static func cover_material(source: StandardMaterial3D, amount: float, tint := Color.WHITE) -> ShaderMaterial:
	if _cover_shader == null:
		_cover_shader = Shader.new()
		_cover_shader.code = COVER_SHADER % NOISE_GLSL
	var mat := ShaderMaterial.new()
	mat.shader = _cover_shader
	mat.set_shader_parameter("albedo_color", source.albedo_color * tint)
	mat.set_shader_parameter("has_texture", source.albedo_texture != null)
	if source.albedo_texture:
		mat.set_shader_parameter("albedo_tex", source.albedo_texture)
	mat.set_shader_parameter("snow_amount", amount)
	return mat


static func _is_skipped(node: Node, root: Node, skip: PackedStringArray) -> bool:
	var current := node
	while current != null and current != root:
		for prefix in skip:
			if String(current.name).begins_with(prefix):
				return true
		current = current.get_parent()
	return false
