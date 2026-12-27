extends RefCounted

const MAX_STRENGTH := 20
const STONE_RECOVERY := 200
const HEAL_AMOUNT := 25

var fight
var stock := {}
var days := 0
var pelts := 0
var spent := {"feed":0,"buy":0,"train":0,"heal":0,"restore":0,"forge":0,"repair":0}
var eaten := {}
var missed := {}
var training := 0
var purifications := 0
const PURIFY_LIMIT := 12

func _init(session):
	fight = session
	for offer in fight.catalog.offers.values():
		if not fight.catalog.entries.has(offer.id):
			stock[offer.id] = 0
			eaten[offer.id] = 0
			missed[offer.id] = 0

func daily() -> Dictionary:
	var demand := {}
	for item in fight.roster.items.values():
		var spec: Dictionary = fight.catalog.entries[item.kind]
		demand[spec.food] = demand.get(spec.food, 0) + spec.daily
	return demand

func shortages(duration: int) -> Dictionary:
	var lack := {}
	var demand := daily()
	for key in demand:
		var gap: int = demand[key] * duration - stock[key]
		if gap > 0:
			lack[key] = gap
	return lack

func _feed(item: Dictionary, grow: bool) -> bool:
	var spec: Dictionary = fight.catalog.entries[item.kind]
	if stock[spec.food] < spec.daily:
		return false
	stock[spec.food] -= spec.daily
	eaten[spec.food] += spec.daily
	item.hunger = 0
	if grow and not item.injured and spec.role == "body":
		fight.strength = mini(MAX_STRENGTH, fight.strength + spec.power)
	return true

func travel(duration: int) -> void:
	for i in duration:
		days += 1
		for item in fight.roster.items.values():
			if not _feed(item, true):
				var spec: Dictionary = fight.catalog.entries[item.kind]
				missed[spec.food] += spec.daily
				item.hunger = mini(2, item.hunger + 1)

func supplement() -> bool:
	var fed := false
	for item in fight.roster.items.values():
		if item.hunger > 0 and _feed(item, false):
			fed = true
	return fed

func grant(key: String, amount: int) -> void:
	if key == "stones":
		fight.stones += amount
	elif stock.has(key):
		stock[key] += amount
	elif fight.catalog.entries.has(key):
		for i in amount:
			fight.roster.acquire(key)

func pay(price: int, purpose: String) -> bool:
	if price < 0 or price > fight.stones or not spent.has(purpose):
		return false
	fight.stones -= price
	spent[purpose] += price
	return true

func purchase(key: String) -> bool:
	if not fight.catalog.offers.has(key):
		return false
	var offer: Dictionary = fight.catalog.offers[key]
	if not pay(offer.price, "feed" if stock.has(key) else "buy"):
		return false
	grant(key, offer.bundle)
	return true

func trade() -> bool:
	if pelts < 8:
		return false
	pelts -= 8
	fight.stones += 1
	return true

func heal() -> bool:
	if fight.hero.hp >= 100 or fight.hero.hp <= 0 or not pay(1,"heal"):
		return false
	fight.hero.hp = mini(100, fight.hero.hp + HEAL_AMOUNT)
	return true

func refill() -> bool:
	if fight.aperture.current >= fight.aperture.capacity or not pay(1,"restore"):
		return false
	fight.aperture.recover(STONE_RECOVERY)
	return true

func repair() -> bool:
	for item in fight.roster.items.values():
		if item.injured and pay(1, "repair"):
			item.injured = false
			return true
	return false

func purify() -> bool:
	if purifications >= PURIFY_LIMIT:
		return false
	var owned = fight.roster
	for item in owned.items.values():
		var spec: Dictionary = fight.catalog.entries[item.kind]
		if spec.role == "purify" and owned.usable(item.uid):
			if fight.aperture.purify(spec.cost, owned.strength(item.uid)):
				purifications += 1
				return true
	return false

func train() -> bool:
	var sea = fight.aperture
	if sea.stage >= sea.TRAIN_COSTS.size():
		return false
	if training >= 2 and sea.refined < sea.quote(sea.TRAIN_COSTS[sea.stage]):
		return false
	var price: int = sea.TRAIN_PRICES[sea.stage]
	if fight.stones < price or not sea.advance():
		return false
	training += 1
	return pay(price,"train")

func snapshot() -> Dictionary:
	return {"stock":stock, "days":days, "pelts":pelts, "spent":spent, "eaten":eaten,
		"missed":missed, "training":training, "purifications":purifications}.duplicate(true)

func restore(data: Variant) -> bool:
	if not fight._matches(data, snapshot()) or data.days < 0 or data.pelts < 0 or data.training not in [0,1,2,3,4]:
		return false
	if data.purifications < 0 or data.purifications > PURIFY_LIMIT:
		return false
	for key in ["stock","spent","eaten","missed"]:
		if data[key].size() != get(key).size() or not fight._matches(data[key], get(key)):
			return false
		for amount in data[key].values():
			if amount < 0:
				return false
	var copy: Dictionary = data.duplicate(true)
	for key in snapshot():
		set(key, copy[key])
	return true
