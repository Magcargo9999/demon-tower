extends RefCounted
## 요트 주사위(정산 뒤 한 번). 굴림 횟수는 전투 결과가 정한다(전멸 3, 판정승 2, 판정패 1).
## 잭팟은 첫 굴림 전에만 걸 수 있고, 받기 때 족보 배율만큼 돌려받는다(2026-12-20 사용자 확정: 요트 화면에서 건다).

const Rng := preload("res://src/logic/rng.gd")
const Data := preload("res://src/data.gd")

## 낮은 족보부터.
const ORDER := ["none", "triple", "small", "fullhouse", "large", "four", "yacht"]

var seed_value: int
var dice: Array[int] = [0, 0, 0, 0, 0]
var held: Array[bool] = [false, false, false, false, false]
var rolls_left: int
var rolled := 0
var bet := 0
var bet_max: int
var twoface := -1  # 두 얼굴 주사위: 이 주사위를 두 눈으로 셈(풀하우스·포카드 판정에서만)


func _init(s: int, rolls: int, max_bet: int) -> void:
	seed_value = s & Rng.MASK
	rolls_left = rolls
	bet_max = maxi(0, max_bet)


func can_roll() -> bool:
	return rolls_left > 0


func roll() -> bool:
	if not can_roll():
		return false
	var rng := Rng.new(Rng.mix(seed_value, rolled + 1))
	for i in dice.size():
		var r := 1 + rng.int_below(6)  # 고정한 주사위도 수열은 똑같이 뽑아 둔다(시드 재현)
		if rolled == 0 or not held[i]:
			dice[i] = r
	rolls_left -= 1
	rolled += 1
	return true


## 추천대로 고정한다(굴린 뒤, 굴림이 남았을 때만).
func hold_suggested() -> bool:
	if rolled == 0 or rolls_left == 0:
		return false
	var s := suggest(dice)
	for i in held.size():
		held[i] = s[i]
	return true


func toggle(i: int) -> bool:
	if rolled == 0 or rolls_left == 0 or i < 0 or i >= dice.size():
		return false
	held[i] = not held[i]
	return true


## 잭팟 금액. 첫 굴림 전에만 바꿀 수 있다.
func set_bet(v: int, gold: int) -> bool:
	if rolled > 0:
		return false
	bet = clampi(v, 0, mini(bet_max, gold))
	return true


static func _counts(d: Array) -> Dictionary:
	var c := {}
	for v in d:
		c[v] = c.get(v, 0) + 1
	return c


## 이 눈들이 그 족보를 만족하는가(가장 높은 족보만이 아니라 조건 자체).
static func has(d: Array, kind: String) -> bool:
	var c := _counts(d)
	var top := 0
	for v in c:
		top = maxi(top, c[v])
	var run := 0
	var longest := 0
	for v in range(1, 7):
		run = run + 1 if c.has(v) else 0
		longest = maxi(longest, run)
	match kind:
		"none":
			return true
		"triple":
			return top >= 3
		"small":
			return longest >= 4
		"fullhouse":
			var vals: Array = c.values()
			vals.sort()
			return vals == [2, 3]
		"large":
			return longest >= 5
		"four":
			return top >= 4
		"yacht":
			return top >= 5
	return false


static func best(d: Array) -> String:
	if d.has(0):
		return "none"
	for i in range(ORDER.size() - 1, -1, -1):
		if has(d, ORDER[i]):
			return ORDER[i]
	return "none"


## 주사위 하나만 바꾸면 그 족보가 되는가(족보표의 "1개 더" 표시).
static func near(d: Array, kind: String) -> bool:
	if d.has(0) or has(d, kind):
		return false
	for i in d.size():
		for v in range(1, 7):
			var e := d.duplicate()
			e[i] = v
			if has(e, kind):
				return true
	return false


## 추천 고정(통역사처럼: 플레이어가 "다음 족보를 노리고 싶다"는 뜻을 대신 읽는다).
## 한 개만 바꾸면 되는 더 높은 족보가 있으면 그 하나만 다시 굴린다. 없으면 가장 많이 나온 눈(2개 이상)이나
## 3칸 이상 이어진 눈을 남긴다. 이미 큰 족보(라지·요트)면 전부 고정. 결과 = 주사위마다 고정할지.
static func suggest(d: Array) -> Array[bool]:
	var out: Array[bool] = [false, false, false, false, false]
	if d.has(0):
		return out
	var now := ORDER.find(best(d))
	if now >= ORDER.find("large") and best(d) != "four":
		out.fill(true)
		return out
	for k in range(ORDER.size() - 1, now, -1):
		var kind: String = ORDER[k]
		for i in d.size():
			for v in range(1, 7):
				var e := d.duplicate()
				e[i] = v
				if has(e, kind):
					for j in d.size():
						out[j] = j != i
					return out
	var c := _counts(d)
	var top := main_pip(d)
	if int(c[top]) >= 2:
		for j in d.size():
			out[j] = d[j] == top
		return out
	for start in range(1, 5):  # 3칸 이상 이어진 눈(같은 눈은 하나만)
		if c.has(start) and c.has(start + 1) and c.has(start + 2):
			var want := [start, start + 1, start + 2]
			if c.has(start + 3):
				want.append(start + 3)
			for j in d.size():
				if want.has(d[j]):
					out[j] = true
					want.erase(d[j])
			return out
	return out


## 가장 많이 나온 눈(같으면 큰 눈). 요트로 얻은 유닛이 이 눈을 단다.
static func main_pip(d: Array) -> int:
	var c := _counts(d)
	var bp := 1
	var bn := 0
	for v in c:
		if v > 0 and (c[v] > bn or (c[v] == bn and v > bp)):
			bn = c[v]
			bp = v
	return bp


func kind() -> String:
	if rolled == 0:
		return "none"
	var k := best(dice)
	if twoface < 0:
		return k
	var c := _counts(dice)
	c[dice[twoface]] = int(c[dice[twoface]]) + 1
	var four := false
	var full := false
	for v in c:
		if int(c[v]) >= 4:
			four = true
		if int(c[v]) >= 3:
			for w in c:
				if w != v and int(c[w]) >= 2:
					full = true
	for extra in ["four", "fullhouse"]:
		if (extra == "four" and four or extra == "fullhouse" and full) and ORDER.find(extra) > ORDER.find(k):
			return extra
	return k
