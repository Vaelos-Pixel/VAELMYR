class_name Mount
extends Node3D
## Monture sous le joueur : modèle Blender en pièces (Body, Neck, Head, Tail, LegFL...) animé par code.
## Au pas, les pattes se balancent en diagonale ; au galop, le corps tangue et la tête hoche.

var mount_id := ""
var _model: Node3D
var _parts := {}
var _rest := {}
var _phase := 0.0
var _saddle_y := 1.2


static func create(id: String) -> Mount:
	var mount := Mount.new()
	mount.mount_id = id
	mount.name = "Mount"
	return mount


func _ready() -> void:
	var info: Dictionary = Content.MOUNTS.get(mount_id, {})
	var scene: PackedScene = load(info.get("model", "")) if ResourceLoader.exists(info.get("model", "")) else null
	if scene:
		_model = scene.instantiate()
		add_child(_model)
		for part in PARTS:
			var node := _model.find_child(part, true, false) as Node3D
			if node:
				_parts[part] = node
				_rest[part] = node.transform
		var saddle := _model.find_child("Saddle", true, false) as Node3D
		if saddle:
			_saddle_y = saddle.position.y
	_ear_timer = randf_range(1.0, 3.0)
	_puff()


const PARTS := ["Body", "Neck", "Head", "EarL", "EarR", "Tail", "TailTip", "Pack", "Halter", "Tack", "Bridle", "Antlers",
	"Collar", "Fangs", "LegFL", "LegFR", "LegBL", "LegBR", "ShinFL", "ShinFR", "ShinBL", "ShinBR",
	"HoofFL", "HoofFR", "HoofBL", "HoofBR"]
## Décalage de chaque patte dans le cycle. Pas : séquence latérale à quatre temps (comme un vrai cheval) ;
## galop : rotatoire, les pattes arrière poussent puis l'avant se reçoit.
const WALK := {"BL": 0.0, "FL": 0.25, "BR": 0.5, "FR": 0.75}
const GALLOP := {"BL": 0.0, "BR": 0.1, "FL": 0.4, "FR": 0.5}

var _gait := 0.0 ## 0 = pas, 1 = galop (mélange progressif)
var _move := 0.0 ## 0 = arrêté, 1 = en marche (mélange progressif)
var _ear_timer := 2.0
var _ear_flick := {"EarL": 0.0, "EarR": 0.0}
var _body_lift := 0.0
var _body_pitch := 0.0


## Où poser le héros : les hanches du héros (vers 0,9 m) sur la selle.
func seat_offset() -> Vector3:
	return Vector3(0, _saddle_y - 0.78, 0)


## Le cavalier suit le dos : il monte et descend avec la foulée.
func rider_offset() -> Vector3:
	return seat_offset() + Vector3(0, _body_lift, 0)


func animate(ratio: float, delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	_move = move_toward(_move, 1.0 if ratio > 0.05 else 0.0, delta * 4.0)
	_gait = move_toward(_gait, 1.0 if ratio > 0.95 else 0.0, delta * 2.5)
	var speed := clampf(ratio, 0.0, 1.6)
	# Fréquence de la foulée : un pas lent, un galop vif
	_phase = fmod(_phase + delta * lerpf(0.9, 1.75, _gait) * (0.6 + 0.5 * speed), 1.0)
	var amp := lerpf(0.42, 0.72, _gait) * _move
	for leg in ["FL", "FR", "BL", "BR"]:
		var off := lerpf(WALK[leg], GALLOP[leg], _gait)
		_leg(leg, fmod(_phase + off, 1.0), amp, leg.begins_with("B"))
	# Le dos : deux petites bosses par cycle au pas, un grand balancement au galop
	var walk_bob := (0.5 - 0.5 * cos(_phase * TAU * 2.0)) * 0.035
	var gallop_bob := maxf(0.0, sin(_phase * TAU)) * 0.11
	_body_lift = lerpf(walk_bob, gallop_bob, _gait) * _move + sin(t * 1.6) * 0.008 * (1.0 - _move)
	_body_pitch = sin(_phase * TAU + 0.6) * lerpf(0.02, 0.09, _gait) * _move
	position.y = _body_lift
	for rider in ["Body", "Pack", "Tack", "Collar"]:
		_pose(rider, Basis(Vector3.RIGHT, _body_pitch))
	# Respiration au repos (le ventre gonfle doucement)
	if _parts.has("Body"):
		var breathe := 1.0 + sin(t * 1.9) * 0.012 * (1.0 - _move * 0.5)
		(_parts["Body"] as Node3D).scale = Vector3(breathe, 1.0, breathe)
	# Cou et tête : hochement synchronisé avec les antérieurs ; au repos, la tête regarde autour
	var nod := sin(_phase * TAU * (2.0 - _gait)) * lerpf(0.09, 0.16, _gait) * _move
	var idle_look := (1.0 - _move) * sin(t * 0.37) * 0.35
	var idle_graze := (1.0 - _move) * maxf(0.0, sin(t * 0.21) - 0.6) * 0.9
	_pose("Neck", Basis(Vector3.RIGHT, nod - _body_pitch + idle_graze) * Basis(Vector3.UP, idle_look * 0.6))
	_pose("Head", Basis(Vector3.RIGHT, -nod * 0.6 + 0.03 * sin(t * 1.2)) * Basis(Vector3.UP, idle_look * 0.4))
	# Oreilles : petits mouvements de temps en temps
	_ear_timer -= delta
	if _ear_timer <= 0.0:
		_ear_timer = randf_range(1.5, 4.0)
		_ear_flick["EarL" if randf() < 0.5 else "EarR"] = 1.0
	for ear in ["EarL", "EarR"]:
		_ear_flick[ear] = maxf(0.0, _ear_flick[ear] - delta * 3.0)
		var f: float = _ear_flick[ear]
		_pose(ear, Basis(Vector3.RIGHT, -0.5 * sin(f * PI)) * Basis(Vector3.FORWARD, (0.3 if ear == "EarL" else -0.3) * sin(f * PI)))
	# Queue : balancement souple, le bout suit avec du retard
	var sway := sin(t * 2.1) * 0.25 + sin(_phase * TAU) * 0.15 * _move
	var lift := -0.35 * _gait * _move
	_pose("Tail", Basis(Vector3.UP, sway) * Basis(Vector3.RIGHT, lift))
	_pose("TailTip", Basis(Vector3.UP, sin(t * 2.1 - 0.8) * 0.35) * Basis(Vector3.RIGHT, lift * 0.5))


## Une patte dans son cycle (p de 0 à 1) : appui (la patte recule, tendue) puis soutien
## (elle revient vers l'avant en pliant le genou ou le jarret, le sabot se replie).
func _leg(leg: String, p: float, amp: float, back: bool) -> void:
	var stance := lerpf(0.62, 0.45, _gait)
	var hip := 0.0
	var knee := 0.0
	var hoof := 0.0
	if p < stance:
		var k := p / stance
		hip = lerpf(amp, -amp, k)
		hoof = -0.25 * amp * smoothstep(0.6, 1.0, k)  # le sabot décolle en fin d'appui
	else:
		var k := (p - stance) / (1.0 - stance)
		hip = lerpf(-amp, amp, 0.5 - 0.5 * cos(k * PI))
		var lift := sin(k * PI)
		knee = lift * (1.1 if not back else 0.9) * (amp / 0.72 + 0.25) * signf(amp)
		hoof = lift * 0.9 * signf(amp) * (amp / 0.72 + 0.2)
	# L'antérieur plie le genou vers l'arrière ; le postérieur plie le jarret vers l'avant
	var kdir := 1.0 if not back else -1.0
	_pose("Leg" + leg, Basis(Vector3.RIGHT, -hip))
	_pose("Shin" + leg, Basis(Vector3.RIGHT, knee * kdir))
	_pose("Hoof" + leg, Basis(Vector3.RIGHT, hoof * kdir * 0.8))


func _pose(part: String, rot: Basis) -> void:
	if not _parts.has(part):
		return
	var node: Node3D = _parts[part]
	var rest: Transform3D = _rest[part]
	node.transform = Transform3D(rest.basis * rot, rest.origin)


func _puff() -> void:
	var puff := CPUParticles3D.new()
	puff.one_shot = true
	puff.emitting = true
	puff.amount = 30
	puff.lifetime = 0.7
	puff.explosiveness = 0.9
	puff.direction = Vector3.UP
	puff.spread = 80.0
	puff.initial_velocity_min = 1.5
	puff.initial_velocity_max = 3.0
	puff.gravity = Vector3(0, -2, 0)
	puff.scale_amount_min = 0.12
	puff.scale_amount_max = 0.25
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	puff.mesh = mesh
	puff.position.y = 0.6
	add_child(puff)
	get_tree().create_timer(1.2).timeout.connect(puff.queue_free)
