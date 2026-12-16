class_name Island
extends Node3D
## Île personnelle (débloquée par un premier premium, à toi pour toujours) : une grande île avec sa
## maison, son ponton et dix parcelles carrées où bâtir maisons et fermes, puis un îlot de plus à
## chaque niveau, relié par une passerelle. Modèles : tools/blender/build_island.py.

const ORIGIN := Vector3(-4000, 0, 0)
const MAIN_R := 22.0
const PLOT := 6.0
## Centres des parcelles (x, z), mêmes valeurs que PLOTS dans build_island.py (z = -y Blender)
const PLOTS := [Vector2(-4.25, -2.5), Vector2(4.25, -2.5), Vector2(-11.75, -2.5), Vector2(11.75, -2.5),
	Vector2(-4.25, 5.0), Vector2(4.25, 5.0), Vector2(-11.75, 5.0), Vector2(11.75, 5.0), Vector2(-4.25, 12.5), Vector2(4.25, 12.5)]
const ISLET_R := 6.5
const BRIDGE_LEN := 11.0
const ISLET_DIST := MAIN_R - 0.5 + BRIDGE_LEN + ISLET_R - 0.5
const DOCK_END := MAIN_R + 8.6
## Îlots dans l'ordre des niveaux 2 à 6 : modèle et direction depuis le centre (x, z)
const ISLETS := [
	{"kind": "garden", "dir": Vector2(1, 0)},
	{"kind": "workshop", "dir": Vector2(-1, 0)},
	{"kind": "vault", "dir": Vector2(0, -1)},
	{"kind": "stable", "dir": Vector2(0.7071, -0.7071)},
	{"kind": "lighthouse", "dir": Vector2(-0.7071, -0.7071)},
]
const INFO := {"id": "island", "name": "Ton île", "tier": 0, "color": Color(0.55, 0.85, 0.75),
	"desc": "Île personnelle · zone sûre", "cell": Vector2i(99, 99)}

const WATER_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 deep : source_color = vec4(0.10, 0.30, 0.46, 1.0);
uniform vec4 shallow : source_color = vec4(0.26, 0.58, 0.70, 1.0);
uniform vec4 foam : source_color = vec4(0.92, 0.97, 1.0, 1.0);
uniform vec3 origin;
uniform vec4 isles[6];
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(world.x * 0.18 + TIME * 1.1) * 0.06 + cos(world.z * 0.22 + TIME * 0.9) * 0.06;
}
void fragment() {
	float shore = 1e5;
	for (int i = 0; i < 6; i++) {
		if (isles[i].z > 0.0) {
			shore = min(shore, length(world.xz - origin.xz - isles[i].xy) - isles[i].z);
		}
	}
	float near = clamp(1.0 - shore / 9.0, 0.0, 1.0);
	vec3 col = mix(deep.rgb, shallow.rgb, near * near);
	float ripple = sin(shore * 2.2 - TIME * 1.6) * 0.5 + 0.5;
	float band = smoothstep(0.82, 1.0, ripple) * clamp(1.0 - shore / 3.5, 0.0, 1.0);
	col = mix(col, foam.rgb, band * 0.7 + smoothstep(1.2, 0.0, shore) * 0.6);
	ALBEDO = col;
	ROUGHNESS = 0.18;
	METALLIC = 0.1;
	SPECULAR = 0.7;
	float t = TIME * 0.35;
	NORMAL_MAP = vec3(0.5 + sin(world.x * 0.9 + t * 3.0) * 0.06, 0.5 + cos(world.z * 1.1 + t * 2.0) * 0.06, 1.0);
}
"""

var level := 1
var mounts: Array = [] ## montures possédées, à faire paître sur l'îlot écurie
var player: Player ## pour lire les parcelles (bâtiments, cultures, travailleurs)
var _plot_nodes: Array = []
var _walls: StaticBody3D


static func create(island_level: int, owned_mounts: Array = [], owner: Player = null) -> Island:
	var island := Island.new()
	island.name = "Island"
	island.level = clampi(island_level, 1, Content.ISLAND_LEVELS.size())
	island.mounts = owned_mounts
	island.player = owner
	island.position = ORIGIN
	return island


func islet_center(index: int) -> Vector3:
	var d: Vector2 = ISLETS[index]["dir"]
	return Vector3(d.x, 0, d.y) * ISLET_DIST


func islet_count() -> int:
	return level - 1


func arrival_point() -> Vector3:
	return global_position + Vector3(0, 0.1, DOCK_END - 2.0)


func _ready() -> void:
	_walls = StaticBody3D.new()
	_walls.name = "Walls"
	_walls.collision_layer = 1
	add_child(_walls)
	_build_sea()
	_add_model("island_main", Vector3.ZERO, 0.0)
	_floor_disc(Vector3.ZERO, MAIN_R + 0.6)
	var openings: Array = [Vector2(0, 1)]  # le ponton au sud
	for i in islet_count():
		openings.append(ISLETS[i]["dir"])
	_ring_walls(Vector3.ZERO, MAIN_R + 0.35, openings)
	_dock()
	_house_collider()
	for i in islet_count():
		_build_islet(i)
	_spawn_people()
	for i in PLOTS.size():
		var holder := Node3D.new()
		holder.name = "Plot_%d" % i
		holder.position = plot_center(i)
		add_child(holder)
		_plot_nodes.append(holder)
		refresh_plot(i)
	if player:
		player.island_changed.connect(_on_island_changed)
	_bake_navigation()


func plot_center(index: int) -> Vector3:
	return Vector3(PLOTS[index].x, 0, PLOTS[index].y)


func plot_count() -> int:
	return int(Content.ISLAND_LEVELS[level - 1]["plots"])


func _on_island_changed() -> void:
	for i in PLOTS.size():
		refresh_plot(i)


## (Re)construit le contenu d'une parcelle : panneau, maison avec coffres et travailleurs, ou ferme et plants.
func refresh_plot(index: int) -> void:
	var holder: Node3D = _plot_nodes[index]
	for child in holder.get_children():
		holder.remove_child(child)
		child.queue_free()
	var locked := index >= plot_count()
	var data: Dictionary = player.plot(index) if player else {"b": ""}
	var kind: String = "" if locked else data["b"]
	var spot := IslandPlot.make(index, kind, locked)
	holder.add_child(spot)
	if locked:
		var post := _sign(Color(0.5, 0.5, 0.55))
		post.position = Vector3(0, 0, PLOT * 0.5 - 0.6)
		holder.add_child(post)
		return
	match kind:
		"house":
			holder.add_child(_model("plot_house"))
			var body := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(4.7, 3.0, 3.7)
			shape.shape = box
			shape.position = Vector3(0, 1.5, -1.1)
			body.add_child(shape)
			holder.add_child(body)
			for c in int(data["chests"]):
				var chest := _model("chest_small")
				chest.position = Vector3(-2.0 + c * 0.0, 0, 0.6 + c * 0.75)
				chest.rotation.y = PI / 2
				holder.add_child(chest)
			for b in int(data["beds"]):
				var bed := _model("bed")
				bed.position = Vector3(2.05, 0, 0.2 + b * 1.15)
				bed.rotation.y = PI / 2
				bed.scale = Vector3.ONE * 0.85
				holder.add_child(bed)
			var workers: Array = data["workers"]
			for k in workers.size():
				var model_name: String = Content.WORKERS[workers[k]["trade"]]["model"]
				var scene := load("res://assets/models/npcs/%s.glb" % model_name) as PackedScene
				if scene:
					var npc: Node3D = scene.instantiate()
					npc.position = Vector3(-0.9 + k * 0.9, 0, 1.9)
					npc.rotation.y = 0.3 * (k - 1)
					holder.add_child(npc)
					var anim := npc.find_child("AnimationPlayer", true, false) as AnimationPlayer
					if anim and anim.has_animation("idle"):
						anim.play("idle")
						anim.seek(randf() * 2.0)
		"farm":
			holder.add_child(_model("plot_farm"))
			if data["crop"] != "":
				var grow := 0.15 + 0.85 * player.crop_progress(index)
				for row in 5:
					for k in 6:
						var crop := _model("crop")
						crop.position = Vector3(-1.9 + k * 0.84, 0.1, 2.0 - row * 1.0)
						crop.rotation.y = (row * 7 + k) * 0.9
						crop.scale = Vector3(0.9, grow * 1.2, 0.9) * (0.8 + 0.2 * grow)
						holder.add_child(crop)
		_:
			var post := _sign(Color(0.95, 0.8, 0.35))
			post.position = Vector3(0, 0, PLOT * 0.5 - 0.6)
			holder.add_child(post)


func _model(file: String) -> Node3D:
	var scene: PackedScene = load("res://assets/models/island/%s.glb" % file)
	return scene.instantiate()


## Petit panneau de bois (parcelle libre ou verrouillée).
func _sign(color: Color) -> Node3D:
	var root := Node3D.new()
	var post := MeshInstance3D.new()
	var pole := BoxMesh.new()
	pole.size = Vector3(0.12, 1.2, 0.12)
	post.mesh = pole
	post.position.y = 0.6
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.4, 0.27, 0.16)
	pole.material = wood
	root.add_child(post)
	var board := MeshInstance3D.new()
	var plank := BoxMesh.new()
	plank.size = Vector3(0.9, 0.5, 0.08)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.emission_enabled = true
	paint.emission = color * 0.25
	plank.material = paint
	board.mesh = plank
	board.position.y = 1.15
	root.add_child(board)
	return root


func _add_model(file: String, at: Vector3, yaw: float) -> Node3D:
	var scene: PackedScene = load("res://assets/models/island/%s.glb" % file)
	var node: Node3D = scene.instantiate()
	node.position = at
	node.rotation.y = yaw
	add_child(node)
	return node


func _build_sea() -> void:
	var sea := MeshInstance3D.new()
	sea.name = "Sea"
	var plane := PlaneMesh.new()
	plane.size = Vector2(700, 700)
	plane.subdivide_width = 90
	plane.subdivide_depth = 90
	sea.mesh = plane
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = WATER_SHADER
	mat.shader = shader
	mat.set_shader_parameter("origin", global_position)
	var isles: Array[Vector4] = [Vector4(0, 0, MAIN_R + 1.2, 0)]
	for i in 5:
		var c := islet_center(i)
		isles.append(Vector4(c.x, c.z, ISLET_R + 1.0, 0) if i < islet_count() else Vector4.ZERO)
	isles[0].z = MAIN_R + 1.2
	mat.set_shader_parameter("isles", isles)
	sea.material_override = mat
	sea.position = Vector3(0, -0.55, 0)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)


## Sol invisible et plat (le dessus des îles est à y = 0).
func _floor_disc(center: Vector3, radius: float) -> void:
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = 1.0
	shape.shape = cylinder
	shape.position = center + Vector3(0, -0.5, 0)
	_walls.add_child(shape)


func _floor_box(center: Vector3, size: Vector3, yaw: float) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	shape.rotation.y = yaw
	_walls.add_child(shape)


## Garde-fous invisibles au bord d'une île, sauf aux passerelles et au ponton.
func _ring_walls(center: Vector3, radius: float, openings: Array) -> void:
	var count := int(radius * 2.6)
	var seg := TAU * radius / count
	for i in count:
		var a := TAU * (i + 0.5) / count
		var dir := Vector2(cos(a), sin(a))
		var blocked := false
		for open in openings:
			if absf(dir.angle_to(open)) * radius < 1.5 + seg * 0.5:
				blocked = true
		if blocked:
			continue
		var p := center + Vector3(dir.x, 0, dir.y) * radius
		_floor_box(p + Vector3(0, 1.0, 0), Vector3(seg * 1.08, 2.0, 0.4), -a + PI / 2.0)


func _dock() -> void:
	var length := DOCK_END - MAIN_R + 1.0
	var mid := MAIN_R - 1.0 + length / 2.0
	_floor_box(Vector3(0, -0.5, mid), Vector3(3.0, 1.0, length), 0.0)
	for side: float in [-1.0, 1.0]:
		_floor_box(Vector3(side * 1.6, 1.0, mid + 0.6), Vector3(0.3, 2.0, length - 1.2), 0.0)
	_floor_box(Vector3(0, 1.0, DOCK_END + 0.3), Vector3(3.2, 2.0, 0.3), 0.0)


func _house_collider() -> void:
	_floor_box(Vector3(0, 1.6, -14.5), Vector3(6.6, 3.2, 5.2), 0.0)


func _build_islet(index: int) -> void:
	var info: Dictionary = ISLETS[index]
	var dir: Vector2 = info["dir"]
	var center := islet_center(index)
	var yaw := atan2(-dir.x, -dir.y)  # l'entrée de l'îlot fait face à l'île principale
	var basis := Basis(Vector3.UP, yaw)
	_add_model("islet_" + info["kind"], center, yaw)
	_floor_disc(center, ISLET_R + 0.5)
	_ring_walls(center, ISLET_R + 0.25, [-dir])
	# Passerelle : le modèle s'étend vers -Z depuis son origine
	var start := Vector3(dir.x, 0, dir.y) * (MAIN_R - 0.5)
	var bridge := _add_model("bridge", start, atan2(-dir.x, -dir.y))
	bridge.name = "Bridge_" + info["kind"]
	var mid := start + Vector3(dir.x, 0, dir.y) * BRIDGE_LEN * 0.5
	var along := atan2(dir.x, dir.y)
	_floor_box(mid + Vector3(0, -0.5, 0), Vector3(2.4, 1.0, BRIDGE_LEN + 1.0), along)
	var side := Vector3(-dir.y, 0, dir.x)
	for s: float in [-1.0, 1.0]:
		_floor_box(mid + side * 1.35 * s + Vector3(0, 1.0, 0), Vector3(0.3, 2.0, BRIDGE_LEN - 2.0), along)
	match info["kind"]:
		"workshop":
			var bench := Workbench.create("sawmill")
			bench.position = center + basis * Vector3(-2.2, 0, 1.6)
			add_child(bench)
		"vault":
			var banker := Npc.create("Ylva")
			banker.position = center + basis * Vector3(1.1, 0, 1.9)
			banker.rotation.y = yaw
			add_child(banker)
			_floor_box(center + basis * Vector3(0, 1.4, -1.0), Vector3(4.8, 2.8, 4.0), yaw)
		"lighthouse":
			var light := OmniLight3D.new()
			light.light_color = Color(0.55, 0.9, 1.0)
			light.light_energy = 3.0
			light.omni_range = 22.0
			light.position = center + Vector3(0, 8.8, 0)
			add_child(light)
			_floor_box(center + Vector3(0, 1.5, 0), Vector3(3.2, 3.0, 3.2), yaw)
		"stable":
			_floor_box(center + basis * Vector3(0.8, 1.0, -2.4), Vector3(5.8, 2.0, 3.2), yaw)
			for k in mounts.size():
				var id: String = mounts[k]
				var model: PackedScene = load(Content.MOUNTS[id]["model"])
				var animal: Node3D = model.instantiate()
				animal.position = center + basis * Vector3(-2.4 + 1.6 * (k % 4), 0, 1.0 + 1.3 * int(k / 4.0))
				animal.rotation.y = yaw + 0.4 * (k % 3) - 0.4
				add_child(animal)
		_:
			pass


func _spawn_people() -> void:
	var hedda := Npc.create("Hedda")
	hedda.position = Vector3(2.6, 0, MAIN_R - 3.2)
	hedda.rotation.y = 0.5
	add_child(hedda)


func _bake_navigation() -> void:
	var navmesh := NavigationMesh.new()
	navmesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navmesh.geometry_collision_mask = 1
	navmesh.agent_radius = 0.45
	navmesh.agent_height = 2.0
	navmesh.agent_max_climb = 0.25
	navmesh.cell_size = 0.25
	navmesh.cell_height = 0.25
	navmesh.filter_baking_aabb = AABB(Vector3(-60, -2, -60), Vector3(120, 6, 120))
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(navmesh, source, self)
	NavigationServer3D.bake_from_source_geometry_data(navmesh, source)
	var region := NavigationRegion3D.new()
	region.name = "Navigation"
	region.navigation_mesh = navmesh
	add_child(region)
