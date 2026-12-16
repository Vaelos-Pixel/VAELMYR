class_name CharacterPreview
extends SubViewportContainer
## Le héros en 3D dans l'inventaire, dans son propre petit monde.
## On le tourne seulement en glissant la souris (clic gauche maintenu) : prévu pour les futurs skins.

const DRAG_SPEED := 0.012

var viewport: SubViewport
var pivot: Node3D
var hero: Node3D
var anim: AnimationPlayer
var _weapon_parts: Array[Node3D] = []
var _weapon_default := {}
var _weapon_id := ""
var _dragging := false
var camera: Camera3D
var _stand: Array[Node3D] = []


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.9)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	viewport.add_child(world_env)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 30, 0)
	key.light_energy = 1.25
	key.light_color = Color(1.0, 0.94, 0.85)
	viewport.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, 200, 0)
	rim.light_energy = 0.9
	rim.light_color = Color(0.55, 0.7, 1.0)
	viewport.add_child(rim)

	camera = Camera3D.new()
	camera.fov = 28.0
	camera.position = Vector3(0, 1.15, 4.4)
	viewport.add_child(camera)
	camera.look_at_from_position(camera.position, Vector3(0, 0.88, 0))

	pivot = Node3D.new()
	viewport.add_child(pivot)
	# Socle : disque sombre avec un liseré doré
	var base := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.62
	disc.bottom_radius = 0.66
	disc.height = 0.08
	disc.radial_segments = 40
	base.mesh = disc
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.13, 0.11, 0.1)
	base_mat.metallic = 0.6
	base_mat.roughness = 0.45
	base.material_override = base_mat
	base.position.y = -0.04
	pivot.add_child(base)
	_stand.append(base)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.6
	torus.outer_radius = 0.65
	torus.rings = 40
	ring.mesh = torus
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.75, 0.58, 0.3)
	ring_mat.metallic = 0.9
	ring_mat.roughness = 0.3
	ring.material_override = ring_mat
	pivot.add_child(ring)
	_stand.append(ring)


func setup(hero_id: String) -> void:
	if hero:
		hero.queue_free()
	var scene := load(GameData.hero_model_path(hero_id)) as PackedScene
	if scene == null:
		scene = load(GameData.hero_model_path("gardien"))
	hero = scene.instantiate()
	GameData.hide_hero_tools(hero)
	pivot.add_child(hero)
	_weapon_parts.clear()
	_weapon_default.clear()
	_weapon_id = ""
	for part in ["Weapon", "Offhand"]:
		var node := hero.find_child(part, true, false) as Node3D
		if node:
			_weapon_parts.append(node)
	anim = hero.find_child("AnimationPlayer", true, false)
	if anim and anim.has_animation("idle"):
		anim.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
		anim.play("idle")
	pivot.rotation.y = PI + 0.35  # le héros regarde la caméra (les modèles regardent vers -Z)


## Buste en gros plan (cadre du personnage) : pas de socle, pas de rotation à la souris.
func bust_mode() -> void:
	for node in _stand:
		node.visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	camera.fov = 30.0
	camera.look_at_from_position(Vector3(0.15, 1.56, 2.0), Vector3(0, 1.5, 0))
	pivot.rotation.y = PI + 0.3
	show_weapon(false, false)


## L'arme du héros n'apparaît que si une arme est équipée (comme en jeu).
func show_weapon(visible_weapon: bool, visible_offhand := true) -> void:
	for node in _weapon_parts:
		node.visible = visible_offhand if node.name == "Offhand" else visible_weapon


## Modèle de l'arme de classe équipée (les armes de l'Arsenal ont leur propre .glb).
func set_weapon(id: String) -> void:
	if id == _weapon_id:
		return
	_weapon_id = id
	var path := "res://assets/models/weapons/%s.glb" % id
	var inst: Node = null
	if id != "" and Arsenal.index_of(id) > 0 and ResourceLoader.exists(path):
		inst = (load(path) as PackedScene).instantiate()
	for node in _weapon_parts:
		var mi := node as MeshInstance3D
		if mi == null:
			continue
		if not _weapon_default.has(node.name):
			_weapon_default[node.name] = [mi.mesh, mi.skin]
		var mesh: Mesh = _weapon_default[node.name][0]
		var skin: Skin = _weapon_default[node.name][1]
		if inst:
			var src := inst.find_child(node.name, true, false) as MeshInstance3D
			if src:
				mesh = src.mesh
				skin = src.skin
		mi.mesh = mesh
		mi.skin = skin
	if inst:
		inst.free()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		pivot.rotation.y += event.relative.x * DRAG_SPEED
		accept_event()
