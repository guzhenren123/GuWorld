extends Node

const SAMPLE_RATE := 22050
const VOICES := 4
const GROUP_GAP_MS := 75
const GLOBAL_GAP_MS := 28
const HIT_FEEDBACK = preload("res://rules/brotato/hit_feedback.gd")
const HIT_DURATIONS := {
	"heavy": 0.15, "steel": 0.105, "fire": 0.17, "glass": 0.15,
	"spark": 0.105, "venom": 0.14, "spirit": 0.22, "splash": 0.15,
	"stone": 0.18, "bell": 0.21, "tick": 0.10, "chime": 0.19,
	"stamp": 0.12, "wood": 0.13, "air": 0.15, "rend": 0.14,
}
const HIT_GAP_MS := 55

var streams: Dictionary = {}
var players: Array[AudioStreamPlayer] = []
var last_group: Dictionary = {}
var last_play_ms := -1000
var last_hit_ms := -1000
var last_accent_ms := -1000
var last_hit_target := -1
var last_hit_path := ""
var next_player := 0
var next_impact := 0
var enabled := true:
	set(value):
		enabled = value
		if not value:
			for player in players:
				player.stop()


func _ready() -> void:
	for group in ["blade", "fire", "thunder", "ice", "water", "heavy", "spirit"]:
		streams[group] = _make_sound(group)
	for group in HIT_DURATIONS:
		streams["hit_" + group] = _make_sound(group, true)
	# Independent pools keep the cast from cutting off its own impact.
	for i in VOICES * 2:
		var player := AudioStreamPlayer.new()
		player.volume_db = -17.0
		add_child(player)
		players.append(player)


func _exit_tree() -> void:
	for player in players:
		player.stop()
		player.stream = null
	streams.clear()


func bind_arena(sim) -> void:
	if not sim.weapon_cast.is_connected(play_cast):
		sim.weapon_cast.connect(play_cast)
	if not sim.enemy_hit.is_connected(play_hit):
		sim.enemy_hit.connect(play_hit)


func play_cast(path: String, melee: bool) -> void:
	if not enabled or players.is_empty():
		return
	var group := _group_for(path, melee)
	var now := Time.get_ticks_msec()
	if now - last_play_ms < GLOBAL_GAP_MS or now - int(last_group.get(group, -1000)) < GROUP_GAP_MS:
		return
	_play(group, -17.0)
	last_play_ms = now
	last_group[group] = now


func play_hit(hit: Dictionary) -> void:
	if not enabled or players.is_empty():
		return
	var path: String = hit["path"]
	var profile: Dictionary = HIT_FEEDBACK.PROFILES.get(path, HIT_FEEDBACK.DEFAULT)
	var group := "hit_" + str(profile["voice"])
	var now := Time.get_ticks_msec()
	var periodic := bool(hit.get("periodic", false))
	var strong := bool(hit.get("critical", false)) or bool(hit.get("killer_move", false))
	var target := int(hit.get("target_uid", -1))
	var gap := now - last_hit_ms
	var accent := gap < HIT_GAP_MS and target == last_hit_target and path != last_hit_path
	var volume := -13.0 if strong else -16.5
	if periodic or accent:
		# Quiet status ticks and same-target follow-ups never block a direct hit.
		if now - last_accent_ms < (210 if periodic else 140) or (periodic and gap < 110):
			return
		volume = -24.5 if periodic else -21.0
		last_accent_ms = now
	else:
		if gap < (36 if strong else HIT_GAP_MS) or now - int(last_group.get(group, -1000)) < GROUP_GAP_MS:
			return
		last_hit_ms = now
		last_hit_target = target
		last_hit_path = path
		last_group[group] = now
	var weight := clampf(float(hit.get("strength", 1.0)) - 1.0, 0.0, 0.55)
	_play(group, volume + weight * 2.0, float(profile["pitch"]) * (1.0 - 0.16 * weight), true)


func _play(group: String, volume: float, pitch := 1.0, impact := false) -> void:
	var slot := VOICES + next_impact if impact else next_player
	if impact:
		next_impact = (next_impact + 1) % VOICES
	else:
		next_player = (next_player + 1) % VOICES
	var player := players[slot]
	player.stream = streams[group]
	player.volume_db = volume
	player.pitch_scale = pitch * (1.0 + float((slot % 3) - 1) * 0.024)
	player.play()


static func _group_for(path: String, melee: bool) -> String:
	match path:
		"flame", "fire", "refinement": return "fire"
		"lightning", "thunder", "metal": return "thunder"
		"ice", "snow", "time", "star": return "ice"
		"water", "poison", "food", "cloud": return "water"
		"earth", "strength", "bone", "wood", "human", "transformation", "enslavement": return "heavy"
		"moon", "sword", "blade", "blood", "wind", "theft": return "blade"
	return "heavy" if melee else "spirit"


static func _make_sound(group: String, impact: bool = false) -> AudioStreamWAV:
	var durations := {"blade": 0.17, "fire": 0.20, "thunder": 0.15,
		"ice": 0.21, "water": 0.19, "heavy": 0.16, "spirit": 0.18}
	var duration: float = HIT_DURATIONS[group] if impact else durations[group]
	var count := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9871 + group.hash()
	var filtered := 0.0
	var previous := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var u := t / duration
		var noise := rng.randf_range(-1.0, 1.0)
		filtered = lerpf(filtered, noise, 0.12)
		var high := noise - previous
		previous = noise
		var envelope := minf(t / (0.0015 if impact else 0.008), 1.0) * pow(1.0 - u, 2.2)
		var sample := 0.0
		if impact:
			sample = _impact_sample(group, t, filtered, high)
		else:
			match group:
				"blade":
					phase += TAU * lerpf(1900.0, 680.0, u) / SAMPLE_RATE
					sample = filtered * 0.65 + sin(phase) * 0.18 + high * 0.04
				"fire":
					phase += TAU * lerpf(420.0, 180.0, u) / SAMPLE_RATE
					sample = filtered * 1.05 + sin(phase) * 0.15 + noise * 0.06
				"thunder":
					phase += TAU * lerpf(2800.0, 530.0, sqrt(u)) / SAMPLE_RATE
					sample = sin(phase) * 0.36 + high * 0.13 * sin(t * 240.0) + filtered * 0.3
				"ice":
					sample = filtered * 0.35
					for freq in [1700.0, 2460.0, 3390.0]:
						sample += sin(TAU * freq * t) * exp(-t * (18.0 + freq * 0.004)) * 0.13
				"water":
					phase += TAU * lerpf(780.0, 320.0, u) / SAMPLE_RATE
					sample = filtered * 0.8 + sin(phase) * 0.18
				"heavy":
					phase += TAU * lerpf(180.0, 75.0, u) / SAMPLE_RATE
					sample = sin(phase) * 0.44 + filtered * 0.8
				_:
					phase += TAU * lerpf(850.0, 1250.0, u) / SAMPLE_RATE
					sample = sin(phase) * 0.24 + filtered * 0.55
		var pcm := int(clampf(sample * envelope, -0.85, 0.85) * 32767.0)
		data.encode_s16(i * 2, pcm)
	var result := AudioStreamWAV.new()
	result.format = AudioStreamWAV.FORMAT_16_BITS
	result.mix_rate = SAMPLE_RATE
	result.stereo = false
	result.data = data
	return result


# Baked once at startup. The transient, resonant body and tail have different
# lifetimes, so hard materials ring and soft ones fall away quickly.
static func _impact_sample(group: String, t: float, low: float, high: float) -> float:
	var w := TAU * t
	var snap := exp(-t * 100.0)
	match group:
		"heavy":
			return sin(w * (166.0 - t * 390.0)) * 0.62 + low * exp(-t * 44.0) * 0.92
		"steel":
			return sin(w * 1490.0) * 0.31 + sin(w * 2737.0) * 0.16 + high * snap * 0.25
		"fire":
			return low * 1.18 + sin(w * (178.0 - t * 270.0)) * 0.40 + high * snap * 0.13
		"glass":
			return (sin(w * 2100.0) * 0.21 + sin(w * 3286.0) * 0.15 + sin(w * 4050.0) * 0.08
				+ high * exp(-t * 64.0) * 0.20)
		"spark":
			return (high * 0.31 + sin(w * (2780.0 - t * 8600.0)) * 0.21) * (0.65 + 0.35 * cos(w * 91.0))
		"venom":
			return low * 0.63 + sin(w * (252.0 + t * 2480.0)) * 0.38 + high * snap * 0.13
		"spirit":
			return (sin(w * 218.0) + sin(w * 234.0)) * 0.26 + low * 0.30
		"splash":
			return low * 1.18 + sin(w * (638.0 - t * 1920.0)) * 0.21 + high * exp(-t * 25.0) * 0.15
		"stone":
			return low * 1.28 + sin(w * 112.0) * 0.41 + high * exp(-t * 38.0) * 0.15
		"bell":
			return sin(w * 510.0) * 0.34 + sin(w * 1284.0) * 0.15 + high * snap * 0.12
		"tick":
			return (sin(w * 1370.0) * 0.36 + high * 0.23) * (0.30 + 0.70 * cos(w * 22.0))
		"chime":
			return sin(w * 1120.0) * 0.26 + sin(w * 1680.0) * 0.19 + sin(w * 2240.0) * snap * 0.15
		"stamp":
			return sin(w * 285.0) * 0.38 + sin(w * 670.0) * 0.23 + low * snap * 1.15
		"wood":
			return sin(w * 413.0) * 0.33 + sin(w * 732.0) * 0.17 + high * exp(-t * 45.0) * 0.23
		"air":
			return low * 1.20 + high * 0.05 + sin(w * (515.0 - t * 1280.0)) * 0.16
		"rend":
			return low * 1.12 + high * exp(-t * 26.0) * 0.20 + sin(w * (350.0 - t * 960.0)) * 0.29
	return 0.0
