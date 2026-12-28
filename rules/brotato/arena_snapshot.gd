extends RefCounted

const Arena = preload("res://rules/brotato/arena_sim.gd")

# The run, spatial index, input devices, audio and animation objects live outside
# this record. Only these named fields may be restored onto an Arena.
const FIELDS := [
	"elapsed", "wave_duration", "time_left", "wave_over", "player_dead",
	"player_pos", "player_vel", "facing_dir", "stealth_decoy_pos", "hp",
	"invuln_timer", "last_hurt_at", "hurt_direction", "regen_acc", "spawn_acc",
	"boss_spawned", "next_uid", "enemies", "projectiles", "enemy_shots", "enemy_shockwaves",
	"pickups", "allies", "zone_hazards", "active_kms", "delayed_effects", "tether_pins", "recent_attacks",
	"weapon_cds", "weapon_cd_max", "weapon_angles", "weapon_aim_angles", "weapon_recoil",
	"weapon_lunge", "weapon_swing_t", "weapon_swing_dir", "weapon_runtime", "item_runtime",
	"trait_state", "trait_temp_stats", "extreme_state", "event_state",
	"stamina", "auto_stone_restore_left", "essence_recovery_wait", "hold_gu_fire",
	"utility_guard_until", "utility_guard_ratio", "utility_guard_rear_only", "utility_veil_until",
	"dash_utility_speed", "_stamina_recovery_wait", "dash_cd", "dash_cd_max", "dash_timer",
	"dash_dir", "dash_ghost_acc", "dash_buffer_t", "dash_ghosts", "shake_amp", "shake_offset",
	"hitstop_timer", "combo_count", "combo_timer", "perfect_dash_count", "manual_aim_active",
	"aim_world_pos", "combat_mode", "gu_momentum", "divine_charge", "right_skill_cd",
	"right_skill_cd_max", "base_guard_cd", "selected_km_idx", "km_channel_enabled", "km_channel",
	"brawl_cd", "stone_absorb_vuln_t", "overcast_backlash_count", "km_backlash_count", "brawl_hits",
	"fx_rings", "ice_blade_ready_slots", "fx_impacts", "fx_rays", "fx_ten_paths", "fx_slashes",
	"fx_floats", "_hit_burst_budget", "_next_hit_shake", "_hit_seq", "_hit_dedup",
	"banner_text", "banner_timer", "aperture_ruptured", "_cicada_checkpoint",
	"_cicada_rng_state", "_cicada_rewind_pending",
]


static func capture(sim: Arena) -> Dictionary:
	var data := {"v": 1, "wave": sim.run.wave, "visual_rng_state": sim._visual_rng.state}
	for key in FIELDS:
		var value: Variant = sim.get(key)
		data[key] = value.duplicate(true) if value is Array or value is Dictionary else value
	for enemy in data["enemies"]:
		enemy.erase("_gait")
	_pack_jobs(sim, data["weapon_runtime"].get("ten_path_jobs", []))
	return data


static func restore(run, raw: Variant) -> Arena:
	if not raw is Dictionary or raw.get("v") != 1 or raw.get("wave") != run.wave or not raw.get("visual_rng_state") is int:
		return null
	var sim := Arena.new(run, Arena.Start.RESUME)
	for key in FIELDS:
		var value: Variant = raw.get(key)
		var current: Variant = sim.get(key)
		if typeof(value) != typeof(current):
			return null
		if current is Array and current.is_typed():
			if value.size() != run.weapons.size():
				return null
			for entry in value:
				if typeof(entry) != current.get_typed_builtin():
					return null
			current.assign(value)
		else:
			sim.set(key, value.duplicate(true) if value is Dictionary or value is Array else value)
	if sim.event_state.get("arena_id") != run.arena_id or not sim.player_pos.is_finite():
		return null
	if not Arena.WILD_GU.valid_snapshot(sim):
		return null
	if sim.is_channeling_km():
		var ch := sim.km_channel
		if not ch.get("km") is Dictionary or not ch.get("elapsed") is float or not ch.get("duration") is float \
				or not is_finite(ch.elapsed) or not is_finite(ch.duration) or ch.duration <= 0.0:
			return null
		var slot: int = run.killer_moves.find_custom(func(km): return km.id == ch.km.get("id"))
		if slot < 0:
			return null
		ch.km = run.killer_moves[slot]
		if not ch.has("cost"):
			ch.cost = Arena.WEAPON_KM.killer_move_cost(run.cult, ch.km)
		if not ch.cost is float or not is_finite(ch.cost) or ch.cost <= 0.0:
			return null
	for enemy in sim.enemies:
		if not enemy is Dictionary or not enemy.has_all(["uid", "pos", "hp", "max_hp", "radius", "kind", "speed"]):
			return null
		if not enemy.has("phase"):
			enemy["phase"] = 2 if bool(enemy.get("boss_enraged", false)) else 1
		if not enemy.has("phase_transition_t"):
			enemy["phase_transition_t"] = 0.0
		if not enemy.has("phase2_cd"):
			enemy["phase2_cd"] = 0.0
		if bool(enemy.get("is_boss", false)) and str(enemy.get("boss_arena_id", "")) == "":
			enemy["boss_arena_id"] = str(run.arena_id)
		enemy.erase("_gait")
	if not _unpack_jobs(sim):
		return null
	sim._visual_rng.state = raw["visual_rng_state"]
	sim.cached_stats = run.compute_stats(sim.trait_temp_stats)
	return sim


# Variant serialization copies dictionaries by value. Consecutive pulses can
# share a flight path or hit limit, and a theft hook follows a live enemy.
static func _pack_jobs(sim: Arena, saved: Array) -> void:
	var source: Array = sim.weapon_runtime.get("ten_path_jobs", [])
	for i in source.size():
		var effect: Dictionary = saved[i]["effect"]
		for key in ["wind", "hits"]:
			if not effect.has(key):
				continue
			for prev in i:
				if is_same(source[i]["effect"][key], source[prev]["effect"].get(key)):
					effect[key] = prev
					break
		if effect.get("wind") is Dictionary and effect.wind.has("visual"):
			var trail: Dictionary = source[i].effect.wind.visual
			var idx := sim.fx_ten_paths.find_custom(func(fx): return is_same(fx, trail))
			if idx >= 0:
				effect.wind.visual = idx
			else:
				effect.wind.erase("visual")
		for hook in effect.get("hooks", []):
			hook["target"] = int(hook["target"].get("uid", -1))


static func _unpack_jobs(sim: Arena) -> bool:
	var jobs: Variant = sim.weapon_runtime.get("ten_path_jobs", [])
	if not jobs is Array:
		return false
	for i in jobs.size():
		if not jobs[i] is Dictionary or not jobs[i].get("effect") is Dictionary \
				or not jobs[i].get("cast") is Dictionary or not jobs[i].has_all(["lines", "width", "power", "due"]):
			return false
		var effect: Dictionary = jobs[i]["effect"]
		for key in ["wind", "hits"]:
			if effect.get(key) is int:
				var prev: int = effect[key]
				if prev < 0 or prev >= i or not jobs[prev]["effect"].get(key) is Dictionary:
					return false
				effect[key] = jobs[prev]["effect"][key]
			elif effect.has(key) and not effect[key] is Dictionary:
				return false
			elif key == "wind" and effect.has(key) and effect.wind.has("visual"):
				var idx: Variant = effect.wind.visual
				if not idx is int or idx < 0 or idx >= sim.fx_ten_paths.size():
					return false
				effect.wind.visual = sim.fx_ten_paths[idx]
		if not effect.get("hooks", []) is Array:
			return false
		for hook in effect.get("hooks", []):
			if not hook is Dictionary or not hook.get("target") is int or not hook.get("tip") is Vector2:
				return false
			var uid := int(hook["target"])
			var idx := sim.enemies.find_custom(func(enemy): return enemy["uid"] == uid)
			hook["target"] = sim.enemies[idx] if idx >= 0 else {}
	return true
