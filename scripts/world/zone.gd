class_name Zone
extends Node3D
## Une zone du monde (voir WorldMap), construite à la demande quand le joueur y entre :
## sol du biome, forêt et falaises sur les bords, passages vers les zones voisines,
## ressources et monstres de son tier, parfois un lac gelé où pêcher.
## Tout est tiré d'une graine propre à la zone : elle est identique à chaque visite.

signal exit_reached(dir: String)

const TREE_SCENE := preload("res://scenes/world/tree.tscn")
const ROCK_SCENE := preload("res://scenes/world/rock.tscn")
const BUSH_SCENE := preload("res://scenes/world/bush.tscn")
const FIBER_SCENE := preload("res://scenes/world/fiber.tscn")
const HOLE_SCENE := preload("res://scenes/world/fishing_hole.tscn")
const EXIT_WIDTH := 9.0

## Couleurs du sol par biome : neige claire, neige à l'ombre, teinte, couleur de ce qui perce la neige, quantité.
const GROUND := {
	"bois": [Color(0.97, 0.98, 1.0), Color(0.8, 0.86, 0.95), Color(1, 1, 1), Color(0.42, 0.52, 0.33), 0.3],
	"collines": [Color(0.96, 0.96, 0.97), Color(0.8, 0.83, 0.9), Color(0.96, 0.93, 0.9), Color(0.52, 0.46, 0.41), 0.6],
	"foret": [Color(0.9, 0.94, 0.98), Color(0.66, 0.74, 0.86), Color(0.86, 0.9, 0.96), Color(0.33, 0.41, 0.38), 0.5],
	"toundra": [Color(0.97, 0.98, 1.0), Color(0.78, 0.82, 0.98), Color(0.95, 0.94, 1.06), Color(0.6, 0.72, 0.96), 0.55],
	"marais": [Color(0.84, 0.87, 0.88), Color(0.6, 0.66, 0.7), Color(0.88, 0.9, 0.9), Color(0.26, 0.33, 0.34), 0.6],
	"pics": [Color(0.92, 0.92, 0.98), Color(0.66, 0.66, 0.8), Color(0.9, 0.88, 0.98), Color(0.3, 0.28, 0.36), 0.7],
}

const GROUND_SHADER := """
shader_type spatial;
uniform vec3 snow_light : source_color;
uniform vec3 snow_shadow : source_color;
uniform vec3 tint : source_color;
uniform vec3 accent : source_color;
uniform float accent_amount = 0.4;
uniform vec4 exits = vec4(0.0); // est, ouest, sud, nord
uniform vec3 origin;
uniform vec4 lake = vec4(0.0, 0.0, 0.0, 0.0); // x, z, rayon, présent
varying vec3 world_p;
%s
float height(vec2 p) {
	return fbm(p * 0.35) * 0.55 + vnoise(p * 2.4) * 0.3 + vnoise(p * 7.0) * 0.15;
}
float path_mask(vec2 p) {
	float m = 0.0;
	float wob = (vnoise(p * 0.08) - 0.5) * 5.0;
	m = max(m, exits.x * step(0.0, p.x) * smoothstep(3.2, 1.6, abs(p.y + wob)));
	m = max(m, exits.y * step(p.x, 0.0) * smoothstep(3.2, 1.6, abs(p.y + wob)));
	m = max(m, exits.z * step(0.0, p.y) * smoothstep(3.2, 1.6, abs(p.x + wob)));
	m = max(m, exits.w * step(p.y, 0.0) * smoothstep(3.2, 1.6, abs(p.x + wob)));
	m = max(m, smoothstep(9.0, 6.0, length(p))); // place au centre
	return m;
}
void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_p.xz - origin.xz;
	float large = fbm(p * 0.04);
	float mid = fbm(p * 0.22);
	float fine = vnoise(p * 3.0);
	vec3 col = mix(snow_shadow, snow_light, smoothstep(0.25, 0.75, large * 0.6 + mid * 0.4)) * tint;
	// Ce qui perce la neige (herbe, roche, aiguilles, glace...) par plaques
	float patch = smoothstep(0.58, 0.7, fbm(p * 0.09 + 11.0) * 0.7 + mid * 0.3);
	col = mix(col, accent * (0.85 + fine * 0.25), patch * accent_amount);
	// Chemins de terre battue vers les passages
	float path = path_mask(p);
	col = mix(col, vec3(0.58, 0.5, 0.42) * (0.85 + fine * 0.2), path * 0.75);
	// Berges du lac
	if (lake.w > 0.5) {
		float d = length(p - lake.xy);
		col = mix(col, vec3(0.86, 0.92, 1.0), smoothstep(lake.z + 4.0, lake.z, d) * 0.7);
	}
	col *= 0.96 + fine * 0.06;
	ALBEDO = col;
	// Relief : petites bosses de neige (normales calculées à partir du bruit)
	float e = 0.15;
	float h0 = height(p);
	float hx = height(p + vec2(e, 0.0));
	float hz = height(p + vec2(0.0, e));
	vec3 n = normalize(vec3((h0 - hx) * 1.4, 1.0, (h0 - hz) * 1.4));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(0.82, 1.0, path + patch * accent_amount);
	SPECULAR = 0.45;
	vec3 view_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	EMISSION = vec3(1.0) * sparkle(world_p, view_world, 22.0) * (1.0 - path) * (1.0 - patch * accent_amount) * 1.2;
}
"""
static var _ground_shader: Shader

var info: Dictionary = {}
var zone_exits: Dictionary = {}
var lake_center := Vector3.INF
var lake_radius := 15.0
var spawned: Node3D
var _placed: Array[Vector3] = []
var _rng := RandomNumberGenerator.new()
var _half := WorldMap.ZONE_SIZE / 2.0


static func create(id: String) -> Zone:
	var zone := Zone.new()
	zone.info = WorldMap.zone(id)
	zone.name = "Zone_" + id
	zone.position = WorldMap.ORIGIN
	return zone


func _ready() -> void:
	_rng.seed = int(info.get("seed", 1))
	zone_exits = WorldMap.exits(info["id"])
	spawned = Node3D.new()
	spawned.name = "Spawned"
	add_child(spawned)
	if info.get("lake", false):
		var angle := _rng.randf_range(0, TAU)
		lake_center = Vector3(cos(angle), 0, sin(angle)) * _rng.randf_range(26.0, 34.0)
		_build_lake()
	_build_ground()
	_build_border()
	for dir in zone_exits:
		_build_exit(dir, zone_exits[dir])
	_populate_all()
	_bake_navigation()


## Point d'arrivée quand on entre par le bord `dir` (au centre si dir est vide).
func arrival_point(dir: String) -> Vector3:
	if dir == "" or not WorldMap.DIRS.has(dir):
		return global_position + Vector3(0, 0.1, 4)
	var d: Vector2i = WorldMap.DIRS[dir]
	return global_position + Vector3(d.x, 0, d.y) * (_half - 11.0) + Vector3(0, 0.1, 0)


func exit_position(dir: String) -> Vector3:
	var d: Vector2i = WorldMap.DIRS[dir]
	return global_position + Vector3(d.x, 0, d.y) * (_half - 2.0)


# --- Sol, bords, passages ------------------------------------------------------------

func _build_ground() -> void:
	if _ground_shader == null:
		_ground_shader = Shader.new()
		_ground_shader.code = GROUND_SHADER % Snow.NOISE_GLSL
	var colors: Array = GROUND.get(info.get("biome", "bois"), GROUND["bois"])
	var mat := ShaderMaterial.new()
	mat.shader = _ground_shader
	mat.set_shader_parameter("snow_light", colors[0])
	mat.set_shader_parameter("snow_shadow", colors[1])
	mat.set_shader_parameter("tint", colors[2])
	mat.set_shader_parameter("accent", colors[3])
	mat.set_shader_parameter("accent_amount", colors[4])
	mat.set_shader_parameter("origin", global_position)
	mat.set_shader_parameter("exits", Vector4(float(zone_exits.has("est")), float(zone_exits.has("ouest")),
		float(zone_exits.has("sud")), float(zone_exits.has("nord"))))
	if lake_center != Vector3.INF:
		mat.set_shader_parameter("lake", Vector4(lake_center.x, lake_center.z, lake_radius, 1.0))
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 1
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (WorldMap.ZONE_SIZE + 120.0)
	plane.subdivide_width = 8
	plane.subdivide_depth = 8
	mesh.mesh = plane
	mesh.material_override = mat
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(WorldMap.ZONE_SIZE + 120.0, 1.0, WorldMap.ZONE_SIZE + 120.0)
	shape.shape = box
	shape.position.y = -0.5
	body.add_child(shape)
	add_child(body)


## Forêt dense et murs invisibles tout autour, avec une ouverture à chaque passage.
func _build_border() -> void:
	var tree_scene: Node3D = (load("res://assets/models/tree.glb") as PackedScene).instantiate()
	var source := tree_scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = source.mesh
	var transforms: Array[Transform3D] = []
	var attempts := 0
	while transforms.size() < 700 and attempts < 6000:
		attempts += 1
		var p := Vector3(_rng.randf_range(-_half - 40, _half + 40), 0.0, _rng.randf_range(-_half - 40, _half + 40))
		if absf(p.x) < _half - 2.0 and absf(p.z) < _half - 2.0:
			continue
		if _in_exit_corridor(p, 1.5) and maxf(absf(p.x), absf(p.z)) < _half + 9.0:
			continue
		var s := _rng.randf_range(1.3, 2.6)
		var basis := Basis(Vector3.UP, _rng.randf_range(0, TAU)).scaled(Vector3(s, s * _rng.randf_range(0.9, 1.2), s))
		transforms.append(Transform3D(basis, p))
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	var forest := MultiMeshInstance3D.new()
	forest.name = "Forest"
	forest.multimesh = multimesh
	var mat := source.get_active_material(0)
	if mat is StandardMaterial3D:
		forest.material_override = Snow.cover_material(mat, 0.6)
	add_child(forest)
	tree_scene.free()
	# Murs : chaque côté en deux morceaux si un passage s'y ouvre
	for dir in WorldMap.DIRS:
		var d: Vector2i = WorldMap.DIRS[dir]
		var along := Vector3(absf(d.y), 0, absf(d.x)) # direction du mur
		var center := Vector3(d.x, 0, d.y) * (_half + 0.5)
		if zone_exits.has(dir):
			var piece := (WorldMap.ZONE_SIZE - EXIT_WIDTH) / 2.0
			for side: float in [-1.0, 1.0]:
				_wall(center + along * side * (EXIT_WIDTH / 2.0 + piece / 2.0), along, piece)
			# Le passage est fermé un peu plus loin (on ne sort pas de la carte)
			_wall(center + Vector3(d.x, 0, d.y) * 6.0, along, EXIT_WIDTH + 4.0)
			for side: float in [-1.0, 1.0]:
				var cheek: Vector3 = center + Vector3(d.x, 0, d.y) * 3.0 + along * side * (EXIT_WIDTH / 2.0 + 0.5)
				_wall(cheek, Vector3(absf(d.x), 0, absf(d.y)), 6.0)
		else:
			_wall(center, along, WorldMap.ZONE_SIZE + 2.0)


func _wall(at: Vector3, along: Vector3, length: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(1.0, along.x * length), 6.0, maxf(1.0, along.z * length))
	shape.shape = box
	body.add_child(shape)
	body.position = at + Vector3(0, 3, 0)
	add_child(body)


func _in_exit_corridor(p: Vector3, margin: float) -> bool:
	for dir in zone_exits:
		var d: Vector2i = WorldMap.DIRS[dir]
		var axis := Vector2(d.x, d.y)
		var along := Vector2(p.x, p.z).dot(axis)
		var across := absf(Vector2(p.x, p.z).dot(Vector2(-axis.y, axis.x)))
		if along > _half - 30.0 and across < EXIT_WIDTH / 2.0 + margin:
			return true
	return false


## Passage : deux piliers de pierre, une arche, une bannière lumineuse et le nom de la zone voisine.
func _build_exit(dir: String, target: String) -> void:
	var d: Vector2i = WorldMap.DIRS[dir]
	var gate := Node3D.new()
	gate.name = "Exit_" + dir
	gate.position = Vector3(d.x, 0, d.y) * (_half - 1.0)
	gate.rotation.y = atan2(float(d.x), float(d.y))
	add_child(gate)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.55, 0.55, 0.6)
	stone.roughness = 0.95
	var target_info := WorldMap.zone(target)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = target_info.get("color", Color.WHITE)
	glow.emission_enabled = true
	glow.emission = target_info.get("color", Color.WHITE)
	glow.emission_energy_multiplier = 1.6
	for side: float in [-1.0, 1.0]:
		_box(gate, Vector3(1.1, 4.6, 1.1), Vector3(side * (EXIT_WIDTH / 2.0 - 0.2), 2.3, 0), stone)
		_box(gate, Vector3(1.4, 0.4, 1.4), Vector3(side * (EXIT_WIDTH / 2.0 - 0.2), 4.7, 0), stone)
	_box(gate, Vector3(EXIT_WIDTH + 0.6, 0.6, 0.9), Vector3(0, 4.9, 0), stone)
	_box(gate, Vector3(EXIT_WIDTH - 1.6, 0.12, 0.2), Vector3(0, 4.45, -0.4), glow)
	Snow.apply_cover(gate, 0.6)
	var light := OmniLight3D.new()
	light.light_color = target_info.get("color", Color.WHITE)
	light.light_energy = 1.2
	light.omni_range = 7.0
	light.position = Vector3(0, 3.0, -1.0)
	gate.add_child(light)
	var label := Label3D.new()
	label.text = "%s\n%s" % [target_info.get("name", target), "Ville · zone sûre" if target == "town" else "Zone " + WorldMap.tier_text(target_info)]
	label.font_size = 40
	label.pixel_size = 0.007
	label.outline_size = 12
	label.modulate = target_info.get("color", Color.WHITE).lerp(Color.WHITE, 0.35)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 6.2, 0)
	gate.add_child(label)
	var area := Area3D.new()
	area.name = "Trigger"
	area.collision_layer = 0
	area.collision_mask = 0xFFFF
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(EXIT_WIDTH, 3.0, 2.5)
	shape.shape = box
	shape.position = Vector3(0, 1.5, 1.6)
	area.add_child(shape)
	gate.add_child(area)
	area.body_entered.connect(func(body: Node3D):
		if body is Player:
			exit_reached.emit(dir))


func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)
	if size.y > 1.0:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		shape.shape = bs
		body.add_child(shape)
		body.position = at
		parent.add_child(body)


# --- Lac gelé ----------------------------------------------------------------------

func _build_lake() -> void:
	var ice := MeshInstance3D.new()
	ice.name = "Lake"
	var disc := CylinderMesh.new()
	disc.top_radius = lake_radius
	disc.bottom_radius = lake_radius
	disc.height = 0.04
	disc.radial_segments = 48
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.8, 0.94)
	mat.roughness = 0.12
	mat.metallic = 0.15
	mat.metallic_specular = 0.9
	disc.material = mat
	ice.mesh = disc
	ice.position = lake_center + Vector3(0, 0.03, 0)
	add_child(ice)
	var fish_tier := clampi(int(info["tier"]), 1, GameData.MAX_TIER)
	for i in 7:
		var a := TAU * i / 7.0 + _rng.randf_range(-0.2, 0.2)
		var r := _rng.randf_range(3.0, lake_radius - 3.0)
		var hole: ResourceNode = HOLE_SCENE.instantiate()
		hole.item_id = GameData.tier_id("fish", fish_tier if i % 3 != 0 else maxi(1, fish_tier - 1))
		hole.position = lake_center + Vector3(cos(a) * r, 0.0, sin(a) * r)
		spawned.add_child(hole)
		_placed.append(hole.position)


# --- Ressources, monstres, décor ---------------------------------------------------

func _populate_all() -> void:
	var t := int(info["tier"])
	var biome: Dictionary = WorldMap.BIOMES[t]
	var list := [["res", GameData.tier_id("wood", t), 34], ["res", GameData.tier_id("stone", t), 22],
		["res", GameData.tier_id("fiber", t), 18], ["deco", biome["deco"], biome["deco_count"]]]
	if t > 1:
		list.append_array([["res", GameData.tier_id("wood", t - 1), 6], ["res", GameData.tier_id("stone", t - 1), 6]])
	if t <= 2:
		list.append(["res", "berries", 14])
	var mobs: Array = biome["mobs"]
	list.append(["mob", mobs[0], 10])
	list.append(["mob", mobs[1], 8])
	for entry in list:
		_populate(entry[0], entry[1], entry[2])


func _populate(kind: String, id: String, count: int) -> void:
	var created := 0
	var attempts := 0
	var spacing := 2.6 if kind == "res" else 7.0 if kind == "mob" else 3.5
	var limit := _half - 5.0
	while created < count and attempts < count * 80:
		attempts += 1
		var point := Vector3(_rng.randf_range(-limit, limit), 0.0, _rng.randf_range(-limit, limit))
		if point.length() < (22.0 if kind == "mob" else 9.0):
			continue # le centre reste calme
		if lake_center != Vector3.INF and point.distance_to(lake_center) < lake_radius + 2.0:
			continue
		if _in_exit_corridor(point, 6.0 if kind == "mob" else 1.0):
			continue
		if (absf(point.x) < 3.5 and zone_exits.has("sud" if point.z > 0 else "nord")) or \
				(absf(point.z) < 3.5 and zone_exits.has("est" if point.x > 0 else "ouest")):
			if kind != "mob":
				continue # chemins dégagés
		if not _is_free(point, spacing):
			continue
		match kind:
			"res": _spawn_resource(id, point)
			"mob":
				var mob := Mob.create(id)
				mob.position = point
				spawned.add_child(mob)
			"deco": _spawn_deco(id, point)
		_placed.append(point)
		created += 1


func _spawn_resource(item_id: String, point: Vector3) -> void:
	var family: String = GameData.ITEMS[item_id].get("family", "")
	var scene: PackedScene = {"wood": TREE_SCENE, "stone": ROCK_SCENE, "fiber": FIBER_SCENE}.get(family, BUSH_SCENE)
	var node: ResourceNode = scene.instantiate()
	node.item_id = item_id
	node.position = point
	var visual := node.get_node_or_null("Visual") as Node3D
	if visual:
		visual.rotation.y = _rng.randf_range(0.0, TAU)
		visual.scale = Vector3.ONE * _rng.randf_range(0.85, 1.2)
	spawned.add_child(node)


func _spawn_deco(kind: String, point: Vector3) -> void:
	var path: String = {"boulder": "res://assets/models/rock.glb", "pine": "res://assets/models/tree.glb",
		"deadtree": "res://assets/models/tree.glb", "crystal": "res://assets/models/crystal.glb"}[kind]
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = point
	var model: Node3D = (load(path) as PackedScene).instantiate()
	model.rotation.y = _rng.randf_range(0, TAU)
	var s := _rng.randf_range(2.2, 4.2) if kind == "boulder" else _rng.randf_range(1.4, 2.2) if kind in ["pine", "deadtree"] else _rng.randf_range(0.9, 1.8)
	model.scale = Vector3.ONE * s
	if kind == "deadtree":
		model.scale = Vector3(s * 0.7, s * 1.1, s * 0.7)
	body.add_child(model)
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = {"boulder": 0.8 * s, "pine": 0.4 * s, "deadtree": 0.3 * s, "crystal": 0.45 * s}[kind]
	cylinder.height = 3.0
	shape.shape = cylinder
	shape.position.y = 1.5
	body.add_child(shape)
	match kind:
		"pine": Snow.apply_cover(model, 0.7, PackedStringArray(), Color(0.75, 0.82, 0.95))
		"deadtree": Snow.apply_cover(model, 0.35, PackedStringArray(), Color(0.45, 0.42, 0.45))
		"boulder": Snow.apply_cover(model, 0.7, PackedStringArray(), Color(0.95, 0.9, 0.85) if info["tier"] < 6 else Color(0.6, 0.55, 0.7))
		"crystal":
			if info["tier"] >= 6:
				Snow.apply_cover(model, 0.0, PackedStringArray(), Color(1.4, 1.1, 0.6))
			var light := OmniLight3D.new()
			light.light_color = Color(1.0, 0.8, 0.45) if info["tier"] >= 6 else Color(0.6, 0.85, 1.0)
			light.light_energy = 0.8
			light.omni_range = 4.0
			light.position.y = 1.2
			body.add_child(light)
	spawned.add_child(body)


func _is_free(point: Vector3, spacing: float) -> bool:
	for other in _placed:
		if other.distance_to(point) < spacing:
			return false
	return true


func _bake_navigation() -> void:
	var navmesh := NavigationMesh.new()
	navmesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navmesh.geometry_collision_mask = 1 | 8
	navmesh.agent_radius = 0.5
	navmesh.agent_height = 2.0
	navmesh.agent_max_climb = 0.25
	navmesh.cell_size = 0.3
	navmesh.cell_height = 0.25
	var h := _half + 1.0
	navmesh.filter_baking_aabb = AABB(Vector3(-h, -2, -h), Vector3(h * 2, 8, h * 2))
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(navmesh, source, self)
	NavigationServer3D.bake_from_source_geometry_data(navmesh, source)
	var region := NavigationRegion3D.new()
	region.name = "Navigation"
	region.navigation_mesh = navmesh
	add_child(region)
