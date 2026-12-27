extends RefCounted

const RATES := [100, 85, 70, 55, 42, 34]
const STAGES := ["一转初阶", "一转中阶", "一转高阶", "一转巅峰", "二转初阶"]
const TRAIN_COSTS := [200, 240, 280, 360]
const TRAIN_PRICES := [1, 1, 2, 3]

var capacity := 440
# current includes the refined portion. Never count the two as separate pools.
var current := 440
var refined := 0
var stage := 0

func rank() -> int:
	return 2 if stage == 4 else 1

func quote(base: int, pure := -1) -> int:
	if base <= 0:
		return 0
	if pure < 0:
		pure = refined
	var full: int = ceili(base * RATES[stage + 1] / 100.0)
	if pure >= full:
		return full
	var ordinary: int = ceili(base * RATES[stage] / 100.0)
	return pure + ceili((full - pure) * ordinary / float(full))

func can_spend(base: int, reserve := 0) -> bool:
	var cost := quote(base)
	return base > 0 and cost + quote(reserve, maxi(0, refined - cost)) <= current

func spend(base: int, reserve := 0) -> bool:
	if not can_spend(base, reserve):
		return false
	var cost := quote(base)
	refined = maxi(0, refined - cost)
	current -= cost
	return true

func uses(base: int, reserve := 0) -> int:
	if base <= 0:
		return 0
	var left := current
	var pure := refined
	var count := 0
	while left > 0:
		var cost := quote(base, pure)
		pure = maxi(0, pure - cost)
		if left < cost + quote(reserve, pure):
			break
		left -= cost
		count += 1
	return count

func recover(amount: int) -> void:
	current = mini(capacity, current + maxi(0, amount))

func purify(amount: int, output: int) -> bool:
	if amount <= 0 or output <= 0 or amount < output or current - refined < amount:
		return false
	current -= amount - output
	refined += output
	return true

func advance() -> bool:
	if stage >= TRAIN_COSTS.size() or not spend(TRAIN_COSTS[stage]):
		return false
	stage += 1
	refined = 0
	return true
