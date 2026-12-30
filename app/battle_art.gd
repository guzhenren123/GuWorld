extends RefCounted

const ATLAS := "res://art/mod/enemy_battle_atlas"
const SIM = preload("res://rules/brotato/arena_sim.gd")
const MOTION = preload("res://app/battle_motion.gd")
const FLAW = preload("res://rules/brotato/flaw_system.gd")
const GU_ATTACK_ART = preload("res://app/gu_attack_art.gd")
const ENEMY_ROOT := "res://art/mod/enemies/"
const DANGER := Color("ff775f")
const ENEMY_HP_NORMAL := Color("8bc8b7")
const ENEMY_HP_ELITE := Color("f1c56c")
const ENEMY_HP_BOSS := Color("ff726a")
const DETAIL_NAMES := ["性能", "均衡", "精细"]
const SUN_DIR := Vector2(0.72, 0.54)
const ATTACK_POSE_SECONDS := 0.14

var _rows: Dictionary = {}
var _shadow := Rect2()
var motion := MOTION.new()

# Reuse these records so shadows, depth sorting and sprites see one position.
class VisibleEnemy:
	var enemy: Dictionary
	var uid := 0
	var world: Vector2
	var center: Vector2
	var scale := 1.0
	var death := -1.0
	var row: Dictionary
	var pose_ready := false
	var wing := false
	var facing_left := false
	var movement := 0.0
	var crouch := 0.0
	var stride := 0.0
	var frame := 0
	var altitude := 0.0
	var face := Vector2.ZERO


var _visible: Array[VisibleEnemy] = []
var _visible_collected := false
var _body_centers := {}
var _border_cache_key := ""
var _border_decor: Array = []
const UPRIGHT_IMPACTS := ["soul", "dream", "time", "rule", "refinement", "heaven", "food", "human"]
const PROP_DIR := "res://art/mod/props/"
const BORDER_THEMES := {
	"qingmao": {
		"primary": [PROP_DIR + "qingmao.png"],
		"secondary": [PROP_DIR + "stone_forest.png"],
		"corner": PROP_DIR + "qingmao.png",
		"base_size": 92.0,
		"tint_a": Color(0.86, 0.91, 0.89),
		"tint_b": Color(0.76, 0.83, 0.82),
	},
	"stone_forest": {
		"primary": [PROP_DIR + "stone_forest.png"],
		"secondary": [PROP_DIR + "hu_immortal.png"],
		"corner": PROP_DIR + "stone_forest.png",
		"base_size": 88.0,
		"tint_a": Color(0.88, 0.89, 0.87),
		"tint_b": Color(0.75, 0.80, 0.85),
	},
	"huanglong": {
		"primary": [PROP_DIR + "huanglong.png"],
		"secondary": [PROP_DIR + "qingmao.png", PROP_DIR + "stone_forest.png"],
		"corner": PROP_DIR + "huanglong.png",
		"base_size": 86.0,
		"tint_a": Color(0.88, 0.90, 0.88),
		"tint_b": Color(0.78, 0.86, 0.84),
	},
	"white_bone": {
		"primary": [PROP_DIR + "white_bone.png"],
		"secondary": [PROP_DIR + "stone_forest.png"],
		"corner": PROP_DIR + "white_bone.png",
		"base_size": 86.0,
		"tint_a": Color(0.87, 0.90, 0.92),
		"tint_b": Color(0.77, 0.82, 0.85),
	},
	"shang_arena": {
		"primary": [PROP_DIR + "shang_arena.png"],
		"secondary": [PROP_DIR + "sancha.png"],
		"corner": PROP_DIR + "sancha.png",
		"base_size": 86.0,
		"tint_a": Color(0.90, 0.88, 0.84),
		"tint_b": Color(0.82, 0.81, 0.79),
	},
	"sancha": {
		"primary": [PROP_DIR + "sancha.png"],
		"secondary": [PROP_DIR + "stone_forest.png", PROP_DIR + "huanglong.png"],
		"corner": PROP_DIR + "sancha.png",
		"base_size": 90.0,
		"tint_a": Color(0.89, 0.87, 0.84),
		"tint_b": Color(0.80, 0.78, 0.76),
	},
	"hu_immortal": {
		"primary": [PROP_DIR + "hu_immortal.png"],
		"secondary": [PROP_DIR + "white_bone.png", PROP_DIR + "qingmao.png"],
		"corner": PROP_DIR + "hu_immortal.png",
		"base_size": 84.0,
		"tint_a": Color(0.90, 0.86, 0.91),
		"tint_b": Color(0.80, 0.82, 0.88),
	},
}


func _init() -> void:
	if not FileAccess.file_exists(ATLAS + ".json"):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(ATLAS + ".json"))
	if not data is Dictionary:
		return
	_shadow = _region(data["shadow"])
	for name in data["sprites"]:
		var row: Dictionary = data["sprites"][name]
		var frames: Array[Rect2] = []
		for bounds in row["frames"]:
			frames.append(_region(bounds))
		_rows[ENEMY_ROOT + name + ".png"] = {
			"frames": frames, "foot": float(row["foot"]), "gait": row["gait"],
			"attack_frame": int(row.get("attack_frame", -1)),
		}


# A07: Enemy visibility collection is decoupled from shadow/FX drawing.
# Turning off shadows, effects, or detail never drops or alters this set.
func collect_visible_enemies(sim, view: Rect2, cam, outro = null) -> Array[VisibleEnemy]:
	motion.sync_if_needed(sim)
	var count := 0
	var is_cam: bool = cam is Object
	for enemy in (outro.bodies if outro != null else sim.enemies):
		var death: float = outro.death_progress(enemy.uid) if outro != null else -1.0
		if death >= 1.0:
			continue
		var wp: Vector2 = motion.position(enemy)
		var sp: Vector2 = cam.project(wp, 0.0) if is_cam else (wp + cam)
		var sc: float = cam.scale_at(wp) if is_cam else 1.0
		var r: float = float(enemy["radius"])
		if not view.grow(r * 3.0 * sc).has_point(sp):
			continue
		if count == _visible.size():
			_visible.append(VisibleEnemy.new())
		var entry := _visible[count]
		entry.enemy = enemy
		entry.uid = int(enemy["uid"])
		entry.world = wp
		entry.center = sp
		entry.scale = sc
		entry.death = death
		entry.row = _rows.get(str(enemy.get("icon", "")), {})
		entry.pose_ready = false
		count += 1
	if count < _visible.size():
		_visible.resize(count)
	if count > 1:
		_visible.sort_custom(_behind)
	_visible_collected = true
	return _visible


func visible_enemies() -> Array[VisibleEnemy]:
	return _visible


func _prepare_enemy_pose(entry: VisibleEnemy, is_25d: bool) -> void:
	if entry.pose_ready:
		return
	var e := entry.enemy
	var track: MOTION.Gait = e.get("_gait")
	var uid := entry.uid
	var prep := float(e.get("attack_windup", 0.0))
	var charge := float(e.get("charge_t", 0.0))
	var face: Vector2 = motion.player - (e["pos"] as Vector2)
	if (prep > 0.0 or charge > 0.0) and str(e["active_attack"]) != "stomp":
		face = e["attack_dir"]
	var facing_left := track.left if track != null else face.x < 0.0
	var movement := lerpf(track.weight_from, track.weight, motion.alpha) if track != null else clampf((e["vel"] as Vector2).length() / maxf(1.0, float(e["speed"])), 0.0, 1.0)
	var row := entry.row
	var gait := str(row.get("gait", ""))
	var wing := gait == "wing"
	var crouch := lerpf(track.crouch_from, track.crouch, motion.alpha) if track != null else (1.0 - prep / maxf(0.01, float(e["attack_windup_max"])) if prep > 0.0 else 0.0)
	var anim_time: float = motion.time
	var phase := anim_time * 9.0 * PI + float(uid) * 2.297
	if track != null:
		phase = lerpf(track.phase_from, track.phase, motion.alpha)
	if wing:
		phase = anim_time * TAU * 4.5 + float(uid) * 2.297
		movement = maxf(movement, 0.55)
	var stride := sin(phase)
	var frame := 0
	if movement > 0.18 and crouch < 0.45:
		frame = 1 if stride > 0.42 else (2 if stride < -0.42 else 0)
	var attack_frame := int(row.get("attack_frame", -1))
	if attack_frame > 0:
		# Use ready and step for locomotion. Frame changes at attack release
		# follow the same simulation clock as the projectile or shockwave.
		if prep > 0.0 or frame == attack_frame:
			frame = 0
		var attack_age := anim_time - float(e.get("attack_pose_at", -INF))
		if prep <= 0.0 and attack_age >= 0.0 and attack_age < ATTACK_POSE_SECONDS:
			frame = attack_frame
			var strike_direction: Vector2 = e.get("attack_pose_dir", face)
			if absf(strike_direction.x) > 0.1:
				facing_left = strike_direction.x < 0.0
	entry.wing = wing
	entry.facing_left = facing_left
	entry.movement = movement
	entry.crouch = crouch
	entry.stride = stride
	entry.frame = frame
	entry.altitude = (58.0 + 14.0 * sin(anim_time * 2.8 + float(uid))) if (wing and is_25d) else 0.0
	entry.face = face
	entry.pose_ready = true


func _draw_cast_silhouette(ui: CanvasItem, tex: Texture2D, src: Rect2, size: Vector2,
		foot_ratio: float, foot_screen: Vector2, flip: bool, scale: float,
		direction: Vector2, slope: float, opacity: float) -> void:
	var x_axis := Vector2(-scale if flip else scale, 0.0)
	var y_axis := -Vector2(direction.x, direction.y * slope) * scale
	ui.draw_set_transform_matrix(Transform2D(x_axis, y_axis, foot_screen))
	var box := Rect2(Vector2(-size.x * 0.5, -size.y * foot_ratio), size)
	ui.draw_texture_rect_region(tex, box, src, Color(0.01, 0.04, 0.065, opacity))
	ui.draw_set_transform_matrix(Transform2D.IDENTITY)


func draw_shadows(ui: CanvasItem, paint, sim, view: Rect2, cam, detail: int,
		pillars: Array = [], arena: Dictionary = {}, heroes_ref = null,
		char_def: Dictionary = {}, hero_left: bool = false, hero_pose: String = "idle",
		light_world: Vector2 = Vector2(-9999.0, -9999.0), light_energy: float = 0.0, pressure := 0.0,
		mobile_fast: bool = false) -> void:
	# Read-only consumer: fallback collect only if caller skipped collect_visible_enemies.
	if not _visible_collected:
		collect_visible_enemies(sim, view, cam)
	_visible_collected = false
	if detail <= 0:
		return
	var tex: Texture2D = paint._texture(ATLAS + ".png") if paint.enabled else null
	if tex == null or not _shadow.has_area():
		return
	var is_cam: bool = cam is Object
	var is_25d: bool = is_cam and bool(cam.enabled)
	var slope: float = float(cam.slope) if is_25d else 1.0

	# Prop & mine contact + real silhouetted cast shadows
	for pillar in pillars:
		if not bool(pillar.get("alive", false)):
			continue
		var wp: Vector2 = pillar["pos"]
		var sp: Vector2 = cam.project(wp, 0.0) if is_cam else (wp + cam)
		var sc: float = cam.scale_at(wp) if is_cam else 1.0
		if not view.grow(150.0 * sc).has_point(sp):
			continue
		var ore := bool(pillar.get("is_mine", false))
		var art := "res://art/mod/ui/primeval_mine.png" if ore else str(arena.get("prop_art", ""))
		var extent := 65.0 if ore else float(arena.get("prop_size", 78.0))
		var ptex: Texture2D = paint._texture(art) if paint.enabled and not art.is_empty() else null
		var foot := sp + Vector2(0.0, 15.0 * sc)
		var w := extent * (1.02 if ore else 0.90) * sc
		ui.draw_texture_rect_region(tex, Rect2(foot + Vector2(-w * 0.62, -w * 0.19), Vector2(w * 1.24, w * 0.38)),
			_shadow, Color(0.014, 0.028, 0.032, 0.86))
		if is_25d and ptex != null:
			var isz := ptex.get_size()
			var psize := (isz * (extent / maxf(isz.x, isz.y)))
			var toward := wp - light_world
			var local := light_energy * (1.0 - smoothstep(25.0, 210.0, toward.length()))
			var strength := 0.46 * (1.0 - 0.42 * local)
			var pivot := 0.864 if ore else 0.94
			_draw_cast_silhouette(ui, ptex, Rect2(Vector2.ZERO, isz), psize, pivot, foot, false, sc, SUN_DIR, slope, strength)
			if not mobile_fast and local > 0.06:
				var cast_l := toward.limit_length(115.0) / 130.0
				if absf(cast_l.y) > 0.04:
					_draw_cast_silhouette(ui, ptex, Rect2(Vector2.ZERO, isz), psize, pivot, foot, false, sc,
						cast_l, slope, minf(0.32, local * 0.24))

	# Enemy contact + real silhouetted cast shadows (flying units offset shadow by altitude)
	var shadow_reach := lerpf(650.0, 172.0, pressure)
	for entry in _visible:
		if entry.death >= 0.0:
			continue
		var e := entry.enemy
		var wp := entry.world
		var ep := entry.center
		var sc := entry.scale
		var r: float = float(e["radius"])
		var r_s := r * sc
		var boss := bool(e["is_boss"])
		var row := entry.row if is_25d else {}
		if row.get("gait", "") == "wing":
			_prepare_enemy_pose(entry, true)
			var alt := entry.altitude
			var k := clampf(alt / 96.0, 0.0, 1.0)
			var fly_sp: Vector2 = cam.project(wp + SUN_DIR * alt, 0.0)
			var fw := r_s * 2.2 * lerpf(0.95, 0.62, k)
			ui.draw_texture_rect_region(tex, Rect2(fly_sp + Vector2(-fw * 0.5, -fw * 0.18), Vector2(fw, fw * 0.36)),
				_shadow, Color(0.015, 0.032, 0.035, lerpf(0.80, 0.34, k)))
			continue
		var foot := ep + Vector2(0.0, r_s * 0.62)
		var contact_w := r_s * 2.45
		ui.draw_texture_rect_region(tex, Rect2(foot + Vector2(-contact_w * 0.5, -contact_w * 0.20), Vector2(contact_w, contact_w * 0.40)),
			_shadow, Color(0.015, 0.032, 0.035, 0.88))
		var shadow_opacity := 1.0
		if pressure > 0.02 and not boss:
			var distance_sq := wp.distance_squared_to(motion.player)
			if distance_sq >= shadow_reach * shadow_reach:
				continue
			shadow_opacity = 1.0 - smoothstep(shadow_reach - 48.0, shadow_reach, sqrt(distance_sq))
		if not row.is_empty():
			if mobile_fast and detail <= 1 and not boss:
				continue
			_prepare_enemy_pose(entry, true)
			var src: Rect2 = row["frames"][entry.frame]
			var fit := r * (4.0 if boss else 3.88) / maxf(src.size.x, src.size.y)
			var size := src.size * fit
			var foot_ratio := float(row["foot"]) / maxf(1.0, src.size.y)
			var flip := entry.facing_left
			var toward := wp - light_world
			var local := light_energy * (1.0 - smoothstep(25.0, 210.0, toward.length()))
			var strength := shadow_opacity * 0.40 * (1.0 - 0.44 * local)
			_draw_cast_silhouette(ui, tex, src, size, foot_ratio, foot, flip, sc, SUN_DIR, slope, strength)
			if not mobile_fast and local > 0.06:
				var cast_l := toward.limit_length(110.0) / 124.0
				if absf(cast_l.y) > 0.03:
					_draw_cast_silhouette(ui, tex, src, size, foot_ratio, foot, flip, sc,
						cast_l, slope, shadow_opacity * minf(0.32, local * 0.25))

	# Player contact + real silhouetted cast shadow
	var hero_wp: Vector2 = motion.player
	var hero: Vector2 = cam.project(hero_wp, 0.0) if is_cam else (hero_wp + cam)
	var hsc: float = cam.scale_at(hero_wp) if is_cam else 1.0
	var hero_foot := hero + Vector2(0.0, 18.0 * hsc)
	ui.draw_texture_rect_region(tex, Rect2(hero_foot + Vector2(-24.0 * hsc, -10.0 * hsc), Vector2(48.0 * hsc, 20.0 * hsc)),
		_shadow, Color(0.012, 0.026, 0.03, 0.90))
	if is_25d and heroes_ref != null and not char_def.is_empty():
		var toward := hero_wp - light_world
		var local := light_energy * (1.0 - smoothstep(25.0, 200.0, toward.length()))
		heroes_ref.cast_shadow(ui, char_def, hero_foot, hero_left, hero_pose, hsc, SUN_DIR, slope, 0.40 * (1.0 - 0.42 * local))
		if not mobile_fast and local > 0.06:
			var cast_l := toward.limit_length(110.0) / 124.0
			if absf(cast_l.y) > 0.03:
				heroes_ref.cast_shadow(ui, char_def, hero_foot, hero_left, hero_pose, hsc, cast_l, slope, minf(0.30, local * 0.24))


func clear_body_centers() -> void:
	_body_centers.clear()


func draw_enemies(ui: CanvasItem, paint, sim, cam) -> void:
	_body_centers.clear()
	var tex: Texture2D = paint._texture(ATLAS + ".png") if paint.enabled else null
	for entry in _visible:
		draw_single_enemy(ui, paint, sim, entry, cam, tex)


func draw_single_enemy(ui: CanvasItem, paint, sim, entry: VisibleEnemy, cam, atlas_tex: Texture2D = null,
		reduce_bars := false, aim_world := Vector2.INF) -> void:
	draw_single_enemy_body(ui, paint, sim, entry, cam, atlas_tex)
	draw_single_enemy_ui(ui, paint, entry, cam, reduce_bars, aim_world)


func draw_single_enemy_body(ui: CanvasItem, paint, sim, entry: VisibleEnemy, cam, atlas_tex: Texture2D = null) -> void:
	var tex: Texture2D = atlas_tex if atlas_tex != null else (paint._texture(ATLAS + ".png") if paint.enabled else null)
	var e := entry.enemy
	var is_cam: bool = cam is Object
	var is_25d: bool = is_cam and bool(cam.enabled)
	_prepare_enemy_pose(entry, is_25d)
	var alt := entry.altitude
	var p: Vector2 = cam.project(entry.world, alt) if (is_cam and alt > 0.0) else entry.center
	var sc := entry.scale
	var rad: float = float(e["radius"])
	var rad_s := rad * sc
	var boss: bool = bool(e["is_boss"])
	var track: MOTION.Gait = e.get("_gait")
	var uid := entry.uid
	var flash_t := float(e.get("flash_t", 0.0))
	var flash := clampf((flash_t + motion.step_lag) / 0.11, 0.0, 1.0) if flash_t > 0.0 else 0.0
	var prep := float(e.get("attack_windup", 0.0))
	var charge := float(e.get("charge_t", 0.0))
	var face := entry.face
	var facing_left := entry.facing_left
	var movement := entry.movement
	var crouch := entry.crouch
	var surge := lerpf(track.charge_from, track.charge, motion.alpha) if track != null else (1.0 if charge > 0.0 else 0.0)
	var sx := 1.0 + crouch * 0.18 + surge * 0.14
	var sy := 1.0 - crouch * 0.19 - surge * 0.045
	var tint := Color.WHITE
	if float(e.get("poison_t", 0.0)) > 0.0 and int(e.get("poison_stacks", 0)) > 0:
		tint = Color("96f09e")
	elif not (e.get("bleed_stacks", []) as Array).is_empty():
		tint = Color("ff9eab")
	elif float(e.get("law_mark_t", 0.0)) > 0.0:
		tint = Color("f7e094")
	elif float(e.get("slow_t", 0.0)) > 0.0:
		tint = Color("a6dfff")
	elif float(e.get("burn_t", 0.0)) > 0.0:
		tint = Color("ffbc87")
	elif boss and bool(e.get("boss_enraged", false)):
		tint = Color("ffb5a8")
	var recoil: Vector2 = (e.get("kb_vel", Vector2.ZERO) as Vector2).limit_length(240.0) * flash * 0.024 * sc
	var anim_time: float = motion.time
	var echo := Vector2.ZERO
	var echo_color := Color.TRANSPARENT
	var pose: Dictionary = e.get("hit_pose", {}) if sim.visual_fx_enabled else {}
	var tilt_hit := 0.0
	var age := maxf(0.0, anim_time - float(pose.get("start", anim_time)))
	var hold := float(pose.get("hold", 0.0))
	if not pose.is_empty() and age < hold + SIM.HIT_FEEDBACK.RECOVERY:
		var recovery := 1.0 - maxf(0.0, age - hold) / SIM.HIT_FEEDBACK.RECOVERY
		anim_time -= minf(age, hold) * recovery
		var bend := recovery * recovery
		var armored: bool = bool(pose.get("armored", false))
		if armored:
			recoil = Vector2(sin(age * 165.0) * 1.8 * bend * sc, 0.0)
			var sq_a := float(pose["squash"]) * bend
			sx += sq_a
			sy -= sq_a
			tint = tint.lerp(Color(1.28, 1.16, 0.96), recovery * 0.42)
		else:
			var displacement: Vector2 = (pose["recoil"] as Vector2) * sc
			recoil = displacement * bend
			var squash := float(pose["squash"]) * bend
			var tone := 0.30 if bool(pose["periodic"]) else 0.61
			match str(pose["motion"]):
				"slam":
					recoil.y += absf(squash) * 15.0 * sc
				"shove":
					tilt_hit = (pose["recoil"] as Vector2).x * 0.014
				"cut", "cleave":
					tilt_hit = (pose["recoil"] as Vector2).x * 0.024
					recoil.y -= absf(recoil.x) * 0.4
				"burst", "lift":
					recoil.y -= displacement.length() * bend
				"freeze":
					tone = 0.81
				"shock":
					recoil += displacement.orthogonal() * (0.8 * sin(age * 191.0) * bend)
				"seep":
					squash *= 0.7 + 0.3 * sin(age * 74.0)
				"soul", "phase":
					var raw_disp: Vector2 = pose["recoil"]
					var ghost := (raw_disp.normalized() * 10.0 + Vector2.UP * 5.0) * sc if not raw_disp.is_zero_approx() else Vector2(0.0, -5.0 * sc)
					echo = (ghost if bool(pose["soul_echo"]) else -displacement * 2.7) * bend
					echo_color = Color(pose["tint"], recovery * 0.44)
				"wave":
					recoil *= cos((1.0 - recovery) * TAU)
				"bind":
					recoil = Vector2.DOWN * displacement.length() * bend
				"pinch":
					recoil = -recoil
					tilt_hit = (pose["recoil"] as Vector2).x * 0.022
				"pierce":
					squash *= signf(absf(displacement.y) - absf(displacement.x))
			sx += squash
			sy -= squash
			tint = tint.lerp(pose["tint"], recovery * tone)
	elif flash > 0.0:
		tint = tint.lerp(Color(1.36, 0.72, 0.61), flash * 0.82)
	var spawn_t := float(e.get("spawn_t", 0.0))
	if spawn_t > 0.0:
		tint.a *= lerpf(1.0, 0.38, clampf((spawn_t + motion.step_lag) / 0.45, 0.0, 1.0))

	var death := entry.death
	var away := Vector2.ZERO
	if death >= 0.0:
		away = motion.player.direction_to(entry.world)
		if away.is_zero_approx():
			away = Vector2.UP
		var kick := 1.0 - (1.0 - death) * (1.0 - death)
		var collapse := smoothstep(0.12, 0.90, death)
		recoil += (away * kick - Vector2.DOWN * sin(PI * death) * 0.65) * rad_s
		tilt_hit += (0.62 if away.x >= 0.0 else -0.62) * kick
		sx *= 1.0 + 0.18 * sin(PI * death) - 0.72 * collapse
		sy *= 1.0 - 0.92 * collapse
		tint = Color(1.8, 1.55, 1.15).lerp(Color("1d2025"), smoothstep(0.0, 0.42, death))
		tint.a = 1.0 - smoothstep(0.18, 0.84, death)
		echo_color = Color.TRANSPARENT

	var row := entry.row
	if tex and not row.is_empty():
		var gait := str(row.get("gait", ""))
		var wing := entry.wing
		var stride := entry.stride
		var frame := entry.frame
		var bounce := stride * stride * movement
		var lift := bounce * (4.0 if wing else (0.9 if gait == "crawler" else 2.0)) * sc
		sy += bounce * 0.026
		var tilt := stride * movement * (0.044 if gait == "upright" else 0.022)
		var src: Rect2 = row["frames"][frame]
		var fit := rad_s * (4.0 if boss else 3.88) / maxf(src.size.x, src.size.y)
		var size := src.size * fit
		var foot := p + Vector2(0, rad_s * 0.62 - lift) + recoil
		var left := -1.0 if facing_left else 1.0
		var region := Rect2(Vector2(-size.x * 0.5, -float(row["foot"]) * fit), size)
		if not pose.is_empty() and age < 0.26:
			_body_centers[uid] = foot + Vector2(0.0, region.get_center().y * sy)
		if echo_color.a > 0.0:
			ui.draw_set_transform(foot + echo, tilt * left + tilt_hit, Vector2(left * sx, sy))
			ui.draw_texture_rect_region(tex, region, src, echo_color)
		ui.draw_set_transform(foot, tilt * left + tilt_hit, Vector2(left * sx, sy))
		ui.draw_texture_rect_region(tex, region, src, tint)
		ui.draw_set_transform(Vector2.ZERO)
	elif not paint.draw_file(ui, str(e.get("icon", "")), p + recoil, Vector2(sx, sy) * rad_s * 3.8, tint, tilt_hit, facing_left):
		ui.draw_set_transform(p + recoil, tilt_hit, Vector2(sx, sy))
		var body := tint if death >= 0.0 else Color("3e2730").lerp(Color("ff9375"), flash * 0.55)
		ui.draw_circle(Vector2.ZERO, rad_s, body)
		ui.draw_line(Vector2.ZERO, face.normalized() * rad_s, Color("ffe1c6", body.a), 2.0, true)
		ui.draw_set_transform(Vector2.ZERO)
	if death >= 0.0 and sim.visual_fx_enabled:
		_draw_death_flecks(ui, p + Vector2.UP * rad_s * 0.52, away, rad_s, uid, death)


# Short, local ink strokes follow the recoil. Variation comes from the enemy
# identity, so re-drawing a held frame never moves a fleck or consumes RNG.
static func _draw_death_flecks(ui: CanvasItem, center: Vector2, away: Vector2, size: float, uid: int, t: float) -> void:
	var travel := 1.0 - (1.0 - t) * (1.0 - t)
	var opacity := 1.0 - smoothstep(0.30, 1.0, t)
	for i in 6:
		var k := sin(float(uid * 19 + i * 7))
		var dir := away.rotated((float(i) - 2.5) * 0.52 + k * 0.32)
		var tip := center + (dir * (0.26 + travel * (1.84 + k * 0.62)) + Vector2.UP * sin(t * PI) * 0.42) * size
		var tail := tip - dir * size * (0.12 + 0.74 * (1.0 - t))
		var col := Color("ffe1a0") if i % 3 == 0 else Color("16181e")
		ui.draw_line(tail, tip, Color(col, opacity), maxf(1.0, size * 0.19 * (1.0 - t)), true)


static func enemy_health_color(enemy: Dictionary) -> Color:
	if bool(enemy["is_boss"]):
		return ENEMY_HP_BOSS
	return ENEMY_HP_ELITE if bool(enemy["is_elite"]) else ENEMY_HP_NORMAL


func draw_single_enemy_ui(ui: CanvasItem, paint, entry: VisibleEnemy, cam,
		reduce_bars := false, aim_world := Vector2.INF) -> void:
	if entry.death >= 0.0:
		return
	var e := entry.enemy
	var boss := bool(e["is_boss"])
	var elite := bool(e["is_elite"])
	var marked := float(e.get("wisdom_mark_t", 0.0)) > 0.0
	var control_left := float(e.get("control_until", 0.0)) - motion.time
	var has_flaw := FLAW.has_active_flaw(e, motion.time) != ""
	var life := clampf(float(e["hp"]) / maxf(1.0, float(e["max_hp"])), 0.0, 1.0)
	# Keep nearby targets, active threats, flaws and damaged enemies easy to read.
	if reduce_bars and life >= 0.99 and not (boss or elite or marked or has_flaw or control_left > 0.0):
		if (float(e.get("attack_windup", 0.0)) <= 0.0 and float(e.get("charge_t", 0.0)) <= 0.0
				and entry.world.distance_squared_to(motion.player) > 158.0 * 158.0
				and entry.world.distance_squared_to(aim_world) > 58.0 * 58.0):
			return
	var p := entry.center
	var sc := entry.scale
	var rad: float = float(e["radius"])
	var rad_s := rad * sc
	var is_25d: bool = cam is Object and bool(cam.enabled)
	var altitude := 0.0
	if is_25d:
		if entry.row.get("gait") == "wing":
			_prepare_enemy_pose(entry, true)
			altitude = entry.altitude
			p = cam.project(entry.world, altitude)
	if marked:
		var mark_p: Vector2 = cam.project(entry.world, altitude + rad + 22.0) if is_25d else (p + Vector2(0, -rad_s - 22.0 * sc))
		if not paint.draw_vfx(ui, "sheet:wisdom", SIM.GU_VFX.SHEET_FRAMES, mark_p, Vector2(24, 24) * sc):
			ui.draw_circle(mark_p, 3.5 * sc, Color("bdabff"))
	var bw := rad_s * 2.0
	var height := 5.0 if boss else (4.0 if elite else 3.0)
	var bar := Rect2(p.x - bw * 0.5, p.y + rad_s * 0.72 + 8.0 * sc, bw, height)
	ui.draw_rect(bar.grow(1), Color("131016"))
	var health_color := ENEMY_HP_BOSS if boss else (ENEMY_HP_ELITE if elite else ENEMY_HP_NORMAL)
	ui.draw_rect(Rect2(bar.position, Vector2(bw * life, bar.size.y)), health_color)
	if control_left > 0.0:
		var fill := clampf(control_left / maxf(0.01, float(e["control_duration"])), 0.0, 1.0)
		var control_bar := Rect2(bar.position - Vector2(0, 4), Vector2(bw, 2.0))
		ui.draw_rect(control_bar.grow(1), Color("131016"))
		var color: Color = e.get("control_color", Color.WHITE)
		ui.draw_rect(Rect2(control_bar.position, Vector2(bw * fill, 2.0)), color.lightened(0.20))
	if has_flaw:
		# High-contrast flaw diamond remains visible even with battle VFX disabled.
		var fp: Vector2 = cam.project(entry.world, altitude + rad + 18.0) if is_25d else (p + Vector2(0, -rad_s - 18.0 * sc))
		var ds := (7.0 if boss else 5.5) * sc
		var diamond := PackedVector2Array([fp + Vector2(0, -ds), fp + Vector2(ds, 0), fp + Vector2(0, ds), fp + Vector2(-ds, 0)])
		ui.draw_colored_polygon(diamond, Color("ff9e3d"))
		ui.draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Color("4a0e0e"), 1.6, true)


# A06/A08: Ground-projected enemy attack telegraphs directly from authoritative combat shapes.
func draw_enemy_telegraphs(ui: CanvasItem, cam, detail: int, outlines: bool) -> void:
	var is_cam: bool = cam is Object
	for entry in _visible:
		if entry.death >= 0.0:
			continue
		var e := entry.enemy
		var prep := float(e.get("attack_windup", 0.0))
		if prep <= 0.0:
			continue
		var max_prep := maxf(0.05, float(e.get("attack_windup_max", prep)))
		var prog := clampf(1.0 - prep / max_prep, 0.0, 1.0)
		var atk := str(e.get("active_attack", ""))
		var wp := entry.world
		var boss := bool(e["is_boss"])
		var fill_a := 0.12 + prog * 0.18
		var line_w := 2.4 if (boss or detail > 0) else 2.0
		if atk == "stomp":
			var stomp_r := 106.0 if boss else 74.0
			if is_cam and bool(cam.enabled):
				var outer: PackedVector2Array = cam.project_ground_circle(wp, stomp_r, 32)
				if outlines:
					var inner: PackedVector2Array = cam.project_ground_circle(wp, stomp_r * (0.25 + prog * 0.75), 24)
					ui.draw_polyline(outer, Color("221b25", 0.84), line_w + 2.2, true)
					ui.draw_polyline(outer, Color(DANGER, 0.97), line_w, true)
					ui.draw_polyline(inner, Color("fff0c8", 0.82), 1.6, true)
				else:
					ui.draw_colored_polygon(outer, Color(DANGER, fill_a))
			else:
				var sp: Vector2 = entry.center
				if outlines:
					ui.draw_arc(sp, stomp_r, 0.0, TAU, 32, Color("221b25", 0.84), line_w + 2.2, true)
					ui.draw_arc(sp, stomp_r, 0.0, TAU, 32, Color(DANGER, 0.97), line_w, true)
					ui.draw_arc(sp, stomp_r * (0.25 + prog * 0.75), 0.0, TAU, 24, Color("fff0c8", 0.82), 1.6, true)
				else:
					ui.draw_circle(sp, stomp_r, Color(DANGER, fill_a))


# Contact sprites stay on the struck side, below threats, the player and HUD.
func draw_impacts(ui: CanvasItem, paint, impacts: Array, view: Rect2, cam, detail: int) -> void:
	var is_cam: bool = cam is Object
	var limit := 3 if detail == 0 else (7 if detail == 1 else 12)
	for i in range(maxi(0, impacts.size() - limit), impacts.size()):
		var fx: Dictionary = impacts[i]
		var wp: Vector2 = fx["pos"]
		var elev := 24.0 if (is_cam and bool(cam.enabled)) else 0.0
		var pos: Vector2 = cam.project(wp, elev) if is_cam else (wp + cam)
		var sc: float = cam.scale_at(wp) if is_cam else 1.0
		var size: float = float(fx["size"]) * sc
		if not view.grow(size * 0.65).has_point(pos):
			continue
		var torso: Vector2 = _body_centers.get(fx["target_uid"], pos)
		pos += (torso - pos).limit_length(size * 0.90) * 0.54
		var age := maxf(0.0, 1.0 - (float(fx["left"]) + motion.fx_lag) / float(fx["duration"]))
		var dir: Vector2 = fx["dir"]
		var scale := 0.72 + 0.28 * smoothstep(0.0, 0.17, age) + age * 0.12
		var opacity := (0.68 if bool(fx["periodic"]) else 0.96) * (1.0 - smoothstep(0.15, 1.0, age))
		pos += dir * (age * size * 0.18)
		if bool(fx["follow_up"]):
			pos += dir.orthogonal() * (smoothstep(0.0, 0.45, age) * size * 0.54)
		var upright: bool = str(fx["path"]) in UPRIGHT_IMPACTS
		paint.draw_vfx(ui, str(fx["tex"]), SIM.GU_VFX.SHEET_FRAMES, pos, Vector2.ONE * size * scale,
			Color(1, 1, 1, opacity), 0.0 if upright else dir.angle(), upright and dir.x < 0.0)


func draw_arena_prop(ui: CanvasItem, paint, th, world_pos: Vector2, pillar: Dictionary,
		arena: Dictionary, detail: int, cam = null, occluded: bool = false) -> void:
	draw_arena_prop_body(ui, paint, world_pos, pillar, arena, detail, cam, occluded)
	draw_arena_prop_ui(ui, paint, th, world_pos, pillar, arena, cam)


func draw_arena_prop_body(ui: CanvasItem, paint, world_pos: Vector2, pillar: Dictionary,
		arena: Dictionary, detail: int, cam = null, occluded: bool = false) -> void:
	var is_cam: bool = cam is Object
	var position: Vector2 = cam.project(world_pos, 0.0) if is_cam else world_pos
	var sc: float = cam.scale_at(world_pos) if is_cam else 1.0
	var ore := bool(pillar.get("is_mine", false))
	var art := "res://art/mod/ui/primeval_mine.png" if ore else str(arena.get("prop_art", ""))
	var extent := (65.0 if ore else float(arena.get("prop_size", 78.0))) * sc
	var foot := position + Vector2(0.0, 15.0 * sc)
	var texture: Texture2D = paint._texture(art) if paint.enabled and not art.is_empty() else null
	var size := Vector2(31, 45) * sc
	if texture != null:
		var image_size := texture.get_size()
		size = (image_size * (extent / maxf(image_size.x, image_size.y))).round()
	var rect := Rect2(foot - Vector2(size.x * 0.5, size.y), size)
	var alpha := 0.44 if occluded else 1.0

	if detail > 0 and not is_cam:
		ui.draw_set_transform(foot, 0.0, Vector2(1.0, 0.29))
		ui.draw_circle(Vector2.ZERO, clampf(size.x * 0.47, 12.0, 33.0), Color(0.02, 0.03, 0.03, 0.38))
		ui.draw_set_transform(Vector2.ZERO)
	if texture != null:
		ui.draw_texture_rect(texture, rect, false, Color(1.0, 1.0, 1.0, alpha))
		if occluded:
			ui.draw_rect(rect, Color(0.86, 0.94, 0.88, 0.35), false, 1.2)
	else:
		var tint := Color("bd914c") if ore else Color("879e8b")
		tint.a = alpha
		ui.draw_rect(rect, tint)


func draw_arena_prop_ui(ui: CanvasItem, paint, th, world_pos: Vector2, pillar: Dictionary,
		arena: Dictionary, cam = null) -> void:
	var is_cam: bool = cam is Object
	var position: Vector2 = cam.project(world_pos, 0.0) if is_cam else world_pos
	var sc: float = cam.scale_at(world_pos) if is_cam else 1.0
	var ore := bool(pillar.get("is_mine", false))
	var art := "res://art/mod/ui/primeval_mine.png" if ore else str(arena.get("prop_art", ""))
	var extent := (65.0 if ore else float(arena.get("prop_size", 78.0))) * sc
	var foot := position + Vector2(0.0, 15.0 * sc)
	var texture: Texture2D = paint._texture(art) if paint.enabled and not art.is_empty() else null
	var size := Vector2(31, 45) * sc
	if texture != null:
		var image_size := texture.get_size()
		size = (image_size * (extent / maxf(image_size.x, image_size.y))).round()
	var rect := Rect2(foot - Vector2(size.x * 0.5, size.y), size)
	var ratio := clampf(float(pillar["hp"]) / maxf(1.0, float(pillar["max_hp"])), 0.0, 1.0)
	var bar_width := clampf(size.x * 0.72, 34.0, 56.0)
	var color := Color("e2b768") if ore else Color("8ed6ac")
	var bar := Rect2(foot + Vector2(-bar_width * 0.5, 5.0 * sc), Vector2(bar_width, 4.0))
	ui.draw_rect(bar.grow(1.0), Color(0.05, 0.09, 0.08, 0.89))
	ui.draw_rect(Rect2(bar.position, Vector2(bar_width * ratio, bar.size.y)), color)
	var label := Rect2(Vector2(position.x - 70.0, rect.position.y - 19.0), Vector2(140.0, 17.0))
	var name := str(pillar["name"])
	var font: Font = th.font("ui_bold")
	var title: String = th.fit_line(font, name, 13, label.size.x)
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var baseline := (label.get_center() + Vector2(-width * 0.5, 4)).round()
	ui.draw_string_outline(font, baseline, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color("0b211fde"))
	ui.draw_string(font, baseline, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("ffdf95") if ore else Color("fff0cd"))


func prop_screen_rect(world_pos: Vector2, pillar: Dictionary, arena: Dictionary, cam) -> Rect2:
	var position: Vector2 = cam.project(world_pos, 0.0) if cam is Object else world_pos
	var sc: float = cam.scale_at(world_pos) if cam is Object else 1.0
	var ore := bool(pillar.get("is_mine", false))
	var extent := (65.0 if ore else float(arena.get("prop_size", 78.0))) * sc
	var foot := position + Vector2(0.0, 15.0 * sc)
	var size := Vector2(extent * 0.82, extent)
	return Rect2(foot - Vector2(size.x * 0.5, size.y), size)


func draw_enemy_shockwaves(ui: CanvasItem, sim, cam, view: Rect2) -> void:
	var is_cam: bool = cam is Object
	for wave in sim.enemy_shockwaves:
		var wp: Vector2 = wave["pos"]
		var center: Vector2 = cam.project(wp, 0.0) if is_cam else (wp + cam)
		var radius := lerpf(float(wave.get("_draw_radius", 0.0)), float(wave["radius"]), motion.alpha)
		if radius <= 0.0 or not view.grow(radius * 1.4 + 8.0).has_point(center):
			continue
		var alpha := lerpf(0.94, 0.38, radius / maxf(1.0, float(wave["reach"])))
		if is_cam and bool(cam.enabled):
			var pts: PackedVector2Array = cam.project_ground_circle(wp, radius, 32)
			ui.draw_polyline(pts, Color(DANGER, alpha), 3.0, true)
		else:
			ui.draw_arc(center, radius, 0.0, TAU, 32, Color(DANGER, alpha), 3.0, true)


func draw_player_effects(ui: CanvasItem, sim, cam, view: Rect2) -> void:
	var is_cam: bool = cam is Object
	if sim.tether_pins.size() >= 2:
		for pi in range(sim.tether_pins.size() - 1):
			var aw: Vector2 = sim.tether_pins[pi]["pos"]
			var bw: Vector2 = sim.tether_pins[pi + 1]["pos"]
			var a: Vector2 = cam.project(aw, 0.0) if is_cam else (aw + cam)
			var b: Vector2 = cam.project(bw, 0.0) if is_cam else (bw + cam)
			if Rect2(a, Vector2.ZERO).expand(b).grow(16).intersects(view):
				draw_path_pips(ui, a, b, 2.5, Color(0.55, 0.94, 0.85, 0.72))
				ui.draw_circle(a, 5.0, Color("7ce8dc"))
				ui.draw_circle(b, 5.0, Color("7ce8dc"))

	for de in sim.delayed_effects:
		var dw: Vector2 = de["pos"]
		var dp: Vector2 = cam.project(dw, 0.0) if is_cam else (dw + cam)
		var dr := float(de.get("radius", 80.0))
		if not view.grow(dr * 1.4 + 10.0).has_point(dp):
			continue
		var dcol: Color = de.get("color", Color("7ce8dc"))
		var prog := 1.0 - clampf((float(de["left"]) + motion.step_lag) / maxf(0.05, float(de.get("max_left", 0.5))), 0.0, 1.0)
		if is_cam and bool(cam.enabled):
			var outer: PackedVector2Array = cam.project_ground_circle(dw, dr, 32)
			var inner: PackedVector2Array = cam.project_ground_circle(dw, dr * maxf(0.12, 1.0 - prog * 0.65), 24)
			ui.draw_colored_polygon(outer, Color(dcol, 0.08 + prog * 0.09))
			ui.draw_polyline(outer, Color(dcol, 0.72), 1.8, true)
			ui.draw_polyline(inner, Color(dcol, 0.55), 1.5, true)
		else:
			ui.draw_circle(dp, dr, Color(dcol, 0.08 + prog * 0.09))
			ui.draw_circle(dp, dr * (1.0 - prog * 0.65), Color(dcol, 0.07 + prog * 0.11))


static func draw_path_pips(ui: CanvasItem, a: Vector2, b: Vector2, radius: float, color: Color) -> void:
	var count := clampi(floori(a.distance_to(b) / 34.0), 1, 8)
	for index in range(count):
		var weight := (float(index) + 0.5) / float(count)
		ui.draw_circle(a.lerp(b, weight), radius, color)


func draw_ten_path_attacks(ui: CanvasItem, paint, effects: Array, view: Rect2, cam, detail: int, show_fx: bool) -> void:
	var is_cam: bool = cam is Object
	var budget := int([14, 25, 38][detail]) if show_fx else 14
	for i in range(effects.size() - 1, -1, -1):
		var effect: Dictionary = effects[i]
		var bounds: Rect2 = effect["bounds"]
		var off: Vector2 = cam.ground_offset_2d() if is_cam else cam
		var bscr := Rect2(cam.project(bounds.position, 0.0), Vector2.ZERO).expand(cam.project(bounds.end, 0.0)) if is_cam else Rect2(bounds.position + off, bounds.size)
		if not bscr.grow(24.0).intersects(view):
			continue
		var path: String = str(effect["path"])
		var life := clampf((float(effect["left"]) + motion.fx_lag) / float(effect["max_left"]), 0.0, 1.0)
		var age := float(effect["max_left"]) * (1.0 - life)
		var drift: Vector2 = (effect["drift"] as Vector2) * minf(age, 0.22)
		var points: PackedVector2Array = effect["points"]
		var projected := PackedVector2Array()
		projected.resize(points.size())
		for pi in range(points.size()):
			var wp := points[pi] + drift
			projected[pi] = cam.project(wp, 0.0) if is_cam else (wp + off)
		if path == "wind" and projected.size() >= 2:
			var progress := clampf(age / float(effect["travel"]), 0.0, 1.0)
			projected[-1] = projected[-2].lerp(projected[-1], progress)
		var painted := false
		if show_fx and paint.enabled:
			painted = GU_ATTACK_ART.draw_path_attack(ui, paint, effect, projected, path, 1.0 - life, detail > 0)
			if not painted and path == "sword":
				painted = _draw_sword_path_art(ui, paint, effect, projected, life)
		if not painted:
			_draw_ten_path_markers(ui, effect, projected, Vector2.ZERO, life)
		budget -= 1
		if budget <= 0:
			break


func _draw_ten_path_markers(ui: CanvasItem, effect: Dictionary, points: PackedVector2Array,
		offset: Vector2, life: float) -> void:
	var color: Color = effect["color"]
	var radius := clampf(float(effect["width"]) * 0.37, 5.0, 14.0)
	var fade := pow(life, 0.62)
	if str(effect["path"]) == "wind":
		ui.draw_circle(points[-1] + offset, radius, Color(color, fade * 0.52))
		return
	for i in range(0, mini(points.size(), 12) - 1, 2):
		var center := points[i].lerp(points[i + 1], 0.5) + offset
		ui.draw_circle(center, radius, Color(color, fade * 0.36))


func _draw_sword_path_art(ui: CanvasItem, paint, effect: Dictionary, points: PackedVector2Array, life: float) -> bool:
	var sheet: Texture2D = paint._texture("res://art/mod/vfx/jade_sword_cut.png")
	if sheet == null:
		return false
	var preview := bool(effect.get("preview", false))
	var opacity := 0.30 if preview else minf(1.0, pow(life, 1.45) * 1.16)
	for i in range(0, points.size(), 2):
		var start := points[i]
		var end := points[i + 1]
		var width := float(effect["width"]) * lerpf(2.0, 1.1, 1.0 - life) if not preview else float(effect["width"]) * 2.0
		var size := Vector2(start.distance_to(end), width)
		ui.draw_set_transform(start.lerp(end, 0.5), start.angle_to_point(end))
		ui.draw_texture_rect(sheet, Rect2(-size * 0.5, size), false, Color(0.9, 1.0, 0.96, opacity))
	ui.draw_set_transform(Vector2.ZERO)
	return true


static func _region(bounds: Array) -> Rect2:
	return Rect2(float(bounds[0]), float(bounds[1]), float(bounds[2]), float(bounds[3]))


static func _behind(a: VisibleEnemy, b: VisibleEnemy) -> bool:
	if a.world.y == b.world.y:
		return a.uid < b.uid
	return a.world.y < b.world.y


func prepare_border_art(paint, arena_id: String) -> void:
	var theme: Dictionary = BORDER_THEMES.get(arena_id, BORDER_THEMES["qingmao"])
	paint.prepare(str(theme["corner"]))
	for path in theme["primary"]:
		paint.prepare(str(path))
	for path in theme["secondary"]:
		paint.prepare(str(path))


func border_decor_for(arena_id: String, arena_rect: Rect2) -> Array:
	var key := "%s:%d:%d" % [arena_id, roundi(arena_rect.size.x), roundi(arena_rect.size.y)]
	if key == _border_cache_key:
		return _border_decor
	_border_cache_key = key
	_border_decor = []
	var theme: Dictionary = BORDER_THEMES.get(arena_id, BORDER_THEMES["qingmao"])
	var primary: Array = theme["primary"]
	var secondary: Array = theme["secondary"]
	var corner_art := str(theme["corner"])
	var base_size := float(theme["base_size"])
	var tint_a: Color = theme["tint_a"]
	var tint_b: Color = theme["tint_b"]
	var w := arena_rect.size.x
	var h := arena_rect.size.y
	var rng := RandomNumberGenerator.new()
	rng.seed = 4109 + arena_id.hash()

	# Four corner landmark clusters (3 pieces per corner)
	var corners := [
		{"origin": Vector2(-10.0, -10.0), "dx": 1.0, "dy": 1.0, "fg": false},
		{"origin": Vector2(w + 10.0, -10.0), "dx": -1.0, "dy": 1.0, "fg": false},
		{"origin": Vector2(-10.0, h + 10.0), "dx": 1.0, "dy": -1.0, "fg": true},
		{"origin": Vector2(w + 10.0, h + 10.0), "dx": -1.0, "dy": -1.0, "fg": true},
	]
	for c in corners:
		var o: Vector2 = c["origin"]
		var dx: float = c["dx"]
		var dy: float = c["dy"]
		var fg: bool = c["fg"]
		_border_decor.append({
			"pos": o,
			"art": corner_art,
			"size": base_size * rng.randf_range(1.18, 1.30),
			"tint": tint_b,
			"flip_x": dx < 0.0,
			"major": true,
			"fg": fg,
		})
		_border_decor.append({
			"pos": Vector2(o.x + dx * rng.randf_range(76.0, 112.0), o.y + dy * rng.randf_range(4.0, 14.0)),
			"art": str(primary[rng.randi_range(0, primary.size() - 1)]),
			"size": base_size * rng.randf_range(0.74, 0.92),
			"tint": tint_a,
			"flip_x": rng.randf() < 0.5,
			"major": true,
			"fg": fg,
		})
		_border_decor.append({
			"pos": Vector2(o.x + dx * rng.randf_range(4.0, 16.0), o.y + dy * rng.randf_range(76.0, 112.0)),
			"art": str(secondary[rng.randi_range(0, secondary.size() - 1)]),
			"size": base_size * rng.randf_range(0.72, 0.90),
			"tint": tint_a,
			"flip_x": rng.randf() < 0.5,
			"major": false,
			"fg": fg,
		})

	# Top edge clusters: two staggered rows for depth
	var x := 160.0
	while x < w - 160.0:
		var count := rng.randi_range(2, 3)
		for i in range(count):
			var back := (i == 0)
			var use_sec := (not back) and rng.randf() < 0.32
			var art := str(secondary[rng.randi_range(0, secondary.size() - 1)]) if use_sec else str(primary[rng.randi_range(0, primary.size() - 1)])
			var py := rng.randf_range(-26.0, -6.0) if back else rng.randf_range(-4.0, 12.0)
			var px := clampf(x + float(i) * rng.randf_range(48.0, 76.0), 140.0, w - 140.0)
			_border_decor.append({
				"pos": Vector2(px, py),
				"art": art,
				"size": base_size * (rng.randf_range(0.92, 1.22) if back else rng.randf_range(0.70, 0.96)),
				"tint": tint_b if back else tint_a,
				"flip_x": rng.randf() < 0.5,
				"major": back,
				"fg": false,
			})
		x += float(count - 1) * 60.0 + rng.randf_range(155.0, 215.0)

	# Bottom edge clusters: sparser and lower so foreground stays readable
	x = 180.0
	while x < w - 180.0:
		var count := rng.randi_range(1, 2)
		for i in range(count):
			var use_sec := rng.randf() < 0.32
			var art := str(secondary[rng.randi_range(0, secondary.size() - 1)]) if use_sec else str(primary[rng.randi_range(0, primary.size() - 1)])
			var px := clampf(x + float(i) * rng.randf_range(50.0, 78.0), 160.0, w - 160.0)
			_border_decor.append({
				"pos": Vector2(px, rng.randf_range(h - 2.0, h + 22.0)),
				"art": art,
				"size": base_size * rng.randf_range(0.66, 0.92),
				"tint": tint_a,
				"flip_x": rng.randf() < 0.5,
				"major": i == 0,
				"fg": true,
			})
		x += float(count - 1) * 62.0 + rng.randf_range(185.0, 255.0)

	# Left and right edge clusters
	for side in [-1.0, 1.0]:
		var y := 140.0
		while y < h - 140.0:
			var count := rng.randi_range(1, 2)
			for i in range(count):
				var outer := (i == 0)
				var use_sec := rng.randf() < 0.30
				var art := str(secondary[rng.randi_range(0, secondary.size() - 1)]) if use_sec else str(primary[rng.randi_range(0, primary.size() - 1)])
				var px := rng.randf_range(-28.0, 10.0) if side < 0.0 else rng.randf_range(w - 10.0, w + 28.0)
				var py := clampf(y + float(i) * rng.randf_range(52.0, 80.0), 130.0, h - 130.0)
				_border_decor.append({
					"pos": Vector2(px, py),
					"art": art,
					"size": base_size * (rng.randf_range(0.86, 1.16) if outer else rng.randf_range(0.72, 0.94)),
					"tint": tint_b if outer else tint_a,
					"flip_x": rng.randf() < 0.5,
					"major": outer,
					"fg": false,
				})
			y += float(count - 1) * 64.0 + rng.randf_range(160.0, 225.0)

	_border_decor.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ap: Vector2 = a["pos"]
		var bp: Vector2 = b["pos"]
		if ap.y == bp.y:
			return ap.x < bp.x
		return ap.y < bp.y
	)
	return _border_decor


func draw_border_shadows(ui: CanvasItem, paint, arena_id: String, arena_rect: Rect2, view: Rect2, cam, detail: int, mobile_fast: bool = false) -> void:
	if detail <= 0 or not paint.enabled:
		return
	var tex: Texture2D = paint._texture(ATLAS + ".png")
	if tex == null or not _shadow.has_area():
		return
	var is_cam: bool = cam is Object
	var is_25d: bool = is_cam and bool(cam.enabled)
	for item in border_decor_for(arena_id, arena_rect):
		var wp: Vector2 = item["pos"]
		var sp: Vector2 = cam.project(wp, 0.0) if is_cam else (wp + cam)
		var sc: float = cam.scale_at(wp) if is_cam else 1.0
		if not view.grow(150.0 * sc).has_point(sp):
			continue
		var foot := sp + Vector2(0.0, 14.0 * sc)
		var w := float(item["size"]) * 0.86 * sc
		ui.draw_texture_rect_region(tex, Rect2(foot + Vector2(-w * 0.62, -w * 0.19), Vector2(w * 1.24, w * 0.38)),
			_shadow, Color(0.014, 0.028, 0.032, 0.72))
		if is_25d and not mobile_fast:
			var cast_off := SUN_DIR * (w * 0.34)
			ui.draw_texture_rect_region(tex, Rect2(foot + cast_off + Vector2(-w * 0.56, -w * 0.17), Vector2(w * 1.12, w * 0.34)),
				_shadow, Color(0.014, 0.028, 0.032, 0.28))


func draw_border_decor_item(ui: CanvasItem, paint, item: Dictionary, view: Rect2, cam, detail: int,
		p_world: Vector2, p_box: Rect2) -> void:
	if not paint.enabled:
		return
	if detail <= 0 and not bool(item.get("major", false)):
		return
	var is_cam: bool = cam is Object
	var wp: Vector2 = item["pos"]
	var sp: Vector2 = cam.project(wp, 0.0) if is_cam else (wp + cam)
	var sc: float = cam.scale_at(wp) if is_cam else 1.0
	if not view.grow(140.0 * sc).has_point(sp):
		return
	var tex: Texture2D = paint._texture(str(item["art"]))
	if tex == null:
		return
	var isz := tex.get_size()
	var extent := float(item["size"]) * sc
	var size := (isz * (extent / maxf(isz.x, isz.y))).round()
	var foot := sp + Vector2(0.0, 14.0 * sc)
	var rect := Rect2(foot - Vector2(size.x * 0.5, size.y), size)
	var tint: Color = item["tint"]
	if wp.y > p_world.y and rect.intersects(p_box):
		tint = Color(tint.r, tint.g, tint.b, tint.a * 0.38)
	if bool(item.get("flip_x", false)):
		ui.draw_set_transform(foot, 0.0, Vector2(-1.0, 1.0))
		ui.draw_texture_rect(tex, Rect2(Vector2(-size.x * 0.5, -size.y), size), false, tint)
		ui.draw_set_transform(Vector2.ZERO)
	else:
		ui.draw_texture_rect(tex, rect, false, tint)
