extends SceneTree

# Local art study only. This script uses one frozen simulation per test layout.
# It never starts a live wave, updates a save, or changes the shipping resources.
const HERE := "res://docs/GuWorld-2.5D/ink-look/"
const SIM_SCRIPT = preload("res://rules/brotato/arena_sim.gd")
var scene
var frames := 0
var failed := false

class Stage extends "res://app/main.gd":
	func _load_graphics() -> void:
		combat_audio.enabled = false
		bgm_player.enabled = false
	func _sync_bgm() -> void:
		pass
	func _save_graphics() -> void:
		pass
	func _input(_event: InputEvent) -> void:
		pass

class InkActors extends "res://app/battle_art.gd":
	var style := 0
	var wolf: Texture2D
	var cells: Array[Rect2] = []
	var baselines: Array[float] = []


	func draw_single_enemy_body(ui: CanvasItem, paint, sim, entry: VisibleEnemy, cam, atlas_tex: Texture2D = null) -> void:
		var e := entry.enemy
		if style < 2 or wolf == null or cells.size() != 3 or str(e["icon"]).get_file() != "lightning_wolf.png":
			super.draw_single_enemy_body(ui, paint, sim, entry, cam, atlas_tex)
			return
		var pose := _enemy_pose_params(e, true)
		var i := int(pose.frame)
		var src := cells[i]
		var r := float(e.radius) * entry.scale
		var fit := r * 3.88 / src.size.x
		var foot := entry.center + Vector2(0, 0.62 * r)
		ui.draw_set_transform(foot, 0.0, Vector2(-1.0 if pose.facing_left else 1.0, 1.0))
		ui.draw_texture_rect_region(wolf, Rect2(Vector2(-src.size.x * 0.5, -baselines[i]) * fit, src.size * fit), src)
		ui.draw_set_transform(Vector2.ZERO)

	func draw_arena_prop_ui(ui: CanvasItem, paint, th, world_pos: Vector2, pillar: Dictionary, arena: Dictionary, cam = null) -> void:
		if style == 0 or float(pillar.hp) < float(pillar.max_hp):
			super.draw_arena_prop_ui(ui, paint, th, world_pos, pillar, arena, cam)

class SmallUI extends "res://app/brotato_ui.gd":
	var style := 0

	func _compute_scene_light() -> void:
		super._compute_scene_light()
		if style > 0:
			_frame_light_e *= 0.24 if not sim.projectiles.is_empty() else 0.08

	func ground_oval(ui: CanvasItem, p: Vector2, w: float, h: float, a: float) -> void:
		ui.draw_set_transform(p,0.0,Vector2(1.0,h/w))
		ui.draw_circle(Vector2.ZERO,w/2.0,Color(0.015,0.034,0.045,a),true,-1,true)
		ui.draw_set_transform(Vector2.ZERO)

	func draw_25d_shadows(ui: CanvasItem, paint, vp: Vector2) -> void:
		if style == 0:
			super.draw_25d_shadows(ui,paint,vp)
			return
		# The still study uses only the feet of grounded wolves, bamboo, ore and hero.
		for item in _frame_draw_list:
			match str(item.kind):
				"enemy":
					var e = item.data
					var r:float = e.scale * float(e.enemy.radius)
					ground_oval(ui,e.center + Vector2(0,0.57*r),2.78*r,0.47*r,0.41)
				"prop":
					var pillar:Dictionary=item.data
					var sc:=depth_cam.scale_at(pillar.pos)
					var ore:=bool(pillar.get("is_mine",false))
					ground_oval(ui,depth_cam.project(pillar.pos)+Vector2(0,(11 if ore else 12)*sc), (59 if ore else 41)*sc, (11.0 if ore else 9.0)*sc,0.41)
				"player":
					var sc:=depth_cam.scale_at(motion.player)
					ground_oval(ui,depth_cam.project(motion.player)+Vector2(0,21.4*sc),32*sc,7.6*sc,0.47)
				"pickup":
					if str(item.data.kind)=="gold": jade(ui,paint,item.sp,depth_cam.scale_at(item.wp))

	func _draw_pickup_item(ui: CanvasItem, paint, pickup: Dictionary, p: Vector2, pk_sc: float) -> void:
		if style == 0 or str(pickup.kind) != "gold":
			super._draw_pickup_item(ui, paint, pickup, p, pk_sc)
			return
		return

	func jade(ui: CanvasItem, paint, p: Vector2, pk_sc: float) -> void:
		var s := pk_sc
		# Keep the existing collectible. Separate its outline from the small aura.
		ui.draw_set_transform(p + Vector2(0, 7.0*s), 0, Vector2(1,0.31))
		ui.draw_circle(Vector2.ZERO, 9.5*s, Color(0.015,0.03,0.02,0.36),true,-1,true)
		ui.draw_set_transform(Vector2.ZERO)
		for j in range(13):
			ui.draw_circle(p, (23.0 - j * 1.14) * s, Color(0.22,1.0,0.32,0.011+0.0027*j),true,-1,true)
		var stone := "res://art/mod/ui/primeval_stone.png"
		for j in range(8):
			paint.draw_file(ui, stone, p+Vector2.RIGHT.rotated(TAU*j/8)*1.9*s,Vector2(17,14)*s, Color("07140e"))
		paint.draw_file(ui, stone, p, Vector2(17,14)*s, Color("92ff92"))

	func stamp(ui: CanvasItem, p: Vector2, word: String, size: int, col: Color = Color.WHITE, edge: int = 4) -> void:
		var f: Font = th.font("bold")
		ui.draw_string_outline(f, p, word,HORIZONTAL_ALIGNMENT_LEFT,-1,size,edge,Color("0c1719"))
		ui.draw_string(f,p,word,HORIZONTAL_ALIGNMENT_LEFT,-1,size,col)

	func _draw_dual_orb_hud(ui: CanvasItem, paint, vp: Vector2) -> void:
		if style == 0:
			super._draw_dual_orb_hud(ui,paint,vp)
			return
		var panel := StyleBoxFlat.new()
		panel.bg_color = Color("111d21f2")
		panel.border_color = Color("9f986e")
		panel.set_border_width_all(1)
		panel.set_corner_radius_all(10)
		ui.draw_style_box(panel, Rect2(20,17,274,72))
		var c: Dictionary = run.cult
		var m := maxi(1, int(sim.cached_stats["max_hp"]))
		var zy: float = float(c.get("zhenyuan",0))/maxf(1.0,float(c.get("zuida_zhenyuan",440)))
		paint.draw_file(ui, str(run.char_def.icon), Vector2(55,53),Vector2(50,50))
		stamp(ui,Vector2(91,37),"%s   ·   %d 级" % [run.char_def.name,run.level],14,Color("ffe0a1"),2)
		_battle_meter(ui, Rect2(90,44,190,16),float(sim.hp)/m,Color("c33b3c"))
		_battle_meter(ui, Rect2(90,64,190,13),zy,Color("248969"))
		stamp(ui,Vector2(96,57),"气血   %d / %d" % [roundi(sim.hp),m],12,Color.WHITE,2)
		stamp(ui,Vector2(96,75),"真元   %.0f%%" % (100.0*zy),11,Color.WHITE,2)
		jade(ui,paint,Vector2(38,114),1.3)
		stamp(ui,Vector2(62,122),str(run.gold),22)
		var f: Font = th.font("bold")
		var wave := "第 %d 波" % run.wave
		var secs := "%.1f" % sim.time_left
		stamp(ui,Vector2((vp.x - f.get_string_size(wave,HORIZONTAL_ALIGNMENT_LEFT,-1,25).x)*0.5,42),wave,25,Color.WHITE,6)
		stamp(ui,Vector2((vp.x - f.get_string_size(secs,HORIZONTAL_ALIGNMENT_LEFT,-1,27).x)*0.5,77),secs,27,Color("fff5d1"),6)
		stamp(ui,Vector2(vp.x-130,42),"击杀  %d" % run.wave_kills,18)

func _initialize() -> void:
	call_deferred("_capture")

func _load_shader(path: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = FileAccess.get_file_as_string(HERE+path)
	var mat := ShaderMaterial.new()
	mat.shader = s
	return mat

func _layout(crowd: bool) -> void:
	var b = scene.brotato
	b.depth_25d = true
	b.detail = 2
	b.show_fx = true
	var map_index := 0
	for n in range(b.defs.arenas.size()):
		if str(b.defs.arenas[n].id) == "qingmao":
			map_index = n
	b.start_new_run(0,0,map_index,121401)
	b.on_action("awk_confirm")
	b.run.wave = 4
	b.sim = SIM_SCRIPT.new(b.run)
	b.phase = b.Phase.WAVE
	scene.paused = false
	scene.info = ""
	var s = b.sim
	var p: Vector2 = s.player_pos
	s.step(1.0/60.0,Vector2.ZERO)
	s.enemies.clear()
	s.pickups.clear()
	s.projectiles.clear()
	s.fx_floats.clear()
	s.fx_rings.clear()
	for rock in s.event_state["pillars"]:
		if rock.get("is_mine",false):
			rock.pos=p+Vector2(-185,171)
	var where := [Vector2(-221,-234),Vector2(58,-254),Vector2(280,-92),Vector2(-375,8),Vector2(-196,-46),Vector2(348,46),Vector2(-294,208),Vector2(178,158),Vector2(11,230),Vector2(103,66)]
	if crowd:
		for j in range(16):
			var angle := TAU*float(j)/16.0+0.12
			where.append(Vector2(cos(angle)*222.0, sin(angle)*152.0))
		for j in range(8):
			var angle := TAU*float(j)/8.0+0.4
			where.append(Vector2(cos(angle)*114.0, sin(angle)*93.0))
	for i in range(where.size()):
		s._spawn_enemy(b.run.arena.enemies[0],false)
		var e: Dictionary = s.enemies.back()
		e.pos=p+where[i]
		e["_draw_from"]=e.pos
		e.spawn_t=0.0
		e.vel=Vector2(e.pos).direction_to(p)*float(e.speed)
		e.attack_windup=0.0
		e["is_elite"]=false
		e.radius=20.0
	for q in [Vector2(-339,-67),Vector2(-130,-282),Vector2(-53,-163),Vector2(92,-102),Vector2(213,-200),Vector2(389,-120),Vector2(230,53),Vector2(244,180),Vector2(75,182),Vector2(-65,111),Vector2(-265,82),Vector2(-360,120)]:
		s._spawn_pickup(p+q,"gold",1)
	s.projectiles.append({"pos":p+Vector2(132,-18),"_draw_from":p+Vector2(132,-18),"vel":Vector2(450,-35),"dmg":0.0,"pierce":1,"hit_uids":{},"left":0.8,"color":Color("6ce6cd"),"tex":"res://art/mod/vfx/moon_blade_projectile.png","size":62.0})
	b.motion.sync_if_needed(s)

func _capture() -> void:
	scene = Stage.new()
	var b := SmallUI.new()
	var ink := InkActors.new()
	b.battle_art=ink
	scene.brotato=b
	root.add_child(scene)
	scene.set_physics_process(false)
	scene.set_process(false)
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(1600,900)
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
	root.position=Vector2i(-24000,-24000)
	await process_frame
	var base_ground=scene._ground_layer.material
	var base_shadow=scene._shadow_layer.material
	var base_actor=scene._actors_layer.material
	var light_ground=_load_shader("ground-study.gdshader")
	var light_actor=_load_shader("actor-study.gdshader")
	ink.wolf=scene.art._texture(HERE+"wolf-study.png")
	ink.cells.assign([Rect2(121,192,544,328),Rect2(824,192,544,328),Rect2(1525,192,544,328)])
	ink.baselines.assign([313.0,310.0,313.0])
	if ink.wolf == null or ink.wolf.get_size()!=Vector2(2172,724):
		printerr("Wolf study texture missing or changed")
		quit(2)
		return
	for crowd in [false,true]:
		_layout(crowd)
		var mark := _signature(b.sim)
		for style in [0,1,2]:
			b.style=style
			ink.style=style
			scene._ground_layer.material=base_ground if style==0 else light_ground
			scene._actors_layer.material=base_actor if style==0 else light_actor
			scene._shadow_layer.material=base_shadow if style==0 else null
			scene._actors_layer.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST if style==0 else CanvasItem.TEXTURE_FILTER_LINEAR
			for k in range(3):
				scene.queue_redraw()
				await process_frame
				await RenderingServer.frame_post_draw
			var frame:=root.get_texture().get_image()
			var file: String = HERE+("crowd-" if crowd else "field-")+["original","light","ink"][style]+".png"
			var err:=frame.save_png(ProjectSettings.globalize_path(file))
			var unchanged:bool=mark==_signature(b.sim)
			print("Study ",file,"   ",frame.get_size(),"   enemies=",b.sim.enemies.size(),"  visible=",ink.visible_enemies().size(),"   state_match=",unchanged,"   file=",err)
			if err!=OK or not unchanged or ink.visible_enemies().size()!=b.sim.enemies.size(): failed=true
			frames+=1
	scene.queue_free()
	await process_frame
	print("Reference frames=",frames," failure=",failed)
	quit(1 if failed else 0)

func _signature(s) -> Array:
	var a := [s.hp,s.run.gold,s.elapsed,s.player_pos,s.run.rng.state,s.projectiles.size(),s.pickups.size()]
	for e in s.enemies: a.append([e.uid,e.pos,e.hp,e.radius])
	for p in s.projectiles: a.append([p.pos,p.vel,p.left])
	for obj in s.pickups: a.append([obj.pos,obj.kind])
	return a
