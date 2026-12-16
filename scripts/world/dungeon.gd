class_name Dungeon
extends Node3D
## Un donjon : une arène fermée (sol de dalles, murs et piliers, braseros), des vagues de monstres,
## puis le chef. Chaque monstre lâche des pièces d'argent ; le chef garde un coffre plein d'argent.
## À la fin, un portail de sortie s'ouvre pour rentrer en ville.

signal finished(success: bool)
signal progress_changed

const RADIUS := 15.0

var dungeon_id := ""
var info: Dictionary = {}
var wave := 0 ## vague en cours (0 = pas commencé ; waves.size() + 1 = chef)
var alive: Array[Mob] = []
var silver_earned := 0
var done := false
var _player: Player
var _silver_at_start := 0


static func create(id: String) -> Dungeon:
	var d := Dungeon.new()
	d.dungeon_id = id
	d.name = "Dungeon"
	return d


func total_waves() -> int:
	return info["waves"].size() + 1


func entrance() -> Vector3:
	return global_position + Vector3(0, 0.1, RADIUS - 3.0)


func _ready() -> void:
	info = Content.DUNGEONS[dungeon_id]
	_build_arena()
	_player = get_tree().get_first_node_in_group("players") as Player
	if _player == null:
		_player = get_tree().current_scene.get_node_or_null("Player") as Player
	if _player:
		_silver_at_start = _player.silver
		_player.silver_changed.connect(_on_silver)
	get_tree().create_timer(2.5).timeout.connect(_next_wave)


func _on_silver(amount: int) -> void:
	silver_earned = maxi(0, amount - _silver_at_start)
	progress_changed.emit()


func banner_text() -> String:
	return "Tier %d · bats toutes les vagues et le chef" % info["tier"]


func status_text() -> String:
	if done:
		return "Donjon terminé !"
	if wave == 0:
		return "Prépare-toi..."
	if wave > info["waves"].size():
		return "Le chef : %d / 1" % alive.size()
	return "Vague %d / %d · monstres : %d" % [wave, info["waves"].size(), alive.size()]


func _next_wave() -> void:
	if not is_inside_tree() or done:
		return
	wave += 1
	var waves: Array = info["waves"]
	if wave <= waves.size():
		var list: Array = waves[wave - 1]
		for i in list.size():
			_spawn(list[i], i, list.size(), false)
	else:
		_spawn(info["boss"], 0, 1, true)
	progress_changed.emit()


func _spawn(mob_id: String, index: int, count: int, boss: bool) -> void:
	var mob := Mob.create(mob_id)
	mob.dungeon_boss = boss
	mob.no_respawn = true
	var range_v: Array = info["silver"]
	mob.silver_range = Vector2i(range_v[0], range_v[1]) * (4 if boss else 1)
	var spread := (float(index) - (count - 1) * 0.5) * 2.6
	mob.position = Vector3(spread, 0.1, -RADIUS + 4.0 + (0.0 if boss else absf(spread) * 0.2))
	add_child(mob)
	mob.aggro_radius = RADIUS * 3.0
	mob.health.died.connect(func(): _on_mob_died(mob))
	alive.append(mob)
	_spawn_flash(mob.position)


func _on_mob_died(mob: Mob) -> void:
	alive.erase(mob)
	progress_changed.emit()
	if not alive.is_empty() or done:
		return
	if wave < total_waves():
		get_tree().create_timer(2.0).timeout.connect(_next_wave)
	else:
		_victory()


func _victory() -> void:
	done = true
	if _player:
		_player.add_silver(int(info["bonus"]))
		_player.message.emit("%s terminé ! Le coffre du chef contenait %d pièces d'argent." % [info["name"], info["bonus"]])
	_spawn_chest()
	var exit := Portal.create(true, Color(1.0, 0.85, 0.45))
	exit.position = Vector3(0, 0, -RADIUS + 2.5)
	add_child(exit)
	progress_changed.emit()
	finished.emit(true)


# --- Décor ----------------------------------------------------------------------------

func _mat(color: Color, rough := 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


func _build_arena() -> void:
	var floor_color: Color = info["floor"]
	var wall_color: Color = info["wall"]
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(RADIUS * 2.6, 1.0, RADIUS * 2.6)
	shape.shape = box
	shape.position.y = -0.5
	ground.add_child(shape)
	add_child(ground)
	# Grand sol sombre puis dalles claires en anneaux
	var under := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(RADIUS * 5, RADIUS * 5)
	under.mesh = plane
	under.material_override = _mat(wall_color.darkened(0.55))
	add_child(under)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(dungeon_id)
	for ring in range(0, 5):
		var r0 := ring * 3.0
		var count := maxi(1, ring * 8)
		for k in count:
			var a := TAU * (k + rng.randf() * 0.2) / count
			var tile := MeshInstance3D.new()
			var tb := BoxMesh.new()
			tb.size = Vector3(2.6 if ring > 0 else 3.4, 0.08, 2.4 if ring > 0 else 3.4)
			tile.mesh = tb
			tile.material_override = _mat(floor_color.darkened(rng.randf_range(0.0, 0.18)))
			tile.position = Vector3(cos(a) * r0, 0.02 + rng.randf() * 0.02, sin(a) * r0)
			tile.rotation.y = -a + rng.randf_range(-0.08, 0.08)
			add_child(tile)
	# Rune centrale lumineuse
	var rune := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.0
	torus.outer_radius = 2.25
	torus.rings = 32
	rune.mesh = torus
	var glow := _mat(info["color"])
	glow.emission_enabled = true
	glow.emission = info["color"]
	glow.emission_energy_multiplier = 1.5
	rune.material_override = glow
	rune.position.y = 0.06
	rune.scale.y = 0.1
	add_child(rune)
	# Murs : blocs irréguliers en cercle (avec collision), piliers et braseros
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	add_child(wall)
	var segments := 36
	for k in segments:
		var a := TAU * k / segments
		var at := Vector3(cos(a), 0, sin(a)) * (RADIUS + 1.0)
		var h := rng.randf_range(2.6, 4.2)
		var block := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(1.4, h, 2.8)
		block.mesh = bb
		block.material_override = _mat(wall_color.darkened(rng.randf_range(0.0, 0.25)))
		block.position = at + Vector3(0, h * 0.5, 0)
		block.rotation.y = -a
		wall.add_child(block)
		var col := CollisionShape3D.new()
		var cs := BoxShape3D.new()
		cs.size = bb.size
		col.shape = cs
		col.transform = block.transform
		wall.add_child(col)
		if k % 6 == 0:
			_brazier(Vector3(cos(a), 0, sin(a)) * (RADIUS - 1.2))
	for k in 8:
		var a := TAU * (k + 0.5) / 8
		var pillar := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.45
		pm.bottom_radius = 0.6
		pm.height = 5.5
		pm.radial_segments = 7
		pillar.mesh = pm
		pillar.material_override = _mat(wall_color.lightened(0.1))
		pillar.position = Vector3(cos(a), 0, sin(a)) * (RADIUS - 0.3) + Vector3(0, 2.75, 0)
		add_child(pillar)
	var title := Label3D.new()
	title.text = info["name"]
	title.font_size = 90
	title.outline_size = 18
	title.modulate = Color(info["color"]).lightened(0.3)
	title.position = Vector3(0, 6.5, -RADIUS - 1.0)
	add_child(title)


func _brazier(at: Vector3) -> void:
	var bowl := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.45
	cm.bottom_radius = 0.2
	cm.height = 0.5
	bowl.mesh = cm
	bowl.material_override = _mat(Color(0.2, 0.2, 0.22), 0.6)
	bowl.position = at + Vector3(0, 1.0, 0)
	add_child(bowl)
	var stand := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.08
	sm.bottom_radius = 0.18
	sm.height = 0.8
	stand.mesh = sm
	stand.material_override = bowl.material_override
	stand.position = at + Vector3(0, 0.4, 0)
	add_child(stand)
	var fire := CPUParticles3D.new()
	fire.amount = 26
	fire.lifetime = 0.7
	fire.direction = Vector3.UP
	fire.spread = 15.0
	fire.initial_velocity_min = 0.8
	fire.initial_velocity_max = 1.6
	fire.gravity = Vector3.ZERO
	fire.scale_amount_min = 0.15
	fire.scale_amount_max = 0.3
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.2
	var flame := SphereMesh.new()
	flame.radius = 0.5
	flame.height = 1.0
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.6, 0.2)
	fm.vertex_color_use_as_albedo = true
	flame.material = fm
	fire.mesh = flame
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.85, 0.4))
	ramp.set_color(1, Color(0.9, 0.2, 0.05, 0.0))
	fire.color_ramp = ramp
	fire.position = at + Vector3(0, 1.3, 0)
	add_child(fire)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 1.6
	light.omni_range = 8.0
	light.position = at + Vector3(0, 1.8, 0)
	add_child(light)


func _spawn_flash(at: Vector3) -> void:
	var ring := CPUParticles3D.new()
	ring.one_shot = true
	ring.emitting = true
	ring.amount = 30
	ring.lifetime = 0.8
	ring.explosiveness = 0.9
	ring.direction = Vector3.UP
	ring.spread = 30.0
	ring.initial_velocity_min = 2.0
	ring.initial_velocity_max = 4.0
	ring.scale_amount_min = 0.08
	ring.scale_amount_max = 0.16
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(info["color"]).lightened(0.3)
	sm.material = m
	ring.mesh = sm
	ring.position = at + Vector3(0, 0.3, 0)
	add_child(ring)
	get_tree().create_timer(1.5).timeout.connect(ring.queue_free)


func _spawn_chest() -> void:
	var chest := Node3D.new()
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.2, 0.7, 0.8)
	base.mesh = bm
	base.material_override = _mat(Color(0.45, 0.28, 0.14))
	base.position.y = 0.35
	chest.add_child(base)
	var lid := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.4
	lm.bottom_radius = 0.4
	lm.height = 1.2
	lid.mesh = lm
	lid.material_override = base.material_override
	lid.rotation.z = PI / 2
	lid.position.y = 0.72
	chest.add_child(lid)
	for x in [-0.45, 0.0, 0.45]:
		var band := MeshInstance3D.new()
		var bandm := BoxMesh.new()
		bandm.size = Vector3(0.08, 1.2, 0.84)
		band.mesh = bandm
		band.material_override = _mat(Color(0.95, 0.75, 0.3), 0.4)
		band.position = Vector3(x, 0.55, 0)
		chest.add_child(band)
	var coins := CPUParticles3D.new()
	coins.amount = 40
	coins.lifetime = 1.4
	coins.direction = Vector3.UP
	coins.spread = 25.0
	coins.initial_velocity_min = 3.0
	coins.initial_velocity_max = 5.0
	coins.scale_amount_min = 0.08
	coins.scale_amount_max = 0.12
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 0.15
	var coin_mat := StandardMaterial3D.new()
	coin_mat.albedo_color = Color(0.85, 0.88, 0.95)
	coin_mat.metallic = 0.9
	coin_mat.roughness = 0.25
	cm.material = coin_mat
	coins.mesh = cm
	coins.position.y = 0.9
	chest.add_child(coins)
	chest.position = Vector3(0, 0, -2.0)
	add_child(chest)
