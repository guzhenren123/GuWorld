extends RefCounted

const GU_VFX = preload("res://rules/brotato/gu_vfx_atlas.gd")
const EVENTS = preload("res://rules/brotato/arena_events.gd")


static func tick_enemy_shockwaves(sim, dt: float) -> void:
	var waves: Array = sim.enemy_shockwaves
	var ppos: Vector2 = sim.player_pos
	for i in range(waves.size() - 1, -1, -1):
		var wave: Dictionary = waves[i]
		var inner := float(wave["radius"])
		var reach := float(wave["reach"])
		if inner >= reach:
			waves.remove_at(i)
			continue
		var outer := minf(reach, inner + 360.0 * dt)
		wave["radius"] = outer
		if bool(wave["spent"]):
			continue
		var center: Vector2 = wave["pos"]
		var dist := center.distance_to(ppos)
		if dist >= inner - 12.0 and dist <= minf(outer + 12.0, reach):
			if sim.get("growth_frame") != null and not sim.growth_frame.segment(center, ppos).wall.is_empty():
				continue
			wave["spent"] = true
			if float(sim.invuln_timer) <= 0.0:
				sim._hurt_player(int(wave["dmg"]), center)


static func tick_projectiles(sim, dt: float) -> void:
	var projectiles: Array = sim.projectiles
	if projectiles.is_empty():
		return
	var grid = sim._grid
	var nearby: Array = sim._nearby
	grid.rebuild(sim.enemies)
	var bounds: Rect2 = (sim.arena_rect as Rect2).grow(30.0)
	var pillars: Array = sim.event_state.get("pillars", [])
	var ppos: Vector2 = sim.player_pos
	var hits: Array = []
	var field = sim.get("growth_frame")
	for i in range(projectiles.size() - 1, -1, -1):
		var p: Dictionary = projectiles[i]
		if bool(p["boomerang"]) and float(p["dist_left"]) < float(p["max_dist"]) * 0.45 and not bool(p["returning"]):
			var ling := float(p.get("linger_t", 0.0))
			if ling > 0.0:
				p["linger_t"] = ling - dt
				p["linger_tick"] = float(p.get("linger_tick", 0.0)) + dt
				if float(p["linger_tick"]) >= 0.20:
					p["linger_tick"] = 0.0
					sim._pulse_aoe(p["pos"], 52.0, float(p["dmg"]) * 0.55, p["color"], p["path"], 35.0, 0.0, 0.0, str(p["hit_tex"]), p.get("wopts", {}))
				continue
			p["returning"] = true
			p["hit_uids"].clear()
		var from: Vector2 = p["pos"]
		var velocity: Vector2 = p["vel"]
		var speed := velocity.length()
		if speed <= 0.0:
			projectiles.remove_at(i)
			continue
		if bool(p["returning"]):
			if from.distance_squared_to(ppos) <= 18.0 * 18.0:
				projectiles.remove_at(i)
				continue
			var r_spd := speed * float(p.get("return_speed_mult", 1.0))
			velocity = from.direction_to(ppos) * r_spd
			speed = r_spd
			p["vel"] = velocity
		var travel := minf(speed * dt, float(p["dist_left"]))
		var direction := velocity / speed
		var dest := from + direction * travel
		var wall := {}
		if field != null:
			var clip: Dictionary = field.segment(from, dest)
			dest = clip.to
			wall = clip.wall
			travel = from.distance_to(dest)
		p["pos"] = dest
		p["dist_left"] = float(p["dist_left"]) - travel

		var hit_uids: Array = p["hit_uids"]
		var sweep := Rect2(from, Vector2.ZERO).expand(dest)
		grid.nearby(sweep.grow(46.0), nearby)
		var sweep_min := sweep.position
		var sweep_max := sweep.end
		hits.clear()
		for e in nearby:
			if float(e["hp"]) <= 0.0:
				continue
			var center: Vector2 = e["pos"]
			var radius := float(e["radius"]) + 10.0
			if center.x < sweep_min.x - radius or center.x > sweep_max.x + radius:
				continue
			if center.y < sweep_min.y - radius or center.y > sweep_max.y + radius:
				continue
			if hit_uids.has(e["uid"]):
				continue
			var entry := segment_entry(from, direction, travel, center, radius)
			if entry < INF:
				if field != null and not field.segment(from, center).wall.is_empty():
					continue
				hits.append({"entry": entry, "enemy": e})
		for pillar in pillars:
			if not bool(pillar["alive"]):
				continue
			var entry := segment_entry(from, direction, travel, pillar["pos"], 28.0)
			if entry < INF:
				hits.append({"entry": entry, "pillar": pillar})
		if hits.size() > 1:
			hits.sort_custom(earlier_hit)

		var consumed := false
		for hit in hits:
			var impact := from + direction * float(hit["entry"])
			if hit.has("pillar"):
				var pillar: Dictionary = hit["pillar"]
				var mine := bool(pillar.get("is_mine", false))
				pillar["hp"] = float(pillar["hp"]) - (1.0 if mine else float(p["dmg"]))
				sim._spawn_float((pillar["pos"] as Vector2) + Vector2(0, -18), "-%d" % (1 if mine else int(p["dmg"])), Color("e9bb70"))
				if float(pillar["hp"]) <= 0.0:
					pillar["alive"] = false
					EVENTS.on_pillar_destroyed(sim, pillar)
				consumed = true
				break
			var e: Dictionary = hit["enemy"]
			if float(e["hp"]) <= 0.0:
				continue
			if field != null and int(p["piercing"]) <= 0:
				p.pos = impact
				wall = {}
			hit_uids.append(e["uid"])
			var contact := {"position": impact, "direction": direction, "texture": p["hit_tex"]}
			var wopts: Dictionary = p.get("wopts", {})
			sim._damage_enemy(e, float(p["dmg"]), true, true, p["path"], float(p["slow"]), float(p["burn"]),
				impact - direction * 12.0, float(p["kb"]), wopts, contact)
			trigger_proj_on_hit(sim, p, e, impact)
			if int(p["piercing"]) > 0:
				p["piercing"] = int(p["piercing"]) - 1
			elif int(p["bounce"]) > 0:
				var nxt: Dictionary = sim._nearest_enemy(impact, 260.0, int(e["uid"]), hit_uids)
				if nxt.is_empty():
					consumed = true
				else:
					p["bounce"] = int(p["bounce"]) - 1
					p["pos"] = impact
					p["dist_left"] = float(p["dist_left"]) + travel - float(hit["entry"])
					var aim: Vector2 = sim.predict_target_pos(impact, nxt, speed)
					p["vel"] = impact.direction_to(aim) * speed
				break
			else:
				consumed = true
				break
		if consumed or not wall.is_empty() or (field == null and not bounds.has_point(p["pos"])) or float(p["dist_left"]) <= 0.0:
			if field != null:
				field.contact(p.pos, wall, p.path if p.path in ["ice", "lightning"] else "basic")
			trigger_proj_on_end(sim, p)
			projectiles.remove_at(i)


static func earlier_hit(a: Dictionary, b: Dictionary) -> bool:
	return float(a["entry"]) < float(b["entry"])


static func segment_entry(from: Vector2, direction: Vector2, length: float, center: Vector2, radius: float) -> float:
	var delta := center - from
	var radius_sq := radius * radius
	var along := delta.dot(direction)
	var delta_sq := delta.length_squared()
	if delta_sq <= radius_sq:
		return 0.0
	if along <= 0.0 or along > length + radius:
		return INF
	var chord_sq := radius_sq - (delta_sq - along * along)
	if chord_sq < 0.0:
		return INF
	var entry := along - sqrt(chord_sq)
	return entry if entry <= length else INF


static func tick_enemy_shots(sim, dt: float) -> void:
	var shots: Array = sim.enemy_shots
	var field = sim.get("growth_frame")
	var bounds: Rect2 = sim.arena_rect
	var ppos: Vector2 = sim.player_pos
	for i in range(shots.size() - 1, -1, -1):
		var s: Dictionary = shots[i]
		var from: Vector2 = s["pos"]
		var vel: Vector2 = s["vel"]
		var spd := vel.length()
		var dest := from + vel * dt
		var blocked := false
		if field != null:
			var clip: Dictionary = field.segment(from, dest)
			dest = clip.to
			blocked = not clip.wall.is_empty()
		s["pos"] = dest
		s["left"] = float(s["left"]) - dt
		if float(s["left"]) <= 0.0 or (field == null and not bounds.has_point(dest)):
			shots.remove_at(i)
			continue
		var dir := vel / maxf(1.0, spd)
		var travel := spd * dt if field == null else from.distance_to(dest)
		if field != null and from.distance_to(ppos) <= travel + 34.0 and not field.segment(from, ppos).wall.is_empty():
			if blocked:
				shots.remove_at(i)
			continue
		if float(sim.dash_timer) > 0.0 and segment_entry(from, dir, travel, ppos, 34.0) < INF:
			sim.perfect_dash_count = int(sim.perfect_dash_count) + 1
			sim.combo_count = int(sim.combo_count) + 2
			sim.combo_timer = 3.5
			sim.dash_cd = maxf(0.25, float(sim.dash_cd) - 0.60)
			var cult: Dictionary = sim.run.cult
			cult["zhenyuan"] = minf(float(cult.get("zuida_zhenyuan", 440.0)), float(cult.get("zhenyuan", 0.0)) + 15.0)
			sim._spawn_ring(dest, 54.0, Color("7ce8dc"), 0.30)
			sim._spawn_float(ppos + Vector2(0, -32), "绝闪 +15真元!", Color("7ce8dc"), true)
			sim.add_screen_feel(0.014, 3.2)
			shots.remove_at(i)
			continue
		if segment_entry(from, dir, travel, ppos, 18.0) < INF:
			shots.remove_at(i)
			if float(sim.invuln_timer) <= 0.0:
				var remaining := shots.size()
				sim._hurt_player(maxi(1, int(s["dmg"])), ppos - dir * 18.0, true)
				if bool(sim.player_dead) or shots.size() != remaining:
					return
		elif blocked:
			shots.remove_at(i)


static func tick_zone_hazards(sim, dt: float) -> void:
	var hazards: Array = sim.zone_hazards
	for i in range(hazards.size() - 1, -1, -1):
		var z: Dictionary = hazards[i]
		z["left"] = float(z["left"]) - dt
		if float(z["left"]) <= 0.0:
			hazards.remove_at(i)
			continue
		z["tick"] = float(z.get("tick", 0.0)) + dt
		var per: float = float(z.get("interval", 0.5))
		if float(z["tick"]) >= per:
			z["tick"] = 0.0
			var zpos: Vector2 = z["pos"]
			var zrad: float = float(z["radius"])
			if bool(z.get("enemy_hazard", false)):
				if not bool(sim.player_dead) and float(sim.invuln_timer) <= 0.0 and (sim.player_pos as Vector2).distance_to(zpos) <= zrad:
					sim._hurt_player(maxi(1, int(z["dmg"])), zpos)
				continue
			for e in sim.enemies.duplicate():
				if zpos.distance_to(e["pos"]) <= zrad:
					if str(z["kind"]) == "cloud_slow":
						e["slow_t"] = 1.0
						e["slow_ratio"] = 0.25
					else:
						var path := "refinement" if z["kind"] == "burn" else "formation"
						sim._damage_enemy(e, float(z["dmg"]), false, false, path, 0.0, 0.0, zpos,
							0.0, z.get("source", {}), {"position": e["pos"], "periodic": true})


static func fire_single_proj(sim, origin: Vector2, dir: Vector2, spd: float, dmg: float, max_dist: float,
		piercing: int, col: Color, path: String, slow_s: float = 0.0, bounce: int = 0, burn_s: float = 0.0,
		vfx_tex: String = "", boomerang: bool = false, kb: float = 115.0, draw_size: float = 0.0,
		hit_tex: String = "", extra: Dictionary = {}) -> void:
	var ptex := vfx_tex if vfx_tex != "" else GU_VFX.resolve_path_proj(path)
	var htex := hit_tex if hit_tex != "" else GU_VFX.resolve_path_hit(path)
	var dsz := draw_size if draw_size > 0.0 else 72.0
	(sim.projectiles as Array).append({
		"pos": origin,
		"_draw_from": origin,
		"vel": dir.normalized() * spd,
		"dmg": dmg,
		"dist_left": max_dist * (1.8 if boomerang else 1.0),
		"max_dist": max_dist * (1.8 if boomerang else 1.0),
		"piercing": piercing,
		"bounce": bounce,
		"color": col,
		"path": path,
		"slow": slow_s,
		"burn": burn_s,
		"tex": ptex,
		"hit_tex": htex,
		"size": dsz,
		"boomerang": boomerang,
		"returning": false,
		"linger_t": float(extra.get("linger_t", 0.0)),
		"linger_tick": 0.0,
		"return_speed_mult": float(extra.get("return_speed_mult", 1.0)),
		"on_hit": str(extra.get("on_hit", "")),
		"on_end": str(extra.get("on_end", "")),
		"aoe_radius": float(extra.get("aoe_radius", 100.0)),
		"wopts": extra,
		"kb": kb,
		"hit_uids": []
	})


static func trigger_proj_on_hit(sim, p: Dictionary, e: Dictionary, impact: Vector2) -> void:
	var hook := str(p.get("on_hit", ""))
	if hook == "":
		return
	var pdmg := float(p["dmg"])
	match hook:
		"blood_moon":
			sim.apply_bleed(e, pdmg)
		"poison":
			sim.apply_poison(e, pdmg, false)
		"thunder_burst":
			sim._pulse_aoe(impact, float(p.get("aoe_radius", 104.0)), pdmg * 0.72, Color("ffe169"), "lightning", 110.0, 0.0, 0.0, "res://art/mod/vfx/vfx_thunder_burst_nova.png",
				{"rank": p["wopts"].get("rank", 1)})
		"rule_edict":
			sim.apply_law_mark(e, 3.0)
			if int(sim.run.items.get("item_ri_rule_two_gu", 0)) > 0:
				var r2_cnt := (int(sim.item_runtime.get("rule_two_hits", 0)) + 1) % 2
				sim.item_runtime["rule_two_hits"] = r2_cnt
				if r2_cnt == 0:
					var other: Dictionary = sim._nearest_enemy(impact, 180.0, int(e["uid"]))
					if not other.is_empty():
						sim.apply_law_mark(other, 3.0)
						sim._spawn_slash_ray(impact, other["pos"], Color("f2cf78"), pdmg * 0.65, "rule", true,
							{"rank": p["wopts"].get("rank", 1)})
		"soul_howl":
			e["haunted_t"] = maxf(float(e.get("haunted_t", 0.0)), 3.0)
		"water_surge":
			var sp_hits := 0
			for oe in sim.enemies.duplicate():
				if int(oe["uid"]) != int(e["uid"]) and impact.distance_to(oe["pos"]) <= 130.0 and sp_hits < 3:
					sim._damage_enemy(oe, pdmg * 0.50, false, false, "water", 1.2, 0.0, impact, 0.0,
						{"rank": p["wopts"].get("rank", 1)})
					sp_hits += 1
		"wisdom_thought":
			e["wisdom_mark_t"] = maxf(float(e.get("wisdom_mark_t", 0.0)), 3.5)
			var w_nodes := int(sim.weapon_runtime.get("wisdom_nodes", 0)) + 1
			sim.weapon_runtime["wisdom_nodes"] = w_nodes
			if w_nodes >= 3:
				sim.weapon_runtime["wisdom_nodes"] = 0
				sim._pulse_aoe(impact, 130.0, pdmg * 1.45, Color("9a82f5"), "wisdom", 70.0, 0.0, 0.0, "sheet:wisdom",
					{"rank": p["wopts"].get("rank", 1)})


static func trigger_proj_on_end(sim, p: Dictionary) -> void:
	if str(p.get("on_end", "")) == "earth_dragon":
		sim._pulse_aoe(p["pos"], float(p.get("aoe_radius", 115.0)), float(p["dmg"]) * 0.50, Color("d9a35f"), "earth", 130.0, 0.25, 1.5, "res://art/mod/vfx/vfx_earth_mud_pool.png",
			{"rank": p["wopts"].get("rank", 1)})


static func clear_enemy_bullets(sim, center: Vector2, radius: float) -> int:
	var shots: Array = sim.enemy_shots
	var removed := 0
	for i in range(shots.size() - 1, -1, -1):
		if center.distance_to(shots[i]["pos"]) <= radius:
			shots.remove_at(i)
			removed += 1
	return removed


static func has_melee_target(sim, dir: Vector2, radius: float, spread := 0.0) -> bool:
	var aim: Vector2 = dir if dir != Vector2.ZERO else sim.facing_dir
	var min_dot := cos(acos(0.25) + spread) if spread > 0.0 else 0.25
	var ppos: Vector2 = sim.player_pos
	for e in sim.enemies:
		if float(e["hp"]) > 0.0 and in_melee_arc(ppos, aim, radius, e["pos"], min_dot):
			if sim.get("growth_frame") != null and not sim.growth_frame.segment(ppos, e.pos).wall.is_empty():
				continue
			return true
	for pillar in sim.event_state.get("pillars", []):
		if bool(pillar["alive"]) and in_melee_arc(ppos, aim, radius, pillar["pos"], min_dot):
			return true
	return false


static func in_melee_arc(center: Vector2, dir: Vector2, radius: float, target: Vector2, min_dot := 0.25) -> bool:
	var delta := target - center
	var distance_sq := delta.length_squared()
	return distance_sq <= radius * radius and (distance_sq < 26.0 * 26.0 or dir.dot(delta) >= min_dot * sqrt(distance_sq))
