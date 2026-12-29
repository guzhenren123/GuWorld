extends Node

const BGM_DIR := "res://audio/bgm/"
const DEFAULT_MENU_TRACK := "hu_immortal"
const VOLUME_STEPS: Array[int] = [20, 40, 60, 80, 100]
const BASE_OFFSET_DB := -7.0
const CROSSFADE_SEC := 0.85
const DUCK_SPEED_DB := 14.0

const FALLBACK_TRACKS := {
	"sancha": "shang_arena",
	"stone_forest": "white_bone",
}

const TRACK_LABELS := {
	"qingmao": "青茅山狼潮 · 风雷夜猎",
	"stone_forest": "石林秘洞 · 幽窟石林",
	"huanglong": "黄龙江畔 · 江涛笛韵",
	"white_bone": "白骨山脉 · 枯骨寒弦",
	"shang_arena": "商家城演武场 · 擂台鸣鼓",
	"sancha": "三叉山传承 · 古原争锋",
	"hu_immortal": "狐仙福地 · 荡魂灵韵",
}

var enabled := true:
	set(value):
		enabled = value
		if enabled and not current_track.is_empty():
			_ensure_active_playing()
		elif not enabled:
			for i in _decks.size():
				_weights[i] = 0.0
				_decks[i].stop()

var volume_percent := 60:
	set(value):
		volume_percent = clampi(value, 0, 100)
		_apply_volumes()

var current_track := ""
var requested_track := ""
var evict_unused_streams := false

var _decks: Array[AudioStreamPlayer] = []
var _weights: Array[float] = [0.0, 0.0]
var _active_deck := 0
var _duck_db := 0.0
var _target_duck_db := 0.0
var _stream_cache: Dictionary = {}


func _ready() -> void:
	for _i in 2:
		var p := AudioStreamPlayer.new()
		p.volume_db = -60.0
		add_child(p)
		_decks.append(p)
	if enabled and not current_track.is_empty():
		_ensure_active_playing()


func _exit_tree() -> void:
	for deck in _decks:
		deck.stop()
		deck.stream = null
	_stream_cache.clear()


func _process(delta: float) -> void:
	if _decks.is_empty():
		return
	var dt := clampf(delta, 0.0, 0.1)
	_duck_db = move_toward(_duck_db, _target_duck_db, DUCK_SPEED_DB * dt)
	var step := dt / maxf(0.05, CROSSFADE_SEC)
	var changed := false
	for i in _decks.size():
		var target := 1.0 if (enabled and i == _active_deck and _decks[i].stream != null) else 0.0
		if not is_equal_approx(_weights[i], target):
			_weights[i] = move_toward(_weights[i], target, step if enabled else dt * 4.0)
			changed = true
		if _weights[i] <= 0.001 and _decks[i].playing and target <= 0.0:
			_decks[i].stop()
			if evict_unused_streams:
				_evict_inactive_streams()
	if changed or not is_equal_approx(_duck_db, _target_duck_db):
		_apply_volumes()


func load_from(config: ConfigFile) -> void:
	enabled = bool(config.get_value("audio", "bgm_enabled", true))
	volume_percent = clampi(int(config.get_value("audio", "bgm_volume", 60)), 0, 100)


func save_to(config: ConfigFile) -> void:
	config.set_value("audio", "bgm_enabled", enabled)
	config.set_value("audio", "bgm_volume", volume_percent)


func track_path(track_id: String) -> String:
	return BGM_DIR + track_id + ".mp3"


func has_dedicated_track(track_id: String) -> bool:
	return not track_id.is_empty() and (FileAccess.file_exists(track_path(track_id)) or ResourceLoader.exists(track_path(track_id)))


func resolve_track_id(track_id: String) -> String:
	if has_dedicated_track(track_id):
		return track_id
	var fb: String = str(FALLBACK_TRACKS.get(track_id, ""))
	if has_dedicated_track(fb):
		return fb
	if has_dedicated_track(DEFAULT_MENU_TRACK):
		return DEFAULT_MENU_TRACK
	return ""


func current_label() -> String:
	if not enabled or volume_percent <= 0:
		return "已静音"
	var key := requested_track if not requested_track.is_empty() else current_track
	if TRACK_LABELS.has(key):
		return str(TRACK_LABELS[key])
	return key if not key.is_empty() else "无配乐"


func sync_state(phase_tag: String, arena_id: String, paused: bool = false) -> void:
	var target := DEFAULT_MENU_TRACK
	var duck := -3.5
	match phase_tag:
		"none":
			target = DEFAULT_MENU_TRACK
			duck = -3.5
		"hub":
			target = "qingmao"
			duck = -3.5
		"setup":
			target = arena_id if not arena_id.is_empty() else DEFAULT_MENU_TRACK
			duck = -3.0
		"wave":
			target = arena_id if not arena_id.is_empty() else DEFAULT_MENU_TRACK
			duck = -5.0 if paused else 0.0
		_:
			target = arena_id if not arena_id.is_empty() else DEFAULT_MENU_TRACK
			duck = -4.5
	play_track(target, duck)


func play_track(track_id: String, duck_db: float = 0.0) -> bool:
	requested_track = track_id
	_target_duck_db = duck_db
	var resolved := resolve_track_id(track_id)
	if resolved.is_empty():
		return false
	if resolved == current_track:
		if enabled:
			_ensure_active_playing()
		_apply_volumes()
		return true
	var stream := _load_stream(resolved)
	if stream == null:
		return false
	current_track = resolved
	if _decks.is_empty():
		return true
	var next_deck := 1 - _active_deck
	_active_deck = next_deck
	var deck := _decks[_active_deck]
	deck.stop()
	deck.stream = stream
	_weights[_active_deck] = 0.02 if enabled else 0.0
	deck.volume_db = _effective_db(_weights[_active_deck])
	if enabled and volume_percent > 0:
		deck.play()
	return true


func _evict_inactive_streams() -> void:
	if _stream_cache.size() <= 1:
		return
	var keep: Array[String] = []
	if not current_track.is_empty():
		keep.append(current_track)
	for i in _decks.size():
		if _decks[i].playing and _decks[i].stream != null:
			for key in _stream_cache:
				if _stream_cache[key] == _decks[i].stream and key not in keep:
					keep.append(key)
	var drop: Array[String] = []
	for key in _stream_cache:
		if key not in keep:
			drop.append(key)
	for key in drop:
		_stream_cache.erase(key)


func _ensure_active_playing() -> void:
	if _decks.is_empty() or current_track.is_empty():
		return
	var deck := _decks[_active_deck]
	if deck.stream == null:
		var stream := _load_stream(current_track)
		if stream == null:
			return
		deck.stream = stream
	if volume_percent <= 0:
		if deck.playing:
			deck.stop()
		return
	if not deck.playing:
		_weights[_active_deck] = maxf(_weights[_active_deck], 0.05)
		deck.volume_db = _effective_db(_weights[_active_deck])
		deck.play()


func _load_stream(track_id: String) -> AudioStreamMP3:
	if _stream_cache.has(track_id):
		return _stream_cache[track_id]
	var path := track_path(track_id)
	var stream: AudioStreamMP3 = null
	if FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if bytes.is_empty():
			return null
		stream = AudioStreamMP3.new()
		stream.data = bytes
		stream.loop = true
	elif ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path)
		if loaded is AudioStreamMP3:
			stream = loaded.duplicate() as AudioStreamMP3
			stream.loop = true
	if stream == null:
		return null
	_stream_cache[track_id] = stream
	return stream


func _effective_db(weight: float) -> float:
	var lin := (float(volume_percent) / 100.0) * clampf(weight, 0.0, 1.0)
	if not enabled or lin <= 0.001:
		return -60.0
	return clampf(linear_to_db(lin) + BASE_OFFSET_DB + _duck_db, -60.0, 0.0)


func _apply_volumes() -> void:
	for i in _decks.size():
		_decks[i].volume_db = _effective_db(_weights[i])
	if enabled and volume_percent <= 0:
		for d in _decks:
			if d.playing:
				d.stop()
	elif enabled and volume_percent > 0 and not current_track.is_empty():
		_ensure_active_playing()
