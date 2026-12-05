class_name GRng
extends RefCounted
## Deterministic PRNG (mulberry32), bit-compatible with the web version's Rng.
## All arithmetic is done on unsigned 32-bit values held in 64-bit ints.

const M32: int = 0xFFFFFFFF

var s: int


func _init(seed_value: int) -> void:
	s = seed_value & M32
	if s == 0:
		s = 1


## JS Math.imul: 32-bit multiply, result as unsigned 32-bit.
static func imul(a: int, b: int) -> int:
	var au: int = a & M32
	var lo: int = au * (b & 0xFFFF)
	var hi: int = ((au * ((b >> 16) & 0xFFFF)) & 0xFFFF) << 16
	return (lo + hi) & M32


func next() -> float:
	s = (s + 0x6D2B79F5) & M32
	var t: int = s
	t = imul(t ^ (t >> 15), t | 1)
	t = (t ^ ((t + imul(t ^ (t >> 7), t | 61)) & M32)) & M32
	return float((t ^ (t >> 14)) & M32) / 4294967296.0


func range_int(min_v: int, max_incl: int) -> int:
	return min_v + int(floor(next() * float(max_incl - min_v + 1)))


func pick(arr: Array) -> Variant:
	return arr[int(floor(next() * float(arr.size())))]


func shuffle(arr: Array) -> Array:
	var i: int = arr.size() - 1
	while i > 0:
		var j: int = int(floor(next() * float(i + 1)))
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
		i -= 1
	return arr
