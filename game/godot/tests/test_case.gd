class_name TestCase
extends RefCounted
## Minimal assertion base for the headless runner (tests/run_tests.gd).

var failures: Array[String] = []
var notes: Array[String] = []


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func eq(a: Variant, b: Variant, msg: String) -> void:
	if not _same(a, b):
		failures.append("%s: expected %s, got %s" % [msg, str(b), str(a)])


func near(a: float, b: float, eps: float, msg: String) -> void:
	if absf(a - b) > eps:
		failures.append("%s: expected %s ±%s, got %s" % [msg, b, eps, a])


func note(s: String) -> void:
	notes.append(s)


static func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return float(a) == float(b)
	if a is Array and b is Array:
		if (a as Array).size() != (b as Array).size():
			return false
		for i: int in (a as Array).size():
			if not _same(a[i], b[i]):
				return false
		return true
	if a is Dictionary and b is Dictionary:
		if (a as Dictionary).size() != (b as Dictionary).size():
			return false
		for k: Variant in (a as Dictionary).keys():
			if not (b as Dictionary).has(k) or not _same(a[k], b[k]):
				return false
		return true
	return typeof(a) == typeof(b) and a == b
