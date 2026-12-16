extends Node
## Chargé automatiquement (autoload « Audio ») : bus audio, musique, ambiance et bruitages.
## Tous les sons sont synthétisés au démarrage (aucun fichier audio externe) :
## coups, critiques, morts, sorts, pièces, clics d'interface, vent d'hiver et une musique douce en boucle.
## Les autres scripts passent par Sfx.play("hit") qui retrouve ce nœud.

const RATE := 22050
const BUSES := ["Musique", "Effets", "Ambiance", "Interface"]

var _streams := {}
var _music: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _pool: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus_name in BUSES:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")
	Settings.boot()
	_build_sounds()
	for i in 12:
		var player := AudioStreamPlayer.new()
		player.bus = "Effets"
		add_child(player)
		_pool.append(player)
	if DisplayServer.get_name() == "headless":
		return  # tests automatiques : pas besoin de musique
	_music = AudioStreamPlayer.new()
	_music.bus = "Musique"
	_music.stream = _make_music()
	_music.volume_db = -6.0
	add_child(_music)
	_wind = AudioStreamPlayer.new()
	_wind.bus = "Ambiance"
	_wind.stream = _make_wind()
	_wind.volume_db = -10.0
	add_child(_wind)
	_music.play()
	_wind.play()


func play(sound: String, volume_db := 0.0, pitch_jitter := 0.08) -> void:
	if not _streams.has(sound):
		return
	var player := _pool[_next]
	_next = (_next + 1) % _pool.size()
	player.stream = _streams[sound]
	player.bus = "Interface" if sound in ["click", "open", "coin_ui"] else "Effets"
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	player.play()


# --- Synthèse ---------------------------------------------------------------------

func _wav(samples: PackedFloat32Array, loop := false, rate := RATE) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = samples.size()
	return stream


func _buffer(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


## Bruit filtré (passe-bas simple) avec enveloppe décroissante.
func _noise(b: PackedFloat32Array, from: float, length: float, gain: float, smooth: float, decay: float) -> void:
	var start := int(from * RATE)
	var n := int(length * RATE)
	var last := 0.0
	for i in n:
		if start + i >= b.size():
			break
		last = lerpf(last, randf_range(-1.0, 1.0), smooth)
		b[start + i] += last * gain * exp(-decay * i / RATE)


## Note sinusoïdale avec glissando optionnel et enveloppe.
func _tone(b: PackedFloat32Array, from: float, length: float, freq: float, gain: float, decay: float, to_freq := -1.0, attack := 0.004) -> void:
	var start := int(from * RATE)
	var n := int(length * RATE)
	var phase := 0.0
	for i in n:
		if start + i >= b.size():
			break
		var t := float(i) / RATE
		var f := freq if to_freq < 0.0 else lerpf(freq, to_freq, float(i) / n)
		phase += TAU * f / RATE
		var env := minf(1.0, t / attack) * exp(-decay * t)
		b[start + i] += sin(phase) * gain * env


func _build_sounds() -> void:
	var b := _buffer(0.18)
	_noise(b, 0.0, 0.16, 0.7, 0.35, 26.0)
	_tone(b, 0.0, 0.16, 120.0, 0.8, 22.0, 60.0)
	_streams["hit"] = _wav(b)
	b = _buffer(0.4)
	_noise(b, 0.0, 0.2, 0.8, 0.5, 20.0)
	_tone(b, 0.0, 0.2, 140.0, 0.9, 16.0, 55.0)
	_tone(b, 0.01, 0.38, 1320.0, 0.25, 9.0)
	_tone(b, 0.01, 0.38, 1980.0, 0.12, 12.0)
	_streams["crit"] = _wav(b)
	b = _buffer(0.22)
	var last := 0.0
	for i in b.size():
		var t := float(i) / b.size()
		last = lerpf(last, randf_range(-1.0, 1.0), lerpf(0.05, 0.4, t))
		b[i] = last * sin(t * PI) * 0.6
	_streams["swing"] = _wav(b)
	b = _buffer(0.5)
	_noise(b, 0.0, 0.45, 0.7, 0.2, 8.0)
	_tone(b, 0.0, 0.4, 90.0, 1.0, 9.0, 40.0)
	_streams["kill"] = _wav(b)
	b = _buffer(0.4)
	_tone(b, 0.0, 0.38, 320.0, 0.45, 6.0, 960.0, 0.02)
	_tone(b, 0.0, 0.38, 480.0, 0.25, 7.0, 1440.0, 0.02)
	_noise(b, 0.0, 0.3, 0.15, 0.6, 10.0)
	_streams["cast"] = _wav(b)
	b = _buffer(0.2)
	_tone(b, 0.0, 0.18, 160.0, 0.7, 14.0, 110.0)
	_noise(b, 0.0, 0.1, 0.4, 0.3, 30.0)
	_streams["hurt"] = _wav(b)
	b = _buffer(0.3)
	_tone(b, 0.0, 0.12, 1320.0, 0.35, 18.0)
	_tone(b, 0.07, 0.22, 1760.0, 0.35, 12.0)
	_streams["coin"] = _wav(b)
	_streams["coin_ui"] = _streams["coin"]
	b = _buffer(0.05)
	_tone(b, 0.0, 0.04, 1500.0, 0.25, 90.0)
	_streams["click"] = _wav(b)
	b = _buffer(0.35)
	_tone(b, 0.0, 0.3, 660.0, 0.22, 10.0)
	_tone(b, 0.06, 0.28, 990.0, 0.18, 10.0)
	_streams["open"] = _wav(b)
	b = _buffer(1.0)
	for k in 4:
		_tone(b, k * 0.11, 0.6, [523.0, 659.0, 784.0, 1046.0][k], 0.3, 4.0)
	_streams["level"] = _wav(b)
	b = _buffer(0.2)
	_noise(b, 0.0, 0.15, 0.6, 0.15, 25.0)
	_tone(b, 0.0, 0.15, 180.0, 0.5, 25.0)
	_streams["chop"] = _wav(b)
	b = _buffer(0.25)
	_tone(b, 0.0, 0.22, 2100.0, 0.25, 22.0)
	_noise(b, 0.0, 0.08, 0.5, 0.7, 40.0)
	_streams["mine"] = _wav(b)
	b = _buffer(0.9)
	_tone(b, 0.0, 0.85, 440.0, 0.2, 3.0, 220.0, 0.05)
	_noise(b, 0.0, 0.8, 0.3, 0.1, 3.0)
	_streams["portal"] = _wav(b)


## Vent d'hiver : bruit très filtré qui ondule (boucle de 8 s).
func _make_wind() -> AudioStreamWAV:
	var b := _buffer(8.0)
	var last := 0.0
	for i in b.size():
		var t := float(i) / RATE
		last = lerpf(last, randf_range(-1.0, 1.0), 0.02)
		b[i] = last * (0.6 + 0.4 * sin(t * TAU / 8.0)) * 1.4
	# fondu aux bords pour une boucle propre
	for i in 2000:
		var k := float(i) / 2000.0
		b[i] *= k
		b[b.size() - 1 - i] *= k
	return _wav(b, true)


## Musique douce : nappe d'accords (la mineur, fa, do, sol) et clochettes, boucle de 16 s.
func _make_music() -> AudioStreamWAV:
	var rate := 16000
	var seconds := 16.0
	var b := PackedFloat32Array()
	b.resize(int(seconds * rate))
	var chords := [[220.0, 261.6, 329.6], [174.6, 220.0, 261.6], [130.8, 196.0, 261.6], [196.0, 246.9, 293.7]]
	var bells := [659.3, 523.3, 587.3, 493.9, 523.3, 440.0, 392.0, 493.9]
	for c in 4:
		var start := int(c * 4.0 * rate)
		var n := int(4.0 * rate)
		for note in chords[c]:
			var phase := 0.0
			for i in n:
				var t := float(i) / rate
				phase += TAU * note / rate
				var env := minf(1.0, t / 0.8) * minf(1.0, (4.0 - t) / 0.8)
				b[start + i] += (sin(phase) + 0.25 * sin(phase * 2.0)) * 0.07 * env
	for k in bells.size():
		var start := int(k * 2.0 * rate + rate * 0.5)
		var phase := 0.0
		for i in int(1.6 * rate):
			if start + i >= b.size():
				break
			var t := float(i) / rate
			phase += TAU * bells[k] / rate
			b[start + i] += sin(phase) * 0.1 * exp(-3.0 * t) * minf(1.0, t / 0.005)
	var data := PackedByteArray()
	data.resize(b.size() * 2)
	for i in b.size():
		data.encode_s16(i * 2, int(clampf(b[i], -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = b.size()
	return stream
