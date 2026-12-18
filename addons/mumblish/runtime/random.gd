@tool
class_name MumblishRandom
extends RefCounted

const MASK := 0xffffffff
var state: int

func _init(value: int) -> void:
	state = value & MASK

static func fnv(text: String) -> int:
	var bytes := text.to_utf16_buffer()
	var h := 2166136261
	for i in range(0, bytes.size(), 2):
		h = ((h ^ bytes.decode_u16(i)) * 16777619) & MASK
	return h

func next() -> int:
	state = (state + 0x6D2B79F5) & MASK
	var t := ((state ^ (state >> 15)) * (1 | state)) & MASK
	t = ((t + (t ^ (t >> 7)) * (61 | t)) ^ t) & MASK
	return t ^ (t >> 14)

func unit() -> float:
	return next() / 4294967296.0

func signed() -> float:
	return 2.0 * unit() - 1.0
