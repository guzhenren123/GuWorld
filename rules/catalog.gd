extends RefCounted

var entries := {}
var routes := []
var offers := {}
var recipes := {}
var revision := ""

static func _integer(value: Variant, minimum := 1) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= minimum and value <= 1000000 and int(value) == value

func register_all(rows: Variant) -> bool:
	if not rows is Array or rows.is_empty():
		return false
	var pending := {}
	for row in rows:
		if not row is Dictionary:
			return false
		for key in ["id", "name", "role", "food", "origin", "source", "note"]:
			if not row.get(key) is String or row[key].strip_edges().is_empty():
				return false
		if pending.has(row.id) or entries.has(row.id):
			return false
		var fields := ["rank", "daily", "power"]
		if row.role != "body":
			fields.append("cost")
		match row.role:
			"blade":
				fields.append_array(["range", "cooldown"])
			"guard":
				fields.append("cooldown")
			"body", "purify":
				pass
			"support":
				if not row.get("target") is String or not row.get("group") is String or row.group.is_empty():
					return false
				fields.append("limit")
			_:
				return false
		var spec: Dictionary = row.duplicate(true)
		if row.role in ["blade","support"]:
			if not _integer(row.get("pierce"), 0):
				return false
			spec.pierce = int(row.pierce)
		for key in fields:
			if not _integer(row.get(key)):
				return false
			spec[key] = int(row[key])
		pending[row.id] = spec
	var all := entries.merged(pending)
	var limits := {}
	for spec in all.values():
		if spec.role != "support":
			continue
		if not all.has(spec.target) or all[spec.target].role != "blade":
			return false
		if limits.get(spec.group, spec.limit) != spec.limit:
			return false
		limits[spec.group] = spec.limit
	entries.merge(pending)
	return true

func load_content() -> bool:
	var payload := ""
	var files := {}
	for key in ["gu","supplies","recipes","routes"]:
		var raw := FileAccess.get_file_as_string("res://content/%s.json" % key)
		payload += raw.replace("\r","")
		files[key] = JSON.parse_string(raw)
		if not files[key] is Array or files[key].is_empty():
			return false
	var staging: RefCounted = get_script().new()
	if not entries.is_empty() or not staging.register_all(files.gu):
		return false
	if not staging._index(files.supplies, staging.offers, ["price","bundle"]):
		return false
	if not staging._index(files.recipes, staging.recipes, ["price","count","chance"]):
		return false
	staging.routes = files.routes
	if not staging._routes_valid() or not staging._references_valid():
		return false
	routes = staging.routes
	entries = staging.entries
	offers = staging.offers
	recipes = staging.recipes
	revision = payload.sha256_text()
	return true

func _index(rows: Array, target: Dictionary, fields: Array) -> bool:
	for row in rows:
		if not row is Dictionary:
			return false
		for key in ["id","name","source"]:
			if not row.get(key) is String or row[key].strip_edges().is_empty():
				return false
		if target.has(row.id):
			return false
		for key in fields:
			if not _integer(row.get(key)):
				return false
			row[key] = int(row[key])
		target[row.id] = row
	return true

func _routes_valid() -> bool:
	if routes.size() != 12:
		return false
	var seen := {}
	for i in routes.size():
		var row: Variant = routes[i]
		if not row is Array or row.size() != 3:
			return false
		for node in row:
			if not node is Dictionary or not node.get("reward") is Dictionary:
				return false
			for key in ["id","name","source","goal"]:
				if not node.get(key) is String or node[key].strip_edges().is_empty():
					return false
			if seen.has(node.id) or node.goal not in ["hunt","hold","gather","exit"] or (node.goal == "exit") != (i == 11):
				return false
			seen[node.id] = true
			if not _integer(node.get("days")) or not _integer(node.get("risk")) or node.risk > 3:
				return false
			node.days = int(node.days)
			node.risk = int(node.risk)
			for key in node.reward:
				if key not in ["heal","stones"] and not offers.has(key):
					return false
				if not _integer(node.reward[key]):
					return false
				node.reward[key] = int(node.reward[key])
	return true

func _references_valid() -> bool:
	if not entries.has("moonlight") or entries.moonlight.role != "blade" or not recipes.has("moon_merge"):
		return false
	if not offers.has("petals") or not entries.has("little_light") or not offers.has("little_light"):
		return false
	for spec in entries.values():
		if spec.rank > 2 or (spec.role == "purify" and spec.power > spec.cost):
			return false
		if not offers.has(spec.food) or entries.has(spec.food):
			return false
		if offers.has(spec.id) and (offers[spec.id].bundle != 1 or offers[spec.id].name != spec.name):
			return false
	var reachable := {"moonlight":true}
	for key in offers:
		if entries.has(key):
			reachable[key] = true
	for recipe in recipes.values():
		for key in ["main","support","result"]:
			if not recipe.get(key) is String or not entries.has(recipe[key]):
				return false
		if not recipe.get("note") is String or recipe.note.is_empty() or recipe.chance > 100:
			return false
		if entries[recipe.main].role != "blade" or entries[recipe.result].role != "blade":
			return false
		if entries[recipe.support].role != "support" or entries[recipe.support].target != recipe.main:
			return false
	for i in recipes.size():
		for recipe in recipes.values():
			if reachable.has(recipe.main) and reachable.has(recipe.support):
				reachable[recipe.result] = true
	return reachable.size() == entries.size()

func ability(spec: Dictionary) -> String:
	match spec.role:
		"blade":
			return "基础消耗 %d 格   ·   威力 %d   ·   射程 %d   ·   贯穿 %d 次" % [spec.cost,spec.power,spec.range,spec.pierce]
		"support":
			return "%s   ·   +%d 格消耗   ·   +%d 威力   ·   同组上限 %d" % [entries[spec.target].name,spec.cost,spec.power,spec.limit]
		"guard":
			return "基础消耗 %d 格   ·   持续 %.1f 秒   ·   冷却 %.1f 秒" % [spec.cost,spec.power/60.0,spec.cooldown/60.0]
		"purify":
			return "普通真元 %d 格换 %d 格提纯真元   ·   每次用一刻" % [spec.cost,spec.power]
		"body":
			return "日增拳力 %d   ·   已得力量在失去蛊后仍保留" % spec.power
	return ""
