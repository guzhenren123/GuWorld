# 《江底有天》X0 / 接口 1.6。仅测试数据，不是 SceneTree 入口。
# 2027-01-01 1.6 保留 1.5。F.service_room("c1.r04.a", defs) 返回只读受控状态，
# 人物仍为快照；用 F.actor_copy 替换 actor 后可查 RM.service_options、测服务候选。
# 青茅山 0 的 r04.a/r04.b/r07.a 和石林 17 的 r07.c 等借用首房空地，不提供 .save。
# 2027-01-01 1.5 保留 1.4 签名。首批按 R4 独立编组流抽取；fork 用 R5 种子 0
# 受控账：10 普通敌，击杀经验 50、实拾 2、地面 8、喂养 2，30→30，两类待选。
# 实战按走位分账。进下一房重置本房金额，opener 保留当时的来源账和入房余额。
# requests() 新增 relic，成功项的 reply.patch.rooms 是 RM 补丁；Session 另交 nav、
# combat。camp / retry_outside / retry 为撤回后的样例，未开放撤回操作。
# 2027-01-01 1.4 最终锁定 R5 为 1.2 提议的二参接口，无需再改签名：
# Rewards.settle(run, context)；X 传 room、encounter_id、
# trail、hp、gold_before、picked_gold、hunt、upkeep，采用 value.hp、
# value.settlement。journal.picked_sources 为来源账，journal.room_gold 为入房余额，
# journal.picked_gold 只累计已拾元石（均在 journal，不占 rooms 字段）。
# 2027-01-01 1.3 接 R3～R6：RM.initial_state()，state.difficulty_id；R4 增
# spawn.clock 和敌人 spawn_index（0 起）；曾拟 R5 五参接口，已由 1.4 取代。
# R6 Snapshot.validate(snapshot, world) 返回 {ok,code}，snapshot 为 _character 字典。
# 2027-01-01 1.2 锁定 Route 六字段（gate_id 只要求在 world.rooms，按文档 §3）。
# 2027-01-01 1.0 首发；1.1 曾增加 route[].gate_id，补齐可由 Adapter
# 恢复的敌人记录、出生已探格和已取来源；暂用受控编组，实际编组由 R4 提供。
# const F = preload("res://tests/growth_rooms_fixtures.gd")
# F.route() / F.world() / F.requests() / F.sample("gap", defs) / F.v1(defs)
# sample 名见 STAGES；直接读 .rooms/.combat/.nav/.frame/.save，均递归只读。
# 要改先 duplicate(true)，人物用 F.actor_copy(defs, sample.actor)，勿共享 RunState。
# defs 可省略。save 是 A5.create 的 snapshot 输入；world 只放三个房，非全章。
# 合作接口：Session.create(id, seed, {start_arena_id, difficulty_id, ...}) 默认 v2；
# 显式 generator_version:1 走旧版。A1.build 收 route、start_arena_id。RM.inspect
# 取 value；RM.enter 收 requests().mine.args，角色号必传，缺失或不符均在查命令号前
# 返回 stale；X 内部通过 state.gate_pass 临时放行
# gate_id，仅用于两段 A8.move。RM.settle 收 room_id、encounter_id、expected_revision。
# A4.start 收 room_id、nest_id、encounter_id、site、region_id、boss、quota；
# A4.reinforce 收 dt；A4.can_win(state) 为判胜唯一入口。约定变更只在此处记一份。
#
# X0 开工快照 63481acf790fb689477ba9153ced0c345300932d + 完整工作区（含未跟踪）。
# git status --short -uall -- app/growth rules/growth tests/*growth* test.cmd
# 2794 条；M test.cmd，以下均 ??（花括号为同目录文件名展开）：
# app/growth/atlas/{ink,knowledge,sheet,view}.gd
# app/growth/field/README.md、{brush_batch,landmarks,landscape,renderer,terrain,view,water}.gd
# app/growth/integration/{controller,frame,panels}.gd
# rules/growth/combat/README.md、{arena_adapter,battle,field,port}.gd
# rules/growth/integration/{ports,session,tick}.gd、{save,water,world}/port.gd
# rules/growth/terrain/{grid,motion,port}.gd、rules/growth/travel/{grid,port}.gd
# tests/growth_{a1,a2,a3,a4,a5,a6,a7,a8,landscape,q,x}.gd
# tests/growth_acceptance/G1.md、{extras,regression,run_candidate,verify_fixtures}.py
# 同目录 {battle,candidate,g1_cases,g1_checks,interruptions,journeys,legacy,raw_origin,
# routes,settlement,storage,supplement,window_input,windows}.gd，另有 .q-* 原始证据
# 41 目录共 2732 个文件（日志、图片、存档等，完整保留）。逐文件清单见隔离目录
# %TEMP%/opencode/GUWord-X0-63481ac-manifest.txt，SHA256
# 6BD104AC4EEEBDBD9B35C550B8B484AB4B703B8C4A3ABD81DE4B4B57524C1C09。
extends RefCounted

const Ports = preload("res://rules/growth/integration/ports.gd")
const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const AI = preload("res://rules/brotato/enemy_ai.gd")
const Difficulty = preload("res://rules/brotato/difficulty.gd")
const Pickups = preload("res://rules/brotato/arena_pickups.gd")
const Rewards = preload("res://rules/growth/rooms/rewards.gd")
const Route = preload("res://rules/growth/rooms/route.gd")
const RM = preload("res://rules/growth/rooms/port.gd")
const A1 = preload("res://rules/growth/world/port.gd")
const A3 = preload("res://rules/growth/water/port.gd")
const ROLE := "x0"
const FIRST := "c1.r01.a"
const RELIC := "c1.r02.a"
const MINE := "c1.r02.b"
const TEMPLATE := {"char_id": "character_ri_fang_yuan_proto", "weapon_id": "weapon_ri_moon_blade",
	"start_arena_id": "qingmao", "difficulty_id": "standard"}
const STAGES := ["well", "outside", "opening", "gap", "fork", "mine_outside", "mine", "camp", "retry_outside", "retry"]


static func _readonly(data: Variant) -> Variant:
	Ports.freeze(data)
	return data


static func route() -> Array:
	return _readonly([
		{"id": FIRST, "chapter": 1, "depth": 1, "slot": 0, "room_type": "gu_room", "arena_id": "qingmao"},
		{"id": RELIC, "chapter": 1, "depth": 2, "slot": 0, "room_type": "relic_room", "arena_id": "qingmao"},
		{"id": MINE, "chapter": 1, "depth": 2, "slot": 1, "room_type": "mine_room", "arena_id": "qingmao"},
	])


static func cell(x: int, y: int) -> Dictionary:
	return _readonly({"layout": "surface3", "x": x, "y": y})


static func center(c: Dictionary) -> Dictionary:
	return _readonly({"band": 3, "x": 64.0 * c.x + 32, "y": 64.0 * c.y + 32})


static func world() -> Dictionary:
	var w := A1.build({"seed": 0, "generator_version": 1}).duplicate(true)
	w.generator_version = 2
	w.start_arena_id = "qingmao"
	w.rooms = {}
	w.groups = {1: [FIRST], 2: [RELIC, MINE]}
	w.gate_by_cell = {}
	var rows: Array = w.layouts.surface3.rows
	rows.resize(6)
	for y in range(6, 50):
		rows.append("#".repeat(14) + "..." + "#".repeat(44) if y <= 31 else "#".repeat(61))
	for item in route():
		var r: Dictionary = item.duplicate()
		var x := 17 if r.id == RELIC else 13
		var y := 25 if r.id == MINE else 12
		var dx := 1 if x == 17 else -1
		var left := 18 if x == 17 else 1
		r.merge({"layout": "surface3", "site": "D3", "gate_id": r.id + ":gate",
			"bounds": {"x": left, "y": y - 5, "w": 12, "h": 12}, "gate": cell(x, y),
			"outside": cell(x - dx, y), "inside": cell(x + dx, y),
			"shape_id": "open", "service_cell": {}, "spawn_cells": []})
		for row in range(y - 5, y + 7):
			rows[row] = rows[row].left(left) + ".".repeat(12) + rows[row].substr(left + 12)
		for dy in [-4, -2, 0, 2, 4]:
			r.spawn_cells.append(cell(x + dx * 10, y + dy))
		w.rooms[r.id] = r
		w.gate_by_cell["surface3:%d:%d" % [x, y]] = r.gate_id
	return _readonly(w)


static func _progress(revision: int, branch := MINE) -> Dictionary:
	var progress := {"revision": revision, "trail": [], "picked": "", "attempts": {}, "services": {}}
	if revision >= 1:
		progress.attempts[FIRST] = 1
		progress.picked = FIRST if revision == 1 else ""
	if revision >= 2:
		progress.trail.append(FIRST)
	if revision >= 3:
		progress.picked = branch
		progress.attempts[branch] = 2 if revision == 5 else 1
	return progress


static func requests() -> Dictionary:
	var out := {}
	for entry in [["first", FIRST, 0, "x0-first", "ok"], ["relic", RELIC, 2, "x0-relic", "ok"],
			["mine", MINE, 2, "x0-mine", "ok"],
			["duplicate", MINE, 2, "x0-mine", "ok"], ["stale", RELIC, 2, "x0-other", "stale"],
			["blocked", RELIC, 3, "x0-other", "blocked"], ["retry", MINE, 4, "x0-retry", "ok"]]:
		var reply := Ports.result(entry[4])
		if entry[0] == "duplicate":
			reply.value.duplicate = true
		elif reply.ok:
			reply.value = {"room_id": entry[1], "encounter_id": "%s:%s:%d" % [ROLE, entry[1], 2 if entry[0] == "retry" else 1]}
			reply.patch.rooms = _progress(entry[2] + 1, entry[1])
		out[entry[0]] = {"target": "RM", "op": "enter", "command_id": entry[3], "reply": reply,
			"args": {"character_id": ROLE, "gate_id": entry[1] + ":gate", "expected_revision": entry[2]}}
	return _readonly(out)


static func actor_copy(defs, snapshot := {}):
	var run := Run.new(defs, TEMPLATE.char_id, TEMPLATE.weapon_id, "qingmao", 0, "standard")
	if snapshot.is_empty():
		for path in ["ice", "lightning"]:
			run.add_item(defs.control_gu[path].id)
	elif not run.restore(snapshot.duplicate(true), true):
		return null
	run.game_mode = "growth"
	run.awakening_pending = false
	return run


static func _base(defs, version: int) -> Dictionary:
	if defs == null:
		defs = Catalog.new()
		if not defs.load_all():
			return {}
	var run = actor_copy(defs)
	var terrain := {"revision": 0, "edits": {}, "bridges": {}}
	var map := world() if version == 2 else A1.build({"seed": 0, "generator_version": 1})
	var water := A3.resolve("reflow", {"world": map, "water": {}, "terrain": terrain},
		{"cells": [], "command_id": "x0-well", "character_id": ROLE})
	return {"character_id": ROLE, "generator_version": version, "seed": 0, "template_id": TEMPLATE.char_id,
		"meta": {"schema": 1, "generator_version": version, "seed": 0, "character_id": ROLE, "tick": 0},
		"actor": run.snapshot().duplicate(true), "nav": {"site": "D3", "last_camp": "D3",
			"pos": center(cell(5, 3)), "seen": {"D3": true, "surface3:5:3": true}, "marks": [], "ropes": {}},
		"terrain": terrain, "water": water.patch.water,
		"combat": {"status": "idle", "encounter_id": "", "entities": [], "projectiles": [],
			"resolved_ids": {}, "cleared_nests": {}, "checkpoint": {}, "drops": []},
		"journal": {"serial": 0, "commands": {}, "events": {}, "hp": run.compute_stats().max_hp,
			"opener": {}, "cooldowns": {}, "motion": {}, "nest_attempts": 0}}


static func v1(defs = null) -> Dictionary:
	return _readonly(_base(defs, 1))


static func _opening(s: Dictionary, r: Dictionary, attempt: int, defs) -> void:
	var c: Dictionary = s.combat
	c.merge({"status": "active", "character_id": ROLE, "room_id": r.id, "nest_id": r.id,
		"encounter_id": "%s:%s:%d" % [ROLE, r.id, attempt], "band": 3, "site": "D3", "region_id": "qingmao",
		"next_uid": 5, "wave": 1, "hp": s.journal.hp, "difficulty_id": "standard", "boss": false,
		"arena": {}, "elapsed": 0.0, "shockwaves": [], "hit_commands": {}, "used_paths": [], "hit_move_ids": [],
		"rewound": false, "spawn": {"left": 6 if r.id == FIRST else 7,
			"elites_left": 0, "boss_pending": false, "boss_spawned": false, "boss_defeated": false,
			"interval": 0.52, "acc": 0.0, "clock": 0.0, "max_alive": 12, "cursor": 4, "rng_state": 1}}, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = ("2:0:qingmao:%s:spawn:0" % r.id).hash()
	var sim := {"run": {"wave": 1, "arena_id": "qingmao", "rng": rng}, "_difficulty": Difficulty.profile("standard"),
		"player_pos": Vector2(s.nav.pos.x, s.nav.pos.y), "arena_rect": Rect2(0, 0, 3904, 3200), "next_uid": 1, "enemies": []}
	var roster: Array = defs.arenas_by_id.qingmao.enemies
	for i in 4:
		AI.spawn_enemy(sim, roster[rng.randi_range(0, roster.size() - 1)], false)
		var e: Dictionary = sim.enemies.back().duplicate(true)
		e.pos = center(r.spawn_cells[i])
		e.home = e.pos
		e.id = "%s:enemy:%d" % [c.encounter_id, e.uid]
		e.spawn_index = i
		c.entities.append(e)
	c.spawn.rng_state = rng.state
	var checkpoint_id: String = c.encounter_id + ":opening"
	c.checkpoint = {"checkpoint_id": checkpoint_id, "character_id": ROLE, "encounter_id": c.encounter_id,
		"uses": s.actor.get("cicada_uses", 0), "opening": c.duplicate(true)}
	c.last_command_id = ("x0-first" if r.id == FIRST else ("x0-mine" if attempt == 1 else "x0-retry")) + ":sub:3"
	s.journal.opener = {"character_id": ROLE, "encounter_id": c.encounter_id, "checkpoint_id": checkpoint_id,
		"actor": s.actor, "nav": s.nav, "hp": s.journal.hp, "water": s.water, "terrain": s.terrain,
		"picked_sources": s.journal.picked_sources.duplicate(), "room_gold": s.journal.room_gold, "picked_gold": 0,
		"rooms": s.rooms, "cooldowns": {}, "motion": {}, "tick": 0}


static func _first_clear(s: Dictionary, room: Dictionary, defs) -> void:
	var run: Run = actor_copy(defs, s.actor)
	var won := ROLE + ":" + FIRST + ":1"
	run.wave_kills = 10
	run.kills_total = 10
	for i in 10:
		var key := "%s:%d:0" % [FIRST, i]
		Rewards.hunt(run, {"is_boss": false, "is_elite": false}, s.journal.hunt)
		s.journal.picked_sources["%s:%d:hunt" % [FIRST, i]] = true
		if i < 2:
			s.journal.picked_sources[key] = true
			run.gold += 1
		else:
			s.journal.ground[key] = {"pos": center(room.spawn_cells[i % room.spawn_cells.size()]),
				"kind": "gold", "val": 1, "room_id": FIRST}
	s.journal.picked_gold = 2
	var before_feed := run.gold
	run.cult.gu_feed_due = run.gu_upkeep_cost()
	if run.settle_gu_upkeep():
		Run.FEEDING.bump_battle_serial(run.cult)
	var paid := Rewards.settle(run, {"room": room, "encounter_id": won, "trail": [],
		"hp": s.journal.hp, "gold_before": s.journal.room_gold, "picked_gold": s.journal.picked_gold,
		"hunt": s.journal.hunt, "upkeep": before_feed - run.gold})
	s.actor = run.snapshot()
	s.combat.cleared_nests[FIRST] = won
	s.combat.merge({"status": "won", "room_id": FIRST, "nest_id": FIRST, "encounter_id": won}, true)
	s.combat.resolved_ids[won] = "won"
	s.journal.events[won + ":won"] = true
	s.journal.hp = paid.value.hp
	s.journal.settlement = paid.value.settlement


static func _frame(s: Dictionary, w: Dictionary, stage: String) -> Dictionary:
	var progress: Dictionary = s.rooms
	var depth: int = progress.trail.size() + 1
	var active: bool = s.combat.status == "active"
	var frame := {"revision": progress.revision, "depth": depth, "choices": [], "interactable_gate_id": "",
		"waypoint": {}, "alive": s.combat.entities.size(), "left": s.combat.get("spawn", {}).get("left", 0),
		"enemies": s.combat.entities, "settlement": s.journal.get("settlement", {}), "services": []}
	for id in w.groups[depth] if progress.picked == "" else [progress.picked]:
		var r: Dictionary = w.rooms[id]
		frame.choices.append({"gate_id": r.gate_id, "site": "D3", "short": {FIRST: "妖兽蛊窟", RELIC: "宝匣", MINE: "元矿"}[id],
			"quota": 10 if id == FIRST else 11, "source": {FIRST: "猎兽拾元石", RELIC: "开宝匣取蛊材", MINE: "寻矿脉采元石"}[id],
			"locked": active})
		if not active and s.nav.pos == center(r.outside):
			frame.interactable_gate_id = r.gate_id
	if not active:
		frame.waypoint = {"well": cell(14, 3), "camp": cell(14, 3), "fork": cell(14, 12)}.get(stage,
			cell(14, 25) if depth == 2 else cell(14, 12))
	return frame


static func sample(stage: String, defs = null) -> Dictionary:
	if stage not in STAGES:
		return {}
	if defs == null:
		defs = Catalog.new()
		if not defs.load_all():
			return {}
	var w := world()
	var s := _base(defs, 2)
	s.meta.start_arena_id = "qingmao"
	s.journal.picked_sources = {}
	s.journal.ground = {}
	s.journal.hunt = Rewards.empty_hunt()
	s.journal.room_gold = s.actor.gold
	s.journal.picked_gold = 0
	var rev: int = [0, 0, 1, 1, 2, 2, 3, 4, 4, 5][STAGES.find(stage)]
	s.rooms = _progress(rev)
	s.journal.serial = rev
	if stage == "outside":
		s.nav.pos = center(w.rooms[FIRST].outside)
	if rev >= 1:
		s.journal.commands["x0-first"] = true
		s.nav.pos = center(w.rooms[FIRST].inside)
	if rev == 1:
		_opening(s, w.rooms[FIRST], 1, defs)
		if stage == "gap": # 首批已清，增援钟停在 0，奖励仍未结算。
			s.combat.entities = []
	if rev >= 2:
		_first_clear(s, w.rooms[FIRST], defs)
	if stage in ["mine_outside", "retry_outside"]:
		s.nav.pos = center(w.rooms[MINE].outside)
	if rev >= 3:
		s.journal.hunt = Rewards.empty_hunt()
		s.actor.wave_kills = 0
		s.journal.room_gold = s.actor.gold
		s.journal.picked_gold = 0
		s.journal.commands["x0-mine"] = true
		if rev >= 4:
			s.journal.commands["x0-retreat"] = true
			s.combat.resolved_ids[ROLE + ":" + MINE + ":1"] = "retreat"
			s.combat.merge({"status": "retreat", "room_id": MINE, "nest_id": MINE, "encounter_id": ROLE + ":" + MINE + ":1"}, true)
			s.journal.events[ROLE + ":" + MINE + ":1:retreat"] = true
		if stage == "camp":
			s.nav.pos = center(cell(5, 3))
		if stage == "retry":
			s.journal.commands["x0-retry"] = true
		if stage in ["mine", "retry"]:
			s.nav.pos = center(w.rooms[MINE].inside)
			_opening(s, w.rooms[MINE], s.rooms.attempts[MINE], defs)
	var result := s.duplicate()
	result.save = s
	result.world = w
	result.route = route()
	result.frame = _frame(s, w, stage)
	return _readonly(result)


# 只复用 X0 房形核验脚点，按真实路线的房次和波次结算。没有前面各战的完整记录，
# 此状态仅供服务和界面测试，不能写入 A5 或作为实际入场证据。
static func service_room(id: String, defs = null, seed_value := 0, arena_id := "qingmao") -> Dictionary:
	if defs == null:
		defs = Catalog.new()
		if not defs.load_all():
			return {}
	var entries := Route.build(defs, seed_value, arena_id)
	var index := entries.find_custom(func(entry): return entry.id == id)
	if index < 0 or not Rewards.preview(entries[index], "standard").get("safe", false):
		return {}
	var base := sample("well", defs)
	var room: Dictionary = base.world.rooms[FIRST].merged(entries[index], true)
	room.gate_id = id + ":gate"
	room.service_cell = room.inside
	room.spawn_cells = []
	var progress := RM.initial_state()
	for entry in entries:
		if entry.depth >= room.depth:
			break
		if entry.slot == 0:
			progress.trail.append(entry.id)
	var run: Run
	if seed_value == 0 and arena_id == "qingmao":
		run = actor_copy(defs, sample("fork", defs).actor)
	else:
		run = Run.new(defs, TEMPLATE.char_id, TEMPLATE.weapon_id, arena_id, seed_value, "standard")
		run.game_mode = "growth"
		run.awakening_pending = false
	run.wave = Route.quota(room, run.difficulty_id).wave
	var paid := Rewards.settle(run, {"room": room, "encounter_id": "", "trail": progress.trail,
		"hp": 1, "gold_before": run.gold, "picked_gold": 0, "upkeep": 0})
	if not paid.ok:
		return {}
	progress.trail.append(id)
	for visited in progress.trail:
		progress.attempts[visited] = 1
	progress.revision = 2 * room.depth
	var key := "%s:%d:%d" % [room.layout, room.gate.x, room.gate.y]
	var map: Dictionary = base.world.merged({"seed": seed_value, "start_arena_id": arena_id,
		"rooms": {id: room}, "groups": {room.depth: [id]}, "gate_by_cell": {key: room.gate_id}}, true)
	var journal: Dictionary = base.journal.merged({"hp": paid.value.hp, "settlement": paid.value.settlement,
		"room_gold": paid.value.settlement.gold_before, "serial": progress.revision}, true)
	return _readonly({"meta": base.meta.merged({"seed": seed_value, "start_arena_id": arena_id}, true),
		"world": map, "nav": base.nav.merged({"pos": center(room.inside)}, true),
		"terrain": base.terrain, "water": base.water, "combat": base.combat,
		"rooms": progress, "journal": journal, "actor": run.snapshot()})
