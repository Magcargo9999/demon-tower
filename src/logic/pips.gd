extends RefCounted
## 주사위 눈 낙인과 편성 족보. 화면을 모르는 순수 로직.
## 출전 유닛마다 대표 눈 1개를 세고, 그 눈들로 만들 수 있는 가장 높은 족보 하나가 전투 내내 켜진다.

const Data := preload("res://src/data.gd")
const RANK := ["none", "pair", "triple", "straight", "fullhouse", "yacht"]


## 눈 목록으로 족보를 찾는다. {"kind": "none"|"pair"|"triple"|"fullhouse"|"straight"|"yacht", "p": 눈, "q": 둘째 눈}
## straight_len이 0보다 크면 스트레이트 길이를 그 값으로 본다(퍽 "외길 숭배").
static func combo(pips: Array, straight_len: int = 0) -> Dictionary:
	# 와일드 눈(-1, 뼈 딜러·예언자의 주사위)은 1~6 중 가장 높은 족보가 되는 눈으로 친다.
	var wild := pips.find(-1)
	if wild >= 0:
		var best := {"kind": "none", "p": 0, "q": 0}
		for v in range(1, 7):
			var trial := pips.duplicate()
			trial[wild] = v
			var c := combo(trial, straight_len)
			if RANK.find(c["kind"]) > RANK.find(best["kind"]) or (c["kind"] == best["kind"] and int(c["p"]) > int(best["p"])):
				best = c
		return best
	var counts := {}
	for p in pips:
		if int(p) > 0:  # 눈 없는 유닛(0)은 족보에 들지 않는다
			counts[int(p)] = counts.get(int(p), 0) + 1
	var best_n := 0
	var best_p := 0
	for p: int in counts:
		if counts[p] > best_n or (counts[p] == best_n and p > best_p):
			best_n = counts[p]
			best_p = p
	if best_n >= 5:
		return {"kind": "yacht", "p": best_p, "q": 0}
	var run := 0
	var longest := 0
	for p in range(1, 7):
		run = run + 1 if counts.has(p) else 0
		longest = maxi(longest, run)
	if longest >= (straight_len if straight_len > 0 else int(Data.balance()["combos"]["straightLen"])):
		return {"kind": "straight", "p": 0, "q": 0}
	if best_n >= 3:
		for p: int in counts:
			if p != best_p and counts[p] >= 2:
				return {"kind": "fullhouse", "p": best_p, "q": p}
		return {"kind": "triple", "p": best_p, "q": 0}
	if best_n == 2:
		return {"kind": "pair", "p": best_p, "q": 0}
	return {"kind": "none", "p": 0, "q": 0}


## 유닛 하나가 받는 눈 효과의 세기. {눈: 배율}
## own: [[눈, 강화 단계], ...] 첫 칸이 대표 눈이다. 같은 눈끼리 합성하면 강화 단계가 오른다.
static func effects(own: Array, c: Dictionary) -> Dictionary:
	var cb: Dictionary = Data.balance()["combos"]
	var step := float(Data.balance()["merge"]["boostStep"])
	var fx := {}
	var own_pip := 0
	for slot: Array in own:
		if int(slot[0]) > 0:
			fx[int(slot[0])] = maxf(fx.get(int(slot[0]), 0.0), 1.0 + step * int(slot[1]))
			if own_pip == 0:
				own_pip = int(slot[0])
	match c["kind"]:
		"pair", "triple":
			if own_pip == c["p"]:
				fx[own_pip] = fx[own_pip] * float(cb[c["kind"]])
		"fullhouse":
			fx[c["p"]] = maxf(fx.get(c["p"], 0.0), 1.0)
			fx[c["q"]] = maxf(fx.get(c["q"], 0.0), 1.0)
		"yacht":
			fx[c["p"]] = maxf(fx.get(c["p"], 1.0), 1.0) * float(cb["yacht"])
	return fx
