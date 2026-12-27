extends RefCounted

const Desk = preload("res://app/desk.gd")
const INK = Desk.INK
const MUTED = Desk.MUTED
const MINT = Desk.MINT
const GOLD = Desk.GOLD
const RED = Desk.RED
const LINE = Desk.LINE
const PANEL = Desk.PANEL
const PAGE := 5
var tab := 0
var page := 0
var selected := []
var steady := false
var proposal := {}

func enter(run) -> void:
	tab = 0
	page = 0
	steady = false
	_reset_ids(run)

func _reset_ids(run) -> void:
	var recipe: Dictionary = run.catalog.recipes.moon_merge
	selected = run.fight.roster.ids(recipe.support).slice(0,recipe.count)
	proposal.clear()

func _preview(run) -> Dictionary:
	return run.forge.preview("moon_merge",[run.fight.roster.main] + selected,steady)

func _pager(ui,count: int) -> void:
	if count <= PAGE:
		return
	if page > 0:
		ui.button(440,220,75,35,"上一页","page:-1",false,MINT,14)
	if (page+1)*PAGE < count:
		ui.button(528,220,75,35,"下一页","page:1",false,MINT,14)

func _food(ui,run) -> void:
	var bag = run.supplies
	var roster = run.fight.roster
	ui.block(56,201,611,506)
	ui.txt(80,221,"所养蛊虫   /   %d 只" % roster.items.size(),20,INK)
	_pager(ui,roster.items.size())
	var rows: Array = roster.items.values().slice(page*PAGE,(page+1)*PAGE)
	for i in rows.size():
		var item: Dictionary = rows[i]
		var spec: Dictionary = run.catalog.entries[item.kind]
		var y := 272 + 60*i
		ui.rule(80,y,561)
		ui.token(item.kind,102,y+29,43)
		ui.txt(134,y+20,"#%d   %s" % [item.uid,spec.name],16,INK)
		ui.txt(304,y+20,"%s ×%d / 日" % [run.catalog.offers[spec.food].name,spec.daily],15,MUTED)
		ui.right(422,y+20,218,ui.condition(item),16,MINT if item.hunger == 0 and not item.injured else RED)
	ui.txt(80,579,"先入手的先吃，同种蛊分别扣粮。缺一天虚弱，两天休眠。",15,MUTED)
	ui.button(80,625,174,49,"补喂缺粮蛊","camp:feed")
	ui.button(266,625,174,49,"修复一只  ·  1 石","camp:repair")
	ui.button(452,625,188,49,"E  辅助 "+("开" if roster.assisted else "关"),"camp:support")
	ui.block(685,201,539,506)
	ui.txt(709,221,"行囊与商队",20,INK)
	ui.right(929,225,269,"迄今购粮 %d 元石" % bag.spent.feed,15,GOLD)
	var demand: Dictionary = bag.daily()
	for i in bag.stock.size():
		var key: String = bag.stock.keys()[i]
		var spec: Dictionary = run.catalog.offers[key]
		var y: int = 272 + i*72
		var need: int = demand.get(key,0)
		ui.rule(709,y,489)
		ui.token(key,732,y+34,44)
		ui.txt(763,y+25,"%s   %d" % [spec.name,bag.stock[key]],16,INK)
		ui.txt(874,y+25,"每日 %d" % need,15,RED if bag.stock[key] < need else MUTED)
		ui.button(970,y+12,228,46,"买 %d 份   ·   %d 石" % [spec.bundle,spec.price],"buy:"+key,false,GOLD)
	var missing: String = ui.food_label(run.catalog,run.care_log)
	ui.txt(709,580,"累计断供   "+missing if missing else "至今没有断供",15,RED if missing else MINT)
	ui.txt(709,625,"青竹酒按份计，一坛四份。",15,MUTED)
	ui.txt(709,655,"补喂消耗一日份，不额外增长拳力。",15,MUTED)

func _train(ui,run) -> void:
	var f = run.fight
	var sea = f.aperture
	var bag = run.supplies
	ui.block(56,201,611,506)
	ui.txt(80,221,"空窍    /    丙等  ·  四成四",20,INK)
	ui.txt(80,272,"元海 %d / 440    ·    其中提纯 %d    ·    拳力 +%d" % [sea.current,sea.refined,f.strength],16,MINT)
	ui.meter(80,318,560,10,sea.current/440.0,MINT)
	if sea.refined > 0:
		ui.block(80,318,560*sea.refined/440.0,10,Desk.BLUE)
	var train_label := "已达本版上限"
	if sea.stage < sea.TRAIN_COSTS.size():
		train_label = "冲至%s   ·   %d 格 + %d 石" % [sea.STAGES[sea.stage+1],sea.quote(sea.TRAIN_COSTS[sea.stage]),sea.TRAIN_PRICES[sea.stage]]
	ui.button(80,360,360,48,train_label,"camp:train")
	ui.right(448,373,192,"本营已冲 %d 次" % bag.training,15,MUTED)
	ui.txt(80,427,"每营两次，额外冲关须全用提纯真元。进阶清除提纯标记。",15,MUTED)
	ui.button(80,479,268,46,"酒虫提纯   ·   余 %d 刻" % (bag.PURIFY_LIMIT-bag.purifications),"camp:purify")
	ui.button(363,479,277,46,"回元 200 格   ·   1 石","camp:restore")
	ui.button(80,543,268,46,"疗伤 25 点   ·   1 石","camp:heal")
	ui.button(363,543,277,46,"G   预留玉皮 "+("开" if f.reserve else "关"),"camp:reserve")
	ui.button(80,620,268,46,"8 兽材换 1 石","camp:trade")
	ui.token("pelts",390,641,43)
	ui.txt(429,632,"兽材库存    %d" % bag.pelts,16,GOLD)
	ui.block(685,201,539,506)
	ui.txt(709,221,"购蛊    /    成交即入行囊",20,INK)
	var notes := {"little_light":"同组一次增幅，多余可合炼","liquor":"提纯真元，不直接升阶","white_boar":"每日喂饱永久增加 2 点拳力","jade_skin":"短时减伤 75%，可预留真元"}
	var sale := []
	for key in run.catalog.offers:
		if run.catalog.entries.has(key):
			sale.append(key)
	if page > 0:
		ui.button(1019,216,80,37,"上一页","page:-1",false,Desk.MINT,14)
	if (page+1)*4 < sale.size():
		ui.button(1116,216,80,37,"下一页","page:1",false,Desk.MINT,14)
	var visible := sale.slice(page*4,page*4+4)
	for i in visible.size():
		var key: String = visible[i]
		var y := 271 + 99*i
		var offer: Dictionary = run.catalog.offers[key]
		ui.rule(709,y,489)
		ui.token(key,740,y+44,58)
		ui.txt(779,y+16,"%s   ×%d" % [offer.name,f.roster.ids(key).size()],17,INK)
		ui.txt(779,y+51,notes.get(key,"详见图鉴"),15,MUTED)
		ui.button(1019,y+23,179,48,"购入   ·   %d 石" % offer.price,"buy:"+key,false,GOLD)

func _forge(ui,run) -> void:
	var owned = run.fight.roster
	var recipe: Dictionary = run.catalog.recipes.moon_merge
	var main: Dictionary = owned.items[owned.main]
	var ids: Array = owned.ids(recipe.support)
	var plan := _preview(run)
	ui.block(56,201,611,506)
	ui.txt(80,221,"入炉材料    /    选择两个编号",20,INK)
	_pager(ui,ids.size())
	ui.token(main.kind,106,288,54)
	ui.txt(153,277,"主蛊    #%d   %s    ·    %s" % [main.uid,run.catalog.entries[main.kind].name,ui.condition(main)],17,MINT)
	var visible: Array = ids.slice(page*PAGE,(page+1)*PAGE)
	for i in visible.size():
		var uid: int = visible[i]
		var label := "#%d     小光蛊      %s       %s" % [uid,ui.condition(owned.items[uid]),"已选择" if uid in selected else "点选入炉"]
		ui.button(80,332+52*i,560,43,label,"material:"+str(uid),uid in selected)
		ui.token(recipe.support,110,353+52*i,35)
	if ids.size() < 2:
		ui.txt(80,461,"还需 %d 只小光蛊，可在下方补购。" % (2-ids.size()),16,MUTED)
	ui.button(80,620,267,46,"补购小光蛊  ·  %d 石" % run.catalog.offers[recipe.support].price,"buy:"+recipe.support)
	ui.button(362,620,278,46,"修复伤蛊  ·  1 石","camp:repair")
	ui.block(685,201,539,506)
	ui.token("cauldron",740,253,60)
	ui.token("moon_radiance",1148,252,90)
	ui.txt(794,221,recipe.name,20,INK)
	ui.txt(793,270,"一只月光蛊 + 两只小光蛊    /    需二转",17,MUTED)
	ui.rule(709,319,488)
	ui.txt(709,344,"成功率 %d%%    ·    花费 %d 元石" % [plan.chance,plan.price],20,GOLD)
	ui.txt(709,391,"成功消耗三只材料蛊，产出一只月芒蛊。",16,INK)
	var loss := "失败伤主蛊并损失一只辅蛊，元石照扣。"
	if plan.injury > 0:
		loss = "失败伤 #%d" % plan.injury + ("，损失 #%d" % plan.loss if plan.loss else "，本命受保护") + "，元石照扣。"
	ui.txt(709,432,loss,16,RED)
	ui.txt(709,473,"本命最多受伤。失败可修复、补购后再试。",15,MUTED)
	ui.button(709,523,226,48,"稳火 +1 石   "+("开" if steady else "关"),"steady")
	ui.button(950,523,248,48,"预览并确认","preview",plan.reason.is_empty())
	ui.txt(709,597,plan.reason if plan.reason else "材料齐备，可开炉。",16,GOLD if plan.reason else MINT)
	if not run.forge.history.is_empty():
		var last: Dictionary = run.forge.history.back()
		ui.txt(709,649,"上次结果   %s   ·   掷点 %d / %d" % ["成功" if last.success else "失败",last.roll,last.proposal.chance],15,MUTED)

func render(ui,run) -> void:
	ui.backdrop("camp_lamp",0.36)
	if ui.art.enabled:
		ui.art.fade(ui,Rect2(0,0,1280,120),Color(Desk.BG,0.78),Color(Desk.BG,0.02))
	var f = run.fight
	ui.txt(56,27,"营地    /    已行 %d 日    ·    %s" % [run.supplies.days,run.section()],15,MINT)
	ui.txt(54,60,"休整与补给",32,INK,-1,HORIZONTAL_ALIGNMENT_LEFT,ui.title_face)
	ui.txt(304,73,"%s    ·    生命 %d    ·    真元 %d    ·    元石 %d" % [f.aperture.STAGES[f.aperture.stage],f.hero.hp,f.aperture.current,f.stones],17,GOLD)
	ui.top_actions(true)
	for i in 3:
		ui.button(56+208*i,130,195,45,["1   养蛊与口粮","2   修行与商贸","3   合炼"][i],"tab:"+str(i),tab == i)
	ui.button(1031,130,193,45,"Enter   出发","depart",true,GOLD)
	match tab:
		0: _food(ui,run)
		1: _train(ui,run)
		2: _forge(ui,run)
	ui.footer("离营前记得准备口粮。   ·    P 回放上一战    ·    F5 保存    ·    F9 读取    ·    Esc 菜单")
	if not proposal.is_empty():
		ui.shade()
		ui.block(339,216,602,358,PANEL,LINE)
		ui.txt(379,250,"确认开炉",28,INK)
		ui.token("cauldron",857,272,73)
		ui.txt(379,321,"材料编号 %s    ·    %d 石    ·    成功率 %d%%" % [str(proposal.uids),proposal.price,proposal.chance],17,GOLD)
		ui.txt(379,367,"失败伤 #%d%s，元石不退。" % [proposal.injury,"，损失 #%d" % proposal.loss if proposal.loss else "，本命受保护"],16,RED)
		ui.txt(379,407,"成功后所有材料将合为一只二转月芒蛊。",16,MUTED)
		ui.button(379,472,251,54,"Enter   开炉","commit",true)
		ui.button(646,472,251,54,"Esc   返回","cancel")

func dispatch(ui,run,key: String,arg: String) -> void:
	match key:
		"tab":
			tab = int(arg)
			page = 0
		"page": page = maxi(0,page+int(arg))
		"camp":
			var notes := {"repair":"没有伤蛊或元石不足","feed":"没有饥饿的蛊，或口粮不足","trade":"需要 8 份兽材","train":"请检查境界、元石和真元。两次后需全用提纯真元","purify":"每营最多提纯 12 刻，需要酒虫和 100 格普通真元","heal":"生命已满或元石不足","restore":"元海已满或元石不足"}
			ui.notice("已完成" if run.action(arg) else notes.get(arg,"暂时不可用"))
		"buy":
			if run.action("buy",arg):
				ui.notice("已购入 "+run.catalog.offers[arg].name)
				if tab == 2 and selected.size() < 2:
					selected.append(run.fight.roster.next_uid-1)
			else:
				ui.notice("元石不足")
		"material":
			var uid := int(arg)
			if uid in selected:
				selected.erase(uid)
			elif selected.size() < 2:
				selected.append(uid)
			else:
				ui.notice("请先取消一个已选编号")
		"steady": steady = not steady
		"preview":
			var preview := _preview(run)
			if not preview.reason.is_empty():
				ui.notice(preview.reason)
			else:
				proposal = preview
		"commit":
			if run.refine(proposal):
				ui.notice("合炼成功，已装备月芒蛊" if run.forge.history.back().success else "合炼失败，请修复并补购材料")
			else:
				ui.notice("投入已变化，请重新选择")
			_reset_ids(run)
			page = 0
		"cancel": proposal.clear()
