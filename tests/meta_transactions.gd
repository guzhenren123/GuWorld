extends SceneTree

const Main = preload("res://app/main.tscn")
const Meta = preload("res://rules/brotato/meta_progress.gd")
const Dungeon = preload("res://rules/dungeon/dungeon_sim.gd")
const Save = preload("res://adapters/save.gd")
const TX = preload("res://rules/brotato/meta_transaction.gd")

var desk
var defs
var meta
var checks := 0
var failures := 0
var prefix := ""
var spath := ""
var dpath := ""
var mpath := ""
var scratch_path := ""
var missing_path := ""


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()


func _block_meta() -> bool:
	return DirAccess.make_dir_absolute(mpath + ".tmp") == OK


func _unblock_meta() -> void:
	DirAccess.remove_absolute(mpath + ".tmp")


func _run() -> void:
	prefix = "user://p0b-%d-" % OS.get_process_id()
	spath = prefix + "survival.v1"
	dpath = prefix + "dungeon.v1"
	mpath = prefix + "meta.v1"
	scratch_path = prefix + "scratch.v1"
	missing_path = prefix + "nonexistent-dir/save.v1"
	desk = Main.instantiate()
	desk.save_path = spath
	desk.dungeon_save_path = dpath
	meta = Meta.new(mpath)
	desk.brotato.meta = meta
	root.add_child(desk)
	desk.set_physics_process(false)
	desk.bgm_player.enabled = false
	desk.combat_audio.enabled = false
	defs = desk.brotato.defs
	await process_frame

	_test_legacy_profile_and_ids()
	_test_dungeon_failures()
	_test_real_entries()
	_test_survival()
	_test_discoveries()
	_test_startup_recovery()

	_unblock_meta()
	for path in [spath, dpath, mpath, scratch_path, scratch_path + ".survival"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	desk.queue_free()
	await process_frame
	print("META_TRANSACTIONS checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _new_dungeon(seed_value: int, character := "character_ri_fang_yuan_proto"):
	var ds = Dungeon.new()
	ds.start_expedition(defs, character, "weapon_ri_moon_blade", "qingmao", "standard", seed_value)
	return ds


func _step(ds, dt := 1.0 / 60.0) -> void:
	ds.step(dt, Vector2.ZERO, false, Vector2.ZERO)


func _finish_dungeon(ds) -> void:
	# Explicit valid final-room fixture. Actual final boss, regular spawns,
	# kill path, pickups and settlement are still executed by the simulation.
	ds.state.chapter = 4
	ds.state.room = 10
	ds.state.arena_id = "hu_immortal"
	ds.state.room_type = "boss_room"
	ds.state.rooms_cleared = 39
	ds.state.battle_serial = 28
	ds.enter_current_room()
	for _i in 250:
		for i in range(ds.sim.enemies.size() - 1, -1, -1):
			ds.sim._damage_enemy(ds.sim.enemies[i], 1e8, false, false)
		ds.sim.invuln_timer = 10.0
		_step(ds, 0.05)
		if ds.campaign_won or ds.player_dead:
			break


func _test_legacy_profile_and_ids() -> void:
	var old: Dictionary = meta._payload()
	old.v = 1
	old.erase("dungeon_stats")
	old.erase("applied_transactions")
	old.stats.runs_played = 7
	old.stats.runs_won = 2
	old.stats.total_kills = 100
	old.stats.cicada_rewinds = 1
	old.achievements["cicada_fate"] = {"at_run": 1}
	old.equipped_title = "逆流之人"
	check(Save.write_data(old, mpath) and meta.load_data(true), "legacy v1 meta reads")
	check(meta.stats.runs_played == 7 and meta.equipped_title == "逆流之人" and meta.applied_transactions.is_empty() and meta.dungeon_stats.runs_played == 0, "legacy stats/title survive and dungeon defaults are separate")
	var a = _new_dungeon(8080)
	var b = _new_dungeon(8080)
	check(a.state.expedition_id != b.state.expedition_id and a.run.rng.state == b.run.rng.state and a.sim.enemies == b.sim.enemies, "same seed new dungeon IDs differ but the gameplay RNG and enemies match")
	var old_save: Dictionary = a.snapshot()
	old_save.v = 1
	old_save.erase("meta_outbox")
	var one = Dungeon.from_snapshot(defs, old_save)
	var two = Dungeon.from_snapshot(defs, old_save)
	check(one != null and two != null and one.state.expedition_id == a.state.expedition_id and one.state.expedition_id == two.state.expedition_id, "v1 dungeon retains stable expedition identity")


func _test_dungeon_failures() -> void:
	var ds = _new_dungeon(707)
	check(ds.save(dpath), "persist a real playing run")
	var before_run := _bytes(dpath)
	var before_meta := _bytes(mpath)
	var old_stats: Dictionary = meta.stats.duplicate(true)
	var old_gold: int = ds.run.gold
	_finish_dungeon(ds)
	check(ds.campaign_won and ds.state.rooms_cleared == 40 and ds.run.meta_bosses_slain > 0 and ds.run.gold > old_gold, "real boss fixture pays local rewards and creates terminal event")
	if not ds.campaign_won:
		return
	var event: Dictionary = ds.meta_outbox.event.duplicate(true)
	check(event.mode == "dungeon" and event.progress == 40 and event.won and event.run_id == ds.state.expedition_id, "terminal event is bound to the real expedition and actual room count")
	var first_bad := func(data: Dictionary, _path: String) -> bool:
		return Save.write_data(data, missing_path)
	check(not ds.save_with_meta(dpath, meta, first_bad), "first outbox write failure")
	check(_bytes(dpath) == before_run and _bytes(mpath) == before_meta and ds.meta_outbox.status == "pending" and ds.state.rooms_cleared == 40, "first failure retains old files and in-memory terminal result")
	check(_block_meta(), "block actual meta tmp write")
	check(not ds.save_with_meta(dpath, meta), "meta write failure after durable outbox")
	var saved: Dictionary = Save.read_data(dpath)
	check(saved.meta_outbox.status == "pending" and saved.meta_outbox.event == event and _bytes(mpath) == before_meta and meta.dungeon_stats.runs_played == 0, "durable pending saved, no precommit meta mutation")
	_unblock_meta()
	var damaged := saved.duplicate(true)
	damaged.v = 99
	check(Save.write_data(damaged, dpath), "simulate corrupt pending file header")
	var damaged_bytes := _bytes(dpath)
	check(not ds.save_with_meta(dpath, meta) and _bytes(dpath) == damaged_bytes and _bytes(mpath) == before_meta, "active F5 never overwrites a recognized damaged pending outbox")
	damaged.v = 1
	check(Dungeon.from_snapshot(defs, damaged) == null, "cannot downgrade pending to legacy history")
	check(Save.write_data(saved, dpath), "restore the test's genuine pending checkpoint")

	# Fresh process-style objects recover; fail exactly the acknowledgement write.
	var recovered = Dungeon.load_saved(defs, dpath)
	var fresh := Meta.new(mpath)
	check(recovered != null and fresh.load_data(true), "load both persisted files after interruption")
	if recovered == null:
		return
	var writes := [0]
	var ack_bad := func(data: Dictionary, path: String) -> bool:
		writes[0] += 1
		return Save.write_data(data, path if writes[0] == 1 else missing_path)
	check(not recovered.save_with_meta(dpath, fresh, ack_bad) and writes[0] == 2, "meta succeeds, actual acknowledgement write fails")
	check(fresh.dungeon_stats.runs_played == 1 and fresh.dungeon_stats.runs_won == 1 and fresh.dungeon_stats.total_rooms_cleared == 40 and fresh.dungeon_stats.total_kills == event.kills and fresh.dungeon_stats.bosses_slain == event.bosses, "exact terminal dungeon facts committed")
	check(fresh.stats == old_stats and fresh.equipped_title == "逆流之人" and fresh.applied_transactions.size() == 1 and not fresh.is_difficulty_unlocked("hard"), "dungeon never impersonates survival clear/unlock")
	var committed := _bytes(mpath)
	check(Save.read_data(dpath).meta_outbox.status == "pending" and recovered.meta_outbox.status == "pending", "ack failure leaves disk and memory pending")
	recovered = Dungeon.load_saved(defs, dpath)
	fresh = Meta.new(mpath)
	check(recovered != null and recovered.save_with_meta(dpath, fresh), "restart repeats only acknowledgement")
	check(_bytes(mpath) == committed and Save.read_data(dpath).meta_outbox.status == "applied" and fresh.dungeon_stats.runs_played == 1, "recovered receipt does not pay twice or rewrite meta")
	var stable := _bytes(dpath)
	for _i in 3:
		var copy = Dungeon.load_saved(defs, dpath)
		check(copy != null and copy.save_with_meta(dpath, Meta.new(mpath)), "repeated applied terminal load/save is safe")
	check(_bytes(mpath) == committed, "repeated terminal display/save does not issue new rewards")
	var spoof: Dictionary = event.duplicate(true)
	spoof.kills += 1
	check(not bool(fresh.apply_transaction(spoof).get("ok", false)) and _bytes(mpath) == committed, "same transaction ID with changed payload is rejected")
	var wrong := Save.read_data(dpath) as Dictionary
	wrong.meta_outbox.event.kills += 1
	check(Dungeon.from_snapshot(defs, wrong) == null, "forged run outbox does not match actual terminal state")
	wrong = Save.read_data(dpath)
	wrong.meta_outbox.status = 999
	check(Dungeon.from_snapshot(defs, wrong) == null, "bad status type safely rejected")
	check(not recovered.save_with_meta(dpath, Meta.new(scratch_path)) and _bytes(dpath) == stable, "an applied terminal cannot be silently reissued to a missing ledger")

	var old_terminal := Save.read_data(dpath) as Dictionary
	old_terminal.v = 1
	old_terminal.erase("meta_outbox")
	var old_ds = Dungeon.from_snapshot(defs, old_terminal)
	check(old_ds != null and old_ds.meta_outbox.status == "legacy" and old_ds.save_with_meta(scratch_path, fresh), "old terminal migrates as history")
	check(_bytes(mpath) == committed and Save.read_data(scratch_path).meta_outbox.status == "legacy", "legacy terminal never doubles old meta")


func _test_real_entries() -> void:
	meta.load_data(true)
	# Create a real committed terminal pending from a different run, then
	# exercise the user's title -> hub -> dungeon launch button.
	var ds = _new_dungeon(900, "character_ri_bai_ning_bing")
	_finish_dungeon(ds)
	if not ds.campaign_won:
		check(false, "second terminal fixture")
		return
	check(ds.save(dpath), "persist pending old dungeon slot (simulated crash)")
	var old_id: String = ds.state.expedition_id
	var before := _bytes(dpath)
	var count: int = meta.dungeon_stats.runs_played
	check(_block_meta(), "block old-outbox recovery")
	desk._act("bt_hub")
	desk._act("hub_launch_dungeon")
	check(desk.hub.active and not desk.dungeon.active and _bytes(dpath) == before, "new launch cannot overwrite an unacknowledged old dungeon slot")
	_unblock_meta()
	# Start with Bai Ning Bing (no cicada) for the real fatal-hit callback.
	desk.brotato.setup_char = 1
	desk._act("hub_launch_dungeon")
	check(desk.dungeon.active and not desk.hub.active and desk.dungeon.dsim.state.expedition_id != old_id and meta.dungeon_stats.runs_played == count + 1, "launch recovers old event once before replacing slot")
	if not desk.dungeon.active:
		return
	var active = desk.dungeon.dsim
	check(_block_meta(), "block terminal UI meta write")
	active.sim.cached_stats["dodge"] = 0
	active.sim.invuln_timer = 0.0
	active.sim._hurt_player(100000, active.sim.player_pos + Vector2.RIGHT * 80, true)
	desk.dungeon.step(desk, desk.brotato)
	check(desk.dungeon.phase == "defeat" and desk.dungeon.save_blocked and active.meta_outbox.status == "pending", "real lethal hit creates pending terminal and blocks progress on meta failure")
	var terminal_bytes := _bytes(dpath)
	var failed_meta := _bytes(mpath)
	desk._act("dg_to_title")
	desk._act("dg_retry")
	desk._act("bt_hub")
	desk._act("load_dungeon")
	check(desk.dungeon.active and desk.dungeon.dsim == active and desk.dungeon.save_blocked and _bytes(mpath) == failed_meta and _bytes(dpath) == terminal_bytes, "retry/exit/mode switch/load cannot discard failed terminal")
	_unblock_meta()
	desk._act("save")
	check(not desk.dungeon.save_blocked and active.meta_outbox.status == "applied" and meta.dungeon_stats.runs_played == count + 2, "F5 retries terminal and acknowledges exactly once")
	var applied_meta := _bytes(mpath)
	for _i in 2:
		desk._act("load_dungeon")
	check(desk.dungeon.active and desk.dungeon.phase == "defeat" and _bytes(mpath) == applied_meta, "repeated terminal F9 reopens without reward")
	desk._act("dg_to_title")
	check(not desk.dungeon.active and desk.brotato.phase == desk.brotato.Phase.NONE, "exit after successful settlement works")


func _start_survival() -> void:
	desk._act("bt_open")
	desk._act("start_run")
	if desk.brotato.phase == desk.brotato.Phase.AWAKEN:
		desk._act("awk_confirm")


func _test_survival() -> void:
	_start_survival()
	var game = desk.brotato
	check(game.phase_tag() == "wave", "real survival start")
	if game.phase_tag() != "wave":
		return
	var a_id: String = game.run.meta_run_id
	var same_seed: int = game.run.rng.seed
	var old_active: Dictionary = Save.read_data(spath)
	old_active.resume_version = 1
	old_active.erase("run_id")
	old_active.erase("meta_outbox")
	check(game.open_save(old_active), "legacy survival wave parses")
	var legacy_id: String = game.run.meta_run_id
	check(game.open_save(old_active) and game.run.meta_run_id == legacy_id, "identical legacy survival snapshot has stable identity")
	game.start_new_run(-1, -1, -1, same_seed)
	if game.phase_tag() == "awaken":
		desk._act("awk_confirm")
	check(game.run.meta_run_id != a_id and game.run.meta_run_id != legacy_id and game.run.rng.seed == same_seed, "same-seed survival new run gets new stable identity")
	var before_wins: int = meta.stats.runs_won
	var before_dungeon: Dictionary = meta.dungeon_stats.duplicate(true)
	check(_block_meta(), "block survival terminal meta write")
	game.run.wave = game.run.max_waves
	game.sim.time_left = 0.0
	game.step_wave(desk)
	check(game.phase_tag() == "victory" and game.save_blocked and game.meta_outbox.status == "pending" and Save.read_data(spath).meta_outbox.status == "pending", "survival terminal uses outbox before meta")
	var before := _bytes(mpath)
	var active = game.run
	desk._act("bt_hub")
	desk._act("retry")
	desk._act("load")
	check(game.run == active and game.phase_tag() == "victory" and _bytes(mpath) == before, "survival terminal cannot be discarded after save failure")
	_unblock_meta()
	desk._act("save")
	check(not game.save_blocked and game.run_meta_settled and meta.stats.runs_won == before_wins + 1 and meta.dungeon_stats == before_dungeon, "survival pays only real survival statistics and ACK")
	var once := _bytes(mpath)
	desk._act("load")
	desk._act("load")
	check(game.phase_tag() == "victory" and _bytes(mpath) == once, "repeated survival end restores receipt without re-award")
	var old_terminal: Dictionary = Save.read_data(spath)
	old_terminal.resume_version = 1
	old_terminal.erase("run_id")
	old_terminal.erase("meta_outbox")
	check(game.open_save(old_terminal) and game.meta_outbox.status == "legacy", "legacy survival terminal is historical")
	check(game.save_run(scratch_path + ".survival") and _bytes(mpath) == once, "legacy survival terminal not re-awarded")
	desk._act("back_title")

	# A second survival terminal: fail first run write then the ACK write.
	_start_survival()
	if game.phase_tag() != "wave":
		check(false, "second survival fixture starts")
		return
	var previous_slot := _bytes(spath)
	var previous_meta := _bytes(mpath)
	var wins: int = meta.stats.runs_won
	game.run.wave = game.run.max_waves
	game.sim.time_left = 0.0
	game.tick(0.05, Vector2.ZERO, false, Vector2.ZERO)
	check(game.phase_tag() == "victory" and game.meta_outbox.status == "pending", "survival terminal queues before the UI save")
	var bad_first := func(data: Dictionary, _path: String) -> bool: return Save.write_data(data, missing_path)
	check(not game.save_run(spath, bad_first) and _bytes(spath) == previous_slot and _bytes(mpath) == previous_meta, "survival first write failure leaves both files intact")
	var writes := [0]
	var bad_ack := func(data: Dictionary, path: String) -> bool:
		writes[0] += 1
		return Save.write_data(data, path if writes[0] == 1 else missing_path)
	check(not game.save_run(spath, bad_ack) and writes[0] == 2 and game.meta_outbox.status == "pending" and Save.read_data(spath).meta_outbox.status == "pending", "survival acknowledgement failure retains durable pending")
	check(meta.stats.runs_won == wins + 1, "survival meta event committed before ACK failure")
	var settled_meta := _bytes(mpath)
	var raw_pending: Dictionary = Save.read_data(spath)
	var invalid_header := raw_pending.duplicate(true)
	invalid_header.resume_version = 99
	check(Save.write_data(invalid_header, spath), "damage survival pending header")
	var bad_bytes := _bytes(spath)
	check(not game.save_run(spath) and _bytes(spath) == bad_bytes and _bytes(mpath) == settled_meta, "survival F5 refuses to erase damaged pending")
	check(Save.write_data(raw_pending, spath), "restore genuine survival pending in fixture")
	# Emulate a process restart without the in-memory pending flag.
	var new_game = game.get_script().new()
	new_game.meta = Meta.new(mpath)
	check(new_game.ensure_loaded() and new_game.load_run(spath), "fresh survival controller recovers ACK")
	check(Save.read_data(spath).meta_outbox.status == "applied" and _bytes(mpath) == settled_meta, "fresh survival restores receipt, no double win")
	check(game.save_run(spath), "stale in-memory pending can acknowledge after another recovery")
	desk._act("back_title")


func _test_discoveries() -> void:
	_start_survival()
	var game = desk.brotato
	if game.phase_tag() != "wave":
		check(false, "discovery fixture starts")
		return
	# Force an actual end-of-wave durable shop/upgrade checkpoint with a
	# known Gu that the current career has never seen.
	var new_id := ""
	for gu in defs.weapons:
		var id: String = str(gu["id"])
		if not meta.codex.gu.has(id) and game.run.add_weapon(id):
			new_id = id
			break
	check(not new_id.is_empty(), "add an unseen Gu into a real available role slot")
	if new_id.is_empty():
		return
	var before: Dictionary = meta.codex.gu.duplicate(true)
	check(_block_meta(), "block discovery metadata write")
	game.sim.time_left = 0.0
	game.step_wave(desk)
	check(game.save_blocked and game.discovery_pending and Save.read_data(spath).discovery_pending and meta.codex.gu == before, "safe-phase codex sync is itself recoverable and fails without in-memory reward")
	_unblock_meta()
	var fresh = game.get_script().new()
	fresh.meta = Meta.new(mpath)
	check(fresh.ensure_loaded() and fresh.recover_pending_save(spath), "recover pending discovery before replacing old slot")
	check(not Save.read_data(spath).discovery_pending and fresh.meta.codex.gu.has(new_id), "discovery acknowledged after durable idempotent merge")
	var stable := _bytes(mpath)
	check(fresh.load_run(spath) and _bytes(mpath) == stable, "reloading acknowledged discovery does not write meta again")
	desk._act("save")
	desk._act("back_title")


func _test_startup_recovery() -> void:
	var ds = _new_dungeon(42, "character_ri_bai_ning_bing")
	ds.sim.cached_stats["dodge"] = 0
	ds.sim._hurt_player(100000, ds.sim.player_pos + Vector2.RIGHT * 80, true)
	_step(ds)
	check(ds.player_dead and ds.save(dpath), "startup fixture stores an actual defeat awaiting meta")
	var before := int(meta.dungeon_stats.runs_played)
	var second = Main.instantiate()
	second.save_path = spath
	second.dungeon_save_path = dpath
	second.brotato.meta = Meta.new(mpath)
	root.add_child(second)
	second.set_physics_process(false)
	second.bgm_player.enabled = false
	second.combat_audio.enabled = false
	check(not second.dungeon.active and not second.brotato.is_active() and second.brotato.meta.dungeon_stats.runs_played == before + 1 and Save.read_data(dpath).meta_outbox.status == "applied", "startup reconciles durable pending without launching a mode")
	var once := _bytes(mpath)
	second._act("load_dungeon")
	check(second.dungeon.active and second.dungeon.phase == "defeat" and _bytes(mpath) == once, "startup-reconciled defeat loads without another payout")
	second.queue_free()
