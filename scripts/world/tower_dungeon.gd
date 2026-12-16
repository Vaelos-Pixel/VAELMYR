class_name TowerDungeon
extends Dungeon
## Tour de l'Ombre : le hall (quatre portails d'étage) ou un étage élémentaire.
##
## Un étage est une suite de salles reliées par des couloirs, vers le nord (-Z) :
## l'entrée, cinq salles gardées puis la salle du seigneur. Une barrière magique ferme la sortie
## de chaque salle gardée ; elle tombe quand tous ses monstres sont vaincus, et la salle suivante
## se réveille. Le seigneur appelle des renforts à 66 % et 33 % de vie. À sa mort : coffre,
## gemme de son élément, portails vers la ville et vers le hall.
##
## Le décor vient du kit Blender assets/models/dungeons/<élément>/ (build_tower.py).

const TILE := 4.0
const CORRIDOR := 12.0
const ROOM_SIZES := [Vector2(16, 12), Vector2(20, 20), Vector2(24, 16), Vector2(20, 24), Vector2(28, 20), Vector2(24, 24),
	Vector2(32, 28)]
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
var room_index := 0 ## salle à vider (1..5), 6 = seigneur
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


func _process(delta: float) -> void:
	_flicker(delta)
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
		var first := not _player.tower_cleared.has(dungeon_id)
		_player.clear_tower_floor(dungeon_id)
		_player.add_gem(element)
		var big := first or randf() < Content.GEM_BIG_DROP
		if big:
			_player.add_gem(element, 1, "big")
		_player.message.emit("%s vaincu ! Le coffre contenait %d argent et %s." % [
			GameData.MOBS["%s_boss" % element]["name"], info["bonus"],
			"une grande gemme et une petite" if big else "une %s" % String(Content.GEMS[element]["name"]).to_lower()])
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
	plane.size = Vector2(200, 360)
	under.mesh = plane
	var void_mat := StandardMaterial3D.new()
	void_mat.albedo_color = Color(info["color"]).darkened(0.92)
	void_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	under.material_override = void_mat
	under.position = Vector3(0, -0.6, -130)
	add_child(under)
	for i in rooms.size():
		_build_room(body, i)
		_decorate_room(i)
		if i < rooms.size() - 1:
			_build_corridor(body, i)
			_decorate_corridor(i)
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
	for k in int(CORRIDOR / TILE):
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
	navmesh.filter_baking_aabb = AABB(Vector3(-24, -2, -280), Vector3(48, 6, 300))
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(navmesh, source, self)
	NavigationServer3D.bake_from_source_geometry_data(navmesh, source)
	var region := NavigationRegion3D.new()
	region.name = "Navigation"
	region.navigation_mesh = navmesh
	add_child(region)


# --- Décors : bannières, torches, cercles runiques, tapis, particules, estrade du seigneur ----------

const RUNE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec4 tint : source_color = vec4(0.6, 0.4, 1.0, 1.0);
uniform float speed = 0.15;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + TIME * speed;
	float ring1 = smoothstep(0.03, 0.0, abs(r - 0.92)) + smoothstep(0.02, 0.0, abs(r - 0.82));
	float ring2 = smoothstep(0.025, 0.0, abs(r - 0.5));
	float ticks = step(0.86, fract(a * 24.0 / 6.2832)) * step(0.83, r) * step(r, 0.91);
	float star = smoothstep(0.03, 0.0, abs(r - 0.66 - 0.12 * cos(a * 5.0))) * step(r, 0.82);
	float core = smoothstep(0.35, 0.0, r) * 0.25;
	float glow = ring1 + ring2 * 0.8 + ticks + star * 0.9 + core;
	float pulse = 0.75 + 0.25 * sin(TIME * 1.6);
	ALBEDO = tint.rgb * glow * pulse;
	ALPHA = clamp(glow, 0.0, 1.0) * step(r, 1.0) * 0.85;
	ALBEDO *= ALPHA;
}
"""

var _flames: Array = [] ## [OmniLight3D, énergie de base, phase] : lumières qui vacillent


func _flicker(delta_time: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	for f in _flames:
		var light: OmniLight3D = f[0]
		if is_instance_valid(light):
			light.light_energy = float(f[1]) * (0.82 + 0.12 * sin(t * 9.0 + float(f[2])) + 0.06 * sin(t * 23.0 + float(f[2]) * 2.0))


func _unshaded(color: Color, energy := 2.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _solid(color: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


func _mesh(mesh: Mesh, mat: Material, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	add_child(mi)
	return mi


## Bannière accrochée à un mur : tissu à la couleur de l'étage, liseré d'or, emblème lumineux.
func _banner(at: Vector3, inward: Vector3) -> void:
	var yaw := _facing(inward)
	var root := Node3D.new()
	root.position = at
	root.rotation.y = yaw
	add_child(root)
	var cloth_color: Color = Color(info["color"]).darkened(0.55)
	var rod := BoxMesh.new()
	rod.size = Vector3(1.5, 0.08, 0.08)
	var gold := _solid(Color(0.9, 0.72, 0.35), 0.4)
	gold.metallic = 0.7
	_child_mesh(root, rod, gold, Vector3(0, 3.05, -0.05))
	var cloth := BoxMesh.new()
	cloth.size = Vector3(1.2, 2.1, 0.04)
	_child_mesh(root, cloth, _solid(cloth_color), Vector3(0, 1.95, 0))
	var tail := PrismMesh.new()
	tail.size = Vector3(1.2, 0.4, 0.04)
	_child_mesh(root, tail, _solid(cloth_color), Vector3(0, 0.7, 0), Vector3(0, 0, PI))
	for x in [-0.56, 0.56]:
		var edge := BoxMesh.new()
		edge.size = Vector3(0.06, 2.1, 0.05)
		_child_mesh(root, edge, gold, Vector3(x, 1.95, -0.005))
	var emblem := CylinderMesh.new()
	emblem.top_radius = 0.26
	emblem.bottom_radius = 0.26
	emblem.height = 0.03
	emblem.radial_segments = 6
	_child_mesh(root, emblem, _unshaded(info["light"], 2.2), Vector3(0, 2.1, -0.04), Vector3(PI / 2, 0, 0))


func _child_mesh(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Applique murale : support de fer, flamme de la couleur de l'étage et lumière qui vacille.
func _sconce(at: Vector3, inward: Vector3) -> void:
	var root := Node3D.new()
	root.position = at
	root.rotation.y = _facing(inward)
	add_child(root)
	var iron := _solid(Color(0.18, 0.17, 0.2), 0.6)
	var arm := BoxMesh.new()
	arm.size = Vector3(0.1, 0.1, 0.5)
	_child_mesh(root, arm, iron, Vector3(0, 0, -0.25))
	var cup := CylinderMesh.new()
	cup.top_radius = 0.18
	cup.bottom_radius = 0.08
	cup.height = 0.2
	cup.radial_segments = 8
	_child_mesh(root, cup, iron, Vector3(0, 0.08, -0.5))
	var flame := SphereMesh.new()
	flame.radius = 0.14
	flame.height = 0.4
	flame.radial_segments = 8
	flame.rings = 4
	_child_mesh(root, flame, _unshaded(info["light"], 5.0), Vector3(0, 0.32, -0.5))
	var light := OmniLight3D.new()
	light.light_color = info["light"]
	light.light_energy = 1.4
	light.omni_range = 6.0
	light.omni_attenuation = 1.4
	light.position = Vector3(0, 0.5, -0.7)
	root.add_child(light)
	_flames.append([light, 1.4, _rng.randf() * 10.0])


## Grand cercle runique lumineux au sol, qui tourne doucement.
func _rune_circle(at: Vector3, radius: float, speed := 0.15) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(radius * 2.0, radius * 2.0)
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = RUNE_SHADER
	mat.shader = shader
	mat.set_shader_parameter("tint", Color(info["light"]))
	mat.set_shader_parameter("speed", speed)
	var mi := _mesh(quad, mat, at + Vector3(0, 0.06, 0), Vector3(-PI / 2, 0, 0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Tapis le long de l'allée centrale, bordé d'or.
func _runner(from_z: float, to_z: float) -> void:
	var length := absf(to_z - from_z)
	var mid := (from_z + to_z) * 0.5
	var carpet := BoxMesh.new()
	carpet.size = Vector3(2.2, 0.03, length)
	var mi := _mesh(carpet, _solid(Color(info["color"]).darkened(0.72)), Vector3(0, 0.035, mid))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gold := _solid(Color(0.85, 0.66, 0.3), 0.5)
	for x in [-1.05, 1.05]:
		var edge := BoxMesh.new()
		edge.size = Vector3(0.12, 0.035, length)
		var e := _mesh(edge, gold, Vector3(x, 0.04, mid))
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Particules d'ambiance : bulles (eau), filets de vent (air), braises (feu), étoiles (cosmique).
func _motes(c: Vector3, size: Vector2) -> void:
	var p := GPUParticles3D.new()
	p.amount = int(clampf(size.x * size.y / 6.0, 30.0, 110.0))
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.position = c + Vector3(0, 2.0, 0)
	p.visibility_aabb = AABB(Vector3(-size.x, -3, -size.y), Vector3(size.x * 2.0, 10, size.y * 2.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(size.x * 0.45, 1.8, size.y * 0.45)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.15
	pm.initial_velocity_max = 0.5
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	match element:
		"water":
			pm.gravity = Vector3(0, 0.25, 0)
		"air":
			pm.direction = Vector3(1, 0.1, 0.3)
			pm.initial_velocity_min = 0.8
			pm.initial_velocity_max = 1.8
		"fire":
			pm.gravity = Vector3(0, 0.6, 0)
			pm.initial_velocity_max = 0.9
		"cosmic":
			pm.initial_velocity_max = 0.15
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.add_point(0.8, Color(1, 1, 1, 1))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09) if element != "air" else Vector2(0.4, 0.03)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES if element != "air" else BaseMaterial3D.BILLBOARD_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(info["light"]).lightened(0.35)
	quad.material = m
	p.draw_pass_1 = quad
	add_child(p)


## Estrade du seigneur : trois marches, deux grands braseros et un cercle runique.
func _dais(c: Vector3, hd: float) -> void:
	var stone := _solid(Color(info["color"]).darkened(0.78), 0.95)
	var trim := _solid(Color(0.85, 0.66, 0.3), 0.5)
	var z := c.z - hd + 4.2
	for k in 3:
		var step := BoxMesh.new()
		step.size = Vector3(12.0 - k * 2.5, 0.18, 7.0 - k * 1.6)
		_mesh(step, stone, Vector3(0, 0.09 + k * 0.18, z))
		var lip := BoxMesh.new()
		lip.size = Vector3(12.0 - k * 2.5, 0.05, 0.1)
		_mesh(lip, trim, Vector3(0, 0.18 + k * 0.18, z + (7.0 - k * 1.6) * 0.5))
	_rune_circle(Vector3(0, 0.54, z), 2.6, 0.4)
	for sx in [-1.0, 1.0]:
		var at := Vector3(sx * 7.5, 0, z + 2.0)
		var bowl := CylinderMesh.new()
		bowl.top_radius = 0.7
		bowl.bottom_radius = 0.35
		bowl.height = 0.5
		bowl.radial_segments = 10
		var foot := CylinderMesh.new()
		foot.top_radius = 0.18
		foot.bottom_radius = 0.4
		foot.height = 1.1
		foot.radial_segments = 8
		var iron := _solid(Color(0.16, 0.15, 0.18), 0.6)
		_mesh(foot, iron, at + Vector3(0, 0.55, 0))
		_mesh(bowl, iron, at + Vector3(0, 1.3, 0))
		var fire := SphereMesh.new()
		fire.radius = 0.55
		fire.height = 1.1
		_mesh(fire, _unshaded(info["light"], 4.5), at + Vector3(0, 1.75, 0))
		var light := OmniLight3D.new()
		light.light_color = info["light"]
		light.light_energy = 3.0
		light.omni_range = 11.0
		light.position = at + Vector3(0, 2.4, 0)
		add_child(light)
		_flames.append([light, 3.0, _rng.randf() * 10.0])


## Décore une salle : bannières sur les murs latéraux, appliques, tapis, cercle runique, particules.
func _decorate_room(i: int) -> void:
	var room: Dictionary = rooms[i]
	var c: Vector3 = room["center"]
	var size: Vector2 = room["size"]
	var hw := size.x * 0.5
	var hd := size.y * 0.5
	var last := i == rooms.size() - 1
	# Bannières et appliques, en alternance le long des murs est et ouest
	var nz := int(size.y / TILE)
	for iz in range(1, nz - 1):
		var zz := c.z - hd + TILE * (iz + 0.5)
		for side in [-1.0, 1.0]:
			var wall_x: float = side * (hw - 0.05)
			if iz % 2 == 1:
				_banner(Vector3(wall_x, 0, zz), Vector3(-side, 0, 0))
			else:
				_sconce(Vector3(wall_x, 2.4, zz), Vector3(-side, 0, 0))
	# Bannières de part et d'autre de la porte nord
	if not last:
		for sx in [-1.0, 1.0]:
			_banner(Vector3(sx * 3.6, 0, c.z - hd - 0.05), Vector3(0, 0, 1))
	_runner(c.z + hd, c.z - hd)
	if last and not hall:
		_dais(c, hd)
	else:
		_rune_circle(c, minf(hw, hd) * (0.42 if i > 0 else 0.3))
	_motes(c, size)


func _decorate_corridor(i: int) -> void:
	var a: Dictionary = rooms[i]
	var start: float = a["center"].z - a["size"].y * 0.5 - 0.8
	var end := start - CORRIDOR + 1.6
	_runner(start, end)
	var n := int(CORRIDOR / TILE)
	for k in n:
		var zz: float = a["center"].z - a["size"].y * 0.5 - TILE * (k + 0.5)
		var side := -1.0 if k % 2 == 0 else 1.0
		_sconce(Vector3(side * (TILE * 0.5 - 0.05), 2.3, zz), Vector3(-side, 0, 0))
