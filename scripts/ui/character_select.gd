extends Node3D
## Écran de sélection des héros, affiché avant d'entrer dans le monde.
## Les six héros se tiennent sur la place de la ville, au coucher du soleil.
## Clic sur un héros, flèches gauche/droite ou boutons : choisir. Entrée : jouer.

const HUB_SCENE := preload("res://assets/models/hub.glb")
const GAME_SCENE := "res://scenes/main.tscn"
const STAGE_CENTER := Vector3(0.0, 0.0, 4.3)
const SPACING := 1.75
const CAMERA_POS := Vector3(0.0, 2.7, 11.8)
const CAMERA_LOOK := Vector3(0.0, 0.55, 3.2)
## Éléments de la ville qui gêneraient la vue sur les héros.
const HIDDEN_HUB_PARTS := ["Bench0", "Bench1", "Bench2", "RoadBanner2-1", "RoadBanner2+1"]
const PICK_LAYER := 16

var _heroes: Array[Node3D] = []
var _anims: Array[AnimationPlayer] = []
var _index := 0
var _camera: Camera3D
var _spot: SpotLight3D
var _base_positions: Array[Vector3] = []

var _name_label: Label
var _role_label: Label
var _desc_label: Label
var _stat_bars := {}


func _ready() -> void:
	_build_world()
	_build_heroes()
	_build_ui()
	var start := 0
	for i in GameData.HEROES.size():
		if GameData.HEROES[i]["id"] == GameData.selected_hero:
			start = i
	_select(start, false)


# --- Décor -------------------------------------------------------------------

func _build_world() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.42, 0.68)
	sky_mat.sky_horizon_color = Color(0.96, 0.8, 0.64)
	sky_mat.ground_horizon_color = Color(0.85, 0.72, 0.6)
	sky_mat.ground_bottom_color = Color(0.25, 0.25, 0.3)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.92, 0.8, 0.7)
	env.fog_density = 0.0035
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.88, 0.74)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-24.0, 35.0, 0.0)
	add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160, 160)
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.4, 0.6, 0.3)
	grass.roughness = 1.0
	plane.material = grass
	ground.mesh = plane
	add_child(ground)
	var hub := HUB_SCENE.instantiate()
	add_child(hub)
	for part in HIDDEN_HUB_PARTS:
		var node := hub.find_child(part, true, false)
		if node:
			node.queue_free()

	_spot = SpotLight3D.new()
	_spot.light_color = Color(1.0, 0.92, 0.75)
	_spot.light_energy = 6.0
	_spot.spot_range = 9.0
	_spot.spot_angle = 16.0
	_spot.shadow_enabled = true
	add_child(_spot)

	_camera = Camera3D.new()
	_camera.fov = 42.0
	add_child(_camera)
	_camera.position = CAMERA_POS
	_camera.look_at(CAMERA_LOOK)


func _build_heroes() -> void:
	var pedestal_mesh := CylinderMesh.new()
	pedestal_mesh.top_radius = 0.6
	pedestal_mesh.bottom_radius = 0.68
	pedestal_mesh.height = 0.18
	pedestal_mesh.radial_segments = 8
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.55, 0.52, 0.48)
	stone.roughness = 1.0
	pedestal_mesh.material = stone
	var count := GameData.HEROES.size()
	for i in count:
		var data: Dictionary = GameData.HEROES[i]
		var x := (i - (count - 1) / 2.0) * SPACING
		var pos := STAGE_CENTER + Vector3(x, 0.0, -0.07 * x * x)
		_base_positions.append(pos + Vector3(0, 0.18, 0))
		var pedestal := MeshInstance3D.new()
		pedestal.mesh = pedestal_mesh
		pedestal.position = pos + Vector3(0, 0.09, 0)
		add_child(pedestal)

		var hero: Node3D = (load(GameData.hero_model_path(data["id"])) as PackedScene).instantiate()
		hero.position = pos + Vector3(0, 0.18, 0)
		# Les modèles regardent vers -Z : on les tourne vers la caméra, un peu vers le centre.
		hero.rotation.y = PI - x * 0.08
		add_child(hero)
		_heroes.append(hero)
		var anim: AnimationPlayer = hero.find_child("AnimationPlayer", true, false)
		if anim:
			anim.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
			anim.animation_finished.connect(_on_anim_finished.bind(anim))
			anim.play("idle")
			anim.seek(randf() * 1.5)
		_anims.append(anim)

		var body := StaticBody3D.new()
		body.collision_layer = PICK_LAYER
		body.collision_mask = 0
		body.set_meta("hero_index", i)
		var shape := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.5
		capsule.height = 2.2
		shape.shape = capsule
		shape.position.y = 1.1
		body.add_child(shape)
		body.position = hero.position
		add_child(body)


func _on_anim_finished(anim_name: StringName, anim: AnimationPlayer) -> void:
	if anim_name == "select":
		anim.play("idle", 0.3)


# --- Interface ---------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	var title := Label.new()
	title.text = "VAELMYR"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55))
	title.add_theme_color_override("font_outline_color", Color(0.18, 0.1, 0.05))
	title.add_theme_constant_override("outline_size", 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 14
	root.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Choisis ton héros"
	subtitle.add_theme_font_size_override("font_size", 26)
	subtitle.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.08))
	subtitle.add_theme_constant_override("outline_size", 8)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	subtitle.offset_top = 100
	root.add_child(subtitle)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.07, 0.1, 0.82)
	style.border_color = Color(0.85, 0.68, 0.35)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_bottom = -118
	panel.custom_minimum_size = Vector2(820, 0)
	root.add_child(panel)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	panel.add_child(columns)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	columns.add_child(box)
	var stats_box := VBoxContainer.new()
	stats_box.add_theme_constant_override("separation", 10)
	stats_box.alignment = BoxContainer.ALIGNMENT_CENTER
	columns.add_child(stats_box)

	_name_label = Label.new()
	_name_label.add_theme_font_size_override("font_size", 40)
	_name_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.5))
	box.add_child(_name_label)
	_role_label = Label.new()
	_role_label.add_theme_font_size_override("font_size", 19)
	_role_label.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	box.add_child(_role_label)
	_desc_label = Label.new()
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.custom_minimum_size = Vector2(430, 0)
	_desc_label.add_theme_font_size_override("font_size", 17)
	box.add_child(_desc_label)
	for stat in GameData.HEROES[0]["stats"]:
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = stat
		label.custom_minimum_size = Vector2(110, 0)
		row.add_child(label)
		var pips := HBoxContainer.new()
		pips.add_theme_constant_override("separation", 5)
		for k in 5:
			var pip := ColorRect.new()
			pip.custom_minimum_size = Vector2(36, 14)
			pips.add_child(pip)
		row.add_child(pips)
		stats_box.add_child(row)
		_stat_bars[stat] = pips

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -104
	bottom.offset_bottom = -36
	root.add_child(bottom)
	var prev := _make_button("◀", 26)
	prev.pressed.connect(func() -> void: _select(_index - 1))
	var play := _make_button("Entrer dans Vaelmyr", 26)
	play.custom_minimum_size = Vector2(320, 64)
	play.pressed.connect(_start_game)
	var next := _make_button("▶", 26)
	next.pressed.connect(func() -> void: _select(_index + 1))
	for b in [prev, play, next]:
		bottom.add_child(b)


func _make_button(text: String, size: int) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", size)
	button.custom_minimum_size = Vector2(72, 64)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.45, 0.25, 0.12, 0.92)
	normal.border_color = Color(0.95, 0.78, 0.4)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.6, 0.35, 0.16, 0.95)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button


# --- Sélection --------------------------------------------------------------

func _select(index: int, animate := true) -> void:
	var count := _heroes.size()
	_index = posmod(index, count)
	var data: Dictionary = GameData.HEROES[_index]
	GameData.selected_hero = data["id"]
	_name_label.text = data["name"]
	_role_label.text = data["role"]
	_desc_label.text = data["desc"]
	for stat in _stat_bars:
		var value: int = data["stats"][stat]
		var pips: HBoxContainer = _stat_bars[stat]
		for k in pips.get_child_count():
			(pips.get_child(k) as ColorRect).color = Color(0.95, 0.75, 0.3) if k < value else Color(1, 1, 1, 0.12)

	var hero := _heroes[_index]
	for i in count:
		var h := _heroes[i]
		var chosen := i == _index
		# Le héros choisi s'avance un peu et grandit.
		var target_pos := _base_positions[i] + (Vector3(0, 0, 0.7) if chosen else Vector3.ZERO)
		var target_scale := Vector3.ONE * (1.12 if chosen else 1.0)
		if animate:
			var tween := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tween.tween_property(h, "scale", target_scale, 0.3)
			tween.tween_property(h, "position", target_pos, 0.3)
		else:
			h.scale = target_scale
			h.position = target_pos
	var anim := _anims[_index]
	if animate and anim and anim.has_animation("select"):
		anim.play("select", 0.2)
	var lit := _base_positions[_index] + Vector3(0, 0, 0.7)
	_spot.global_position = lit + Vector3(0.0, 5.0, 2.5)
	_spot.look_at(lit + Vector3(0, 1.0, 0))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left"):
		_select(_index - 1)
	elif event.is_action_pressed("ui_right"):
		_select(_index + 1)
	elif event.is_action_pressed("ui_accept"):
		_start_game()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var origin := _camera.project_ray_origin(event.position)
		var query := PhysicsRayQueryParameters3D.create(
			origin, origin + _camera.project_ray_normal(event.position) * 100.0, PICK_LAYER)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit["collider"].has_meta("hero_index"):
			var i: int = hit["collider"].get_meta("hero_index")
			if i == _index:
				_start_game()
			else:
				_select(i)


func _start_game() -> void:
	get_tree().change_scene_to_file(GAME_SCENE)
