class_name Mob
extends CharacterBody3D
## Monstre : il se promène, repère les joueurs proches, prend son élan avant de frapper
## (on voit l'attaque arriver et on peut l'esquiver d'une roulade), abandonne s'il
## s'éloigne trop de chez lui, donne du butin et de l'expérience, puis réapparaît.
##
## Toutes ses caractéristiques viennent de GameData.MOBS[mob_id] (loup, ours, golem...).
## Le modèle est animé par code : pattes, tête, queue et bras se balancent.

enum State { IDLE, WANDER, CHASE, WINDUP, RETURN, DEAD }

const LEASH_RADIUS := 16.0
const WANDER_RADIUS := 4.0

@export var mob_id := "wolf"

var data: Dictionary = {}
var display_name := ""
var level := 1
var tier := 1
var damage := 6.0
var move_speed := 3.6
var aggro_radius := 6.0
var body_radius := 0.5 ## rayon du corps (taille du modèle)
var attack_range := 1.6
var attack_cooldown := 1.6
var telegraph := 0.4
var respawn_time := 25.0
var dungeon_boss := false ## chef de donjon : plus gros, plus fort
var no_respawn := false ## monstre de donjon : disparaît pour de bon
var silver_range := Vector2i(-1, -1) ## pièces d'argent lâchées (par défaut : selon le tier)
var loot := {}
var xp := 0
var interact_range := 1.9 ## distance à laquelle le joueur peut le frapper
var ranged := false

var state := State.IDLE
var spawn_position := Vector3.ZERO
## Effets en cours : "slow", "stun", "poison" -> {"time": s, "amount": x, "source": Node}
var statuses := {}

var health: Health
var model: Node3D
var bar: WorldBar
var collision: CollisionShape3D
var _name_label: Label3D
var _status_label: Label3D
var _anim: AnimationPlayer
var _parts := {} ## nom -> {"node": Node3D, "rest": Vector3 (rotation)}
var _target: Player = null
var _last_attacker: Node = null
var _wander_point := Vector3.ZERO
var _idle_timer := 0.0
var _attack_timer := 0.0
var _windup := 0.0
var _windup_point := Vector3.ZERO
var _strike_time := 0.0 ## petite animation de coup après l'élan
var _knockback := Vector3.ZERO
var _stagger := 0.0 ## court étourdissement après un coup puissant
var _phase := 0.0
var _dot_ticks := {} ## poison / bleed / burn -> secondes avant le prochain tic
var _telegraph_mesh: MeshInstance3D
var _model_base_y := 0.0
var _height := 1.3


## Crée un monstre prêt à être ajouté à la scène.
static func create(id: String) -> Mob:
	var mob := Mob.new()
	mob.mob_id = id
	mob.name = "Mob_%s" % id
	return mob


func _ready() -> void:
	add_to_group("mobs")
	collision_layer = 4
	collision_mask = 1 | 4 | 8
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	data = GameData.MOBS.get(mob_id, GameData.MOBS["wolf"])
	if dungeon_boss:
		data = data.duplicate()
		data["boss"] = true
		data["scale"] = float(data.get("scale", 1.0)) * 1.4
		data["health"] = float(data["health"]) * Content.BOSS_HEALTH
		data["damage"] = float(data["damage"]) * Content.BOSS_DAMAGE
		data["xp"] = int(data["xp"]) * 3
		if not data.get("lord", false):
			data["name"] = "Chef · " + str(data["name"])
	display_name = data["name"]
	level = data["level"]
	tier = data["tier"]
	damage = data["damage"]
	move_speed = data["speed"]
	aggro_radius = data["aggro"]
	attack_range = data["range"]
	attack_cooldown = data["cooldown"]
	telegraph = data["telegraph"]
	loot = data["loot"]
	xp = data["xp"]
	ranged = data.get("ranged", false)
	respawn_time = 20.0 + tier * 6.0
	_build()
	spawn_position = global_position
	health.max_health = data["health"]
	health.changed.connect(func(current: float, maximum: float) -> void: bar.set_ratio(current / maximum))
	health.died.connect(_on_died)
	health.reset()
	_idle_timer = randf_range(1.0, 4.0)
	_phase = randf() * TAU


func _build() -> void:
	health = get_node_or_null("Health")
	if health == null:
		health = Health.new()
		health.name = "Health"
		add_child(health)
	model = get_node_or_null("Model")
	if model == null:
		model = Node3D.new()
		model.name = "Model"
		add_child(model)
	if model.get_child_count() == 0:
		var scene := load("res://assets/models/%s.glb" % data["model"]) as PackedScene
		if scene:
			var inst: Node3D = scene.instantiate()
			model.add_child(inst)
			_anim = inst.find_child("AnimationPlayer", true, false)
			if _anim:
				for anim_name in ["idle", "run"]:
					if _anim.has_animation(anim_name):
						_anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
				_anim.play("idle")
			if data.has("tint"):
				_tint(inst, data["tint"])
	model.scale = Vector3.ONE * data.get("scale", 1.0)
	for part_name in ["Body", "Head", "Tail", "LegFL", "LegFR", "LegBL", "LegBR", "LegL", "LegR", "ArmL", "ArmR"]:
		var part := model.find_child(part_name, true, false) as Node3D
		if part:
			_parts[part_name] = {"node": part, "rest": part.rotation, "pos": part.position}
	# Taille du monstre d'après son modèle
	var box := AABB()
	var first := true
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh as MeshInstance3D
		var local: AABB = model.transform * (_relative_transform(mi) * mi.get_aabb())
		box = local if first else box.merge(local)
		first = false
	var radius := clampf(maxf(box.size.x, box.size.z) * 0.32, 0.35, 1.1)
	body_radius = radius
	_height = maxf(box.size.y, 1.0)
	interact_range = radius + 1.3
	collision = get_node_or_null("CollisionShape3D")
	if collision == null:
		collision = CollisionShape3D.new()
		collision.name = "CollisionShape3D"
		var capsule := CapsuleShape3D.new()
		capsule.radius = radius
		capsule.height = maxf(_height, radius * 2.0 + 0.1)
		collision.shape = capsule
		collision.position.y = capsule.height / 2.0
		add_child(collision)
	bar = get_node_or_null("HealthBar")
	if bar == null:
		bar = WorldBar.new()
		bar.name = "HealthBar"
		bar.width = clampf(radius * 2.4, 1.0, 2.0)
		bar.fill_color = Color(0.85, 0.2, 0.2)
		bar.position.y = _height + 0.35
		add_child(bar)
	bar.visible = false
	_name_label = Label3D.new()
	_name_label.text = "%s · Nv %d" % [display_name, level]
	_name_label.font_size = 34
	_name_label.pixel_size = 0.006
	_name_label.outline_size = 8
	_name_label.modulate = GameData.TIER_COLORS.get(tier, Color.WHITE).lightened(0.2)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.no_depth_test = true
	_name_label.position.y = _height + 0.62
	_name_label.visible = false
	add_child(_name_label)
	_status_label = Label3D.new()
	_status_label.font_size = 30
	_status_label.pixel_size = 0.006
	_status_label.outline_size = 8
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.no_depth_test = true
	_status_label.position.y = _height + 0.9
	add_child(_status_label)
	# Zone rouge au sol pendant l'élan de l'attaque
	_telegraph_mesh = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	disc.radial_segments = 32
	disc.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.18, 0.1, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = false
	disc.material = mat
	_telegraph_mesh.mesh = disc
	_telegraph_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_telegraph_mesh.top_level = true
	_telegraph_mesh.visible = false
	add_child(_telegraph_mesh)
	_model_base_y = model.position.y


func _relative_transform(node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != model:
		if current is Node3D:
			t = (current as Node3D).transform * t
		current = current.get_parent()
	return t


func _tint(root: Node, color: Color) -> void:
	for mesh in root.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var source := mi.get_active_material(i)
			if source is StandardMaterial3D:
				var copy := source.duplicate() as StandardMaterial3D
				copy.albedo_color = source.albedo_color * color
				mi.set_surface_override_material(i, copy)


func is_dead() -> bool:
	return state == State.DEAD


func is_in_combat() -> bool:
	return state == State.CHASE or state == State.WINDUP


func is_targeting(player: Node) -> bool:
	return is_in_combat() and _target == player


## Dégâts reçus. crit : coup critique (texte plus gros).
func take_damage(amount: float, source: Node = null, crit := false) -> void:
	if is_dead() or state == State.RETURN:
		return
	_last_attacker = source
	var shown := amount * damage_taken_factor()
	FloatingText.damage(self, shown, crit)
	_flash()
	if source is Player:
		CombatFx.hit(self, shown, crit)
		(source as Player).hit_landed.emit(shown, crit)
	if source is Player and not is_in_combat():
		_target = source
		state = State.CHASE
	health.damage(amount * damage_taken_factor())


## Effet de statut : ralentissement, étourdissement, poison (dégâts par seconde).
func apply_status(kind: String, duration: float, amount := 0.0, source: Node = null) -> void:
	if is_dead():
		return
	var current: Dictionary = statuses.get(kind, {})
	statuses[kind] = {"time": maxf(duration, current.get("time", 0.0)), "amount": maxf(amount, current.get("amount", 0.0)), "source": source}
	if kind == "stun":
		_windup = 0.0
		_telegraph_mesh.visible = false
		if state == State.WINDUP:
			state = State.CHASE
	if source is Player and not is_in_combat() and state != State.RETURN:
		_target = source
		state = State.CHASE
	_refresh_status_label()


func has_status(kind: String) -> bool:
	return statuses.has(kind)


## Dégâts sur la durée (poison, saignement, brûlure) : per_second par seconde, cumulable jusqu'à max_stacks fois.
func apply_dot(kind: String, per_second: float, duration: float, max_stacks: int, source: Node = null) -> void:
	if is_dead():
		return
	var current: Dictionary = statuses.get(kind, {})
	var stacks: int = mini(int(current.get("stacks", 0)) + 1, max_stacks)
	statuses[kind] = {"time": duration, "amount": per_second * stacks, "stacks": stacks, "source": source}
	if not _dot_ticks.has(kind):
		_dot_ticks[kind] = 1.0
	if source is Player and not is_in_combat() and state != State.RETURN:
		_target = source
		state = State.CHASE
	_refresh_status_label()


func is_boss() -> bool:
	return bool(data.get("boss", false))


## Les dégâts reçus augmentent sous Armure fendue / Garde brisée et Marque du chasseur.
func damage_taken_factor() -> float:
	var factor := 1.0
	if statuses.has("armor_break"):
		factor += statuses["armor_break"]["amount"]
	if statuses.has("mark"):
		factor += statuses["mark"]["amount"]
	return factor


## Provocation : le monstre attaque le joueur, où qu'il en soit.
func taunt(player: Node, duration: float) -> void:
	if is_dead() or player == null:
		return
	_target = player
	if state != State.WINDUP:
		state = State.CHASE
	statuses["taunt"] = {"time": duration, "amount": 0.0, "source": player}


## Attire le monstre vers un point (Convergence du Gardien).
func pull_to(point: Vector3) -> void:
	if is_dead() or is_boss():
		return
	var offset := point - global_position
	offset.y = 0.0
	var distance := offset.length()
	if distance < 1.6:
		return
	_knockback = offset.normalized() * (distance - 1.3) * 7.5
	_stagger = 0.22


## Repousse le monstre (coups au corps à corps, flèches).
func knockback(direction: Vector3, force: float) -> void:
	if is_dead():
		return
	direction.y = 0.0
	var resist := 1.0 / (1.0 + (tier - 1) * 0.5)
	_knockback += direction.normalized() * force * resist
	_stagger = maxf(_stagger, 0.2 * resist)


func _flash() -> void:
	# Petit écrasement + éclat blanc quand il est touché
	var base: Vector3 = Vector3.ONE * float(data.get("scale", 1.0))
	var tween := create_tween()
	tween.tween_property(model, "scale", base * Vector3(1.12, 0.88, 1.12), 0.05)
	tween.tween_property(model, "scale", base, 0.12)
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh as MeshInstance3D
		var overlay := StandardMaterial3D.new()
		overlay.albedo_color = Color(1, 1, 1, 0.75)
		overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_overlay = overlay
		get_tree().create_timer(0.08).timeout.connect(func():
			if is_instance_valid(mi):
				mi.material_overlay = _status_overlay())


func _status_overlay() -> Material:
	if not (statuses.has("slow") or statuses.has("poison")):
		return null
	var overlay := StandardMaterial3D.new()
	overlay.albedo_color = Color(0.4, 0.75, 1.0, 0.28) if statuses.has("slow") else Color(0.45, 1.0, 0.3, 0.25)
	overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return overlay


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_update_statuses(delta)
	velocity = Vector3.ZERO
	var show_info := is_in_combat() or health.current < health.max_health
	bar.visible = show_info
	_name_label.visible = show_info
	if _stagger > 0.0 or _knockback.length() > 0.05:
		_stagger = maxf(0.0, _stagger - delta)
		velocity = _knockback
		_knockback = _knockback.move_toward(Vector3.ZERO, 30.0 * delta)
		move_and_slide()
		_animate(delta)
		return
	if statuses.has("stun"):
		_animate(delta)
		return
	if statuses.has("fear") and is_instance_valid(statuses["fear"]["source"]):
		var away: Vector3 = global_position - (statuses["fear"]["source"] as Node3D).global_position
		_move_towards(global_position + away.normalized() * 3.0, move_speed, delta)
		move_and_slide()
		global_position.y = 0.0
		_animate(delta)
		return
	match state:
		State.IDLE:
			_idle_timer -= delta
			if _idle_timer <= 0.0:
				var offset := Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(1.0, WANDER_RADIUS)
				_wander_point = spawn_position + Vector3(offset.x, 0.0, offset.y)
				state = State.WANDER
			_look_for_players()
		State.WANDER:
			if _move_towards(_wander_point, move_speed * 0.45, delta) < 0.3:
				state = State.IDLE
				_idle_timer = randf_range(2.0, 5.0)
			_look_for_players()
		State.CHASE:
			_chase(delta)
		State.WINDUP:
			_update_windup(delta)
		State.RETURN:
			if _move_towards(spawn_position, move_speed * 1.5, delta) < 0.5:
				state = State.IDLE
				_idle_timer = 2.0
	move_and_slide()
	global_position.y = 0.0
	_animate(delta)


func _speed_factor() -> float:
	if statuses.has("root"):
		return 0.0
	if statuses.has("slow"):
		var amount: float = statuses["slow"]["amount"]
		return 1.0 - (amount if amount > 0.0 else 0.55)
	return 1.0


## Dégâts infligés par le monstre (réduits par le Rugissement bestial).
func outgoing_damage() -> float:
	return damage * (1.0 - (statuses["weaken"]["amount"] if statuses.has("weaken") else 0.0))


func _update_statuses(delta: float) -> void:
	if statuses.is_empty():
		return
	var changed := false
	for kind in statuses.keys():
		statuses[kind]["time"] -= delta
		if statuses[kind]["time"] <= 0.0:
			statuses.erase(kind)
			changed = true
	for kind in ["poison", "bleed", "burn"]:
		if not statuses.has(kind):
			_dot_ticks.erase(kind)
			continue
		_dot_ticks[kind] = _dot_ticks.get(kind, 1.0) - delta
		if _dot_ticks[kind] <= 0.0:
			_dot_ticks[kind] = 1.0
			var dot: Dictionary = statuses[kind]
			_last_attacker = dot["source"]
			var color: Color = {"poison": Color(0.5, 1.0, 0.35), "bleed": Color(0.95, 0.25, 0.3), "burn": Color(1.0, 0.55, 0.2)}[kind]
			FloatingText.spawn(self, "-%d" % roundi(dot["amount"]), color, 0.8)
			health.damage(dot["amount"])
			if is_dead():
				return
	if changed:
		_refresh_status_label()
		for mesh in model.find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).material_overlay = _status_overlay()


func _refresh_status_label() -> void:
	var parts: PackedStringArray = []
	if statuses.has("stun"):
		parts.append("✦ Étourdi")
	if statuses.has("slow"):
		parts.append("❄ Ralenti")
	if statuses.has("root"):
		parts.append("⛓ Enraciné")
	if statuses.has("poison"):
		parts.append("☠ Poison")
	if statuses.has("bleed"):
		parts.append("✚ Saigne")
	if statuses.has("burn"):
		parts.append("🔥 Brûle")
	if statuses.has("armor_break"):
		parts.append("⛨ Armure brisée")
	if statuses.has("mark"):
		parts.append("◎ Marqué")
	if statuses.has("fear"):
		parts.append("! Effrayé")
	_status_label.text = "  ".join(parts)
	_status_label.modulate = Color(1.0, 0.9, 0.4) if statuses.has("stun") else Color(0.6, 0.9, 1.0) if statuses.has("slow") else Color(0.55, 1.0, 0.4)
	if not is_dead():
		for mesh in model.find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).material_overlay = _status_overlay()


func _target_lost() -> bool:
	if statuses.has("taunt") and _target != null and is_instance_valid(_target) and not _target.is_dead():
		return false
	return _target == null or not is_instance_valid(_target) or _target.is_dead() or _target.is_untargetable() \
		or _flat_distance(spawn_position) > LEASH_RADIUS \
		or Vector2(_target.global_position.x, _target.global_position.z).length() < GameData.HUB_RADIUS - 2.0


func _chase(delta: float) -> void:
	if _target_lost():
		_give_up()
		return
	var distance := _flat_distance(_target.global_position)
	var reach := attack_range + (0.0 if ranged else 0.3)
	if distance > reach:
		_move_towards(_target.global_position, move_speed * _speed_factor(), delta)
		return
	_face(_target.global_position, delta)
	if _attack_timer <= 0.0:
		_start_windup()


func _give_up() -> void:
	_target = null
	_windup = 0.0
	_telegraph_mesh.visible = false
	state = State.RETURN
	health.reset()
	statuses.clear()
	_refresh_status_label()


## L'élan : le monstre se prépare, une zone rouge montre où le coup va tomber.
func _start_windup() -> void:
	state = State.WINDUP
	_windup = telegraph
	if ranged:
		_windup_point = _target.global_position
	else:
		_windup_point = global_position + (_target.global_position - global_position).normalized() * attack_range * 0.6
	_windup_point.y = 0.03
	_telegraph_mesh.global_position = _windup_point
	_telegraph_mesh.scale = Vector3(0.1, 1.0, 0.1)
	_telegraph_mesh.visible = true
	if _anim and _anim.has_animation("attack1"):
		_anim.play("attack1", 0.08)
		_anim.speed_scale = _anim.get_animation("attack1").length / (telegraph + 0.25)


func _update_windup(delta: float) -> void:
	if _target_lost():
		_give_up()
		return
	_windup -= delta
	var progress := 1.0 - _windup / telegraph
	var radius := (1.2 if ranged else attack_range * 0.75) * progress
	_telegraph_mesh.scale = Vector3(maxf(radius, 0.1), 1.0, maxf(radius, 0.1))
	if ranged:
		_face(_windup_point, delta)
	else:
		_face(_target.global_position, delta)
		_windup_point = global_position + (_target.global_position - global_position).normalized() * attack_range * 0.6
		_windup_point.y = 0.03
		_telegraph_mesh.global_position = _windup_point
	if _windup > 0.0:
		return
	_telegraph_mesh.visible = false
	_attack_timer = attack_cooldown
	_strike_time = 0.22
	state = State.CHASE
	if ranged:
		var hand := global_position + Vector3(0, _height * 0.75, 0)
		Projectile.launch_at(get_parent(), hand, _windup_point, self, outgoing_damage(), data.get("projectile", "shadow"))
		return
	# Le coup touche si le joueur est encore devant (une roulade ou un pas de côté l'évite)
	if _flat_distance(_target.global_position) <= attack_range + 0.7:
		_target.take_damage(outgoing_damage(), self)


func _look_for_players() -> void:
	for player in get_tree().get_nodes_in_group("players"):
		if player.is_dead() or player.is_untargetable():
			continue
		if Vector2(player.global_position.x, player.global_position.z).length() < GameData.HUB_RADIUS:
			continue
		if _flat_distance(player.global_position) <= aggro_radius:
			_target = player
			state = State.CHASE
			return


## Avance vers un point et renvoie la distance restante.
func _move_towards(point: Vector3, speed: float, delta: float) -> float:
	var distance := _flat_distance(point)
	if distance > 0.05:
		var direction := point - global_position
		direction.y = 0.0
		velocity = direction.normalized() * speed
		_face(point, delta)
	return distance


func _face(point: Vector3, delta: float) -> void:
	var direction := point - global_position
	if Vector2(direction.x, direction.z).length() < 0.01:
		return
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-direction.x, -direction.z), minf(1.0, delta * 9.0))


func _flat_distance(point: Vector3) -> float:
	return Vector2(global_position.x - point.x, global_position.z - point.z).length()


## Animation procédurale : pattes qui courent, tête qui respire, queue qui remue,
## et posture d'élan avant de frapper.
func _animate(delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	var t := Time.get_ticks_msec() * 0.001
	var stride := clampf(speed / 2.5, 0.0, 1.0)
	_phase += delta * (2.0 + speed * 2.6)
	_strike_time = maxf(0.0, _strike_time - delta)
	var windup := 0.0
	if state == State.WINDUP:
		windup = clampf(1.0 - _windup / telegraph, 0.0, 1.0)
	var strike := _strike_time / 0.22
	if _anim:
		var wanted := "run" if speed > 0.4 else "idle"
		if state != State.WINDUP and _strike_time <= 0.0 and _anim.current_animation != wanted:
			_anim.play(wanted, 0.15)
			_anim.speed_scale = clampf(speed / 3.0, 0.8, 1.4) if wanted == "run" else 1.0
		return
	var swing := sin(_phase) * 0.7 * stride
	_rot("LegFL", Vector3(swing, 0, 0))
	_rot("LegBR", Vector3(swing, 0, 0))
	_rot("LegFR", Vector3(-swing, 0, 0))
	_rot("LegBL", Vector3(-swing, 0, 0))
	_rot("LegL", Vector3(swing * 0.6, 0, 0))
	_rot("LegR", Vector3(-swing * 0.6, 0, 0))
	var arm_raise := -2.3 * windup + 1.2 * strike
	_rot("ArmL", Vector3(-swing * 0.5 + arm_raise, 0, sin(t * 1.3) * 0.05))
	_rot("ArmR", Vector3(swing * 0.5 + arm_raise, 0, -sin(t * 1.3) * 0.05))
	_rot("Head", Vector3(sin(t * 2.1) * 0.06 - windup * 0.35 + strike * 0.45, sin(t * 0.7) * 0.12, 0))
	_rot("Tail", Vector3(0.15, sin(t * 7.0) * (0.35 + stride * 0.2), 0))
	# Tout le corps se cabre pendant l'élan puis plonge en avant
	var lean := -0.22 * windup + 0.28 * strike
	model.rotation.x = lerpf(model.rotation.x, -lean if not _parts.has("ArmL") else 0.0, minf(1.0, delta * 14.0))
	var bob := absf(sin(_phase)) * 0.05 * stride
	if data.get("floating", false):
		bob = 0.25 + sin(t * 2.2) * 0.12
	model.position.y = _model_base_y + bob


func _rot(part_name: String, offset: Vector3) -> void:
	if _parts.has(part_name):
		var part: Dictionary = _parts[part_name]
		(part["node"] as Node3D).rotation = part["rest"] + offset


func _on_died() -> void:
	state = State.DEAD
	_target = null
	velocity = Vector3.ZERO
	statuses.clear()
	_telegraph_mesh.visible = false
	_status_label.text = ""
	var killer := _last_attacker
	# Les peaux restent sur la bête : on dépèce sa dépouille pour les récupérer.
	var drops := {}
	var hide_id := ""
	for id in loot:
		if GameData.ITEMS.get(id, {}).get("family", "") == "hide" and hide_id == "":
			hide_id = id
		else:
			drops[id] = loot[id]
	if data.has("dust"):
		var dust: Array = data["dust"]
		drops[dust[0]] = int(drops.get(dust[0], 0)) + randi_range(int(dust[1]), int(dust[2]))
	if hide_id != "":
		var carcass := Carcass.create(self, hide_id, loot[hide_id])
		get_parent().add_child(carcass)
		carcass.global_position = global_position
	if killer is Player:
		var coins := randi_range(silver_range.x, silver_range.y) if silver_range.x >= 0 else randi_range(1, 3) * tier
		(killer as Player).add_silver(coins)
		if not drops.is_empty():
			(killer as Player).receive_loot(drops)
		(killer as Player).gain_xp(xp, self)
		(killer as Player).on_mob_killed(self)
		CombatFx.kill(self, is_boss() or tier >= 4)
	_death_puff()
	model.visible = false
	bar.visible = false
	_name_label.visible = false
	collision.set_deferred("disabled", true)
	if no_respawn:
		get_tree().create_timer(4.0).timeout.connect(queue_free)
	else:
		get_tree().create_timer(respawn_time).timeout.connect(_respawn)


func _death_puff() -> void:
	# Petit nuage de neige quand le monstre tombe
	var puff := CPUParticles3D.new()
	puff.one_shot = true
	puff.emitting = true
	puff.amount = 24 + tier * 8
	puff.lifetime = 0.8
	puff.explosiveness = 1.0
	puff.direction = Vector3.UP
	puff.spread = 70.0
	puff.initial_velocity_min = 1.5
	puff.initial_velocity_max = 3.5 + tier * 0.5
	puff.gravity = Vector3(0, -4, 0)
	puff.scale_amount_min = 0.6
	puff.scale_amount_max = 1.4
	var mesh := SphereMesh.new()
	mesh.radius = 0.08
	mesh.height = 0.16
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.97, 1.0)
	mesh.material = mat
	puff.mesh = mesh
	get_parent().add_child(puff)
	puff.global_position = global_position + Vector3(0, 0.4, 0)
	get_tree().create_timer(1.5).timeout.connect(puff.queue_free)


func _respawn() -> void:
	global_position = spawn_position
	state = State.IDLE
	_idle_timer = 2.0
	model.visible = true
	collision.set_deferred("disabled", false)
	health.reset()
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_overlay = null
