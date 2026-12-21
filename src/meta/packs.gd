extends RefCounted
## 봉투 한 개에서 카드 세 장 뽑기. 규칙은 data/meta_rules.json "envelope"(봇 추천안, 사용자 확인 전).
## - 문양(suit)별 등급 무게 [I, II, III, IV]
## - 마지막 장은 II 이상
## - III 이상 없이 열린 봉투가 pity(10)번 쌓이면 마지막 장이 III 이상 확정(장부 눈금)
## - 첫 봉투는 III 확정(starter.first_epic)
## 같은 등급 안에서는 아직 없는 카드가 두 배로 잘 나온다(초반 바인더가 빨리 찬다).
## 해금 표(data/unlocks.json)로 여는 카드(유닛 계통·변이·혼혈·72악마)는 마도서에 들어온 뒤에만 봉투에 나온다(사본 = 단련).
## 봉투로 처음 모으는 카드는 에픽 유닛과 함정·도구·특전뿐이다.

const Cards := preload("res://src/meta/card3d.gd")


## rng: RandomNumberGenerator, owned: {key: copies}, force_min: 마지막 장 최소 등급(0이면 규칙대로)
static var _owned: Dictionary = {}  # 이번 roll의 마도서 사본 수(잠긴 카드 거르기)
static var _gated: Dictionary = {}  # 해금 표에 있는 카드 키 → true


static func roll(suit: String, rules: Dictionary, rng: RandomNumberGenerator, owned: Dictionary, force_min: int = 0) -> Array:
	_owned = owned
	if _gated.is_empty():
		var ul: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/unlocks.json"))
		for u: Dictionary in (ul as Dictionary)["unlocks"]:
			for k: String in u["cards"]:
				_gated[k] = true
	var env: Dictionary = rules["envelope"]
	var w: Array = env["weights"].get(suit, [70, 25, 5, 0])
	var n := int(env.get("cards", 3))
	var out: Array = []
	for i in n:
		var lo := 1
		if i == n - 1:
			lo = maxi(int(env.get("last_min", 2)), force_min)
		var r := _rarity(w, lo, rng, suit)
		out.append(_pick(suit, r, rng, owned, out))
	return out


static func _rarity(w: Array, lo: int, rng: RandomNumberGenerator, suit: String) -> int:
	var tot := 0.0
	for r in range(lo, 5):
		if _pool(suit, r).size() > 0:
			tot += float(w[r - 1])
	if tot <= 0.0:
		# 이 문양에 그 등급 이상이 없으면 있는 것 중 가장 높은 등급
		for r in range(4, 0, -1):
			if _pool(suit, r).size() > 0:
				return r
		return 1
	var x := rng.randf() * tot
	for r in range(lo, 5):
		if _pool(suit, r).is_empty():
			continue
		x -= float(w[r - 1])
		if x <= 0.0:
			return r
	return lo


static func _pool(suit: String, r: int) -> Array:
	var out: Array = []
	var cs := Cards.cards()
	for k: String in cs:
		var d: Dictionary = cs[k]
		if d["s"] == suit and int(d["r"]) == r and not (_gated.has(k) and int(_owned.get(k, 0)) <= 0):
			out.append(k)
	return out


static func _pick(suit: String, r: int, rng: RandomNumberGenerator, owned: Dictionary, taken: Array) -> String:
	var pool := _pool(suit, r)
	var tot := 0.0
	var ws: Array = []
	for k: String in pool:
		var wv := 2.0 if int(owned.get(k, 0)) == 0 else 1.0
		if k in taken:
			wv *= 0.25   # 한 봉투에 같은 카드 두 장은 드물게
		ws.append(wv)
		tot += wv
	var x := rng.randf() * tot
	for i in pool.size():
		x -= float(ws[i])
		if x <= 0.0:
			return pool[i]
	return pool[pool.size() - 1]
