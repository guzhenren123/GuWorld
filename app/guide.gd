extends RefCounted

const Foes = preload("res://rules/combat/foes.gd")
const Desk = preload("res://app/desk.gd")
const Save = preload("res://adapters/save.gd")
const PATH := "user://discoveries.v1"
var seen := {}
var opened := false
var index := 0
var page := 0

func read(path := PATH) -> void:
	var data: Variant = Save.read_data(path)
	if data is Dictionary:
		for key in data:
			if key is String and data[key] is bool and data[key]:
				seen[key] = true

func observe(run, persist := true) -> void:
	var count := seen.size()
	for item in run.fight.roster.items.values():
		seen["gu/"+item.kind] = true
	for foe in run.fight.enemies:
		seen["enemy/"+foe.kind] = true
	if run.phase == "camp":
		seen["recipe/moon_merge"] = true
	if seen.size() > count and persist:
		Save.write_data(seen,PATH)

func _entries(catalog) -> Array:
	var rows := []
	for spec in catalog.entries.values():
		rows.append({"key":"gu/"+spec.id,"name":spec.name,"label":"%d 转   /   %s" % [spec.rank,spec.origin],
			"stats":catalog.ability(spec),"detail":spec.note,"source":spec.source,
			"cost":"每日口粮    %s ×%d" % [catalog.offers[spec.food].name,spec.daily]})
	for spec in catalog.recipes.values():
		rows.append({"key":"recipe/"+spec.id,"name":spec.name,"label":"蛊方    /    营地合炼",
			"stats":"%s ×1   +   %s ×%d" % [catalog.entries[spec.main].name,catalog.entries[spec.support].name,spec.count],
			"detail":spec.note,"source":spec.source,"cost":"基础费用 %d 石，成功率 %d%%" % [spec.price,spec.chance]})
	var notes := {"wolf":"靠近后以扇面撕咬。看见扇面就退步出拳。","leaper":"锁定一条直线后扑击。横移，趁它停顿时反击。","crown":"折线扑击三段，每段重新锁定方向。转折和末端都留有反击时间。"}
	for key in Foes.STATS:
		var spec: Dictionary = Foes.STATS[key]
		rows.append({"key":"enemy/"+key,"name":spec.name,"label":"敌情    /    狼潮",
			"stats":"生命 %d   ·   单次伤害 %d   ·   攻击距离 %d" % [spec.hp,spec.damage,spec.distance],
			"detail":notes[key],"source":"卷一第135、163、168节，战斗参数为改编" if key == "crown" else "游戏改编",
			"cost":"前摇 %.2f 秒   ·   末段破绽 %.2f 秒" % [spec.windup/60.0,spec.rest/60.0]})
	return rows

func select(catalog,delta: int) -> void:
	index = posmod(index+delta,catalog.entries.size()+catalog.recipes.size()+Foes.STATS.size())
	page = floori(index/10.0)

func _icon(entry: Dictionary) -> String:
	return "cauldron" if entry.key == "recipe/moon_merge" else entry.key.get_slice("/",1)

func render(ui) -> void:
	ui.shade()
	var rows := _entries(ui.catalog)
	var entry: Dictionary = rows[index]
	ui.block(105,55,1070,690,Desk.PANEL,Desk.LINE)
	ui.txt(147,88,"蛊谱与敌情",30,Desk.INK)
	ui.txt(435,102,"只记录发现，不继承战斗属性。",16,Desk.MUTED)
	ui.button(1001,89,130,43,"F2   返回","guide")
	for i in range(page*10,mini(rows.size(),page*10+10)):
		var label: String = rows[i].name
		var discovered := seen.has(rows[i].key)
		ui.button(147,162+49*(i%10),239,42,label,"entry:"+str(i),i == index)
		ui.token(_icon(rows[i]),174,183+49*(i%10),35)
		if discovered:
			ui.art.diamond(ui,Vector2(361,183+49*(i%10)),6,Desk.GOLD,true)
	ui.block(417,162,714,484,Desk.BG)
	var key := _icon(entry)
	if ui.art.has(key):
		var frame := Rect2(908,185,198,194)
		ui.block(908,185,198,194,Desk.DARK,Desk.LINE)
		ui.art.filigree(ui,frame.grow(-4),Desk.BRONZE)
		ui.token(key,1007,282,165)
	ui.txt(458,202,entry.label,17,Desk.MINT)
	ui.txt(456,251,entry.name,38,Desk.INK,-1,HORIZONTAL_ALIGNMENT_LEFT,ui.title_face)
	ui.txt(458,335,entry.stats,18,Desk.GOLD)
	ui.txt(458,389,entry.cost,17,Desk.INK)
	ui.rule(458,442,626)
	ui.draw_multiline_string(ui.body,Vector2(458,496),entry.detail,HORIZONTAL_ALIGNMENT_LEFT,620,16,-1,Desk.INK)
	ui.txt(458,581,"依据    "+entry.source,15,Desk.MUTED)
	ui.button(147,672,110,40,"←   上一条","previous")
	ui.button(276,672,110,40,"下一条   →","next")
	ui.txt(458,679,"金色标记表示已在本机发现。数值采用饱足时的基础值。",15,Desk.MUTED)
