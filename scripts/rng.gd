class_name Rng
extends RefCounted
## Mulberry32, bit-for-bit the generator the browser version used, so the same seed lays out the same city.

const MASK := 0xFFFFFFFF
var state: int

func _init(seed_value: int = 20261110) -> void:
	state = seed_value & MASK

func next() -> float:
	state = (state + 0x6D2B79F5) & MASK
	var t := ((state ^ (state >> 15)) * (1 | state)) & MASK
	t = ((t + (((t ^ (t >> 7)) * (61 | t)) & MASK)) & MASK) ^ t
	return float((t ^ (t >> 14)) & MASK) / 4294967296.0

func pick(a: Array):
	return a[int(next() * a.size())]
