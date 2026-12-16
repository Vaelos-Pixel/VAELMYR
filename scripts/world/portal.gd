class_name Portal
extends StaticBody3D
## Portail de pierre runique. En ville, un clic ouvre le choix du donjon ;
## dans un donjon, le portail de sortie ramène en ville.

const SWIRL := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add;
uniform vec4 tint : source_color = vec4(0.45, 0.8, 1.0, 1.0);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float swirl = sin(a * 5.0 + r * 9.0 - TIME * 3.0) * 0.5 + 0.5;
	float ring = smoothstep(1.0, 0.85, r);
	float core = smoothstep(0.7, 0.0, r);
	vec3 col = tint.rgb * (0.35 + swirl * 0.8) + vec3(1.0) * core * 0.35;
	ALBEDO = col;
	ALPHA = ring * (0.45 + swirl * 0.4);
	ALBEDO *= ALPHA;
}
"""

var exit := false ## portail de sortie (dans un donjon)
var target := "" ## donjon où mène ce portail (Tour de l'Ombre) ; "" = choix du donjon
var locked := false ## étage encore scellé
var interact_range := 2.8
var tint := Color(0.45, 0.8, 1.0)
var display_name := "Portail des donjons"
var _disc: MeshInstance3D
var _stones: Array[MeshInstance3D] = []


static func create(is_exit := false, color := Color(0.45, 0.8, 1.0)) -> Portal:
	var portal := Portal.new()
	portal.exit = is_exit
	portal.tint = color
	portal.display_name = "Sortie du donjon" if is_exit else "Portail des donjons"
	portal.name = "Portal"
	return portal


func _ready() -> void:
	add_to_group("portals")
	collision_layer = 8 | 1
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.6
	cyl.height = 4.0
	shape.shape = cyl
	shape.position.y = 2.0
	add_child(shape)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.5, 0.52, 0.58)
	stone.roughness = 0.95
	var stone_dark := StandardMaterial3D.new()
	stone_dark.albedo_color = Color(0.3, 0.31, 0.36)
	stone_dark.roughness = 1.0
	var rune := StandardMaterial3D.new()
	rune.albedo_color = tint
	rune.emission_enabled = true
	rune.emission = tint
	rune.emission_energy_multiplier = 2.5
	# Socle à deux marches
	for step in 2:
		var base := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 2.6 - step * 0.5
		mesh.bottom_radius = 2.75 - step * 0.5
		mesh.height = 0.22
		mesh.radial_segments = 10
		base.mesh = mesh
		base.material_override = stone_dark if step == 0 else stone
		base.position.y = 0.11 + step * 0.22
		add_child(base)
	# Arche de pierres taillées, chacune gravée d'une rune lumineuse
	var count := 11
	for i in count:
		var a := PI * float(i) / float(count - 1)
		var piece := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.55, 0.62, 0.45)
		piece.mesh = box
		piece.material_override = stone if i % 2 == 0 else stone_dark
		piece.position = Vector3(cos(a) * 1.55, 0.44 + 0.2 + sin(a) * 2.2 + (0.0 if i in [0, count - 1] else 0.3), 0)
		if i in [0, count - 1]:
			box.size = Vector3(0.6, 1.4, 0.5)
			piece.position.y = 0.44 + 0.7
		piece.rotation.z = a - PI / 2
		add_child(piece)
		var glyph := MeshInstance3D.new()
		var g := BoxMesh.new()
		g.size = Vector3(0.18, 0.18, 0.04)
		glyph.mesh = g
		glyph.material_override = rune
		glyph.position = Vector3(0, 0, 0.24)
		glyph.rotation.z = PI / 4
		piece.add_child(glyph)
		_stones.append(piece)
	# Pilier de l'arche (clé de voûte)
	var key := MeshInstance3D.new()
	var kb := PrismMesh.new()
	kb.size = Vector3(0.7, 0.55, 0.55)
	key.mesh = kb
	key.material_override = rune
	key.position = Vector3(0, 3.35, 0)
	add_child(key)
	# Voile tourbillonnant
	_disc = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.7, 3.0)
	_disc.mesh = quad
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = SWIRL
	mat.shader = shader
	mat.set_shader_parameter("tint", tint)
	_disc.material_override = mat
	_disc.position.y = 1.95
	add_child(_disc)
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = 2.2
	light.omni_range = 7.0
	light.position = Vector3(0, 2.0, 0.6)
	add_child(light)
	# Étincelles qui montent
	var sparks := CPUParticles3D.new()
	sparks.amount = 40
	sparks.lifetime = 2.0
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sparks.emission_box_extents = Vector3(1.2, 1.4, 0.2)
	sparks.direction = Vector3.UP
	sparks.spread = 20.0
	sparks.gravity = Vector3(0, 0.6, 0)
	sparks.initial_velocity_min = 0.2
	sparks.initial_velocity_max = 0.6
	sparks.scale_amount_min = 0.04
	sparks.scale_amount_max = 0.08
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.albedo_color = tint.lightened(0.4)
	sm.material = spark_mat
	sparks.mesh = sm
	sparks.position.y = 1.9
	add_child(sparks)
	var label := Label3D.new()
	label.text = display_name
	label.font_size = 40
	label.outline_size = 10
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = tint.lightened(0.5)
	label.position.y = 4.1
	label.no_depth_test = true
	add_child(label)


func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	if _disc:
		_disc.scale = Vector3.ONE * (1.0 + 0.03 * sin(t * 2.0))
