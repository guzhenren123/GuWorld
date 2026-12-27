extends SceneTree

const Journey = preload("res://rules/run/journey.gd")
const Catalog = preload("res://rules/catalog.gd")
const BATCHES := [[101,"A"],[101,"B"],[901,"B"]]
const BUILDS := {"moon":"月光","wine":"酒虫","body":"肉身"}
var defs := Catalog.new()
var lines := PackedStringArray()
var details := []
var seen := {}

func _initialize() -> void:
	if not defs.load_content():
		quit(1)
		return
	lines.append("# 青茅山战斗回归")
	lines.append("")
	lines.append("版本 %s，规则 %d，Godot 4.8，标准难度。下表来自固定策略自动对局，含提前阵亡。生还率不能代表真人胜率。" % [Journey.BUILD,Journey.RULES_VERSION])
	lines.append("")
	lines.append("对照组使用种子 101–110，复核组使用 901–910。A 仅脱战恢复，B 允许交战缓慢恢复。三种策略从同一开局开始，按 tools/pilot.gd 中的路线和购买策略分化。")
	lines.append("")
	lines.append("种子相同的各组共享刷怪随机流初值。选路不同会改变风险和刷怪间隔。目标为主行程及时撤离或挑战撑过 20 波，击杀头狼为附加战果。")
	for batch in BATCHES:
		if not _read_batch(batch[0],batch[1]):
			push_error("缺少结果、种子重复或版本不一致")
			quit(1)
			return
	lines.append("")
	lines.append("## 指标说明")
	lines.append("")
	lines.append("每组 10 局，时长单位为秒。低血为生命不高于 25 的时长。缺元统计主蛊不可用或扣除玉皮预留后真元不足的时长，含仍在移动或近战的帧。空等只统计缺元时场上有敌人、静止、无冷却且未汲取的帧。购粮与战场汲取按元石计。")
	lines.append("")
	lines.append("低血、缺元、空等、购粮与汲取取全组均值。到二转时点仅统计已达到的局，首领用时仅统计击杀局，余血仅统计遇见头狼的局且包含击杀后的零血。合炼列按实际成功次数与总尝试次数计算。横线表示无样本。")
	lines.append("")
	lines.append("逐局数据见 [回归明细](balance.csv)。路线列按节点编号记录，顺序对应 content/routes.json，挑战以波次代替。内容版本 `%s`。" % defs.revision)
	var report := FileAccess.open("res://docs/balance.md",FileAccess.WRITE)
	var csv := FileAccess.open("res://docs/balance.csv",FileAccess.WRITE)
	if not report or not csv:
		quit(1)
		return
	report.store_line("\n".join(lines))
	report.close()
	csv.store_string("\ufeff")
	csv.store_csv_line(["版本","恢复","模式","构筑","种子","结局","最后场次","死因","总秒数","生命","击杀","首领用时秒","首领余血","低血秒","缺元秒","空等秒","购粮元石","战场汲取元石","二转时点秒","合炼掷点与结果","路线","月刃次数","受普通狼伤害","受扑击狼伤害","受头狼伤害","合炼元石","治疗元石","元石余量","材料余量","拳力","行程日"])
	for row in details:
		csv.store_csv_line(row)
	csv.close()
	print("REPORT OK rows=",details.size())
	quit(0)

func _read_batch(base: int, regen: String) -> bool:
	var path := "user://sim-%d-10-%s-route-waves.jsonl" % [base,regen]
	var file := FileAccess.open(path,FileAccess.READ)
	if not file:
		return false
	var groups := {}
	while not file.eof_reached():
		var line := file.get_line()
		if line.is_empty():
			continue
		var row: Variant = JSON.parse_string(line)
		if not row is Dictionary or row.content != defs.revision or row.build_version != Journey.BUILD or row.rules != Journey.RULES_VERSION:
			return false
		if row.policy != "pilot-v2" or row.difficulty != "standard" or row.regen != regen or row.seed < base or row.seed >= base + 10:
			return false
		if row.mode not in ["route","waves"] or not BUILDS.has(row.build):
			return false
		var key: String = row.mode + row.build
		var identity := "%s-%s-%d" % [regen,key,row.seed]
		if seen.has(identity):
			return false
		seen[identity] = true
		if not groups.has(key):
			groups[key] = []
		row.feed = row.supplies.spent.feed
		groups[key].append(row)
		_detail(row)
	lines.append("")
	lines.append("## %s 组　种子 %d–%d" % [regen,base,base+9])
	lines.append("")
	lines.append("|模式|构筑|生还|击杀头狼|首领用时|首领余血|低血|缺元|空等|购粮|汲取|到二转|合炼成功 / 尝试|")
	lines.append("|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|")
	for mode in ["route","waves"]:
		for build in BUILDS:
			var rows: Array = groups.get(mode+build,[])
			if rows.size() != 10:
				return false
			var wins := 0
			var kills := 0
			var crafted := 0
			var attempts := 0
			for row in rows:
				wins += int(row.result == "survived")
				kills += int(row.boss_seconds != null)
				for event in row.forge:
					attempts += 1
					crafted += int(event.success)
			var cells := PackedStringArray(["行程" if mode == "route" else "挑战",BUILDS[build],str(wins),str(kills)])
			for key in ["boss_seconds","boss_hp","low_seconds","dry_seconds","idle_seconds","feed","absorbed","rank_seconds"]:
				cells.append(_mean(rows,key))
			cells.append("%d / %d" % [crafted,attempts] if attempts else "—")
			lines.append("|"+"|".join(cells)+"|")
	return true

func _mean(rows: Array,key: String) -> String:
	var sum := 0.0
	var count := 0
	for row in rows:
		if row[key] != null:
			sum += row[key]
			count += 1
	return "%.2f" % (sum/count) if count else "—"

func _detail(row: Dictionary) -> void:
	var results := PackedStringArray()
	for attempt in row.forge:
		results.append("%d/%d%s" % [attempt.roll,attempt.proposal.chance,"成功" if attempt.success else "失败"])
	var cells := PackedStringArray()
	for value in [row.build_version,row.regen,row.mode,BUILDS[row.build],row.seed,row.result,row.round,row.cause,
		row.seconds,row.hp,row.kills,row.boss_seconds,row.boss_hp,row.low_seconds,row.dry_seconds,row.idle_seconds,
		row.feed,row.absorbed,row.rank_seconds," ".join(results)," ".join(row.route),row.damage.casts,
		row.damage.wolf,row.damage.leaper,row.damage.crown,row.supplies.spent.forge,row.supplies.spent.heal,
		row.stones,row.supplies.pelts,row.strength,row.supplies.days]:
		cells.append(str(value) if value != null else "")
	details.append(cells)
