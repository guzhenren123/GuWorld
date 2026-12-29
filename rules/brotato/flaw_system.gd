extends RefCounted

# 主动「破绽/要害」窗口规则（纯规则层）
# 顺序约束：命中先判定并消费旧窗口，再由本次命中的控制/减速开启新窗口，制造破绽的那一击不能自享。

const FLAW_DURATION := 0.80
const FLAW_CD_NORMAL := 1.50
const FLAW_CD_BOSS := 3.00
const FLAW_BASE_MULT := 1.50
const FLAW_MAX_MULT := 2.00
const BACKSTAB_DOT := -0.50


static func clear_flaw(enemy: Dictionary) -> void:
	enemy["flaw_source"] = ""
	enemy["flaw_until"] = 0.0
	enemy["flaw_windup_open"] = false


static func _blocked_for_new_flaw(enemy: Dictionary, elapsed: float) -> bool:
	if bool(enemy.get("is_boss", false)) and float(enemy.get("phase_transition_t", 0.0)) > 0.0:
		return true
	return elapsed < float(enemy.get("flaw_cd_until", 0.0))


static func on_enemy_windup_start(enemy: Dictionary, elapsed: float) -> void:
	if _blocked_for_new_flaw(enemy, elapsed):
		return
	var windup := maxf(0.15, float(enemy.get("attack_windup", 0.35)))
	enemy["flaw_windup_seq"] = int(enemy.get("flaw_windup_seq", 0)) + 1
	enemy["flaw_windup_open"] = true
	enemy["flaw_source"] = "windup"
	enemy["flaw_until"] = elapsed + windup


static func on_enemy_windup_end(enemy: Dictionary) -> void:
	if str(enemy.get("flaw_source", "")) == "windup":
		clear_flaw(enemy)


static func on_enemy_control_applied(enemy: Dictionary, elapsed: float, is_hard_cc: bool, slow_ratio: float) -> void:
	if not (is_hard_cc or slow_ratio >= 0.40):
		return
	if _blocked_for_new_flaw(enemy, elapsed):
		return
	if str(enemy.get("flaw_source", "")) == "control" and elapsed < float(enemy.get("flaw_until", 0.0)):
		return
	enemy["flaw_source"] = "control"
	enemy["flaw_until"] = maxf(float(enemy.get("flaw_until", 0.0)), elapsed + FLAW_DURATION)


static func is_backstab_angle(enemy: Dictionary, origin: Vector2) -> bool:
	if origin == Vector2.ZERO:
		return false
	var facing: Vector2 = enemy.get("attack_dir", Vector2.ZERO)
	if facing.length_squared() < 0.01:
		var vel: Vector2 = enemy.get("vel", Vector2.ZERO)
		if vel.length_squared() > 144.0:
			facing = vel
	if facing.length_squared() < 0.01:
		return false
	var epos: Vector2 = enemy.get("pos", Vector2.ZERO)
	var to_origin := origin - epos
	if to_origin.length_squared() <= 1.0:
		return false
	return facing.normalized().dot(to_origin.normalized()) <= BACKSTAB_DOT


static func has_active_flaw(enemy: Dictionary, elapsed: float, origin: Vector2 = Vector2.ZERO) -> String:
	if _blocked_for_new_flaw(enemy, elapsed):
		return ""
	var src := str(enemy.get("flaw_source", ""))
	if not src.is_empty() and elapsed < float(enemy.get("flaw_until", 0.0)):
		return src
	if origin != Vector2.ZERO and is_backstab_angle(enemy, origin):
		return "backstab"
	return ""


static func try_consume_flaw(enemy: Dictionary, elapsed: float, origin: Vector2, weapon_opts: Dictionary, path: String = "", char_id: String = "") -> Dictionary:
	var src := has_active_flaw(enemy, elapsed, origin)
	if src.is_empty():
		return {"triggered": false, "source": "", "mult": 1.0}
	var flaw_bonus := maxf(0.0, float(weapon_opts.get("flaw_bonus_mult", 0.0)))
	var mult := clampf(maxf(FLAW_BASE_MULT, float(weapon_opts.get("crit_damage", FLAW_BASE_MULT))) + flaw_bonus, FLAW_BASE_MULT, FLAW_MAX_MULT)
	if char_id == "character_ri_bai_ning_bing" and path == "ice" and src == "control":
		mult = minf(FLAW_MAX_MULT, mult + 0.25)
	clear_flaw(enemy)
	var cd := FLAW_CD_BOSS if bool(enemy.get("is_boss", false)) else FLAW_CD_NORMAL
	enemy["flaw_cd_until"] = elapsed + cd
	return {"triggered": true, "source": src, "mult": mult}
