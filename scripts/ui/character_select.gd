extends Node3D
## Écran des personnages, affiché avant d'entrer dans le monde (place de la ville, soir de Noël).
##
## Deux modes :
## - Liste : les 2 emplacements de personnages (sauvegardés dans user://). On choisit, on joue
##   ou on supprime ; un emplacement libre propose d'en créer un.
## - Création : les six héros sont alignés. On choisit une classe (clic, flèches, boutons),
##   on tape un nom, puis « Créer le personnage ».

const HUB_SCENE := preload("res://assets/models/hub.glb")
const GAME_SCENE := "res://scenes/main.tscn"
const STAGE_CENTER := Vector3(0.0, 0.0, 4.3)
const SPACING := 1.75
const CAMERA_POS := Vector3(0.0, 2.7, 11.8)
const CAMERA_LOOK := Vector3(0.0, 0.55, 3.2)
## Éléments de la ville qui gêneraient la vue sur les héros.
const HIDDEN_HUB_PARTS := ["Bench0", "Bench1", "Bench2", "RoadBanner2-1", "RoadBanner2+1", "Snowman0"]
const PICK_LAYER := 16

const GOLD := Color(1.0, 0.86, 0.5)
const TEXT_DIM := Color(0.7, 0.68, 0.64)

enum Mode { LIST, CREATE }

var _mode := Mode.LIST
var _slots: Array = []
var _slot_index := 0

var _heroes: Array[Node3D] = []
var _anims: Array[AnimationPlayer] = []
var _pedestals: Array[Node3D] = []
var _index := 0
var _camera: Camera3D
var _spot: SpotLight3D
var _base_positions: Array[Vector3] = []

var _subtitle: Label
# Mode liste
var _list_ui: Control
var _slot_buttons: Array[Button] = []
var _play_button: Button
var _delete_button: Button
var _confirm: ConfirmationDialog
var _slot_name_label: Label
# Mode création
var _create_ui: Control
var _name_label: Label
var _role_label: Label
var _desc_label: Label
var _stat_bars := {}
var _name_edit: LineEdit
var _error_label: Label
var _emblem: SkillIcon
var _skill_icons: Array[SkillIcon] = []
var _passives_label: RichTextLabel
var _slot_emblems: Array[SkillIcon] = []
var _runes: Array[StandardMaterial3D] = []
var _hero_labels: Array[Label3D] = []
var _beam: MeshInstance3D


func _ready() -> void:
	Engine.time_scale = 1.0
	_build_world()
	_build_heroes()
	_build_ui()
	_slots = SaveData.load_slots()
	# Reprend le dernier personnage joué s'il existe, sinon le premier emplacement rempli.
	_slot_index = 0
	if GameData.current_slot >= 0 and _slot_filled(GameData.current_slot):
		_slot_index = GameData.current_slot
	elif not _slot_filled(0) and _slot_filled(1):
		_slot_index = 1
	_show_list()


# --- Décor -------------------------------------------------------------------

func _build_world() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.05, 0.06, 0.16)
	sky_mat.sky_horizon_color = Color(0.55, 0.32, 0.36)
	sky_mat.ground_horizon_color = Color(0.4, 0.28, 0.32)
	sky_mat.ground_bottom_color = Color(0.2, 0.2, 0.28)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.glow_enabled = true
	env.glow_intensity = 1.0
	env.glow_bloom = 0.08
	env.fog_enabled = true
	env.fog_light_color = Color(0.32, 0.3, 0.45)
	env.fog_density = 0.018
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.1
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.62, 0.66, 1.0)
	sun.light_energy = 0.55
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-24.0, 35.0, 0.0)
	add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160, 160)
	plane.material = Snow.ground_material()
	ground.mesh = plane
	add_child(ground)
	var hub := HUB_SCENE.instantiate()
	add_child(hub)
	for part in HIDDEN_HUB_PARTS:
		var node := hub.find_child(part, true, false)
		if node:
			node.queue_free()
	for node in hub.find_children("Garland*", "", true, false):
		node.queue_free()  # les guirlandes passaient devant les héros
	# Braseros de part et d'autre de la scène : lumière chaude et flammes
	for side in [-1.0, 1.0]:
		var brazier := _make_brazier()
		brazier.position = STAGE_CENTER + Vector3(side * 6.4, 0, -0.6)
		add_child(brazier)
	var tree := hub.find_child("ChristmasTree", true, false) as Node3D
	if tree:
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.75, 0.42)
		glow.light_energy = 2.0
		glow.omni_range = 8.0
		glow.position = Vector3(0, 3.0, 1.0)
		tree.add_child(glow)

	var snow := Snow.create(16.0, 1500)
	snow.position = Vector3(0, 12, 2)
	add_child(snow)

	_spot = SpotLight3D.new()
	_spot.light_color = Color(1.0, 0.92, 0.75)
	_spot.light_energy = 14.0
	_spot.spot_range = 10.0
	_spot.spot_angle = 15.0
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
	stone.albedo_color = Color(0.22, 0.2, 0.24)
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
		_pedestals.append(pedestal)
		_decorate_pedestal(pedestal, _class_color(data["id"]), data["name"])

		var hero: Node3D = (load(GameData.hero_model_path(data["id"])) as PackedScene).instantiate()
		GameData.hide_hero_tools(hero)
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


# --- Décor de la scène : socles, braseros, faisceau --------------------------------

const CLASS_LOOK := {"gardien": ["shield", Color(0.55, 0.75, 1.0)], "pretre": ["sun", Color(1.0, 0.88, 0.45)],
	"archer": ["arrow", Color(0.55, 0.95, 0.45)], "mage": ["nova", Color(0.7, 0.5, 1.0)],
	"berserker": ["whirl", Color(1.0, 0.4, 0.25)], "assassin": ["dagger", Color(0.75, 0.4, 1.0)]}


func _class_color(id: String) -> Color:
	return CLASS_LOOK.get(id, ["sword", GOLD])[1]


func _class_glyph(id: String) -> String:
	return CLASS_LOOK.get(id, ["sword", GOLD])[0]


## Anneau de runes lumineuses (couleur de la classe) et liseré doré sur le socle, nom gravé devant.
func _decorate_pedestal(pedestal: MeshInstance3D, color: Color, title: String) -> void:
	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.6
	torus.outer_radius = 0.66
	torus.rings = 24
	torus.ring_segments = 6
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.85, 0.66, 0.32)
	gold.metallic = 0.8
	gold.roughness = 0.35
	torus.material = gold
	rim.mesh = torus
	rim.position.y = 0.09
	pedestal.add_child(rim)
	var rune := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.72
	ring.outer_radius = 0.8
	ring.rings = 32
	ring.ring_segments = 4
	var glow := StandardMaterial3D.new()
	glow.albedo_color = color
	glow.emission_enabled = true
	glow.emission = color
	glow.emission_energy_multiplier = 0.6
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material = glow
	rune.mesh = ring
	rune.position.y = -0.07
	rune.scale.y = 0.2
	pedestal.add_child(rune)
	_runes.append(glow)
	var label := Label3D.new()
	label.text = title.to_upper()
	label.font_size = 40
	label.pixel_size = 0.005
	label.outline_size = 10
	label.modulate = Color(0.8, 0.76, 0.7)
	label.outline_modulate = Color(0.05, 0.04, 0.06)
	label.rotation.x = -PI / 2.6
	label.position = Vector3(0, 0.1, 0.95)
	pedestal.add_child(label)
	_hero_labels.append(label)


func _make_brazier() -> Node3D:
	var root := Node3D.new()
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.12, 0.11, 0.12)
	iron.metallic = 0.6
	var stand := MeshInstance3D.new()
	var leg := CylinderMesh.new()
	leg.top_radius = 0.08
	leg.bottom_radius = 0.18
	leg.height = 1.2
	leg.material = iron
	stand.mesh = leg
	stand.position.y = 0.6
	root.add_child(stand)
	var bowl := MeshInstance3D.new()
	var cup := CylinderMesh.new()
	cup.top_radius = 0.42
	cup.bottom_radius = 0.2
	cup.height = 0.3
	cup.radial_segments = 8
	cup.material = iron
	bowl.mesh = cup
	bowl.position.y = 1.32
	root.add_child(bowl)
	var fire := CPUParticles3D.new()
	fire.amount = 40
	fire.lifetime = 0.7
	fire.position.y = 1.45
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.22
	fire.direction = Vector3.UP
	fire.spread = 12.0
	fire.gravity = Vector3(0, 1.2, 0)
	fire.initial_velocity_min = 0.6
	fire.initial_velocity_max = 1.3
	fire.scale_amount_min = 0.6
	fire.scale_amount_max = 1.2
	var flame := SphereMesh.new()
	flame.radius = 0.09
	flame.height = 0.18
	flame.radial_segments = 6
	flame.rings = 3
	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.vertex_color_use_as_albedo = true
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame.material = flame_mat
	fire.mesh = flame
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.85, 0.35, 1.0))
	ramp.set_color(1, Color(0.9, 0.2, 0.05, 0.0))
	fire.color_ramp = ramp
	root.add_child(fire)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 3.0
	light.omni_range = 7.0
	light.position.y = 1.8
	light.shadow_enabled = true
	root.add_child(light)
	return root


## Faisceau de lumière et runes allumées sous le héros choisi.
func _highlight(hero_i: int) -> void:
	for k in _runes.size():
		var on := k == hero_i
		_runes[k].emission_energy_multiplier = 3.5 if on else 0.5
		_hero_labels[k].modulate = GOLD if on else Color(0.62, 0.6, 0.58)
	if _beam == null:
		_beam = MeshInstance3D.new()
		var tube := CylinderMesh.new()
		tube.top_radius = 0.35
		tube.bottom_radius = 0.8
		tube.height = 7.0
		tube.cap_top = false
		tube.cap_bottom = false
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(1.0, 0.85, 0.55, 0.08)
		tube.material = mat
		_beam.mesh = tube
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_beam)
	_beam.visible = hero_i >= 0
	if hero_i >= 0:
		var base := _pedestals[hero_i].position
		_beam.position = Vector3(base.x, 3.5, base.z)
		var color := _class_color(GameData.HEROES[hero_i]["id"])
		(_beam.mesh.material as StandardMaterial3D).albedo_color = Color(color.lerp(Color(1, 0.9, 0.7), 0.5), 0.09)


# --- Interface ---------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	# Vignette : bords de l'écran assombris, comme au cinéma
	for top in [true, false]:
		var shade := TextureRect.new()
		var grad := GradientTexture2D.new()
		grad.fill_from = Vector2(0.5, 0.0 if top else 1.0)
		grad.fill_to = Vector2(0.5, 1.0 if top else 0.0)
		var g := Gradient.new()
		g.set_color(0, Color(0.02, 0.015, 0.03, 0.85))
		g.set_color(1, Color(0.02, 0.015, 0.03, 0.0))
		grad.gradient = g
		shade.texture = grad
		shade.stretch_mode = TextureRect.STRETCH_SCALE
		shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shade.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		if top:
			shade.offset_bottom = 230
		else:
			shade.offset_top = -300
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(shade)

	var title := Label.new()
	title.text = "VAELMYR"
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", GOLD)
	title.add_theme_color_override("font_outline_color", Color(0.18, 0.1, 0.05))
	title.add_theme_constant_override("outline_size", 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 14
	root.add_child(title)
	_subtitle = Label.new()
	_subtitle.add_theme_font_size_override("font_size", 26)
	_subtitle.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.08))
	_subtitle.add_theme_constant_override("outline_size", 8)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_subtitle.offset_top = 128
	_subtitle.add_theme_font_size_override("font_size", 20)
	_subtitle.add_theme_color_override("font_color", Color(0.85, 0.8, 0.72))
	root.add_child(_subtitle)
	# Ornement sous le titre : deux filets dorés et un losange
	var ornament := Control.new()
	ornament.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	ornament.offset_top = 112
	ornament.offset_bottom = 124
	ornament.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ornament.draw.connect(func():
		var c := Vector2(0, 6)
		for side: float in [-1.0, 1.0]:
			ornament.draw_line(c + Vector2(side * 14, 0), c + Vector2(side * 200, 0), Color(GOLD, 0.8), 2.0)
			ornament.draw_circle(c + Vector2(side * 206, 0), 2.5, GOLD)
		ornament.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(8, 0), c + Vector2(0, 7), c + Vector2(-8, 0)]), GOLD))
	root.add_child(ornament)

	_build_list_ui(root)
	_build_create_ui(root)

	_confirm = ConfirmationDialog.new()
	_confirm.title = "Supprimer le personnage"
	_confirm.ok_button_text = "Supprimer"
	_confirm.cancel_button_text = "Annuler"
	_confirm.confirmed.connect(_delete_slot)
	root.add_child(_confirm)


func _build_list_ui(root: Control) -> void:
	_list_ui = Control.new()
	_list_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_list_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_list_ui)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	panel.offset_left = 40
	panel.offset_right = 420
	panel.offset_top = -150
	panel.offset_bottom = 120
	_list_ui.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var header := _label("Mes personnages", 24, GOLD)
	box.add_child(header)
	for i in SaveData.MAX_SLOTS:
		var button := Button.new()
		button.custom_minimum_size = Vector2(340, 92)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 20)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_slot_pressed.bind(i))
		box.add_child(button)
		_slot_buttons.append(button)
		var emblem := SkillIcon.new()
		emblem.position = Vector2(14, 16)
		emblem.size = Vector2(60, 60)
		emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(emblem)
		_slot_emblems.append(emblem)
	box.add_child(_label("Deux personnages maximum par compte.", 14, TEXT_DIM))

	_slot_name_label = _label("", 40, GOLD)
	_slot_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slot_name_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_slot_name_label.offset_top = -170
	_slot_name_label.offset_bottom = -110
	_slot_name_label.add_theme_color_override("font_outline_color", Color(0.12, 0.07, 0.04))
	_slot_name_label.add_theme_constant_override("outline_size", 10)
	_list_ui.add_child(_slot_name_label)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -104
	bottom.offset_bottom = -36
	_list_ui.add_child(bottom)
	_delete_button = _make_button("Supprimer", 20, Color(0.35, 0.1, 0.08, 0.92))
	_delete_button.custom_minimum_size = Vector2(160, 64)
	_delete_button.pressed.connect(_ask_delete)
	_play_button = _make_button("Entrer dans Vaelmyr", 26)
	_play_button.custom_minimum_size = Vector2(340, 64)
	_play_button.pressed.connect(_on_play_pressed)
	bottom.add_child(_delete_button)
	bottom.add_child(_play_button)
	var pad := Control.new()
	pad.custom_minimum_size.x = 160
	bottom.add_child(pad)


func _build_create_ui(root: Control) -> void:
	_create_ui = Control.new()
	_create_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_create_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_create_ui)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	# Fiche de la classe : carte verticale à droite, les héros restent visibles
	panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	panel.anchor_left = 1.0
	panel.offset_left = -520
	panel.offset_right = -28
	panel.offset_top = 160
	panel.offset_bottom = -118
	_create_ui.add_child(panel)
	var columns := VBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	panel.add_child(columns)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	columns.add_child(box)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	columns.add_child(right)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 14)
	box.add_child(name_row)
	_emblem = SkillIcon.new()
	_emblem.custom_minimum_size = Vector2(58, 58)
	name_row.add_child(_emblem)
	_name_label = _label("", 38, GOLD)
	name_row.add_child(_name_label)
	_role_label = _label("", 19, Color(0.75, 0.85, 1.0))
	box.add_child(_role_label)
	_desc_label = _label("", 17, Color.WHITE)
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.custom_minimum_size = Vector2(440, 0)
	box.add_child(_desc_label)
	box.add_child(_label("Clic droit · Q W E R T F", 14, GOLD))
	var skills_row := HBoxContainer.new()
	skills_row.add_theme_constant_override("separation", 6)
	box.add_child(skills_row)
	for k in 7:
		var icon := SkillIcon.new()
		icon.custom_minimum_size = Vector2(44, 44)
		icon.mouse_filter = Control.MOUSE_FILTER_STOP
		skills_row.add_child(icon)
		_skill_icons.append(icon)
	_passives_label = RichTextLabel.new()
	_passives_label.bbcode_enabled = true
	_passives_label.fit_content = true
	_passives_label.scroll_active = false
	_passives_label.custom_minimum_size = Vector2(440, 0)
	_passives_label.add_theme_font_size_override("normal_font_size", 14)
	box.add_child(_passives_label)
	for stat in GameData.HEROES[0]["stats"]:
		var row := HBoxContainer.new()
		var label := _label(stat, 16, Color.WHITE)
		label.custom_minimum_size = Vector2(100, 0)
		row.add_child(label)
		var pips := HBoxContainer.new()
		pips.add_theme_constant_override("separation", 5)
		for k in 5:
			var pip := ColorRect.new()
			pip.custom_minimum_size = Vector2(34, 12)
			pips.add_child(pip)
		row.add_child(pips)
		right.add_child(row)
		_stat_bars[stat] = pips
		for pip in pips.get_children():
			(pip as ColorRect).custom_minimum_size = Vector2(30, 10)
	right.add_child(_label("Nom du personnage", 16, GOLD))
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Ex. : Aldren"
	_name_edit.max_length = SaveData.NAME_MAX
	_name_edit.custom_minimum_size = Vector2(340, 44)
	_name_edit.add_theme_font_size_override("font_size", 20)
	var edit_style := StyleBoxFlat.new()
	edit_style.bg_color = Color(0.03, 0.03, 0.05, 0.9)
	edit_style.border_color = Color(0.6, 0.48, 0.28)
	edit_style.set_border_width_all(1)
	edit_style.set_corner_radius_all(6)
	edit_style.set_content_margin_all(8)
	_name_edit.add_theme_stylebox_override("normal", edit_style)
	var focus_style := edit_style.duplicate() as StyleBoxFlat
	focus_style.border_color = GOLD
	_name_edit.add_theme_stylebox_override("focus", focus_style)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _create_character())
	_name_edit.text_changed.connect(func(_t: String) -> void: _error_label.text = "")
	right.add_child(_name_edit)
	_error_label = _label("", 15, Color(1.0, 0.45, 0.4))
	right.add_child(_error_label)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -104
	bottom.offset_bottom = -36
	_create_ui.add_child(bottom)
	var cancel := _make_button("Retour", 20, Color(0.2, 0.18, 0.2, 0.92))
	cancel.custom_minimum_size = Vector2(140, 64)
	cancel.pressed.connect(_show_list)
	var prev := _make_button("◀", 26)
	prev.pressed.connect(func() -> void: _select(_index - 1))
	var create := _make_button("Créer le personnage", 26)
	create.custom_minimum_size = Vector2(340, 64)
	create.pressed.connect(_create_character)
	var next := _make_button("▶", 26)
	next.pressed.connect(func() -> void: _select(_index + 1))
	for b in [cancel, prev, create, next]:
		bottom.add_child(b)
	var pad := Control.new()
	pad.custom_minimum_size.x = 140
	bottom.add_child(pad)


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.045, 0.06, 0.9)
	style.border_color = Color(0.72, 0.56, 0.3)
	style.set_border_width_all(2)
	style.border_width_top = 3
	style.border_width_bottom = 3
	style.set_corner_radius_all(3)
	style.set_content_margin_all(20)
	style.shadow_color = Color(0, 0, 0, 0.6)
	style.shadow_size = 14
	return style


func _make_button(text: String, size: int, color := Color(0.45, 0.25, 0.12, 0.92)) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", size)
	button.custom_minimum_size = Vector2(72, 64)
	button.focus_mode = Control.FOCUS_NONE
	var normal := StyleBoxFlat.new()
	normal.bg_color = color
	normal.border_color = Color(0.85, 0.66, 0.34)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(3)
	normal.shadow_color = Color(0, 0, 0, 0.5)
	normal.shadow_size = 6
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = color.lightened(0.18)
	hover.border_color = GOLD
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.2, 0.19, 0.2, 0.8)
	disabled.border_color = Color(0.4, 0.36, 0.3)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("disabled", disabled)
	return button


# --- Mode liste -----------------------------------------------------------------

func _slot_filled(i: int) -> bool:
	return i < _slots.size() and _slots[i] is Dictionary


func _show_list() -> void:
	_mode = Mode.LIST
	_slots = SaveData.load_slots()
	_list_ui.visible = true
	_create_ui.visible = false
	_name_edit.release_focus()
	var filled := 0
	for i in SaveData.MAX_SLOTS:
		filled += 1 if _slot_filled(i) else 0
	_subtitle.text = "Choisis ton personnage (%d / %d)" % [filled, SaveData.MAX_SLOTS]
	_move_camera(CAMERA_POS, CAMERA_LOOK)
	_select_slot(_slot_index)


func _select_slot(i: int) -> void:
	_slot_index = i
	for k in _slot_buttons.size():
		var button := _slot_buttons[k]
		if _slot_filled(k):
			var data: Dictionary = _slots[k]
			button.text = "%s\n%s · Niveau %d" % [data["name"], GameData.hero_name(data["hero"]), int(data.get("level", 1))]
			_slot_emblems[k].setup(_class_glyph(data["hero"]), _class_color(data["hero"]))
		else:
			button.text = "Créer un personnage\nEmplacement libre"
			_slot_emblems[k].setup("star", Color(0.45, 0.42, 0.4))
		var style := StyleBoxFlat.new()
		var chosen := k == i
		style.bg_color = Color(0.2, 0.13, 0.07, 0.95) if chosen else Color(0.08, 0.07, 0.09, 0.9)
		style.border_color = Color(0.95, 0.78, 0.4) if chosen else Color(0.32, 0.27, 0.2)
		style.set_border_width_all(2)
		style.border_width_left = 6 if chosen else 2
		style.set_corner_radius_all(3)
		style.content_margin_left = 92
		if chosen:
			style.shadow_color = Color(0.95, 0.7, 0.3, 0.25)
			style.shadow_size = 10
		var hover := style.duplicate() as StyleBoxFlat
		hover.bg_color = style.bg_color.lightened(0.1)
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_stylebox_override("pressed", style)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_color_override("font_color", GOLD if _slot_filled(k) else TEXT_DIM)
		button.add_theme_color_override("font_hover_color", Color.WHITE)
	var filled := _slot_filled(i)
	_play_button.disabled = not filled
	_delete_button.disabled = not filled
	_play_button.text = "Entrer dans Vaelmyr" if filled else "Emplacement libre"
	if filled:
		var hero_i := _hero_index(_slots[i]["hero"])
		_slot_name_label.text = _slots[i]["name"]
		_stage_single(hero_i)
		_highlight(hero_i)
	else:
		_slot_name_label.text = ""
		_stage_lineup(-1)
		_highlight(-1)


func _on_slot_pressed(i: int) -> void:
	if _slot_filled(i):
		if i == _slot_index:
			return
		_select_slot(i)
	else:
		_slot_index = i
		_show_create()


func _on_play_pressed() -> void:
	if _slot_filled(_slot_index):
		_start_game()


func _ask_delete() -> void:
	if not _slot_filled(_slot_index):
		return
	_confirm.dialog_text = "Supprimer %s ? Son inventaire sera perdu, c'est définitif." % _slots[_slot_index]["name"]
	_confirm.popup_centered(Vector2i(460, 140))


func _delete_slot() -> void:
	SaveData.delete_slot(_slot_index)
	_show_list()


func _hero_index(id: String) -> int:
	for k in GameData.HEROES.size():
		if GameData.HEROES[k]["id"] == id:
			return k
	return 0


## Un seul héros au centre, sous le projecteur (le personnage de l'emplacement choisi).
func _stage_single(hero_i: int) -> void:
	for k in _heroes.size():
		var shown := k == hero_i
		_heroes[k].visible = shown
		_pedestals[k].visible = false
	var hero := _heroes[hero_i]
	hero.position = STAGE_CENTER + Vector3(0, 0, 1.4)
	hero.rotation.y = PI
	hero.scale = Vector3.ONE * 1.25
	_pedestals[hero_i].visible = true
	_pedestals[hero_i].position = hero.position + Vector3(0, -0.09, 0)
	hero.position.y = 0.18
	if _anims[hero_i] and _anims[hero_i].has_animation("select"):
		_anims[hero_i].play("select", 0.2)
	_point_spot(hero.position)


## Les six héros sur leurs socles (création, ou emplacement vide).
func _stage_lineup(chosen: int) -> void:
	var count := _heroes.size()
	for k in count:
		var hero := _heroes[k]
		hero.visible = true
		_pedestals[k].visible = true
		var x := (k - (count - 1) / 2.0) * SPACING
		_pedestals[k].position = STAGE_CENTER + Vector3(x, 0.09, -0.07 * x * x)
		hero.rotation.y = PI - x * 0.08
		hero.position = _base_positions[k] + (Vector3(0, 0, 0.7) if k == chosen else Vector3.ZERO)
		hero.scale = Vector3.ONE * (1.12 if k == chosen else 1.0)
	_spot.visible = chosen >= 0
	if chosen >= 0:
		_point_spot(_base_positions[chosen] + Vector3(0, 0, 0.7))


## Glissement doux de la caméra (la fiche de classe prend la droite de l'écran en création).
func _move_camera(pos: Vector3, look: Vector3) -> void:
	if _camera.position.is_equal_approx(pos):
		return
	var from := _camera.global_transform
	var to := Transform3D(Basis(), pos).looking_at(look)
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(func(t: float): _camera.global_transform = from.interpolate_with(to, t), 0.0, 1.0, 0.6)


func _point_spot(target: Vector3) -> void:
	_spot.visible = true
	_spot.global_position = target + Vector3(0.0, 5.0, 2.5)
	_spot.look_at(target + Vector3(0, 1.0, 0))


# --- Mode création ---------------------------------------------------------------

func _show_create() -> void:
	_mode = Mode.CREATE
	_list_ui.visible = false
	_create_ui.visible = true
	_subtitle.text = "Crée ton héros"
	_move_camera(CAMERA_POS + Vector3(1.0, 0.5, 2.6), CAMERA_LOOK + Vector3(1.7, 0, 0))
	_name_edit.text = ""
	_error_label.text = ""
	_stage_lineup(_index)
	_select(_index, false)
	_name_edit.grab_focus.call_deferred()


func _select(index: int, animate := true) -> void:
	var count := _heroes.size()
	_index = posmod(index, count)
	var data: Dictionary = GameData.HEROES[_index]
	_name_label.text = data["name"]
	_role_label.text = data["role"]
	_desc_label.text = data["desc"]
	_emblem.setup(_class_glyph(data["id"]), _class_color(data["id"]))
	var kit := ClassData.kit(data["id"])
	var ids: Array = [kit["rmb"]] + kit["skills"]
	for k in _skill_icons.size():
		var skill: Dictionary = ClassData.SKILLS[ids[k]]
		_skill_icons[k].setup(skill["glyph"], skill["color"])
		_skill_icons[k].tooltip_text = "%s (%s)\n%s" % [skill["name"], "clic droit" if k == 0 else ClassData.ALL_SKILL_LABELS[k - 1], skill["desc"]]
	var passive_lines: PackedStringArray = []
	for passive in ClassData.PASSIVES[data["id"]]:
		passive_lines.append("[color=#e0b060]✦ %s[/color]  [color=#a8a090]%s[/color]" % [passive["name"], passive["desc"]])
	_passives_label.text = "\n".join(passive_lines)
	_highlight(_index)
	for stat in _stat_bars:
		var value: int = data["stats"][stat]
		var pips: HBoxContainer = _stat_bars[stat]
		for k in pips.get_child_count():
			(pips.get_child(k) as ColorRect).color = _class_color(data["id"]) if k < value else Color(1, 1, 1, 0.1)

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
	_point_spot(_base_positions[_index] + Vector3(0, 0, 0.7))


func _create_character() -> void:
	if _mode != Mode.CREATE:
		return
	var player_name := _name_edit.text.strip_edges()
	var error := SaveData.validate_name(player_name)
	if error != "":
		_error_label.text = error
		return
	SaveData.write_slot(_slot_index, {
		"name": player_name,
		"hero": GameData.HEROES[_index]["id"],
		"created": Time.get_datetime_string_from_system(),
		"inventory": {},
		"equipment": {},
	})
	_show_list()


# --- Entrées -----------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _mode == Mode.CREATE:
		if event.is_action_pressed("ui_left"):
			_select(_index - 1)
		elif event.is_action_pressed("ui_right"):
			_select(_index + 1)
		elif event.is_action_pressed("ui_cancel"):
			_show_list()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var i := _pick_hero(event.position)
			if i >= 0:
				_select(i)
	else:
		if event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down"):
			var other := 1 - _slot_index
			if _slot_filled(other):
				_select_slot(other)
		elif event.is_action_pressed("ui_accept"):
			_on_play_pressed()


func _pick_hero(screen_position: Vector2) -> int:
	var origin := _camera.project_ray_origin(screen_position)
	var query := PhysicsRayQueryParameters3D.create(
		origin, origin + _camera.project_ray_normal(screen_position) * 100.0, PICK_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit["collider"].has_meta("hero_index"):
		return hit["collider"].get_meta("hero_index")
	return -1


func _start_game() -> void:
	var data: Dictionary = _slots[_slot_index]
	GameData.current_slot = _slot_index
	GameData.player_name = data["name"]
	GameData.selected_hero = data["hero"]
	get_tree().change_scene_to_file(GAME_SCENE)
