extends RefCounted

var supplies
var rng := RandomNumberGenerator.new()
var history := []

func _init(bag, run_seed: int):
	supplies = bag
	rng.seed = run_seed ^ 0x2ae671

func preview(recipe_id: String, uids: Array, steady := false) -> Dictionary:
	var fight = supplies.fight
	var catalog = fight.catalog
	var owned = fight.roster
	if not catalog.recipes.has(recipe_id):
		return {}
	var recipe: Dictionary = catalog.recipes[recipe_id]
	var proposal := {"recipe":recipe_id, "uids":uids.duplicate(), "result":recipe.result,
		"price":recipe.price + (1 if steady else 0), "chance":mini(95, recipe.chance + 20) if steady else recipe.chance,
		"steady":steady, "protected":[], "loss":0, "injury":0, "reason":"", "attempt":history.size()}
	if uids.size() != 1 + recipe.count or uids[0] != owned.main:
		proposal.reason = "请选择主蛊和两只不同的小光蛊"
		return proposal
	var seen := {}
	for i in uids.size():
		var uid: Variant = uids[i]
		if not uid is int or seen.has(uid) or not owned.items.has(uid):
			proposal.reason = "材料重复或不存在"
			return proposal
		seen[uid] = true
		var item: Dictionary = owned.items[uid]
		if item.kind != (recipe.main if i == 0 else recipe.support) or not owned.usable(uid):
			proposal.reason = "材料不符、受伤或休眠"
			return proposal
		if item.vital:
			proposal.protected.append(uid)
	proposal.injury = uids[0]
	if uids.back() in proposal.protected:
		proposal.injury = uids.back()
	else:
		proposal.loss = uids.back()
	if fight.aperture.rank() < catalog.entries[recipe.result].rank:
		proposal.reason = "需先冲至二转"
	elif fight.stones < proposal.price:
		proposal.reason = "元石不足"
	return proposal

# One synchronous transaction. Revalidate the exact instance list and attempt
# before paying or drawing. There is no yield or save point while locked.
func commit(proposal: Dictionary) -> bool:
	if not proposal.get("recipe") is String or not proposal.get("uids") is Array or not proposal.get("steady") is bool:
		return false
	var checked := preview(proposal.recipe, proposal.uids, proposal.steady)
	if checked.is_empty() or checked != proposal or not checked.reason.is_empty():
		return false
	var owned = supplies.fight.roster
	if not supplies.pay(checked.price, "forge"):
		return false
	var roll := rng.randi_range(1, 100)
	var success: bool = roll <= checked.chance
	var result_uid := 0
	if success:
		for uid in checked.uids:
			owned.items.erase(uid)
		result_uid = owned.acquire(checked.result, not checked.protected.is_empty())
		owned.main = result_uid
		owned.selected = result_uid
		owned.assisted = false
	else:
		if checked.loss != 0:
			owned.items.erase(checked.loss)
		owned.items[checked.injury].injured = true
	history.append({"success":success,"roll":roll,"proposal":checked,"product":result_uid})
	return true

func restore(rows: Array, state: int) -> bool:
	var fight = supplies.fight
	var sum := 0
	var made := false
	var consumed := {}
	var completed := {}
	for i in rows.size():
		var row: Variant = rows[i]
		if made or not fight._matches(row, {"success":false,"roll":0,"product":0,"proposal":{}}):
			return false
		var p: Dictionary = row.proposal
		if not fight._matches(p,{"recipe":"","attempt":0,"price":0,"chance":0,"steady":false,"uids":[],"result":"","loss":0,"injury":0,"protected":[],"reason":""}):
			return false
		if p.attempt != i or not fight.catalog.recipes.has(p.recipe):
			return false
		var spec: Dictionary = fight.catalog.recipes[p.recipe]
		if p.price != spec.price + int(p.steady) or p.chance != (mini(95,spec.chance + 20) if p.steady else spec.chance):
			return false
		if p.result != spec.result or p.uids.size() != spec.count + 1:
			return false
		var seen := {}
		for uid in p.uids:
			if not uid is int or uid <= 0 or uid >= fight.roster.next_uid or seen.has(uid) or consumed.has(uid):
				return false
			seen[uid] = true
		if p.protected.size() > 1 or not p.reason.is_empty():
			return false
		for uid in p.protected:
			if not uid is int or not seen.has(uid):
				return false
		var protected_last: bool = p.uids.back() in p.protected
		if p.loss != (0 if protected_last else p.uids.back()) or p.injury != (p.uids.back() if protected_last else p.uids.front()):
			return false
		if rng.randi_range(1,100) != row.roll or row.success != (row.roll <= p.chance):
			return false
		made = row.success
		if made and (row.product != fight.roster.main or fight.roster.items[row.product].kind != p.result):
			return false
		if made:
			for uid in p.uids:
				if uid >= row.product:
					return false
				consumed[uid] = true
			completed[p.result] = [row.product]
		else:
			if row.product != 0:
				return false
			if p.loss != 0:
				consumed[p.loss] = true
		sum += p.price
	for uid in consumed:
		if fight.roster.items.has(uid):
			return false
	for recipe in fight.catalog.recipes.values():
		if fight.roster.ids(recipe.result) != completed.get(recipe.result,[]):
			return false
	if state != rng.state or sum != supplies.spent.forge:
		return false
	history = rows.duplicate(true)
	return true
