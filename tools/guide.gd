extends SceneTree

const Catalog = preload("res://rules/catalog.gd")
const Foes = preload("res://rules/combat/foes.gd")

func _initialize() -> void:
	var catalog := Catalog.new()
	if not catalog.load_content():
		push_error("定义、来源、引用或配方可达性校验失败")
		quit(1)
		return
	var lines := PackedStringArray(["# 青茅山图鉴","",
		"由 tools/guide.gd 根据项目内容表生成。章回指向设计依据，战斗数值、掉落和商贸定价采用原型方案。","",
		"## 蛊虫",""])
	for row in catalog.entries.values():
		lines.append("### %s（%d 转）" % [row.name,row.rank])
		lines.append("")
		lines.append(catalog.ability(row))
		lines.append("")
		lines.append("%s。每日吃 %d 份%s。%s" % [row.origin,row.daily,catalog.offers[row.food].name,row.note])
		lines.append("")
		lines.append("依据为%s。" % row.source)
		lines.append("")
	lines.append("## 蛊方")
	lines.append("")
	for recipe in catalog.recipes.values():
		lines.append("**%s**  消耗%s一只、%s %d 只和 %d 块元石，基础成功率 %d%%。" % [
			recipe.name,catalog.entries[recipe.main].name,catalog.entries[recipe.support].name,recipe.count,recipe.price,recipe.chance])
		lines.append("")
		lines.append("依据为%s。%s" % [recipe.source,recipe.note])
		lines.append("")
	lines.append("## 商队整包报价")
	lines.append("")
	lines.append("|物品|每包份数或只数|元石|依据|")
	lines.append("|---|---:|---:|---|")
	for spec in catalog.offers.values():
		lines.append("|%s|%d|%d|%s|" % [spec.name,spec.bundle,spec.price,spec.source])
	lines.append("")
	lines.append("## 敌情")
	lines.append("")
	lines.append("|名称|生命|单击伤害|前摇秒数|末段破绽秒数|")
	lines.append("|---|---:|---:|---:|---:|")
	for foe in Foes.STATS.values():
		lines.append("|%s|%d|%d|%.2f|%.2f|" % [foe.name,foe.hp,foe.damage,foe.windup/60.0,foe.rest/60.0])
	lines.append("")
	lines.append("内容版本校验值 `%s`" % catalog.revision)
	var out := FileAccess.open("res://docs/catalog.md",FileAccess.WRITE)
	if not out:
		quit(1)
		return
	out.store_line("\n".join(lines))
	out.close()
	print("Catalog OK, definitions=",catalog.entries.size()," encounters=",catalog.routes.size()*3)
	quit(0)
