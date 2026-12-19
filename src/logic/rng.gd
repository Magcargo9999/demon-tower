extends RefCounted
## 시드 난수(mulberry32). 게임 규칙에서 쓰는 난수는 전부 여기서만 만든다(randf, randi 금지).
## HTML 실험판(proto-html)의 Rng와 같은 시드에서 같은 수열을 낸다.

const MASK := 0xFFFFFFFF

var _s: int


func _init(seed_value: int) -> void:
	_s = seed_value & MASK
	if _s == 0:
		_s = 1


## 32비트 곱셈(자바스크립트 Math.imul과 같은 결과).
static func imul(a: int, b: int) -> int:
	a &= MASK
	b &= MASK
	return ((a & 0xFFFF) * b + ((((a >> 16) * b) & 0xFFFF) << 16)) & MASK


## 두 정수를 섞어 새 시드를 만든다(층마다 다른 시드를 뽑을 때 쓴다).
static func mix(a: int, b: int) -> int:
	var h := ((a & MASK) ^ 0x9e3779b9) & MASK
	h = imul(h ^ (b & MASK), 0x85ebca6b)
	h ^= h >> 13
	h = imul(h, 0xc2b2ae35)
	h ^= h >> 16
	return h & MASK


## 0 이상 1 미만의 수.
func next() -> float:
	_s = (_s + 0x6d2b79f5) & MASK
	var t := _s
	t = imul(t ^ (t >> 15), t | 1)
	t ^= (t + imul(t ^ (t >> 7), t | 61)) & MASK
	return float((t ^ (t >> 14)) & MASK) / 4294967296.0


func int_below(n: int) -> int:
	return int(floor(next() * n))


func in_range(a: float, b: float) -> float:
	return a + next() * (b - a)
