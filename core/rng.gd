## 局内确定性随机:同一局种子 + 用途标签 -> 固定序列。
extends RefCounted

static func make(rng_seed: int, tag: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d:%s" % [rng_seed, tag])
	return r

static func pick(r: RandomNumberGenerator, arr: Array):
	return arr[r.randi_range(0, arr.size() - 1)] if not arr.is_empty() else null

## 按权重字典 {key: weight} 抽一个键(跳过 _ 开头)。
static func weighted(r: RandomNumberGenerator, w: Dictionary, exclude: Array = []) -> String:
	var total := 0
	for k in w:
		if not str(k).begins_with("_") and not k in exclude:
			total += int(w[k])
	if total <= 0:
		return ""
	var x := r.randi_range(1, total)
	for k in w:
		if str(k).begins_with("_") or k in exclude:
			continue
		x -= int(w[k])
		if x <= 0:
			return k
	return ""

## 不放回抽 n 个。
static func sample(r: RandomNumberGenerator, arr: Array, n: int) -> Array:
	var pool := arr.duplicate()
	var out := []
	while not pool.is_empty() and out.size() < n:
		out.append(pool.pop_at(r.randi_range(0, pool.size() - 1)))
	return out
