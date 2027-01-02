extends RefCounted


func _image(prefix: String) -> Dictionary:
	var image := {}
	for file in DirAccess.get_files_at(prefix):
		var path := prefix + file
		image[file] = [FileAccess.get_sha256(path), FileAccess.get_modified_time(path)]
	return image


func measure(q, stage: String) -> void:
	var evidence := {}
	var ready := false
	if stage in ["prepare", "readback"]:
		var desk = load("res://app/main.tscn").instantiate()
		desk.save_path = q.prefix + "brotato.v1"
		desk.dungeon_save_path = q.prefix + "dungeon.v1"
		var game = desk.brotato
		game.meta = game.META_PROGRESS.new(q.prefix + "meta.v1")
		q.tree.root.add_child(desk)
		desk.set_physics_process(false)
		desk.bgm_player.enabled = false
		desk.transition.enabled = false
		desk.combat_audio.enabled = false
		await q.tree.process_frame
		if stage == "prepare":
			game.start_new_run(1, 0, 0, 8117)
			if game.phase_tag() == "awaken":
				desk._act("awk_confirm")
			evidence.survival = game.save_run(desk.save_path)
			game.setup_seed = 17
			desk.dungeon.start(game, "qingmao", null)
			evidence.dungeon = desk.dungeon.save_run(desk.dungeon_save_path)
			evidence.meta = game.meta.save()
		else:
			evidence.survival = game.load_run(desk.save_path) and game.run.rng.seed == 8117
			evidence.dungeon = desk.dungeon.load_run(game, desk.dungeon_save_path, null) and desk.dungeon.dsim.run.rng.seed == 17
			evidence.meta = game.meta.load_data(true)
		ready = evidence.survival and evidence.dungeon and evidence.meta
		evidence.files = _image(q.prefix)
		desk.queue_free()
		await q.tree.process_frame
	else:
		var before := _image(q.prefix)
		evidence.before = before
		if not await q.mount("growth-" + stage, false):
			return
		evidence.enter = _image(q.prefix)
		q.key(KEY_ENTER)
		evidence.create = _image(q.prefix)
		var id: String = q.session.state.meta.character_id
		q.key(KEY_F)
		q.key(KEY_F5)
		var saved: Dictionary = q.snapshot()
		evidence.save = _image(q.prefix)
		q.key(KEY_ESCAPE)
		q.key(KEY_H)
		if not await q.mount("growth-" + stage, false):
			return
		q.game._act("growth_resume:" + id)
		ready = q.game.growth.focus == "field" and q.differences(saved).is_empty()
		await q._close()
		evidence.reopen = _image(q.prefix)
		ready = ready and evidence.values().all(func(image): return image == before) \
			and (before.is_empty() if stage == "absent" else before.has_all(["dungeon.v1", "brotato.v1", "meta.v1"]))
	q.record("G1.3-06/" + stage, "A5/X", ready, evidence)
