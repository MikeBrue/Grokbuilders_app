class_name Util
extends RefCounted
## Small numeric helpers that reproduce JavaScript semantics where the web version relies on them.

const M32: int = 0xFFFFFFFF


## JS Math.round (round half toward +infinity).
static func js_round(x: float) -> int:
	return int(floor(x + 0.5))


## JS Math.hypot for two values, reproducing V8's Kahan-summed algorithm bit for bit.
static func hypot(x: float, y: float) -> float:
	var ax: float = absf(x)
	var ay: float = absf(y)
	var mx: float = maxf(ax, ay)
	if mx == 0.0:
		return 0.0
	var sum: float = 0.0
	var comp: float = 0.0
	for v: float in [ax, ay]:
		var n: float = v / mx
		var summand: float = n * n - comp
		var prelim: float = sum + summand
		comp = (prelim - sum) - summand
		sum = prelim
	return sqrt(sum) * mx


static func dist(ax: float, ay: float, bx: float, by: float) -> float:
	return hypot(ax - bx, ay - by)


## 32-bit FNV-1a over UTF-16 code units (matches the web fnv()/pairSeed()).
static func fnv_u32(text: String, start: int = 2166136261) -> int:
	var h: int = start & M32
	for i: int in text.length():
		h = (h ^ text.unicode_at(i)) & M32
		h = GRng.imul(h, 16777619)
	return h


static func fnv_hex(text: String) -> String:
	return "%08x" % fnv_u32(text)


## Deep copy of JSON-like data.
static func clone(v: Variant) -> Variant:
	if v is Dictionary:
		return (v as Dictionary).duplicate(true)
	if v is Array:
		return (v as Array).duplicate(true)
	return v


static func to_int(v: Variant, dflt: int = 0) -> int:
	if v is int:
		return v
	if v is float:
		return int(v)
	if v is String and (v as String).is_valid_float():
		return int((v as String).to_float())
	return dflt


static func to_num(v: Variant, dflt: float = 0.0) -> float:
	if v is int or v is float:
		return float(v)
	return dflt


## Stable JSON for hashing / codes (keys in insertion order, integers without ".0").
static func json(v: Variant) -> String:
	return JSON.stringify(_normalize(v), "", false, true)


static func _normalize(v: Variant) -> Variant:
	if v is float and is_finite(v) and float(int(v)) == v and absf(v) < 9.0e15:
		return int(v)
	if v is Dictionary:
		var out: Dictionary = {}
		for k: Variant in (v as Dictionary).keys():
			out[k] = _normalize((v as Dictionary)[k])
		return out
	if v is Array:
		var arr: Array = []
		for x: Variant in v:
			arr.append(_normalize(x))
		return arr
	return v


static func sum_ints(arr: Array) -> int:
	var t: int = 0
	for x: Variant in arr:
		t += int(x)
	return t


## Quiet JSON parse: returns null on malformed input without logging an engine error.
static func parse_json(text: String) -> Variant:
	var j := JSON.new()
	if j.parse(text) != OK:
		return null
	return j.data
