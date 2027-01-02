extends RefCounted

const Dungeon = preload("res://rules/dungeon/dungeon_state.gd")
const RoomSpawn = preload("res://rules/growth/combat/room_spawn.gd")
const CombatField = preload("res://rules/growth/combat/field.gd")
const Ports = preload("res://rules/growth/integration/ports.gd")
const Gates = preload("res://rules/growth/rooms/gates.gd")
const Guidance = preload("res://rules/growth/rooms/guidance.gd")
const Grid = preload("res://rules/growth/travel/grid.gd")
const Finds = preload("res://rules/growth/world/finds.gd")

# A6 needs the authored surface for occlusion. A7 may only see cells that A8
# recorded for this character, even if the other end of a road is a public camp.
static func build(state: Dictionary, vp: Vector2, focus: String, warnings := [],
		inspected := {}, preview_gate_id := "") -> Dictionary:
	var nav: Dictionary = state.nav
	var seen: Dictionary = nav.seen
	var atlas := focus == "atlas"
	var world: Dictionary = state.world
	var camps: Array = world.camps
	if atlas and state.has("rooms"):
		camps = camps.filter(func(id): return seen.get(Grid.cell_key(world.sites[id].cell)) == true)
	var terrain: Dictionary = state.terrain
	var water: Dictionary = state.water
	var frame := {
		"viewport": [vp.x, vp.y], "focus": focus, "character_id": state.meta.character_id,
		"time": float(state.meta.tick) / 60.0, "nav": nav,
		"sites": {}, "links": [], "camps": camps,
		"terrain_view": {"revision": terrain.revision, "layouts": {}, "edits": {}, "bridges": {}},
		"water_view": {"gate": "", "cells": {}, "warnings": []},
		"actors": [], "hints": [],
	}
	for site in world.sites:
		if site in camps or site == nav.site or seen.get(site) == true:
			frame.sites[site] = world.sites[site]
	for link in world.links:
		if seen.get(link.id) == true and seen.get(link.a) == true and seen.get(link.b) == true:
			frame.links.append(link)
	if atlas:
		_crop(frame, state, terrain, water, seen)
		frame.hints.append({"kind": "rumor", "text": "井沿的月兰落下去，过了几息才听得水声。"})
	else:
		frame.terrain_view.layouts = world.layouts
		frame.terrain_view.edits = terrain.edits
		frame.terrain_view.bridges = terrain.bridges
		frame.water_view.gate = water.gate
		for event in warnings:
			# Gate warnings can cover both local cells and distant reservoirs.
			# Only projected cell keys have a wet line in the field.
			if event is Dictionary and event.get("payload", {}).has("wet_line"):
				var local: Dictionary = event.duplicate()
				local.payload = event.payload.duplicate()
				local.payload.wet_line = event.payload.wet_line.filter(func(key): return key is Dictionary or str(key).contains(":"))
				frame.water_view.warnings.append(local)
			else:
				frame.water_view.warnings.append(event)
		# Only the local scene sees the canal mechanisms. Keep downstream
		# destinations and pressure out of both the field and the atlas.
		var flow: Dictionary = water.get("flow", {})
		frame.water_view.wheel = nav.site == "D4" and flow.get("wheel", water.gate == "west")
		frame.water_view.tracks = nav.site == "D4" and flow.get("tracks", water.gate == "down")
		if not inspected.is_empty():
			_rooms(frame, state, inspected, preview_gate_id, vp)
			_loot(frame, state, vp)
		if state.combat.status == "active":
			_battle(frame, state)
	for key in water.levels:
		if not key.contains(":") or (atlas and seen.get(key) != true):
			continue
		var depth := float(water.levels[key])
		var frozen := int(water.ice.get(key, 0)) > 0
		frame.water_view.cells[key] = {"wet": depth > 0, "depth": depth, "frozen": frozen,
				"charged": not frozen and depth > 0 and water.charge.has(key)}
	return frame


static func _loot(frame: Dictionary, state: Dictionary, vp: Vector2) -> void:
	frame.loot = []
	var pos: Dictionary = state.nav.pos
	var radius := vp.length()
	for point in state.world.get("finds", {}).values():
		if not Finds.visible(state, point) or not Finds.near(pos, point.pos, radius):
			continue
		frame.loot.append(point)
	if state.combat.status == "active":
		for drop in state.combat.drops:
			frame.loot.append({"pos": drop.pos, "id": drop.id, "kind": drop.kind})
	else:
		var ground: Dictionary = state.journal.get("ground", {})
		for key in ground:
			var drop: Dictionary = ground[key]
			if Finds.near(pos, drop.pos, radius):
				frame.loot.append({"pos": drop.pos, "id": key, "kind": drop.kind})


static func _room_number(depth: int) -> String:
	return "第%s房" % ("〇一二三四五六七八九十"[depth] if depth in range(1, 11) else str(depth))


static func _offer(state: Dictionary, r: Dictionary, choice: Dictionary, line: String) -> Dictionary:
	var locked := Gates.has_lock(r)
	var gate := Gates.gate_id(r) if locked else ""
	var risk := "可回访" if r.room_type in Dungeon.SAFE_POOL else "%d 敌" % choice.quota
	if choice.get("has_boss", false):
		risk = "首领＋%d 随从" % choice.quota
	elif choice.get("elites", 0) > 0:
		risk += "（含%d精英）" % choice.elites
	var arena: String = r.get("arena_id", state.meta.get("start_arena_id", ""))
	if state.actor is Object:
		arena = state.actor.defs.arenas_by_id.get(arena, {}).get("name", arena)
	return {"room_id": r.id, "gate_id": gate, "has_lock": locked, "key": gate if locked else r.id,
		"text": line, "arena": arena, "name": Dungeon.ROOM_TYPES[r.room_type].name, "room_type": r.room_type,
		"risk": risk, "reward": choice.source, "action": "径直走入" if locked else "走入区域自动入场"}


static func _result(state: Dictionary, room: Dictionary) -> Dictionary:
	var progress: Dictionary = state.rooms
	var retry: bool = room.retry
	if not retry and (progress.trail.is_empty() or not progress.picked.is_empty()):
		return {}
	var id: String = progress.picked if retry else progress.trail.back()
	var r: Dictionary = state.world.rooms[id]
	var attempt: int = progress.attempts.get(id, 0)
	var result := {"room_id": id, "attempt": attempt, "name": Dungeon.ROOM_TYPES[r.room_type].name,
		"depth": r.depth, "outcome": state.combat.status if retry else "won", "lines": []}
	if retry:
		var action := "再从原门走入" if Gates.has_lock(r) else "重新走入原区域"
		result.lines = ["保留分支、经验与已拾物，原地掉落已失去。", "%s，开始第 %d 次挑战。" % [action, attempt + 1]]
		return result
	var bill: Dictionary = state.journal.get("settlement", {})
	if bill.get("room_id") != id or bill.get("safe", false) or bill.get("economy") != 2 \
			or bill.get("encounter_id") != Gates.encounter_id(state, id, attempt):
		return {}
	var left := 0
	for drop in state.journal.get("ground", {}).values():
		if drop.room_id == id and drop.kind == "gold":
			left += drop.val
	result.rows = [
		["击杀经验 +%d" % bill.xp, "凡材 +%d" % bill.net_mortal, "灵材 +%d" % bill.net_spirit],
		["战中拾取 %d" % bill.picked_gold, "喂养 −%d" % bill.upkeep, "元石净变 %+d" % bill.net_gold]]
	if left > 0:
		result.rows.append(["地上还有 %d 元石，走近可拾取" % left])
	if bill.get("upkeep_due", 0) > 0:
		result.rows.append(["欠饲 %d 元石" % bill.upkeep_due])
	for row in result.rows:
		result.lines.append("　".join(row))
	return result


# Only these labels and the next turn leave the inspection. In particular,
# the route, room interiors, spawn candidates and checkpoints stay out of A7.
static func _rooms(frame: Dictionary, state: Dictionary, inspected: Dictionary, preview: String, vp: Vector2) -> void:
	var active: bool = state.combat.status == "active"
	var room := {"character_id": frame.character_id, "revision": inspected.revision, "choices": [],
		"interactable_gate_id": "", "lock_reason": "", "focused_room_id": "",
		"completed": inspected.get("completed", state.rooms.trail.size()), "depth": inspected.depth,
		"chapter_complete": inspected.get("chapter_complete", false), "retry": inspected.get("retry", false),
		"can_retreat": inspected.get("can_retreat", false), "detail": {},
		"waypoint": {}, "hint": "" if active else inspected.get("hint", ""), "focused_gate_id": "",
		"service_id": "", "service_name": ""}
	frame.room = room
	var layout: Dictionary = state.world.layouts[state.world.sites[state.nav.site].layout]
	var pos: Dictionary = state.nav.pos
	var foot := Vector2i(floori((pos.x - layout.origin[0]) / layout.cell_size),
		floori((pos.y - layout.origin[1]) / layout.cell_size))
	# Revisit a previously selected facility by walking back into its footprint.
	if not active:
		for id in state.rooms.trail:
			var place: Dictionary = state.world.rooms.get(id, {})
			if place.get("room_type", "") in Dungeon.SAFE_POOL and Gates.contains(place, {"layout": layout.id, "x": foot.x, "y": foot.y}):
				room.service_id = id
				room.service_name = Dungeon.ROOM_TYPES[place.room_type].name
				break
	var choices := {}
	var lines: Array = inspected.get("lines", [])
	var focused: String = inspected.interactable_gate_id if preview.is_empty() else preview
	for i in inspected.choices.size():
		var choice: Dictionary = inspected.choices[i]
		var id: String = choice.get("room_id", str(choice.get("gate_id", "")).trim_suffix(":gate"))
		var r: Dictionary = state.world.rooms.get(id, {})
		if r.is_empty():
			continue
		choices[id] = choice
		if active or choice.get("locked", false):
			continue
		var offer := _offer(state, r, choice, lines[i] if i < lines.size() else choice.short)
		room.choices.append(offer)
		if offer.has_lock and offer.gate_id == inspected.interactable_gate_id:
			room.interactable_gate_id = offer.gate_id
			offer.action = Guidance.gate_action(r)
		if room.detail.is_empty() or focused in [id, Gates.gate_id(r)]:
			room.detail = offer
			room.focused_gate_id = offer.gate_id
			room.focused_room_id = id
	_gates(frame, state, choices, layout, foot, vp)
	if active:
		return
	frame.result = _result(state, room)
	var turn: Dictionary = inspected.waypoint
	if turn.get("layout") == layout.id and Vector2i(turn.x, turn.y) != foot:
		room.waypoint = Grid.center(state.world, turn)
	if not room.lock_reason.is_empty():
		room.hint = room.lock_reason
	elif room.choices.size() == 2 and room.hint == "\n".join(lines):
		room.hint = _room_number(inspected.depth) + " · 走入任一房门即可选路"


# Only local floor cells are tinted. Neither the compatibility gate nor an
# enclosing rectangle participates in rendering, pointing or movement.
static func _area(frame: Dictionary, state: Dictionary, r: Dictionary, foot: Vector2i, span: Vector2) -> void:
	var mode := Gates.status(state, Gates.gate_id(r))
	var label: String = Dungeon.ROOM_TYPES[r.room_type].short
	match mode:
		"cleared": label += " · 已清"
		"active": label += " · 交战中"
		"locked": label = "尚未轮到 · 可通行" if r.depth > state.rooms.trail.size() + 1 else "未选 · 可通行"
		_: label += " · 走入重试" if frame.room.retry else " · 走入开场"
	var entries := Gates.entries(r)
	var cells := {}
	for cell in Gates.area_cells(r):
		var delta := (Vector2(cell.x, cell.y) - Vector2(foot)).abs()
		if delta.x <= span.x and delta.y <= span.y:
			cells[Grid.cell_key(cell)] = cell in entries
	if not cells.is_empty():
		frame.areas.append({"room_id": r.id, "mode": mode, "focused": r.id == frame.room.focused_room_id,
			"label": label, "cells": cells})


static func _gates(frame: Dictionary, state: Dictionary, choices: Dictionary,
		layout: Dictionary, foot: Vector2i, vp: Vector2) -> void:
	var gates := {}
	frame.terrain_view.gates = gates
	frame.areas = []
	var room: Dictionary = frame.room
	var progress: Dictionary = state.rooms
	for r in state.world.rooms.values():
		if r.layout != layout.id:
			continue
		if not Gates.has_lock(r):
			_area(frame, state, r, foot, vp / layout.cell_size)
			continue
		var delta: Vector2 = (Vector2(r.gate.x, r.gate.y) - Vector2(foot)).abs() * layout.cell_size
		if delta.x > vp.x or delta.y > vp.y:
			continue
		var choice: Dictionary = choices.get(r.id, {})
		var key := Gates.gate_id(r)
		var surface := Gates.surface(state, key)
		var reason := ""
		if surface.gate_state == "locked":
			if r.depth > progress.trail.size() + 1:
				reason = "尚未开放 · 请先清" + _room_number(r.depth - 1)
			else:
				reason = "本房已选另一扇门，此门封闭"
		elif surface.gate_state == "active":
			reason = "战斗中 · 清敌后开门"
		elif choice.get("locked", false):
			reason = choice.get("lock_reason", "此门暂未开放")
		if not reason.is_empty() and foot in [Vector2i(r.outside.x, r.outside.y), Vector2i(r.inside.x, r.inside.y)]:
			room.lock_reason = reason
		var gate := {"gate_id": key, "open": surface.walkable, "near": room.interactable_gate_id == key,
			"inward": Vector2(r.gate.x - r.outside.x, r.gate.y - r.outside.y),
			"reason": reason, "label": choice.get("short", ""), "portal": ""}
		if not choice.is_empty():
			gate.portal = Dungeon.ROOM_TYPES[r.room_type].portal_tex
		gates[Grid.cell_key(r.gate)] = gate


static func _battle(frame: Dictionary, state: Dictionary) -> void:
	var combat: Dictionary = state.combat
	var arena_id: String = state.meta.get("start_arena_id", combat.get("region_id", ""))
	if combat.get("boss", false):
		arena_id = combat.get("region_id", arena_id)
	var arena: Dictionary = state.actor.defs.arenas_by_id.get(arena_id, {}) if state.actor is Object else {}
	var names: Array[String] = []
	var alive := 0
	var boss := {}
	var spawn: Dictionary = combat.get("spawn", {})
	if spawn.get("boss_defeated", false):
		boss = {"name": arena.get("boss", "首领"), "hp": 0, "max_hp": spawn.boss_hp, "defeated": true}
	for enemy in combat.entities:
		if enemy.get("hp", 1) <= 0:
			continue
		alive += 1 # spawn_t is a warning on a live unit, not a queued spawn.
		var icon: String = enemy.get("icon", "")
		var label: String = enemy.get("name", "")
		if enemy.get("is_boss", false):
			icon = arena.get("boss_icon", icon)
			label = arena.get("boss", label)
			boss = {"name": label, "hp": enemy.hp, "max_hp": enemy.max_hp, "defeated": false}
		elif icon.is_empty() or label.is_empty():
			for entry in arena.get("enemies", []):
				if entry.icon == icon or entry.name == label \
						or (icon.is_empty() and label.is_empty() and entry.kind == enemy.get("kind")):
					icon = entry.icon
					label = entry.name
					break
		if not label.is_empty() and label not in names:
			names.append(label)
		frame.actors.append({"id": enemy.get("id", "enemy:%s" % enemy.get("uid", "")), "pos": enemy.pos,
			"boss": enemy.get("is_boss", false), "elite": enemy.get("is_elite", false),
			"health": clampf(enemy.get("hp", 1) / maxf(1, enemy.get("max_hp", 1)), 0, 1),
			"kind": "enemy", "name": label, "icon": icon, "spawning": enemy.get("spawn_t", 0.0) > 0})
	var ports: Ports
	var field: CombatField
	for shot in combat.projectiles:
		var bullet := {"id": shot.id, "pos": shot.pos, "kind": "projectile", "hostile": shot.get("hostile", false)}
		if bullet.hostile and shot.get("vel") is Vector2 and shot.get("left", 0) > 0:
			if field == null:
				ports = Ports.new()
				ports.modules = {"A2": preload("res://rules/growth/terrain/port.gd"),
					"A3": preload("res://rules/growth/water/port.gd")}
				field = CombatField.new(state, ports.services(state))
			var travel: Vector2 = shot.vel * minf(0.45, shot.left)
			var end := {"band": shot.pos.band, "x": shot.pos.x + travel.x, "y": shot.pos.y + travel.y}
			bullet.target = field.segment(shot.pos, end).get("to", {})
		frame.actors.append(bullet)
	var left := 0
	var text := "在场 %d" % alive
	if combat.has("spawn"):
		# R4 includes scheduled reinforcements, with elites already in the quota.
		left = RoomSpawn.remaining(combat) - combat.entities.size()
		text += " · 待出 %d" % left
		if alive == 0 and left > 0:
			text += "　增援将至"
	var cicada := ""
	if not boss.is_empty():
		boss.icon = arena.get("boss_icon", "")
	var rewound: bool = combat.get("rewound", false)
	var ready: bool = not combat.get("checkpoint", {}).is_empty() and not rewound
	if ready or rewound or (state.actor is Object and "cicada" in state.actor.char_def.get("mechanisms", [])):
		var used: int = state.actor.cicada_uses if state.actor is Object else state.actor.get("cicada_uses", 0)
		var status := "本战已回溯" if rewound else "致命时自动回溯" if ready else "本战不可用"
		cicada = "春秋蝉 · %s · 行旅余 %d 次" % [status, maxi(0, 2 - used)]
	frame.battle = {"alive": alive, "left": left, "text": text, "names": " · ".join(names),
		"boss": boss, "waiting": spawn.get("waiting", false), "cicada": cicada, "ready": ready}
	if state.has("rooms"):
		var hunt: Dictionary = state.journal.get("hunt", {})
		frame.battle.loot = "击杀经验 +%d　拾取元石 +%d" % [hunt.get("xp", 0), state.journal.picked_gold]
		if hunt.get("mortal", 0) > 0 or hunt.get("spirit", 0) > 0:
			frame.battle.materials = "凡材 +%d　灵材 +%d" % [hunt.mortal, hunt.spirit]
	if state.has("rooms") and not state.rooms.picked.is_empty():
		var current: Dictionary = state.world.rooms[state.rooms.picked]
		frame.battle.title = "%s · %s · 第 %d 次挑战" % [_room_number(current.depth),
			Dungeon.ROOM_TYPES[current.room_type].name, state.rooms.attempts[current.id]]


static func _crop(frame: Dictionary, state: Dictionary, terrain: Dictionary, water: Dictionary, seen: Dictionary) -> void:
	var view: Dictionary = frame.terrain_view
	var layouts: Dictionary = state.world.layouts
	var doors: Dictionary = state.world.get("gate_by_cell", {})
	for id in layouts:
		var source: Dictionary = layouts[id]
		var rows := []
		var found := false
		for y in source.rows.size():
			var row: String = source.rows[y]
			var known := " ".repeat(row.length())
			for x in row.length():
				var key := "%s:%d:%d" % [id, x, y]
				if seen.get(key) != true:
					continue
				found = true
				known[x] = row[x]
				if state.has("rooms") and doors.has(key):
					# A7 sees the surveyed surface and a short note, never a
					# room ID, candidate, reward, spawn point or target.
					var surface := Gates.surface(state, doors[key])
					known[x] = surface.material
					if not view.has("notes"):
						view.notes = {}
					view.notes[key] = {"cleared": "已清 · 可通行", "active": "交战封门",
						"candidate": "可直接走入"}.get(surface.gate_state, "封闭的房门")
				if row[x] == "G":
					frame.water_view.gate = water.gate
				if terrain.edits.has(key):
					view.edits[key] = terrain.edits[key]
				if terrain.bridges.has(key):
					view.bridges[key] = terrain.bridges[key]
			rows.append(known)
		if not found:
			continue
		var exits := []
		for door in source.exits:
			var cell: Dictionary = door.from
			if seen.get("%s:%d:%d" % [id, cell.x, cell.y]) == true and seen.get(door.dest) == true:
				exits.append({"from": cell, "dest": door.dest})
		view.layouts[id] = {"id": id, "band": source.band, "cell_size": source.cell_size,
				"origin": source.origin, "rows": rows, "exits": exits}
