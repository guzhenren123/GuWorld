extends RefCounted

const Session = preload("res://rules/growth/integration/session.gd")
const Frame = preload("res://app/growth/integration/frame.gd")
const Field = preload("res://app/growth/field/view.gd")
const Atlas = preload("res://app/growth/atlas/view.gd")
const Panels = preload("res://app/growth/integration/panels.gd")

var save_root := Session.SAVE_ROOT
var session: Session
var active := false
var focus := ""
var field := Field.new()
var model := {}
var atlas := Atlas.new()
var atlas_model := {}
var preview := {}
var characters := []
var page := 0
var template := {}
var seed_value := 0
var book
var warnings := []
var warning_until := 0
var _old_water := {}
var _accept_quit := true
var _aim := {}
var _held := false
var _dash := false
var _control := false
var _skill := false
var _targeting := false
var _tap_start := Vector2.INF
var _field_taps := {}
var _marker_taps := {}
var _touch_down := {}
var _enter_down := false
var _preview_gate_id := ""
var _room_f_down := false
var _retreat := {}
var _fast_context := {}
var result_folded := false
var offers := {}
var offer_focus := ""
var upgrade_folded := false
var upgrade_note := {}
var service_note := {}
var _offer_scope := []
var _offer_key := []
var _offer_version := 0
var _offer_busy := false


func open(desk) -> void:
	var game = desk.brotato
	session = Session.new(game.defs, save_root)
	var listing := session.list_characters()
	if not listing.ok:
		desk.notice("无法读取行旅名册（%s），已保留原档" % listing.code)
		return
	var hero: Dictionary = game.defs.characters[game.setup_char]
	var choices: Array = game._starting_weapons_for(hero)
	template = {"char_id": hero.id, "weapon_id": "" if choices.is_empty() else choices[game.setup_weapon],
			"start_arena_id": desk.hub.setup_dungeon_arena,
			"difficulty_id": game.setup_difficulty, "dao_mode": game.setup_dao_mode}
	seed_value = game.setup_seed
	characters = listing.value.characters
	characters.reverse()
	page = 0
	active = true
	_accept_quit = desk.get_tree().auto_accept_quit
	desk.get_tree().auto_accept_quit = false
	desk.hub.exit()
	game.clear_input()
	desk.help_open = false
	desk.paused = false
	desk.info = ""
	_set_focus(desk, "slots")


func _select(desk, id: String) -> void:
	var reply: Dictionary
	if id.is_empty():
		var number := characters.size() + 1
		while characters.any(func(entry): return entry.character_id == "river-%06d" % number):
			number += 1
		reply = session.create("river-%06d" % number, seed_value, template)
	else:
		reply = session.resume(id)
	if not reply.ok:
		desk.notice("行旅未能启程（%s），请检查存档" % reply.code)
		return
	field = Field.new()
	atlas = Atlas.new()
	_preview_gate_id = ""
	result_folded = false
	_reset_offers()
	_clear_warning()
	_set_focus(desk, "field")


func _set_focus(desk, next: String) -> void:
	focus = next
	if next != "retreat":
		_retreat = {}
	offer_focus = ""
	desk.buttons.clear()
	desk.focus = -1
	desk.touch_controls.reset()
	desk.mouse_blocked = false
	_clear_aim()
	if next != "atlas":
		preview = {}
		_fast_context = {}
		atlas_model = {}
	if next != "book":
		book = null
	if next == "field":
		_present_field(desk)
	elif next == "atlas":
		atlas = Atlas.new()
		_present_atlas(desk)
	desk.queue_redraw()


func _clear_aim() -> void:
	# A release must not reproject an old press onto a different floor.
	_tap_start = Vector2.INF
	_field_taps.clear()
	_marker_taps.clear()
	_aim = {}
	_held = false
	_dash = false
	_control = false
	_skill = false
	_targeting = false


func save(desk, quiet := false) -> bool:
	if session == null or session.state.is_empty():
		return true
	var result := session.save()
	if not result.ok:
		desk.notice("保存未完成（%s），当前行旅已保留，请按 F5 重试" % result.code)
	elif not quiet:
		desk.notice("行旅已保存 · " + session.state.meta.character_id)
	return result.ok


func suspend(desk, persist: bool) -> void:
	_touch_down.clear()
	_enter_down = false
	_room_f_down = false
	_clear_aim()
	if focus == "field":
		_set_focus(desk, "pause")
	elif focus == "retreat":
		_set_focus(desk, "pause")
	if persist:
		save(desk, true)


func _close(desk) -> void:
	desk.get_tree().auto_accept_quit = _accept_quit
	active = false
	_set_focus(desk, "")
	session = null
	_reset_offers()
	_clear_warning()
	model = {}


func leave(desk, to_hub := true) -> bool:
	suspend(desk, false)
	if not save(desk, true):
		return false
	_close(desk)
	if to_hub:
		desk.hub.enter(desk.brotato, desk.combat_audio, true)
	return true


func shutdown(desk) -> void:
	# Direct scene removal bypasses the desktop close request.
	if not save(desk, true):
		push_warning("Growth checkpoint could not be saved before scene unload")
	_close(desk)


func back(desk) -> void:
	match focus:
		"slots":
			leave(desk)
		"atlas":
			_atlas_input(desk, {"action": "back"})
		"field":
			if _targeting:
				_clear_aim()
			else:
				_set_focus(desk, "pause")
		"book":
			_book_action(desk, book.expedition.killer.back_action() if book.study_page == "killer" else "study_close")
		"pause":
			_set_focus(desk, "field")
		"retreat":
			_set_focus(desk, "pause")


func _attempt_context() -> Dictionary:
	var s := session.state
	if not s.has("rooms"):
		return {}
	return {"character_id": s.meta.character_id, "expected_revision": s.rooms.revision,
		"room_id": s.rooms.picked, "encounter_id": s.combat.get("encounter_id", "")}


func _confirm_retreat(desk) -> void:
	if _retreat.is_empty():
		return
	var request := _retreat
	_retreat = {}
	var command := "%s:retreat:%d" % [request.encounter_id, request.expected_revision]
	var previous: Dictionary = session.state.water
	var result := session.dispatch("RM", "retreat", request.merged({"confirmed": true}), command)
	if not result.ok:
		_set_focus(desk, "pause")
		desk.notice("撤出未完成（%s），请重新确认" % result.code)
		return
	_effects(desk, result, previous)
	_set_focus(desk, "field")


func _present_atlas(desk) -> void:
	var frame := Frame.build(session.state, desk.vp_size(), "atlas")
	frame.touch = desk.touch_controls.is_active()
	frame.preview_fast = preview
	frame.room_travel = session.state.has("rooms")
	atlas_model = atlas.present(frame)
	_tap_start = Vector2.INF
	if atlas_model.get("preview", {}).is_empty():
		preview = {}
		_fast_context = {}


func _atlas_input(desk, event: Dictionary) -> void:
	if atlas_model.is_empty():
		_present_atlas(desk)
	var cmd := atlas.intent(event, atlas_model)
	if cmd.get("op") == "close_atlas":
		_set_focus(desk, "field")
		return
	if cmd.get("target") == "A8" and cmd.op in ["mark", "preview_fast", "fast"]:
		if cmd.op == "fast":
			cmd.args.merge(_fast_context)
		var result := session.dispatch("A8", cmd.op, cmd.args)
		if cmd.op == "preview_fast":
			preview = result
			_fast_context = _attempt_context() if result.ok else {}
		if not result.ok:
			desk.notice("只能快行至已踩过且进度允许的其他营地" if cmd.op == "preview_fast" and session.state.has("rooms")
				else "此处暂不可用（%s）" % result.code)
		elif cmd.op == "fast":
			_effects(desk, result, {})
			if not cmd.args.confirmed:
				desk.notice("已抵达" + session.state.world.sites[session.state.nav.site].name)
			_set_focus(desk, "field")
			return
		elif cmd.op == "mark":
			desk.notice("已在舆图上留记")
	_present_atlas(desk)
	desk.queue_redraw()


func _open_book(desk, page_id: String) -> void:
	# An isolated reader borrows the theme/catalog only. No legacy run or save
	# slot is occupied, and inspection cannot change the live combat snapshot.
	book = desk.brotato.get_script().new()
	book.defs = session.defs
	book.catalog = session.defs
	book.th = desk.brotato.th
	book.tut_ui = book.TUTORIAL_UI.new()
	book.comp_ui = book.COMPENDIUM_UI.new()
	book.phase = book.Phase.WAVE
	book.expedition.killer.travel_reader = true
	book.run = session._restore_actor(session.state.actor.snapshot())
	if book.run == null:
		book = null
		return
	book.on_action(page_id)
	_set_focus(desk, "book")


func _book_action(desk, id: String) -> void:
	if id.begins_with("exp_") or id.begins_with("study_") or id.begins_with("weave:") or id.begins_with("soul_"):
		book.on_action(id)
	if not book.has_study_overlay():
		_set_focus(desk, "field")
	desk.queue_redraw()


func _present_field(desk) -> void:
	var s := session.state
	if s.meta.tick >= warning_until:
		_clear_warning()
	# Hold the previous water surface during the wet-line warning. The event
	# and its patch are one rule transaction; only presentation is delayed.
	var shown := s
	if not _old_water.is_empty():
		shown = s.duplicate()
		shown.water = _old_water
	var inspected := {}
	if s.has("rooms"):
		# RM guidance still takes the compatibility key for an open room.
		# The field selection and the visible button retain its room ID.
		var key := _preview_gate_id
		if s.world.rooms.has(key):
			key = Frame.Gates.gate_id(s.world.rooms[key])
		var args := {} if key.is_empty() else {"preview_gate_id": key}
		var reply := session.dispatch("RM", "inspect", args)
		if reply.ok:
			inspected = reply.value
	model = field.present(Frame.build(shown, desk.vp_size(), "field", warnings, inspected, _preview_gate_id))
	_present_offers(model.room)


func _reset_offers() -> void:
	_offer_scope = []
	_offer_key = []
	offers = {}
	offer_focus = ""
	service_note = {}
	upgrade_note = {}
	upgrade_folded = false


func _present_offers(room: Dictionary) -> void:
	if room.is_empty():
		if not offers.is_empty():
			_reset_offers()
		return
	var s := session.state
	var run = s.actor
	var scope := [session.get_instance_id(), room.character_id, s.rooms.trail, s.rooms.picked, s.combat.status, room.service_id]
	if scope != _offer_scope:
		_reset_offers()
		_offer_scope = scope
		_offer_version += 1
	# Session restores a private actor for every query. Neither walking ticks
	# nor the per-step combat actor should rebuild the same list of choices.
	var key := [room.revision, run.level, run.pending_levelups, run.insight_pending_levels, upgrade_folded]
	if not room.service_id.is_empty():
		key.append_array([run.get_instance_id(), run.gold, run.refinement.materials.mortal, run.cult.zhenyuan])
	if key == _offer_key:
		return
	_offer_key = key
	var result := session.dispatch("RM", "service_options", {"room_id": room.service_id})
	offers = Panels.offers(s, room, result.value, _offer_version, upgrade_folded) if result.ok else {}
	if not offers.get("actions", {}).has(offer_focus):
		offer_focus = ""


func _cycle_offer(direction: int, op := "choose_upgrade") -> void:
	var actions: Dictionary = offers.get("actions", {})
	var ids := actions.keys().filter(func(id): return actions[id].op == op)
	if ids.is_empty():
		offer_focus = ""
		return
	var index := ids.find(offer_focus)
	if index < 0:
		index = -1 if direction > 0 else 0
	offer_focus = ids[posmod(index + direction, ids.size())]


func _confirm_offer(desk, action_id: String) -> void:
	if _offer_busy:
		return
	var request: Dictionary = offers.get("actions", {}).get(action_id, {})
	if request.is_empty():
		offer_focus = ""
		desk.notice("选项已失效，请重新确认")
		_present_field(desk)
		return
	# The button carries the displayed identity and option, never a row index.
	# Invalidate all callbacks on return, including a refusal. An explicit retry
	# of the same intent reuses its command ID.
	_offer_busy = true
	var reply := session.dispatch("RM", request.op, request.args, request.command_id)
	_offer_version += 1
	_offer_key = []
	offer_focus = ""
	_present_field(desk)
	_offer_busy = false
	var service: bool = request.op == "service"
	var note := Panels.receipt(reply, service)
	desk.info = ""
	if offers.is_empty() or offers.in_battle or (service and offers.service.is_empty()):
		desk.notice(note.message)
	elif service:
		service_note = note
	else:
		upgrade_note = note
	desk.queue_redraw()


func _preview_gate(desk, key: String) -> void:
	for choice in model.get("room", {}).get("choices", []):
		if key == choice.key:
			_preview_gate_id = key
			_present_field(desk)
			desk.queue_redraw()
			return


func _clear_warning() -> void:
	warnings = []
	warning_until = 0
	_old_water = {}


func _effects(desk, result: Dictionary, previous: Dictionary) -> void:
	if not result.ok:
		return
	if result.value.get("field_gold", 0) > 0:
		desk.notice("拾取元石 +%d" % result.value.field_gold)
	var entered: String = result.value.get("auto_enter_room_id", "")
	if not entered.is_empty():
		# X has already entered and, for a safe room, also settled.
		var room: Dictionary = session.state.world.rooms[entered]
		desk.notice("已走入%s · %s" % [Frame.Dungeon.ROOM_TYPES[room.room_type].name,
			"可选服务，可回访" if result.value.get("safe", false) else "开始交战"])
		_preview_gate_id = ""
		_clear_aim()
		# Keep the movement finger down across a threshold, just like WASD.
		# Aim, buttons and any taps started outside belong to the old scene.
		desk.touch_controls.reset_actions()
	if result.value.has("completed") or result.value.get("retry", false):
		result_folded = false
		_preview_gate_id = ""
	for event in result.events:
		match event.type:
			"terrain.changed":
				if desk.combat_audio.enabled:
					desk.combat_audio._play("hit_stone", -15.0, 1.0, true)
			"water.warning":
				if event.payload.get("kind") == "breach" and previous.get("levels") == session.state.water.levels:
					continue
				if event.payload.get("bell", false):
					if desk.combat_audio.enabled:
						desk.combat_audio._play("hit_bell", -13.0, 1.0, true)
					_old_water = previous
				warnings = [event]
				warning_until = session.state.meta.tick + 24
			"actor.request":
				if event.payload.op == "cicada_rewind":
					_clear_warning()
					_clear_aim()
					desk.touch_controls.reset()
					desk.notice("春秋蝉 · 已回到本战开场，扣除相当于上限两成的当前真元")
			"encounter.finished":
				_clear_aim()
				desk.touch_controls.reset()
				desk.notice({"defeat":"战败 · 退回营地", "won":"已清敌", "retreat":"已撤出战斗"}.get(event.payload.outcome, ""))
			"nav.arrived":
				if event.payload.via not in ["walk", "dig"]:
					_clear_aim()
					desk.touch_controls.reset()


func _interact(desk, request := {}) -> void:
	if focus != "field":
		return
	var s := session.state
	var pos: Dictionary = s.nav.pos
	var located := session.dispatch("A1", "locate", {"pos": pos})
	if not located.ok or not located.value.has("cell"):
		return
	var cell: Dictionary = located.value.cell
	var layout: Dictionary = s.world.layouts[cell.layout]
	var previous: Dictionary = s.water
	for door in layout.exits:
		if door.from == cell and (request.is_empty() or request.get("exit_id") == door.id):
			var crossed := session.dispatch("A8", "cross", {"exit_id": door.id})
			if not crossed.ok:
				desk.notice("追兵未退，无法换层" if s.combat.status == "active" else "出口受阻")
			else:
				# A well or anchor is a walk arrival, but its old aim belongs
				# to another band and must never reach the next combat step.
				_clear_aim()
				desk.touch_controls.reset()
				_effects(desk, crossed, previous)
				_present_field(desk)
			return
	if request.has("exit_id"):
		return
	var room: Dictionary = model.get("room", {})
	var near: String = room.get("interactable_gate_id", "")
	var find: Dictionary = model.get("near_find", {})
	if request.has("find_id") or (request.is_empty() and not find.is_empty()):
		var id: String = request.get("find_id", find.get("find_id", ""))
		var args := {"character_id": request.get("character_id", room.character_id),
			"find_id": id, "expected_revision": request.get("revision", room.revision)}
		# A rewind can restore a resource and its opening inventory while
		# retaining command history. A new interaction needs a new command.
		var command := "%s:search:%d:%s" % [room.character_id, s.journal.serial, id]
		var found := session.dispatch("RM", "search", args, command)
		if found.ok:
			desk.notice(found.value.get("message", "已搜取"))
		elif found.code in ["blocked", "unmet"]:
			desk.notice(found.value.get("reason", "请走近目标再试"))
		elif found.code == "already_claimed":
			desk.notice("此处已搜取")
		else:
			desk.notice("未能搜取（%s），请重试" % found.code)
		_present_field(desk)
		return
	if request.has("gate_id"):
		if request.get("revision") != room.get("revision") or request.get("character_id") != room.get("character_id"):
			return
		if request.has("reason"):
			desk.notice(request.reason)
		else:
			_preview_gate(desk, request.gate_id)
		return
	if request.is_empty() and not near.is_empty():
		desk.notice(room.hint)
		return
	if request.is_empty() and not room.get("lock_reason", "").is_empty():
		desk.notice(room.lock_reason)
		return
	if request.is_empty() and not offers.get("service", {}).get("options", []).is_empty():
		_cycle_offer(1, "service")
		if offer_focus.is_empty():
			desk.notice("暂无可选服务，可直接离开")
		return
	var grid = session.ports.modules.A4.Field.new(s, {})
	var gate: Dictionary = grid.marker("G", pos.band)
	if not gate.is_empty() and (request.is_empty() or request.get("cell") == grid.cell_at(gate)) \
			and grid.xy(gate).distance_to(grid.xy(pos)) <= 1.55 * layout.cell_size:
		var trace := session.dispatch("A2", "trace", {"from": pos, "to": gate})
		if trace.ok and trace.value.clear:
			var turned := session.dispatch("A3", "set_gate", {"mode": "down" if s.water.gate == "west" else "west"})
			_effects(desk, turned, previous)
			_present_field(desk)
			return
	if request.is_empty() and not room.get("detail", {}).get("has_lock", true):
		desk.notice("%s · %s" % [room.detail.name, room.detail.action])
	else:
		desk.notice("请走近物资、出口或手轮" if s.has("rooms") else "请走到出口或手轮旁")


func _pointer(desk, point: Vector2, right := false) -> void:
	var targeting := _targeting
	_targeting = false
	var intent := field.intent({"kind": "aim" if targeting or right else "click", "point": point}, model)
	if intent.is_empty():
		return
	if intent.op == "interact":
		_interact(desk, intent.args)
		return
	var pos: Dictionary = intent.args.pos
	if not targeting and not right:
		var located := session.dispatch("A1", "locate", {"pos": pos})
		if located.ok and located.value.has("cell"):
			var cell: Dictionary = located.value.cell
			var surface := session.dispatch("A2", "query", {"cell": cell})
			if surface.ok and surface.value.destructible:
				var previous: Dictionary = session.state.water
				var dug := session.dispatch("A2", "dig", {"tool": "basic", "cells": [cell]})
				if not dug.ok:
					desk.notice("靠近裂纹，凿开眼前这一格")
				else:
					_effects(desk, dug, previous)
					_present_field(desk)
				return
	_aim = pos
	_control = targeting
	_skill = right
	_held = not targeting and not right


func action(desk, id: String) -> void:
	if focus == "book":
		_book_action(desk, id)
		return
	if id == "growth_back":
		back(desk)
	elif focus == "slots":
		if id == "growth_map_mode":
			session.map_enabled = not session.map_enabled
		elif id == "growth_create":
			_select(desk, "")
		elif id.begins_with("growth_resume:"):
			_select(desk, id.trim_prefix("growth_resume:"))
		elif id in ["growth_prev", "growth_next"]:
			page = clampi(page + (1 if id == "growth_next" else -1), 0, maxi(0, (characters.size() - 1) / Panels.PAGE_SIZE))
	elif focus == "pause":
		if id == "growth_hub":
			leave(desk)
		elif id == "growth_save":
			save(desk)
		elif id == "growth_retreat" and model.room.get("can_retreat", false):
			_retreat = _attempt_context()
			_set_focus(desk, "retreat")
	elif focus == "retreat" and id == "growth_confirm_retreat":
		_confirm_retreat(desk)
	elif focus == "field":
		if id.begins_with("growth_preview:"):
			_preview_gate(desk, id.trim_prefix("growth_preview:"))
			return
		if id.begins_with("growth_choice:"):
			_confirm_offer(desk, id)
			return
		match id:
			"growth_result":
				result_folded = not result_folded
			"growth_finish_hub":
				if model.room.get("chapter_complete", false):
					leave(desk)
			"growth_fold":
				if not offers.is_empty() and not offers.in_battle:
					if offers.upgrades.is_empty():
						upgrade_note = {}
					else:
						upgrade_folded = not upgrade_folded
						_offer_version += 1
						_present_field(desk)
			"growth_atlas":
				if session.map_enabled:
					_set_focus(desk, "atlas")
			"growth_book": _open_book(desk, "exp_inventory")
			"growth_interact": _interact(desk)
			"growth_dash": _dash = true
			"growth_target":
				_targeting = not _targeting
			"growth_swap":
				var swapped := session.swap_control()
				desk.notice("已换上" + swapped.value.name if swapped.ok else "战斗外方可换蛊")


func _key(desk, event: InputEventKey) -> void:
	var k := event.keycode if event.keycode != KEY_NONE else event.physical_keycode
	if k == KEY_ESCAPE:
		back(desk)
	elif focus == "atlas":
		if k == KEY_TAB:
			_atlas_input(desk, {"action": "back" if not preview.is_empty() else "close"})
		else:
			_atlas_input(desk, {"kind": "key", "keycode": k})
	elif k == KEY_TAB and focus != "field":
		for i in desk.buttons.size():
			desk.focus = posmod(desk.focus + (-1 if event.shift_pressed else 1), desk.buttons.size())
			if desk.buttons[desk.focus].get("enabled", true):
				break
	elif k in [KEY_ENTER, KEY_KP_ENTER] and desk.focus >= 0 and desk.focus < desk.buttons.size():
		if desk.buttons[desk.focus].get("enabled", true):
			desk._act(desk.buttons[desk.focus].action)
	elif focus == "book":
		if k in [KEY_Q, KEY_E, KEY_I, KEY_P, KEY_K, KEY_U, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			book.on_key(event)
			if not book.has_study_overlay():
				_set_focus(desk, "field")
	elif focus == "slots":
		if k == KEY_M:
			action(desk, "growth_map_mode")
		elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_N]:
			_select(desk, "")
		elif k >= KEY_1 and k <= KEY_4:
			var index := page * Panels.PAGE_SIZE + k - KEY_1
			if index < characters.size():
				_select(desk, characters[index].character_id)
	elif k == KEY_F5:
		save(desk)
	elif focus == "pause":
		if k == KEY_H:
			leave(desk)
		elif k == KEY_T:
			action(desk, "growth_retreat")
		elif k in [KEY_ENTER, KEY_KP_ENTER]:
			back(desk)
	elif focus == "retreat" and k in [KEY_ENTER, KEY_KP_ENTER]:
		_confirm_retreat(desk)
	elif focus == "field":
		match k:
			KEY_B:
				if not model.result.is_empty():
					action(desk, "growth_result")
			KEY_H:
				if model.room.get("chapter_complete", false) and not result_folded:
					action(desk, "growth_finish_hub")
			KEY_J, KEY_L: _cycle_offer(-1 if k == KEY_J else 1)
			KEY_ENTER, KEY_KP_ENTER:
				if not offer_focus.is_empty():
					desk._act(offer_focus)
			KEY_G:
				if not offers.get("upgrades", []).is_empty() or not upgrade_note.is_empty():
					action(desk, "growth_fold")
			KEY_1, KEY_2, KEY_3:
				var choices: Array = model.get("room", {}).get("choices", [])
				if k - KEY_1 < choices.size():
					_preview_gate(desk, choices[k - KEY_1].key)
			KEY_TAB: action(desk, "growth_atlas")
			KEY_F:
				# Holding F must not bounce across a well or repeat a search.
				if not _room_f_down:
					_room_f_down = not model.get("room", {}).is_empty()
					_interact(desk)
			KEY_SPACE, KEY_SHIFT: _dash = true
			KEY_R: action(desk, "growth_swap")
			KEY_Q:
				_targeting = true
				_pointer(desk, desk.get_local_mouse_position())
			KEY_I: _open_book(desk, "exp_inventory")
			KEY_P: _open_book(desk, "shop_stats")
			KEY_U: _open_book(desk, "exp_cultivation")
			KEY_K: _open_book(desk, "exp_killer")


func _field_touch(desk, event: InputEvent) -> bool:
	var touch = desk.touch_controls
	if event is InputEventScreenDrag:
		if _field_taps.has(event.index) and event.position.distance_to(_field_taps[event.index]) > touch.JOYSTICK_DEADZONE:
			_field_taps.erase(event.index)
		return touch.handle_event(event, desk, desk.brotato)
	if event.canceled:
		touch.reset()
		_clear_aim()
		return true
	if not event.pressed:
		var start: Vector2 = _field_taps.get(event.index, Vector2.INF)
		var marker: Dictionary = _marker_taps.get(event.index, {})
		_field_taps.erase(event.index)
		_marker_taps.erase(event.index)
		var button: String = touch.button_touches.get(event.index, "")
		var consumed: bool = touch.handle_event(event, desk, desk.brotato)
		if start.distance_to(event.position) <= touch.JOYSTICK_DEADZONE:
			if not button.is_empty():
				var hit := _field_button(desk, event.position)
				if hit.get("action") == button and hit.get("enabled", true):
					desk._act(button)
			elif not marker.is_empty():
				if marker == field.intent({"kind": "interact", "point": event.position}, model).get("args", {}):
					_interact(desk, marker)
			else:
				_pointer(desk, event.position)
			_held = false
			return true
		return consumed
	var hit := _field_button(desk, event.position)
	if not hit.is_empty():
		touch.button_touches[event.index] = hit.action
		if hit.get("enabled", true):
			if hit.action.begins_with("growth_choice:") or hit.action == "growth_finish_hub":
				# A purchase, upgrade or departure needs a release on the same
				# displayed intent. A drag, canceled touch or new offer cancels it.
				_field_taps[event.index] = event.position
			else:
				desk._act(hit.action)
		return true
	if _targeting:
		_field_taps[event.index] = event.position
		return true
	if touch.is_active() and touch.move_touch_id == -1 \
			and event.position.distance_to(Panels.stick_center(desk)) <= touch.JOYSTICK_RADIUS:
		return touch.handle_event(event, desk, desk.brotato)
	# Holding a door or well must neither steer the player off the tile nor
	# aim a weapon. Bind the original target until release, including revision.
	var request := field.intent({"kind": "interact", "point": event.position}, model)
	if request.get("op") == "interact":
		_marker_taps[event.index] = request.args
		_field_taps[event.index] = event.position
		return true
	if not touch.handle_event(event, desk, desk.brotato):
		return false
	if focus == "field" and (event.index == touch.aim_touch_id or event.index == touch.move_touch_id):
		# A short tap can chip rock on either side. A drag belongs to the
		# joystick or aiming finger, and must not also dig on release.
		_field_taps[event.index] = event.position
	return true


func _field_button(desk, point: Vector2) -> Dictionary:
	# TouchControls scans from the front. The last painted button must win
	# over the disabled panel underneath, exactly as on mouse press.
	var hits: Array = desk.buttons.duplicate()
	hits.reverse()
	return desk.touch_controls._find_button(hits, point, desk.brotato)


func input(desk, event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	desk.queue_redraw()
	if event is InputEventKey:
		if session.state.has("rooms") and (event.keycode in [KEY_ENTER, KEY_KP_ENTER]
				or event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]):
			if event.pressed and _enter_down:
				return
			_enter_down = event.pressed
		if event.pressed and not event.echo:
			_key(desk, event)
		elif not event.pressed and (event.keycode == KEY_F or event.physical_keycode == KEY_F):
			_room_f_down = false
		return
	if event is InputEventMouseMotion:
		desk.pointer = event.position
		desk.focus = -1
		return
	if event is InputEventScreenTouch:
		if event.canceled or not event.pressed:
			if not _touch_down.erase(event.index):
				return
		elif event.double_tap or _touch_down.has(event.index):
			return
		else:
			_touch_down[event.index] = true
	if focus == "field" and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		if _field_touch(desk, event):
			return
	if event is InputEventScreenDrag:
		if event.index == 0 and event.position.distance_to(_tap_start) > 10.0:
			_tap_start = Vector2.INF
		return
	if not (event is InputEventMouseButton or event is InputEventScreenTouch):
		return
	var mouse := event is InputEventMouseButton
	if mouse and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_held = false
	if not mouse and not event.pressed:
		if event.index == 0:
			var start := _tap_start
			_tap_start = Vector2.INF
			if not event.canceled and event.position.distance_to(start) <= 10.0:
				_click(desk, event.position, MOUSE_BUTTON_LEFT, false)
		return
	if not event.pressed or event.canceled or (not mouse and event.index != 0) \
			or (event.double_click if mouse else event.double_tap):
		return
	if not mouse:
		_tap_start = event.position
		return
	_click(desk, event.position, event.button_index, true)


func _click(desk, point: Vector2, button: int, mouse: bool) -> void:
	if focus == "atlas":
		_atlas_input(desk, {"kind": "click" if mouse else "tap", "point": point, "button_index": button})
	elif button == MOUSE_BUTTON_RIGHT:
		if focus != "field" or _targeting:
			back(desk)
		else:
			_pointer(desk, point, true)
	elif button == MOUSE_BUTTON_LEFT:
		for i in range(desk.buttons.size() - 1, -1, -1):
			var entry: Dictionary = desk.buttons[i]
			if desk.brotato.ui_hit_contains(entry, point):
				if entry.get("enabled", true):
					desk._act(entry.action)
				return
		if focus == "field":
			_pointer(desk, point)


func step(desk) -> void:
	if focus != "field":
		return
	var move := Vector2(
			int(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - int(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
			int(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - int(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
	var touch = desk.touch_controls
	if not touch.move_vec.is_zero_approx():
		move = touch.move_vec
	if _aim.is_empty() and (_held or touch.aim_held):
		var point: Vector2 = touch.aim_pos if touch.aim_held else desk.get_local_mouse_position()
		_aim = field.intent({"kind": "aim", "point": point}, model).get("args", {}).get("pos", {})
	var previous: Dictionary = session.state.water
	var reply := session.step(move, _aim, _dash, _control, _skill)
	if not reply.ok and _control:
		desk.notice("未能催蛊 · 请检查目标、距离、真元和冷却")
		reply = session.step(move, {}, _dash)
	_aim = {}
	_dash = false
	_control = false
	_skill = false
	if not reply.ok:
		suspend(desk, false)
		desk.notice("行旅暂停（%s），进度已保留" % reply.code)
		return
	_effects(desk, reply, previous)
	if reply.patch.has("rooms") or reply.value.get("rewound", false):
		_present_field(desk)


func draw(desk) -> void:
	desk.buttons.clear()
	match focus:
		"slots":
			Panels.slots(desk, self)
		"atlas":
			var touch: bool = desk.touch_controls.is_active()
			if atlas_model.get("viewport") != desk.vp_size() or atlas_model.get("touch") != touch:
				_present_atlas(desk)
			atlas.draw(desk, atlas_model, _tap_start if touch else desk.pointer,
				_tap_start.is_finite() if touch else Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
		"field", "pause", "retreat", "book":
			_present_field(desk)
			var hero: Dictionary = session.state.actor.char_def
			var form: Dictionary = desk.brotato.heroes.current(hero)
			var facing: Vector2 = session.state.journal.motion.get("facing_dir", Vector2.RIGHT)
			field.draw(desk, model, {"sprite": form.key + "_idle", "icon": hero.icon, "left": facing.x < 0})
			match focus:
				"field": Panels.hud(desk, self)
				"pause": Panels.pause(desk, self)
				"retreat": Panels.retreat(desk, self)
				"book": Panels.study(desk, self)
