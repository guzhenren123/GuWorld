extends RefCounted

static func apply(target: Dictionary, amount: int, source: String) -> Dictionary:
	var dealt := mini(target.hp, maxi(0, amount))
	target.hp -= dealt
	return {"source":source, "dealt":dealt, "killed":dealt > 0 and target.hp == 0}

