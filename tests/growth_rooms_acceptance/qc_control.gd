extends RefCounted

# Controlled cases only. A4.hit's own fixed lightning amounts, with the player
# and the last enemy in the SAME request. No hp, motion, spawn or progress edits.
const Fights = preload("res://tests/growth_rooms_acceptance/qc_combat.gd")
const Recovery = preload("res://tests/growth_rooms_acceptance/qc_retries.gd")
const E = preload("res://tests/growth_rooms_acceptance/expected.gd")


static func _hazard(q, targets: Array, mutual := false) -> bool:
	var game = q.ctrl.session
	var prev: Dictionary = q.state()
	q.before = prev
	var tx: Dictionary = game._begin(prev, "qc:lightning:%d" % (prev.journal.serial + 1))
	var hit: Dictionary = game._apply(tx, "A4", "hit", {"kind": "lightning", "entity_ids": targets})
	if not q.check(hit.ok, "A4 natural scale lightning " + hit.code + " " + str(targets)):
		return false
	if mutual:
		var post: Dictionary = tx.next
		q.mutual_ledger = post.merged({"journal": post.journal.duplicate(true)}, true)
		var c: Dictionary = post.combat
		var values := {"tick": post.meta.tick, "ids": targets, "before_hp": [prev.journal.hp, prev.combat.entities[0].hp],
			"after_hp": post.journal.hp, "combat_hp": c.hp, "player_dead": c.arena.get("player_dead"),
			"alive": c.entities.size(), "left": c.spawn.left, "boss_defeated": c.spawn.boss_defeated,
			"status": c.status, "completed": post.rooms.trail.size(), "transaction": tx.id}
		q.record("Q07 单个 A4.hit 同帧命中末敌与玩家 / 提交前", "末敌1→0; HP≤0; 仍9/10", values)
		if not q.stamp("precommit-mutual", post) or not q.check(prev.combat.entities.size() == 1
				and prev.journal.hp > 0 and prev.combat.spawn.left == 0 and post.meta.tick == prev.meta.tick
				and c.status == "active" and c.entities.is_empty() and c.spawn.left == 0 and c.spawn.boss_defeated
				and post.journal.hp <= 0 and c.hp <= 0 and c.arena.player_dead and post.rooms == prev.rooms
				and post.rooms.trail.size() == 9, "both actually lethal before one commit"):
			return false
	var result: Dictionary = game._commit(tx, hit.value)
	if not q.check(result.ok, "hazard commit " + result.code):
		return false
	if mutual:
		q.ctrl._effects(q.desk, result, prev.water)
		var view: Dictionary = q.present()
		var s: Dictionary = q.state()
		var id: String = s.combat.encounter_id
		q.record("Q07 同帧 / 提交后", "不胜; 9/10; 有蝉复原否则战败",
			[s.combat.status, s.combat.rewound, view.completed, view.chapter_complete, view.hint, s.combat.resolved_ids.get(id)])
		return q.check(view.completed == 9 and not view.chapter_complete and "10/10" not in view.hint
			and s.rooms.trail == prev.rooms.trail and s.rooms.picked == q.room and E.feed_count(s) == E.feed_count(prev)
			and not s.journal.events.has(id + ":won") and s.combat.resolved_ids.get(id) != "won"
			and s.journal.get("settlement", {}).get("room_id") != q.room, "death wins arbitration")
	return true


static func stage(q) -> bool:
	var start: Dictionary = q.state()
	var seen := {}
	for n in 1500:
		var c: Dictionary = q.state().combat
		if c.status != "active":
			return Fights.won(q, start, seen)
		if not Fights.observe(q, start, seen):
			return false
		if c.entities.is_empty():
			if not q.step([]):
				return false
		elif not _hazard(q, c.entities.map(func(e): return e.id)):
			return false
	return q.check(false, "controlled encounter limit")


static func wound(q) -> bool:
	var old: Dictionary = q.state()
	var actual := []
	for i in 16:
		for j in 120:
			if q.state().journal.motion.get("invuln_timer", 0.0) <= 0:
				break
			if not q.step([]):
				return false
		var s: Dictionary = q.state()
		if not q.check(s.rooms == old.rooms and s.journal.hp > 0 and s.actor.cicada_uses == old.actor.cicada_uses,
				"wound only outside combat"):
			return false
		if s.journal.hp <= 3:
			q.record("Q07 受控准备 / 脱战环境雷击，逐帧等受伤保护结束", "1～3 气血步行过门", actual)
			return true
		if not _hazard(q, [s.meta.character_id]):
			return false
		actual.append([s.journal.hp, q.state().journal.hp])
	return q.check(false, "no mutual death preparation")


static func _not_yet(q, alive: int, pending: int, down: bool, stage_name: String) -> bool:
	var s: Dictionary = q.state()
	var view: Dictionary = q.present()
	var screen: Dictionary = q.ctrl.model.battle
	var c: Dictionary = s.combat
	var text: String = screen.get("text", "")
	q.record("Q07 " + stage_name, "在场%d, 待出%d, 9/10" % [alive, pending],
		[text, screen.get("boss"), view.completed, view.chapter_complete, c.elapsed])
	return q.check(view.completed == 9 and not view.chapter_complete and "10/10" not in view.hint
		and q.ctrl.model.result.is_empty() and view.choices.is_empty() and c.status == "active"
		and screen.get("alive") == alive and screen.left == pending and screen.boss.defeated == down
		and (screen.boss.hp == 0 if down else screen.boss.hp > 0) and c.spawn.boss_defeated == down
		and c.entities.size() == alive and c.spawn.left == pending and not c.resolved_ids.has(c.encounter_id)
		and not s.journal.events.has(c.encounter_id + ":won") and (alive > 0 or "增援将至" in text),
		"no early victory " + stage_name) and q.stamp(stage_name)


static func _focus(q, opening: Dictionary, seen: Dictionary, boss: bool, leave_one_hit := false) -> bool:
	for i in 96:
		var c: Dictionary = q.state().combat
		if c.status != "active":
			return q.check(not leave_one_hit and c.status == "won", "target operation still valid")
		if not Fights.observe(q, opening, seen):
			return false
		var targets: Array = c.entities.filter(func(e): return e.is_boss == boss)
		if targets.is_empty():
			return q.check(not leave_one_hit, "required final target")
		if leave_one_hit and targets.size() == 1 and targets[0].hp <= 29.0 and targets[0].get("phase_transition_t", 0.0) <= 0.0:
			return true
		if not _hazard(q, targets.map(func(e): return e.id)):
			return false
	return q.check(false, "controlled focus exhausted")


static func _order(q, boss_first: bool, mutual: bool) -> bool:
	var opening: Dictionary = q.state()
	var seen := {}
	if boss_first:
		if not _focus(q, opening, seen, true) or not _not_yet(q, 4, 1, true, "boss-first"):
			return false
	if not _focus(q, opening, seen, false) or not _not_yet(q, int(not boss_first), 1, boss_first, "four-escorts-down"):
		return false
	for i in 240:
		if q.state().combat.spawn.left == 0:
			break
		if not Fights.observe(q, opening, seen) or not q.step([]):
			return false
	var spawn: Dictionary = q.state().combat
	if not q.check(spawn.elapsed >= 1.8 - 1e-8 and spawn.elapsed < 1.8 + 1.0/60 + 1e-8
			and spawn.entities.any(func(e): return e.spawn_index == 5 and not e.is_boss),
			"distinct fifth escort no earlier than 1.8 s: " + str(spawn.elapsed)) \
			or not _not_yet(q, 1 if boss_first else 2, 0, boss_first, "fifth-escort"):
		return false
	if not boss_first:
		if not _focus(q, opening, seen, false) or not _not_yet(q, 1, 0, false, "boss-alone"):
			return false
	if not _focus(q, opening, seen, not boss_first, mutual):
		return false
	if not mutual:
		return Fights.won(q, opening, seen)
	var last: Dictionary = q.state()
	if not q.check(seen.size() == 6 and last.combat.entities.size() == 1 and last.combat.spawn.left == 0,
			"distinct all six including pending reinforcement") or not q.stamp("before-mutual") \
			or not _hazard(q, [last.combat.entities[0].id, last.meta.character_id], true):
		return false
	if boss_first:
		return Recovery.rewind(q, opening, last)
	# The last hunt is legitimate even on failure. Failure itself must not
	# publish any ground drop, clear receipt or feeding. Check the accepted
	# post-hit ledger saved before arbitration against the return to camp.
	return Recovery.retry(q, opening, q.mutual_ledger, "defeat", "mutual", last.nav.last_camp)


static func boss(q) -> bool:
	var first: bool = q.chapter_seed == 0
	var old: Dictionary = q.state()
	if not q.check((not old.combat.checkpoint.is_empty()) == first, "eligible / ineligible for cicada") \
			or not _order(q, first, true):
		return false
	if not q.check(q.state().combat.status == "active" and q.state().rooms.attempts[q.room] == (1 if first else 2)
			and q.state().combat.rewound == first, "reopened exact boss room"):
		return false
	return _order(q, first, false)
