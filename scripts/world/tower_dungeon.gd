class_name TowerDungeon
extends Dungeon
## Tour de l'Ombre : le hall (quatre portails d'étage) ou un étage élémentaire.
##
## Un étage est une suite de salles reliées par des couloirs, vers le nord (-Z) :
## l'entrée, trois salles gardées puis la salle du seigneur. Une barrière magique ferme la sortie
## de chaque salle gardée ; elle tombe quand tous ses monstres sont vaincus, et la salle suivante
## se réveille. Le seigneur appelle des renforts à 66 % et 33 % de vie. À sa mort : coffre,
## gemme de son élément, portails vers la ville et vers le hall.
##
## Le décor vient du kit Blender assets/models/dungeons/<élément>/ (build_tower.py).

const TILE := 4.0
const CORRIDOR := 8.0
const ROOM_SIZES := [Vector2(16, 12), Vector2(20, 20), Vector2(24, 16), Vector2(20, 20), Vector2(28, 24)]
const HALL_SIZE := Vector2(32, 24)
const BARRIER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec4 tint : source_color = vec4(0.6, 0.4, 1.0, 1.0);
uniform float fade = 1.0;
void fragment() {
	float wave = sin(UV.x * 18.0 + TIME * 2.5) * 0.5 + 0.5;
	float rise = fract(UV.y * 3.0 - TIME * 0.6);
	float edge = smoothstep(0.0, 0.12, UV.y) * smoothstep(1.0, 0.75, UV.y);
	ALBEDO = tint.rgb * (0.6 + wave * 0.6 + rise * 0.4);
	ALPHA = edge * (0.35 + wave * 0.25) * fade;
	ALBEDO *= ALPHA;
}
"""

var element := ""
var theme := "" ## dossier du kit de décor (l'élément, ou « shadow » pour le hall)
var hall := false
var rooms: Array = [] ## {"center": Vector3, "size": Vector2, "mobs": Array, "barrier": Node3D}
var room_index := 0 ## salle à vider (1..3), 4 = seigneur
var lord: Mob
var _lord_phase := 0
var _cache := {}
var _rng := RandomNumberGenerator.new()


static func make(id: String) -> TowerDungeon:
	var d := TowerDungeon.new()
	d.dungeon_id = id
	d.name = "Dungeon"
	return d


func _ready() -> void:
	hall = dungeon_id == Content.TOWER_HALL
	if hall:
		info = {"name": "Tour de l'Ombre", "tier": 0, "color": Color(0.7, 0.5, 1.0), "light": Color(0.6, 0.45, 1.0)}
		theme = "shadow"
	else:
		info = Content.TOWER[dungeon_id]
		element = info["element"]
		theme = element
	_rng.seed = hash(dungeon_id)
	add_to_group("tower")
	_build()
	_player = get_tree().get_first_node_in_group("players") as Player
	if _player:
		_silver_at_start = _player.silver
		_player.silver_changed.connect(_on_silver)
	if not hall:
		room_index = 1
		get_tree().create_timer(1.2).timeout.connect(func(): _wake_room(1))


func banner_text() -> String:
	if hall:
		return "Quatre étages, quatre seigneurs. Choisis un portail."
	return "Étage %d · tier %d · vide chaque salle, puis affronte %s" % [info["floor"], info["tier"],
		GameData.MOBS["%s_boss" % element]["name"]]


func entrance() -> Vector3:
	var first: Dictionary = rooms[0]
	return global_position + first["center"] + Vector3(0, 0.1, first["size"].y * 0.5 - 3.0)


func status_text() -> String:
	if hall:
		return "Étages vaincus : %d / %d" % [_player.tower_cleared.size() if _player else 0, Content.TOWER_ORDER.size()]
	if done:
		return "Étage vaincu !"
	if room_index < rooms.size() - 1:
		return "Salle %d / %d · monstres : %d" % [room_index, rooms.size() - 2, _alive_in(room_index)]
	if is_instance_valid(lord) and not lord.is_dead():
		return "%s · %d %%" % [lord.display_name, roundi(lord.health.ratio() * 100.0)]
	return "Le seigneur : renforts %d" % _alive_in(room_index)


func _alive_in(index: int) -> int:
	if index < 0 or index >= rooms.size():
		return 0
	return (rooms[index]["mobs"] as Array).size()


# --- Combat ------------------------------------------------------------------------------

func _wake_room(index: int) -> void:
	if not is_inside_tree() or done or index >= rooms.size():
		return
	var room: Dictionary = rooms[index]
	var c: Vector3 = room["center"]
	var half: Vector2 = room["size"] * 0.5 - Vector2(3.0, 3.0)
	if index == rooms.size() - 1:
		lord = _spawn_mob("%s_boss" % element, c + Vector3(0, 0.1, -half.y * 0.5), index, true)
		for k in 2:
			_spawn_mob("%s_brute" % element, c + Vector3((k * 2 - 1) * half.x * 0.55, 0.1, -half.y * 0.2), index, false)
	else:
		var kinds: Array = info["rooms"][index - 1]
		for i in kinds.size():
			# Brutes au fond, le reste en petits groupes répartis dans la salle
			var kind: String = kinds[i]
			var at: Vector3
			if kind == "brute":
				at = c + Vector3(_rng.randf_range(-half.x, half.x) * 0.5, 0.1, -half.y * _rng.randf_range(0.5, 0.9))
			else:
				var group := i % 3
				var gx := (group - 1) * half.x * 0.65
				at = c + Vector3(gx + _rng.randf_range(-1.8, 1.8), 0.1, _rng.randf_range(-half.y, half.y * 0.35))
			_spawn_mob("%s_%s" % [element, kind], at, index, false)
	progress_changed.emit()


func _spawn_mob(mob_id: String, at: Vector3, room: int, is_lord: bool) -> Mob:
	var mob := Mob.create(mob_id)
	mob.dungeon_boss = is_lord
	mob.no_respawn = true
	var range_v: Array = info["silver"]
	mob.silver_range = Vector2i(range_v[0], range_v[1]) * (5 if is_lord else 1)
	mob.position = at
	mob.rotation.y = PI
	add_child(mob)
	var room_size: Vector2 = rooms[room]["size"]
	mob.aggro_radius = maxf(mob.aggro_radius, maxf(room_size.x, room_size.y) * (0.9 if is_lord else 0.55))
	mob.health.died.connect(func(): _on_room_mob_died(mob, room))
	(rooms[room]["mobs"] as Array).append(mob)
	alive.append(mob)
	_spawn_flash(at)
	return mob


func _on_room_mob_died(mob: Mob, room: int) -> void:
	(rooms[room]["mobs"] as Array).erase(mob)
	alive.erase(mob)
	progress_changed.emit()
	if done or room != room_index or not (rooms[room]["mobs"] as Array).is_empty():
		return
	if room == rooms.size() - 1:
		if not is_instance_valid(lord) or lord.is_dead():
			_victory()
		return
	_open_barrier(room)
	room_index += 1
	if _player:
		_player.message.emit("La barrière se dissipe : la salle suivante s'éveille...")
	Sfx.play("portal", -6.0)
	get_tree().create_timer(0.8).timeout.connect(func(): _wake_room(room_index))


func _process(_delta: float) -> void:
	if done or not is_instance_valid(lord) or lord.is_dead():
		return
	var ratio := lord.health.ratio()
	if (_lord_phase == 0 and ratio < 0.66) or (_lord_phase == 1 and ratio < 0.33):
		_lord_phase += 1
		_call_reinforcements()


func _call_reinforcements() -> void:
	var index := rooms.size() - 1
	var c: Vector3 = rooms[index]["center"]
	var adds: Array = info["adds"]
	for i in adds.size():
		var a := TAU * float(i) / adds.size() + _lord_phase
		_spawn_mob("%s_%s" % [element, adds[i]], lord.position + Vector3(cos(a) * 3.5, 0, sin(a) * 3.5).limit_length(9.0), index, false)
	if _player:
		_player.message.emit("%s appelle ses serviteurs !" % lord.display_name)
	CombatFx.cast_flash(lord, Color(info["color"]))
	CombatFx._shock_ring(self, lord.global_position + Vector3(0, 0.2, 0), Color(info["color"]), 7.0, 0.7, true)
	progress_changed.emit()


func _victory() -> void:
	if done:
		return
	done = true
	var boss_room: Dictionary = rooms[rooms.size() - 1]
	var c: Vector3 = boss_room["center"]
	if _player:
		_player.add_silver(int(info["bonus"]))
		_player.clear_tower_floor(dungeon_id)
		_player.add_gem(element)
		_player.message.emit("%s vaincu ! Le coffre contenait %d argent et une %s." % [
			GameData.MOBS["%s_boss" % element]["name"], info["bonus"], String(Content.GEMS[element]["name"]).to_lower()])
		_player.give_title("explorateur")
	_spawn_chest_at(c + Vector3(0, 0, -2.0))
	var home := Portal.create(true, Color(1.0, 0.85, 0.45))
	home.display_name = "Retour en ville"
	home.position = c + Vector3(-4.0, 0, -boss_room["size"].y * 0.5 + 3.0)
	add_child(home)
	var back := Portal.create(false, info["color"])
	back.target = Content.TOWER_HALL
	back.display_name = "Hall de la tour"
	back.position = c + Vector3(4.0, 0, -boss_room["size"].y * 0.5 + 3.0)
	add_child(back)
	progress_changed.emit()
	finished.emit(true)


func _spawn_chest_at(at: Vector3) -> void:
	_spawn_chest()
	var chest := get_child(get_child_count() - 1) as Node3D
	chest.position = at


func _open_barrier(room: int) -> void:
	var barrier: Node3D = rooms[room].get("barrier")
	if not is_instance_valid(barrier):
		return
	(barrier.get_node("Shape") as CollisionShape3D).set_deferred("disabled", true)
	var veil := barrier.get_node("Veil") as MeshInstance3D
	var mat := veil.material_override as ShaderMaterial
	var tween := create_tween()
	tween.tween_method(func(v: float): mat.set_shader_parameter("fade", v), 1.0, 0.0, 0.9)
	tween.tween_callback(barrier.queue_free)
	_spawn_flash(barrier.position)


# --- Construction ---------------------------------------------------------------------------

func _piece(piece: String) -> PackedScene:
	if not _cache.has(piece):
		var path := "res://assets/models/dungeons/%s/%s.glb" % [theme, piece]
		_cache[piece] = load(path) if ResourceLoader.exists(path) else null
	return _cache[piece]


func _place(piece: String, at: Vector3, yaw := 0.0) -> Node3D:
	var scene := _piece(piece)
	var node: Node3D = scene.instantiate() if scene else Node3D.new()
	node.position = at
	node.rotation.y = yaw
	add_child(node)
	return node


## Rotation qui tourne la face décorée d'un mur (vers -Z) dans la direction `inward`.
static func _facing(inward: Vector3) -> float:
	return atan2(-inward.x, -inward.z)


func _build() -> void:
	var sizes: Array = [HALL_SIZE] if hall else ROOM_SIZES
	var z := 0.0
	for i in sizes.size():
		var size: Vector2 = sizes[i]
		if i > 0:
			z -= size.y * 0.5
		rooms.append({"center": Vector3(0, 0, z), "size": size, "mobs": []})
		z -= size.y * 0.5 + CORRIDOR
	var body := StaticBody3D.new()
	body.name = "Walls"
	body.collision_layer = 1
	add_child(body)
	# Le vide autour (pas de ciel ni de neige sous les dalles)
	var under := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160, 220)
	under.mesh = plane
	var void_mat := StandardMaterial3D.new()
	void_mat.albedo_color = Color(info["color"]).darkened(0.92)
	void_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	under.material_override = void_mat
	under.position = Vector3(0, -0.6, -70)
	add_child(under)
	for i in rooms.size():
		_build_room(body, i)
		if i < rooms.size() - 1:
			_build_corridor(body, i)
	if hall:
		_build_hall()
	_bake_navigation()


func _collider(body: StaticBody3D, size: Vector3, at: Vector3, yaw := 0.0) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	shape.rotation.y = yaw
	body.add_child(shape)


func _build_room(body: StaticBody3D, i: int) -> void:
	var room: Dictionary = rooms[i]
	var c: Vector3 = room["center"]
	var size: Vector2 = room["size"]
	var hw := size.x * 0.5
	var hd := size.y * 0.5
	var last := i == rooms.size() - 1
	# Sol : dalles de 4 m, dalle runique au centre
	_collider(body, Vector3(size.x, 1.0, size.y), c + Vector3(0, -0.5, 0))
	var nx := int(size.x / TILE)
	var nz := int(size.y / TILE)
	for ix in nx:
		for iz in nz:
			var at := c + Vector3(-hw + TILE * (ix + 0.5), 0, -hd + TILE * (iz + 0.5))
			var rune := absf(at.x - c.x) < TILE * 0.6 and absf(at.z - c.z) < TILE * 0.6
			_place("floor_rune" if rune else "floor", at, PI * 0.5 * ((ix + iz) % 4))
	# Murs : nord (haut, avec porte), est / ouest (hauts), sud (bas, pour garder la vue)
	var door_north := not last
	var door_south := i > 0
	for ix in nx:
		var x := -hw + TILE * (ix + 0.5)
		var is_door := absf(x) < TILE * 0.6
		if not (is_door and door_north):
			_place("wall", c + Vector3(x, 0, -hd - 0.4), _facing(Vector3(0, 0, 1)))
			_collider(body, Vector3(TILE, 3.4, 0.8), c + Vector3(x, 1.7, -hd - 0.4))
		if not (is_door and door_south):
			_place("wall_low", c + Vector3(x, 0, hd + 0.4), _facing(Vector3(0, 0, -1)))
			_collider(body, Vector3(TILE, 1.2, 0.8), c + Vector3(x, 0.6, hd + 0.4))
	if door_north:
		_place("arch", c + Vector3(0, 0, -hd - 0.4), _facing(Vector3(0, 0, 1)))
	for iz in nz:
		var zz := -hd + TILE * (iz + 0.5)
		for side in [-1.0, 1.0]:
			_place("wall", c + Vector3(side * (hw + 0.4), 0, zz), _facing(Vector3(-side, 0, 0)))
			_collider(body, Vector3(0.8, 3.4, TILE), c + Vector3(side * (hw + 0.4), 1.7, zz))
	# Piliers aux angles, lumières à leur sommet
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var at := c + Vector3(sx * (hw - 1.0), 0, sz * (hd - 1.0))
			_place("pillar", at, _rng.randf() * TAU)
			_collider(body, Vector3(1.3, 4.0, 1.3), at + Vector3(0, 2.0, 0))
			_glow_orb(at + Vector3(0, 4.55, 0))
			if sz < 0.0 or size.y >= 20.0:
				_light(at + Vector3(0, 4.9, 0), 2.8, 12.0)
	# Grande salle : deux piliers de plus au milieu des côtés
	if size.x >= 24.0:
		for sx in [-1.0, 1.0]:
			var at := c + Vector3(sx * (hw - 5.0), 0, 0)
			_place("pillar", at, 0.0)
			_collider(body, Vector3(1.3, 4.0, 1.3), at + Vector3(0, 2.0, 0))
			_glow_orb(at + Vector3(0, 4.55, 0))
			_light(at + Vector3(0, 4.9, 0), 2.8, 12.0)
	# Décors élémentaires le long des murs
	var props := ["prop_a", "prop_b", "prop_c"]
	var count := 2 if i == 0 else 4
	for k in count:
		var sx := -1.0 if k % 2 == 0 else 1.0
		var at := c + Vector3(sx * (hw - _rng.randf_range(2.2, 3.4)), 0, _rng.randf_range(-hd + 3.0, hd - 3.0))
		if absf(at.z - c.z) < 2.5 and size.x >= 24.0:
			at.z += 4.0
		_place(props[(k + i) % 3], at, _rng.randf() * TAU)
		_collider(body, Vector3(1.4, 2.0, 1.4), at + Vector3(0, 1.0, 0))
	# Éboulis et petits décors (versions réduites) au pied des murs
	for k in 4 + i:
		var side := _rng.randi_range(0, 2)
		var at2: Vector3
		if side == 0:
			at2 = c + Vector3(_rng.randf_range(-hw + 1.5, hw - 1.5), 0, -hd + _rng.randf_range(0.8, 1.6))
		else:
			at2 = c + Vector3((hw - _rng.randf_range(0.8, 1.6)) * (1.0 if side == 1 else -1.0), 0, _rng.randf_range(-hd + 2.0, hd - 2.0))
		if absf(at2.x - c.x) < 3.0 and at2.z < c.z:
			continue
		var small := _place(props[_rng.randi_range(0, 2)], at2, _rng.randf() * TAU)
		small.scale = Vector3.ONE * _rng.randf_range(0.4, 0.6)
	# Barrière à la sortie des salles gardées
	if not hall and i >= 1 and not last:
		room["barrier"] = _barrier(c + Vector3(0, 0, -hd - 0.4))
	# Lumière d'ambiance au centre
	_light(c + Vector3(0, 6.0, 0), 1.6, maxf(size.x, size.y) * 0.8)


func _build_corridor(body: StaticBody3D, i: int) -> void:
	var a: Dictionary = rooms[i]
	var start: float = a["center"].z - a["size"].y * 0.5 - 0.8
	var end := start - CORRIDOR + 1.6
	var mid := (start + end) * 0.5
	_collider(body, Vector3(TILE, 1.0, CORRIDOR + 1.6), Vector3(0, -0.5, mid))
	for k in 2:
		var zz: float = a["center"].z - a["size"].y * 0.5 - TILE * (k + 0.5)
		_place("floor", Vector3(0, 0, zz), PI * 0.5 * k)
		for side in [-1.0, 1.0]:
			_place("wall", Vector3(side * (TILE * 0.5 + 0.4), 0, zz), _facing(Vector3(-side, 0, 0)))
			_collider(body, Vector3(0.8, 3.4, TILE), Vector3(side * (TILE * 0.5 + 0.4), 1.7, zz))
	_light(Vector3(0, 3.5, mid), 1.4, 7.0)


func _barrier(at: Vector3) -> Node3D:
	var barrier := StaticBody3D.new()
	barrier.collision_layer = 1
	barrier.position = at
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3(TILE + 0.4, 4.0, 0.8)
	shape.shape = box
	shape.position.y = 2.0
	barrier.add_child(shape)
	var veil := MeshInstance3D.new()
	veil.name = "Veil"
	var quad := QuadMesh.new()
	quad.size = Vector2(TILE, 3.6)
	veil.mesh = quad
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = BARRIER
	mat.shader = shader
	mat.set_shader_parameter("tint", Color(info["color"]))
	veil.material_override = mat
	veil.position = Vector3(0, 1.8, 0.3)
	barrier.add_child(veil)
	add_child(barrier)
	return barrier


## Orbe lumineux au sommet d'un pilier (le halo vient du « glow » de l'environnement).
func _glow_orb(at: Vector3) -> void:
	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.3
	sphere.height = 0.6
	sphere.radial_segments = 10
	sphere.rings = 6
	orb.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = info["light"]
	mat.emission_enabled = true
	mat.emission = info["light"]
	mat.emission_energy_multiplier = 4.0
	orb.material_override = mat
	orb.position = at
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(orb)


func _light(at: Vector3, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = info["light"]
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = 1.2
	light.position = at
	add_child(light)


## Hall : un portail par étage, la sortie vers la ville au sud.
func _build_hall() -> void:
	var c: Vector3 = rooms[0]["center"]
	for i in Content.TOWER_ORDER.size():
		var id: String = Content.TOWER_ORDER[i]
		var floor_info: Dictionary = Content.TOWER[id]
		var open := _player_or_scene().tower_floor_open(id) if _player_or_scene() else i == 0
		var portal := Portal.create(false, floor_info["color"] if open else Color(0.4, 0.4, 0.45))
		portal.target = id
		portal.locked = not open
		portal.display_name = "Étage %d · %s%s" % [i + 1, floor_info["name"], "" if open else " (scellé)"]
		portal.position = c + Vector3(-10.5 + 7.0 * i, 0, -6.5)
		add_child(portal)
	var home := Portal.create(true, Color(1.0, 0.85, 0.45))
	home.display_name = "Retour en ville"
	home.position = c + Vector3(11.0, 0, 6.0)
	home.rotation.y = -PI * 0.25
	add_child(home)
	_place("prop_a", c + Vector3(-11.0, 0, 6.0))
	_place("prop_b", c + Vector3(-6.0, 0, 9.0))
	_place("prop_c", c + Vector3(0, 0, -1.0))


func _player_or_scene() -> Player:
	if _player:
		return _player
	return get_tree().get_first_node_in_group("players") as Player


func _bake_navigation() -> void:
	var navmesh := NavigationMesh.new()
	navmesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navmesh.geometry_collision_mask = 1
	navmesh.agent_radius = 0.5
	navmesh.agent_height = 2.0
	navmesh.agent_max_climb = 0.25
	navmesh.cell_size = 0.25
	navmesh.cell_height = 0.25
	navmesh.filter_baking_aabb = AABB(Vector3(-24, -2, -140), Vector3(48, 6, 160))
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(navmesh, source, self)
	NavigationServer3D.bake_from_source_geometry_data(navmesh, source)
	var region := NavigationRegion3D.new()
	region.name = "Navigation"
	region.navigation_mesh = navmesh
	add_child(region)
