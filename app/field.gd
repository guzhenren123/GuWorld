extends RefCounted

const Journey = preload("res://rules/run/journey.gd")
const Session = Journey.Session
const Foes = Session.Foes
const Desk = preload("res://app/desk.gd")
const INK = Desk.INK
const GOLD = Desk.GOLD
const MUTED = Desk.MUTED
const MINT = Desk.MINT
const RED = Desk.RED
const BLUE = Desk.BLUE
const LINE = Desk.LINE
const CENTER := Vector2(532,408)
const ARENA := Rect2(CENTER - Foes.HALF, Foes.HALF * 2)
var effects := []
var hit_flash := {}
var enemy_hit := {}
var afterimages := []
var shake := 0.0
var stride := 0.0
var cast_t := 0
var cast_dir := Vector2.RIGHT
var fist_t := 0
var fist_dir := Vector2.RIGHT
var hurt_t := 0
var hurt_dir := Vector2.LEFT

func clear_fx() -> void:
	effects.clear()
	hit_flash.clear()
	enemy_hit.clear()
	afterimages.clear()
	shake = 0.0
	stride = 0.0
	cast_t = 0
	fist_t = 0
	hurt_t = 0

func observe(run, enabled: bool) -> void:
	if not enabled:
		clear_fx()
		return
	var f = run.fight
	if f.vel.length() > 12.0 and f.dash_time == 0:
		stride += f.vel.length() * 0.0022
	shake = maxf(0.0, shake * 0.72 - 0.15)
	cast_t = maxi(0, cast_t - 1)
	fist_t = maxi(0, fist_t - 1)
	hurt_t = maxi(0, hurt_t - 1)
	for id in hit_flash.keys():
		hit_flash[id] -= 1
		if hit_flash[id] <= 0:
			hit_flash.erase(id)
	for id in enemy_hit.keys():
		enemy_hit[id].time -= 1
		if enemy_hit[id].time <= 0:
			enemy_hit.erase(id)
	for i in range(afterimages.size()-1,-1,-1):
		afterimages[i].time -= 1
		if afterimages[i].time <= 0:
			afterimages.remove_at(i)
	for i in range(effects.size()-1,-1,-1):
		effects[i].time -= 1
		if effects[i].time <= 0:
			effects.remove_at(i)
	for foe in f.enemies:
		if foe.phase == "dash" and f.clock % 4 == 0:
			var dash_key: String = foe.kind + "_dash"
			afterimages.append({"key":dash_key,"fallback":foe.kind,"pos":foe.pos,"dir":foe.dir,"time":9,
				"size":{"wolf":Vector2(55,35),"leaper":Vector2(65,40),"crown":Vector2(95,76)}[foe.kind],
				"ref":{"wolf":148.0,"leaper":145.0,"crown":211.0}[foe.kind],
				"tint":RED if foe.kind == "crown" else GOLD})
	for event in f.events:
		match event.type:
			"cast":
				if event.source != "fist":
					cast_t = 12
					cast_dir = event.dir
					effects.append({"type":"muzzle","pos":event.pos + event.dir * 18.0,"dir":event.dir,"time":6,"source":event.source})
			"hit":
				var marker: Dictionary = event.duplicate()
				marker.time = 26
				effects.append(marker)
				hit_flash[event.target] = 5
				var recoil_dir: Vector2 = (event.pos - f.pos).normalized() if event.pos != f.pos else Vector2.RIGHT
				enemy_hit[event.target] = {"time":10, "dir":recoil_dir}
				shake = maxf(shake, 2.0)
			"hurt":
				var marker: Dictionary = event.duplicate()
				marker.time = 28
				effects.append(marker)
				hurt_t = 11
				hurt_dir = (f.pos - event.pos).normalized() if event.pos != f.pos else Vector2.LEFT
				shake = maxf(shake, 4.2)
			"sweep":
				var marker: Dictionary = event.duplicate()
				marker.time = 10
				effects.append(marker)
				fist_t = 13
				fist_dir = event.dir
			"evade":
				var marker: Dictionary = event.duplicate()
				marker.time = 24
				effects.append(marker)
			"dash","afterimage":
				afterimages.append({"key":"keeper_dash_0","fallback":"keeper","pos":event.pos,"dir":event.dir,"time":11,"size":Vector2(56,55),"ref":228.0,"tint":MINT})
				if event.type == "dash":
					shake = maxf(shake, 1.2)

func _arc(ui, pos: Vector2, dir: Vector2, reach: float, half_angle: float, color: Color) -> void:
	var angle := dir.angle()
	var verts := PackedVector2Array([pos])
	for i in 25:
		verts.append(pos + Vector2.from_angle(angle - half_angle + 2*half_angle*i/24.0) * reach)
	ui.draw_colored_polygon(verts,Color(color,0.15))
	ui.draw_arc(pos,reach,angle-half_angle,angle+half_angle,28,color,2.0,true)
	ui.draw_line(pos,verts[1],color,1,true)
	ui.draw_line(pos,verts[25],color,1,true)

func _threat(ui,foe: Dictionary, origin: Vector2) -> void:
	var spec: Dictionary = Foes.STATS[foe.kind]
	var p: Vector2 = origin + foe.pos
	var color := RED if foe.kind == "crown" else GOLD
	if foe.phase == "windup" or foe.phase == "dash":
		if spec.dash == 0:
			_arc(ui,p,foe.dir,spec.distance,acos(Foes.BITE_COS),color)
		else:
			var end: Vector2 = origin + foe.end
			var radius: float = spec.radius + Foes.HERO_RADIUS
			var offset: Vector2 = foe.dir.orthogonal() * radius
			ui.draw_line(p,end,Color(color,0.15),2*radius)
			ui.draw_line(p - offset,end - offset,color,1.3,true)
			ui.draw_line(p + offset,end + offset,color,1.3,true)
			ui.draw_line(p,end,Color(color,0.6),1,true)
			ui.draw_arc(end,radius,foe.dir.angle()-PI/2,foe.dir.angle()+PI/2,20,color,1.3,true)
		if foe.phase == "windup":
			ui.draw_arc(p,spec.radius+5,-PI/2,-PI/2+TAU*(1.0-foe.time/float(spec.windup)),28,color,3.0,true)

static func terrain(run) -> String:
	match run.mode:
		"route": return ["courtyard","bamboo","ravine"][floori((run.round_no-1)/4.0)]
		"waves": return "courtyard" if run.round_no <= 6 else ("bamboo" if run.round_no <= 13 else "ravine")
		"short": return ["courtyard","bamboo","courtyard","ravine"][run.round_no-1]
	return "courtyard"

func _unit(ui, key: String, p: Vector2, radius: float, size: Vector2, left: bool, tint: Color, ring: Color,
		angle := 0.0, scale := Vector2.ONE, offset := Vector2.ZERO, hop := 0.0, ref_height := 0.0) -> void:
	var shadow_scale := clampf(1.0 - hop * 0.018, 0.65, 1.0)
	ui.draw_set_transform(p,0,Vector2(1.28 * shadow_scale, 0.62 * shadow_scale))
	ui.draw_circle(Vector2(0,8),radius*1.2,Color(0.01,0.03,0.025,0.67 * shadow_scale),true,-1,true)
	ui.draw_set_transform(Vector2.ZERO,0)
	ui.draw_circle(p,radius,Color(ring,0.15),true,-1,true)
	ui.draw_circle(p,radius,Color(ring,0.76),false,1.5,true)
	var foot := p + Vector2(0, radius * 0.45)
	var lift := offset + Vector2(0, -hop)
	ui.art.sprite(ui,key,foot,size,left,Color(0,0,0,0.82),angle,scale,lift + Vector2(1,2),ref_height)
	ui.art.sprite(ui,key,foot,size,left,tint,angle,scale,lift,ref_height)
	ui.draw_arc(p,radius,PI*0.27,PI*0.73,20,ring,1.8,true)

func _painted_blade(ui, blade: Dictionary, p: Vector2) -> void:
	var radiant: bool = blade.source == "moon_radiance"
	var color := Color("aeebff") if radiant else Color("7af9e0")
	var reach := 16.0 if radiant else (12.0 if blade.limit > 1 else 9.0)
	var forward: Vector2 = blade.dir
	var base := p-forward*reach
	var tip := forward.angle()
	for stroke in [9.0,5.0,2.0]:
		var alpha := 0.1 if stroke > 5 else (0.35 if stroke > 2 else 0.97)
		ui.draw_arc(base,reach,tip-1.22,tip+1.22,28,Color(color,alpha),stroke,true)
	ui.draw_arc(base,reach-1,tip-0.85,tip+0.85,24,INK,1.5,true)
	for side in [-1,1]:
		var end := base+forward.rotated(side*1.22)*reach
		ui.draw_line(end,end-forward*reach,Color(color,0.58),1.0,true)
	if radiant:
		ui.draw_arc(base-forward*5,reach*0.9,tip-1.05,tip+1.05,24,GOLD,1.5,true)

func _foe_frame(ui, foe: Dictionary, spec: Dictionary, clock: int) -> Dictionary:
	var kind: String = foe.kind
	var fallback: String = kind
	var key: String = kind
	var ref_h: float = {"wolf":148.0,"leaper":145.0,"crown":211.0}[kind]
	var step: int = int(floori(float(clock) * (0.14 if kind == "leaper" else 0.11) + float(foe.id))) % 2
	match kind:
		"wolf":
			match foe.phase:
				"hunt": key = "wolf_run_0" if step == 0 else "wolf_run_1"
				"windup": key = "wolf_windup"
				"rest":
					var since: int = int(spec.rest) - int(foe.time)
					key = "wolf_bite" if since < 9 else "wolf"
		"leaper":
			match foe.phase:
				"hunt": key = "leaper_run" if step == 0 else "leaper"
				"windup": key = "leaper_windup"
				"dash": key = "leaper_dash"
				"rest","turn": key = "leaper_rest"
		"crown":
			match foe.phase:
				"hunt": key = "crown_run" if step == 0 else "crown"
				"windup": key = "crown_windup"
				"dash": key = "crown_dash"
				"rest","turn": key = "crown_rest"
	if key == fallback or not ui.art.has(key):
		return {"key":fallback, "ref":0.0}
	return {"key":key, "ref":ref_h}

func _enemy(ui,foe: Dictionary, hero_pos: Vector2, clock: int, origin: Vector2) -> void:
	var p: Vector2 = origin + foe.pos
	var spec: Dictionary = Foes.STATS[foe.kind]
	var r: float = spec.radius
	var color: Color = {"wolf":Color("c6b69e"),"leaper":GOLD,"crown":RED}[foe.kind]
	if foe.phase == "rest":
		color = color.lerp(Desk.BG,0.4)
	var height := r
	if ui.art.has(foe.kind):
		var size: Vector2 = {"wolf":Vector2(55,35),"leaper":Vector2(65,40),"crown":Vector2(95,76)}[foe.kind]
		height = size.y * 0.72
		var face: Vector2 = foe.dir if foe.phase != "hunt" else hero_pos - foe.pos
		var left: bool = face.x < 0
		var fsign := -1.0 if left else 1.0
		var frame := _foe_frame(ui, foe, spec, clock)
		var animated: bool = frame.ref > 0.0
		var angle := 0.0
		var scale := Vector2.ONE
		var offset := Vector2.ZERO
		var hop := 0.0
		match foe.phase:
			"hunt":
				var rate := 0.23 if foe.kind == "leaper" else (0.17 if foe.kind == "crown" else 0.20)
				var ph: float = clock * rate + float(foe.id) * 1.73
				var wave := absf(sin(ph))
				hop = wave * (4.0 if animated else (6.5 if foe.kind == "leaper" else 4.2))
				scale = Vector2(1.0 + (wave - 0.5) * 0.06, 1.0 - (wave - 0.5) * 0.06)
				angle = cos(ph) * (0.04 if animated else 0.10) * fsign
			"windup":
				var prog := clampf(1.0 - float(foe.time) / float(spec.windup), 0.0, 1.0)
				var shiver: float = sin(clock * 1.9 + float(foe.id)) * 1.6 * prog
				offset = -foe.dir * (6.0 * prog) + foe.dir.orthogonal() * shiver
				scale = Vector2(1.0 + 0.10 * prog, 1.0 - 0.10 * prog)
				angle = (-0.06 if animated else -0.18) * prog * fsign
			"dash":
				var prog := clampf(1.0 - float(foe.time) / float(maxi(1, int(spec.dash))), 0.0, 1.0)
				hop = sin(prog * PI) * (13.0 if foe.kind == "leaper" else 9.0)
				scale = Vector2(1.12, 0.90) if animated else Vector2(1.26, 0.80)
				angle = clampf(float(foe.dir.y) * 0.28, -0.24, 0.24) * fsign
			"turn":
				var prog := clampf(1.0 - float(foe.time) / 18.0, 0.0, 1.0)
				scale = Vector2(1.08 - 0.08 * prog, 0.92 + 0.08 * prog)
				angle = -0.10 * (1.0 - prog) * fsign
			"rest":
				var since: int = int(spec.rest) - int(foe.time)
				if int(spec.dash) == 0 and since < 8:
					var lunge: float = 1.0 - float(since) / 8.0
					offset = foe.dir * (10.0 * lunge)
					scale = Vector2(1.0 + 0.10 * lunge, 1.0 - 0.06 * lunge)
					hop = 3.0 * lunge
				else:
					var breath: float = sin(clock * 0.22 + float(foe.id)) * 0.04
					scale = Vector2(1.0 - breath, 1.0 + breath)
		if ui.fx and enemy_hit.has(foe.id):
			var hit_info: Dictionary = enemy_hit[foe.id]
			var k: float = hit_info.time / 10.0
			offset += hit_info.dir * (5.5 * k)
			scale *= Vector2(1.0 - 0.14 * k, 1.0 + 0.14 * k)
			angle -= 0.18 * k * fsign
		var tint := Color(0.84,0.86,0.90) if foe.phase == "rest" else Color(1.16,1.15,1.12)
		if ui.fx and hit_flash.has(foe.id):
			tint = Color(2.1,2.05,1.95)
		_unit(ui,frame.key,p,r,size,left,tint,color,angle,scale,offset,hop,frame.ref)
	else:
		var fill: Color = INK if (ui.fx and hit_flash.has(foe.id)) else Desk.BG
		ui.draw_circle(p,r,fill,true,-1,true)
		ui.draw_circle(p,r,color,false,2.0,true)
		if foe.kind == "crown":
			ui.draw_circle(p,r-4,color,false,1.0,true)
		ui.centered(p.x-r,p.y-(13 if foe.kind == "crown" else 10),2*r,{"wolf":"狼","leaper":"扑","crown":"冠"}[foe.kind],18 if foe.kind == "crown" else 14,color)
	if foe.hp < spec.hp and foe.kind != "crown":
		ui.meter(p.x-16,maxf(ARENA.position.y+2,p.y-height-7),32,4,float(foe.hp)/spec.hp,color)
	if foe.phase in ["turn","rest"]:
		ui.centered(p.x-34,p.y+r+5,68,"转向" if foe.phase == "turn" else "破绽",12,MUTED)

func _objectives(ui,run,origin: Vector2) -> void:
	if run.mode == "lab":
		return
	var goal: String = run.node().goal
	var radius: float = {"hold":Journey.ZONE_RADIUS,"exit":Journey.EXIT_RADIUS}.get(goal,Journey.PICKUP_RADIUS)
	for point in run.points:
		var p: Vector2 = origin + point
		var ready: bool = goal != "exit" or run.duration() - run.elapsed <= Journey.EXIT_WINDOW
		var color: Color = MINT if ready else MUTED
		ui.draw_circle(p,radius,Color(color,0.07))
		ui.draw_circle(p,radius,color,false,1.5,true)
		var label: String = {"hold":"守备区","gather":"药篓","exit":"撤离" if ready else "未开放"}[goal]
		ui.centered(p.x-55,p.y-11,110,label,16,color)
	if not run.warning.is_empty():
		var warning: Dictionary = run.warning
		var p: Vector2 = origin + warning.pos
		ui.draw_circle(p,22,Color(RED,0.12))
		ui.draw_arc(p,23,-PI/2,-PI/2+TAU*(1.0-(warning.due-run.elapsed)/54.0),32,RED,2,true)
		ui.centered(p.x-26,p.y-13,52,"!",20,RED)

func _hero_frame(ui, f) -> Dictionary:
	var key := "keeper"
	if hurt_t > 5:
		key = "keeper_hurt_0"
	elif f.dash_time > 0:
		key = "keeper_dash_0"
	elif not f.swing.is_empty():
		key = "keeper_fist_0"
	elif fist_t > 0:
		if fist_t >= 9:
			key = "keeper_fist_1"
		elif fist_t >= 5:
			key = "keeper_fist_2"
		else:
			key = "keeper_fist_3"
	elif cast_t > 0:
		key = "keeper_cast_0" if cast_t >= 7 else "keeper_cast_1"
	elif f.vel.length() > 14.0:
		var idx: int = int(floori(stride * 2.2)) % 4
		key = "keeper_run_" + str(idx)
	if key == "keeper" or not ui.art.has(key):
		return {"key":"keeper", "ref":0.0}
	return {"key":key, "ref":228.0}

func _hero_pose(f, left: bool, animated: bool) -> Dictionary:
	var fsign := -1.0 if left else 1.0
	var angle := 0.0
	var scale := Vector2.ONE
	var offset := Vector2.ZERO
	var hop := 0.0
	if f.dash_time > 0:
		scale = Vector2(1.12, 0.90) if animated else Vector2(1.30, 0.78)
		angle = (0.10 if animated else 0.34) * fsign
		hop = 5.0
	elif not f.swing.is_empty():
		var prog := clampf(1.0 - float(f.swing.time) / float(Session.FIST_WINDUP), 0.0, 1.0)
		offset = -f.swing.dir * (5.0 * prog)
		scale = Vector2(1.06, 0.94)
		angle = (-0.06 if animated else -0.24) * prog * fsign
	elif fist_t > 0:
		if fist_t > 8:
			var lunge := (fist_t - 8) / 5.0
			offset = fist_dir * (10.0 * lunge)
			scale = Vector2(1.0 + 0.10 * lunge, 1.0 - 0.06 * lunge)
			angle = (0.08 if animated else 0.32) * lunge * fsign
			hop = 2.5 * lunge
		else:
			var back := fist_t / 8.0
			offset = fist_dir * (3.0 * back)
	elif cast_t > 0:
		if cast_t > 7:
			var snap := (cast_t - 7) / 5.0
			offset = cast_dir * (5.0 * snap)
			scale = Vector2(1.0 + 0.07 * snap, 1.0 - 0.05 * snap)
		else:
			var rec := cast_t / 7.0
			offset = -cast_dir * (2.5 * rec)
	elif f.vel.length() > 14.0:
		var spd := clampf(f.vel.length() / Session.MOVE_SPEED, 0.0, 1.0)
		var wave := absf(sin(stride * 2.2))
		hop = wave * (2.5 if animated else 5.0) * spd
		scale = Vector2(1.0 + (wave - 0.5) * 0.05 * spd, 1.0 - (wave - 0.5) * 0.05 * spd)
		angle = clampf(f.vel.x / Session.MOVE_SPEED * 0.06, -0.06, 0.06)
	else:
		var breath := sin(f.clock * 0.10) * 0.025
		scale = Vector2(1.0 - breath, 1.0 + breath)
	if hurt_t > 0:
		var hk := hurt_t / 11.0
		offset += hurt_dir * (6.0 * hk)
		scale *= Vector2(1.0 - 0.12 * hk, 1.0 + 0.12 * hk)
		angle -= (0.10 if animated else 0.25) * hk * fsign
	return {"angle":angle, "scale":scale, "offset":offset, "hop":hop}

func _slash(ui, pos: Vector2, dir: Vector2, reach: float, half_angle: float, ratio: float) -> void:
	var base := dir.angle()
	var sweep_front := lerpf(base - half_angle, base + half_angle, clampf(1.35 - ratio * 1.15, 0.0, 1.0))
	var sweep_back := maxf(base - half_angle, sweep_front - half_angle * 1.25)
	for stroke in [9.0, 4.5, 2.0]:
		var a := (0.14 if stroke > 5 else (0.38 if stroke > 2.5 else 0.92)) * ratio
		ui.draw_arc(pos, reach * (0.86 if stroke > 5 else 0.96), sweep_back, sweep_front, 24, Color(MINT if stroke > 2.5 else INK, a), stroke, true)
	ui.draw_arc(pos, reach * 0.72, sweep_back, sweep_front, 18, Color(GOLD, 0.35 * ratio), 2.0, true)

func _board(ui,run) -> void:
	var f = run.fight
	var jitter := Vector2.ZERO
	if ui.fx and shake > 0.15:
		var angle := float(f.clock) * 2.39996
		jitter = Vector2(cos(angle), sin(angle)) * shake
	var origin: Vector2 = CENTER + jitter
	var box := Rect2(ARENA.position + jitter, ARENA.size)
	if ui.art.scene(ui,terrain(run),box):
		ui.draw_rect(box,Color("06100e35"))
		ui.draw_rect(box.grow(2),Color(Desk.BRONZE,0.75),false,1.0)
		ui.art.filigree(ui,box.grow(4),GOLD,28)
	else:
		ui.draw_rect(box,Color("101f24"))
		for i in range(-480,481,40):
			ui.draw_line(origin+Vector2(i,-280),origin+Vector2(i,280),Color(LINE,0.28))
		for j in range(-240,241,40):
			ui.rule(box.position.x,origin.y+j,1000,Color(LINE,0.28))
		ui.draw_rect(box,LINE,false,1.0)
	_objectives(ui,run,origin)
	for foe in f.enemies:
		_threat(ui,foe,origin)
	for foe in f.enemies:
		_enemy(ui,foe,f.pos,f.clock,origin)
	var here: Vector2 = origin + f.pos
	if ui.fx:
		for ghost in afterimages:
			var gp: Vector2 = origin + ghost.pos
			var alpha: float = (ghost.time / 11.0) * 0.44
			var gkey: String = ghost.get("key", "keeper")
			var gfb: String = ghost.get("fallback", "keeper")
			var gref: float = ghost.get("ref", 0.0)
			if not ui.art.has(gkey):
				gkey = gfb
				gref = 0.0
			var gcol: Color = ghost.get("tint", MINT)
			if ui.art.has(gkey):
				var gsize: Vector2 = ghost.get("size", Vector2(56,55))
				var gfoot := gp + Vector2(0, 6)
				ui.art.sprite(ui,gkey,gfoot,gsize,ghost.dir.x < 0,Color(gcol.r,gcol.g,gcol.b,alpha),0.08 * (-1.0 if ghost.dir.x < 0 else 1.0),Vector2(1.08,0.92),Vector2.ZERO,gref)
			else:
				ui.draw_circle(gp,Foes.HERO_RADIUS,Color(gcol,alpha),true,-1,true)
	if ui.pointer.x >= 0 and ui.pointer.distance_to(here) > 2:
		var reach: int = f.catalog.entries[f.roster.items[f.roster.main].kind].range
		var end := here + here.direction_to(ui.pointer) * reach
		end = _clip(here,end)
		ui.draw_dashed_line(here,end,Color(MINT,0.32),1.2,7,true)
		ui.draw_circle(end,4,Color(MINT,0.75),false,1.4,true)
		if ARENA.has_point(ui.pointer):
			ui.draw_circle(ui.pointer,7,Color(GOLD,0.6),false,1.3,true)
	if not f.swing.is_empty():
		var charge: float = 1.0 - float(f.swing.time) / float(Session.FIST_WINDUP)
		_arc(ui,here,f.swing.dir,Session.FIST_RANGE * (0.78 + 0.22 * charge),acos(Session.FIST_COS),Color(MINT,0.55 + 0.45 * charge))
	if f.guard > 0:
		ui.draw_circle(here,22,Color(MINT,0.25))
		ui.draw_circle(here,22,MINT,false,2,true)
	if ui.art.has("keeper"):
		var face_left: bool = ui.pointer.x < here.x if ui.pointer.x >= 0 else f.dash_dir.x < 0
		if not f.swing.is_empty():
			face_left = f.swing.dir.x < 0
		elif fist_t > 6:
			face_left = fist_dir.x < 0
		elif cast_t > 5:
			face_left = cast_dir.x < 0
		var hframe := _hero_frame(ui, f)
		var pose := _hero_pose(f, face_left, hframe.ref > 0.0)
		var jade := Color("72ffe1")
		var tint := Color(1.45,1.6,1.55) if f.dash_time > 0 else (Color(1.9,1.0,0.95) if hurt_t > 6 else Color(1.18,1.20,1.18))
		_unit(ui,hframe.key,here,Foes.HERO_RADIUS,Vector2(56,55),face_left,tint,jade,pose.angle,pose.scale,pose.offset,pose.hop,hframe.ref)
		var tag: Vector2 = here + pose.offset + Vector2(0, -45.0 - float(pose.hop))
		ui.art.diamond(ui,tag,6.0,Desk.BG,true)
		ui.art.diamond(ui,tag,4.5,jade,true)
	else:
		ui.draw_circle(here,Foes.HERO_RADIUS,GOLD if f.dash_time > 0 else MINT,true,-1,true)
		ui.draw_circle(here,5,Desk.BG)
	if f.absorb > 0:
		ui.draw_arc(here,18,-PI/2,-PI/2+TAU*f.absorb/90.0,30,GOLD,3,true)
	for b in f.blades:
		var p: Vector2 = origin + b.pos
		if box.has_point(p) and ui.art.enabled and ui.fx:
			_painted_blade(ui,b,p)
		elif box.has_point(p):
			var a: float = b.dir.angle()
			ui.draw_line(p-15*b.dir,p,MINT,3.0,true)
			ui.draw_arc(p-12*b.dir,12,a-0.84,a+0.84,12,INK,2.0,true)
	if ui.fx:
		for effect in effects:
			var p: Vector2 = origin + effect.pos
			if effect.type == "sweep":
				_slash(ui,p,effect.dir,Session.FIST_RANGE,acos(Session.FIST_COS),effect.time/10.0)
			elif effect.type == "muzzle":
				var r_ratio: float = effect.time / 6.0
				var a: float = effect.dir.angle()
				var col := Color("aeebff") if effect.source == "moon_radiance" else MINT
				ui.draw_arc(p, 16.0 * (1.3 - r_ratio * 0.5), a - 0.95, a + 0.95, 16, Color(col, r_ratio * 0.85), 3.0, true)
			elif effect.type == "evade":
				ui.centered(p.x-43,p.y-65+effect.time,86,"闪避",16,Color(MINT,minf(1,effect.time/12.0)))
			else:
				var shade: Color = RED if effect.type == "hurt" else INK
				ui.centered(p.x-43,p.y-65+effect.time,86,"−%d" % effect.dealt,17,Color(shade,minf(1,effect.time/12.0)))

func _clip(start: Vector2, end: Vector2) -> Vector2:
	var delta := end - start
	var ratio := 1.0
	for axis in 2:
		if delta[axis] != 0:
			var edge: float = ARENA.end[axis] if delta[axis] > 0 else ARENA.position[axis]
			ratio = minf(ratio,(edge - start[axis])/delta[axis])
	return start + delta * ratio

func _bars(ui,run) -> void:
	var f = run.fight
	var sea = f.aperture
	var node: Dictionary = run.node()
	ui.txt(32,23,"%s    /    %02d" % [run.section(),run.round_no],15,MUTED)
	ui.txt(32,55,node.get("name","练习场"),25,INK,-1,HORIZONTAL_ALIGNMENT_LEFT,ui.title_face)
	ui.txt(285,28,"生命",16,INK)
	ui.right(367,28,107,"%d / 100" % f.hero.hp,17,INK,ui.numeric)
	ui.meter(285,64,189,11,f.hero.hp/100.0,RED if f.hero.hp <= 25 else GOLD)
	ui.txt(516,28,"元海   %.1f%%" % (sea.current/10.0),16,INK)
	ui.right(651,28,125,"%d / 440" % sea.current,17,INK,ui.numeric)
	ui.meter(516,64,260,11,sea.current/440.0,MINT)
	if sea.refined > 0:
		ui.block(516,64,260*sea.refined/440.0,11,BLUE)
	ui.txt(516,84,"%s   ·   提纯 %d 格" % [sea.STAGES[sea.stage],sea.refined],13,MUTED)
	ui.right(811,26,221,"守住倒计时" if node.get("goal") != "exit" else "抵达东侧出口",15,MUTED)
	ui.right(811,49,221,ui.time_label(run.duration() - run.elapsed if run.mode != "lab" else run.elapsed),34,INK,ui.numeric)
	ui.button(1054,34,194,49,"Enter    暂停","pause")
	if run.boss_hp > 0:
		ui.txt(33,99,"雷冠头狼  %d" % run.boss_hp,15,RED)
		ui.meter(179,106,853,6,run.boss_hp/float(Foes.STATS.crown.hp),RED)

func _side(ui,run) -> void:
	var f = run.fight
	var sea = f.aperture
	var spell: Dictionary = f.roster.blade_spec()
	var guard: Dictionary = f.guard_spec()
	var goal: String = run.node().get("goal","lab")
	ui.block(1054,128,194,560)
	ui.txt(1072,149,"本场目标",14,MUTED)
	ui.txt(1072,181,Journey.GOALS.get(goal,"自由练习"),20,INK)
	var progress := "击杀 %d" % f.kills
	match goal:
		"hold": progress = "%.1f / 12 秒" % (run.progress/60.0)
		"hunt","gather": progress = "%d / %d" % [run.progress,run.target]
		"exit":
			var wait: int = run.duration()-run.elapsed-Journey.EXIT_WINDOW
			progress = "%d 秒后开放" % ceili(wait/60.0) if wait > 0 else "出口已开放"
	ui.txt(1072,220,progress,17,MINT)
	if goal not in ["lab","exit"]:
		ui.txt(1072,251,"已获 1 石和 8 生命" if run.progress >= run.target else "奖励 1 石和 8 生命",14,GOLD)
	ui.rule(1072,294,158)
	var active: Dictionary = f.roster.items[f.roster.main]
	ui.token(active.kind,1209,326,36)
	ui.txt(1072,313,f.catalog.entries[active.kind].name,18,INK)
	if spell.is_empty():
		ui.txt(1072,348,ui.condition(active),16,RED)
	else:
		var uses: int = sea.uses(spell.cost,f.reserved())
		ui.txt(1072,348,"可用 %d 次" % uses,18,MINT if uses else RED)
		ui.txt(1072,381,"消耗 %d  ·  威力 %d" % [sea.quote(spell.cost),spell.power],14,MUTED)
		ui.txt(1072,411,"辅助 ×%d  ·  贯穿 %d" % [spell.uids.size()-1,spell.pierce],14,MUTED)
	ui.rule(1072,454,158)
	if not guard.is_empty():
		ui.token("jade_skin",1209,484,36)
	ui.txt(1072,474,"玉皮蛊",16,INK)
	var guard_label := "未装备或不可用"
	if not guard.is_empty():
		guard_label = "可用 %d 次" % sea.uses(guard.cost)
		if f.guard > 0:
			guard_label = "防护中 %.1f 秒" % (f.guard/60.0)
		elif f.guard_cd > 0:
			guard_label = "冷却 %.1f 秒" % (f.guard_cd/60.0)
	ui.txt(1072,504,guard_label,15,MINT if not guard.is_empty() else MUTED)
	ui.txt(1072,539,"已预留" if f.reserved() > 0 else "无预留",14,MUTED)
	ui.rule(1072,566,158)
	ui.txt(1072,580,"空格  身法",15,INK)
	var dash_text := "已就绪" if f.dash_cd == 0 else ("滑步中" if f.dash_time > 0 else "冷却 %.1f 秒" % (f.dash_cd/60.0))
	ui.right(1134,580,96,dash_text,14,MINT if f.dash_cd == 0 else GOLD)
	ui.txt(1072,616,"元石  %d" % f.stones,17,GOLD)
	var asleep := 0
	for item in f.roster.items.values():
		if item.hunger > 0 or item.injured:
			asleep += 1
	ui.txt(1072,649,"%d 只蛊需照料" % asleep if asleep else "击杀  %d" % f.kills,15,RED if asleep else MUTED)

func _hotbar(ui,run) -> void:
	var f = run.fight
	var bar: Array = f.roster.hotbar()
	var sel: int = f.roster.active_uid()
	for i in 10:
		var x := 32 + i * 100
		var y := 699
		var rect := Rect2(x,y,96,54)
		var label := "0" if i == 9 else str(i + 1)
		if i < bar.size():
			var uid: int = bar[i]
			var item: Dictionary = f.roster.items[uid]
			var spec: Dictionary = f.catalog.entries[item.kind]
			var active: bool = uid == sel
			var boosted: bool = spec.role == "support" and f.roster.assisted and f.roster.usable(uid)
			var bad: bool = item.injured or item.hunger >= 2
			var hot: bool = ui.register(rect,"slot:"+str(i))
			var border: Color = GOLD if active else (MINT if boosted or hot else (RED if bad else LINE))
			var fill: Color = Desk.LIGHT if active or hot else Desk.PANEL
			ui.block(x,y,96,54,fill,border)
			if active:
				ui.draw_rect(rect.grow(-2),Color(GOLD,0.85),false,1.5)
			ui.txt(x+6,y+3,label,14,GOLD if active else MUTED,18)
			ui.token(item.kind,x+74,y+21,28)
			ui.txt(x+6,y+31,spec.name,14,RED if bad else INK,84)
			if boosted:
				ui.draw_circle(Vector2(x+26,y+11),3,MINT)
		else:
			ui.block(x,y,96,54,Color(Desk.BG,0.65),Color(LINE,0.4))
			ui.txt(x+6,y+3,label,14,Color(MUTED,0.45),18)

func render(ui,run) -> void:
	ui.backdrop("moon_pass",0.88)
	_board(ui,run)
	_bars(ui,run)
	_side(ui,run)
	_hotbar(ui,run)
	ui.txt(33,764,"WASD 走位 · 左键 催蛊 · 右键 近战 · 1-0 切蛊 · 空格 身法 · E 辅助 · Q 玉皮 · G 预留 · Shift 汲取",16,INK)
	ui.right(960,764,288,"C 自动拳%s · V 特效%s · %s" % ["开" if ui.auto_fist else "关","开" if ui.fx else "关",run.fight.regen],16,MUTED)
