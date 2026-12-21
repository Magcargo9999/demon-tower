extends SceneTree
## 영상 원칙 개편(2026-12-21) 검사. 화면 없이 돈다. 빨리 끝나서 고칠 때마다 돌린다.
## 사용법: godot --headless --path . --script res://test/principles.gd
## 합격 기준(만들기 전에 적어 둔 것):
##  1. 짝 보정: 한 마리만 가진 유닛이 하우스 팩 ♠에서 보정 없는 때보다 확실히 더 나온다(1.3배 이상), 금지 유닛은 보정 안 함
##  2. 런 첫 하우스 팩 첫 장은 가진 유닛의 짝(시리즈에 그 유닛이 있으면). 두 번째 팩부터는 보장 없음
##  3. 같은 시드 = 같은 팩(보정이 시드 재현을 깨지 않음)
##  4. 요트 추천 고정: 한 개만 바꾸면 되는 상위 족보가 있으면 그 하나만 다시 굴림, 큰 족보는 전부 고정
##  5. 팩 카드 띠: 짝이 맞으면 "승급 짝", 핑 찍은 72악마 재료면 "제물"
##  6. 꽝 방지(2차, 화면 테스트에서 찾음): 한 팩 안에 같은 비유닛 카드 두 장 없음, 설치물 한도가 차면 설치물 카드 안 나옴

const Run := preload("res://src/logic/run.gd")
const Cards := preload("res://src/logic/cards.gd")
const Yacht := preload("res://src/logic/yacht.gd")
const Data := preload("res://src/data.gd")
const Inv := preload("res://src/ui/inventory.gd")

var _failed := 0


func _initialize() -> void:
	_check("짝 보정: 한 마리만 가진 유닛이 팩에서 더 잘 나온다", _pairs)
	_check("런 첫 하우스 팩 첫 장 = 가진 유닛의 짝", _first_pair)
	_check("시드 재현: 같은 시드 같은 팩", _seed)
	_check("요트 추천 고정", _suggest)
	_check("팩 카드 띠: 승급 짝·제물·단련", _tags)
	_check("꽝 방지: 같은 팩 중복 없음, 설치물 한도 차면 설치물 안 나옴", _no_dud)
	print("전부 통과" if _failed == 0 else "실패 %d개" % _failed)
	quit(0 if _failed == 0 else 1)


## 새 런 + 시작 공통팩 개봉(v.0.24부터 시작 유닛이 이 팩에서 들어온다).
func _fresh(s: int) -> Run:
	var run := Run.new(s)
	while not run.pending_packs.is_empty():
		run.open_pending()
	return run


func _check(title: String, fn: Callable) -> void:
	var err: String = fn.call()
	if err == "" or err.begins_with("("):
		print("통과  %s %s" % [title, err])
	else:
		_failed += 1
		print("실패  %s\n      %s" % [title, err])


## 하급 시리즈 유닛 3종 중 한 마리만 가진 것이 ♠ 장에서 나오는 비율(보정 켬/끔).
func _rate(weight: float) -> float:
	var pk: Dictionary = Data.balance()["packs"]
	var keep := float(pk.get("pairWeight", 1.0))
	pk["pairWeight"] = weight
	var hit := 0
	var total := 0
	for s in 400:
		var run := _fresh(1000 + s)
		run.roster = [run.roster[0]]  # 고블린 한 마리만
		run.roster[0]["c"] = 0
		var mine := str(run.roster[0]["type"])
		run.house_packs = 1  # 첫 팩 보장은 빼고 본다
		run.gold = 999
		run.phase = "deploy"
		var p: Dictionary = run.open_pack("house", 0)
		var c: Dictionary = p["cards"][0]
		if str(c["kind"]) == "unit" and int(c["rarity"]) == 0:
			total += 1
			if str(c["id"]) == mine:
				hit += 1
	pk["pairWeight"] = keep
	return float(hit) / maxf(1.0, float(total))


func _pairs() -> String:
	var off := _rate(1.0)
	var on := _rate(float(Data.balance()["packs"]["pairWeight"]))
	if on < off * 1.3:  # 후보 3종·무게 2배면 이론상 1/3 → 1/2
		return "보정이 약함: 끔 %.2f, 켬 %.2f" % [off, on]
	var run := _fresh(5)
	run.bans.append(str(run.roster[0]["type"]))
	if run.single_types().has(str(run.roster[0]["type"])):
		return "금지 유닛이 짝 보정 목록에 들어감"
	if not Cards.pairs.is_empty():
		return "팩을 다 깐 뒤에도 보정 목록이 남음"
	return "(♠ 하급 장에서 내 유닛 비율: 끔 %.0f%% → 켬 %.0f%%)" % [off * 100.0, on * 100.0]


func _first_pair() -> String:
	var ok := 0
	var n := 0
	for s in 60:
		var run := _fresh(2000 + s)
		var single: Array = run.single_types()
		if single.is_empty():
			continue
		run.gold = 999
		run.phase = "deploy"
		var p: Dictionary = run.open_pack("house", 0)
		var c: Dictionary = p["cards"][0]
		if int(c["rarity"]) >= 1:
			continue  # 희귀 장은 중급이라 하급 짝 보장 대상이 아님
		n += 1
		if single.has(str(c["id"])):
			ok += 1
	if n == 0:
		return "검사할 판이 없음"
	if ok != n:
		return "첫 팩 첫 장이 짝이 아닌 판: %d / %d" % [n - ok, n]
	return "(%d판 모두 짝)" % n


func _seed() -> String:
	var a := _fresh(77)
	var b := _fresh(77)
	for r: Run in [a, b]:
		r.gold = 999
		r.phase = "deploy"
	for k in 3:
		var pa: Dictionary = a.open_pack("house", 0)
		var pb: Dictionary = b.open_pack("house", 0)
		if str(pa["cards"]) != str(pb["cards"]):
			return "같은 시드인데 %d번째 팩이 다름" % (k + 1)
	return ""


func _suggest() -> String:
	var cases := [
		[[2, 6, 6, 5, 5], [false, true, true, true, true]],  # 풀하우스 1개 앞: 2만 다시
		[[3, 3, 3, 3, 1], [true, true, true, true, false]],  # 포카드 → 요트 노림: 1만 다시
		[[1, 2, 3, 4, 5], [true, true, true, true, true]],   # 라지: 전부 고정
		[[6, 6, 6, 6, 6], [true, true, true, true, true]],   # 요트
	]
	for c: Array in cases:
		var got := Yacht.suggest(c[0])
		if got != Array(c[1], TYPE_BOOL, "", null):
			return "%s → %s (기대 %s)" % [str(c[0]), str(got), str(c[1])]
	var g := Yacht.suggest([1, 2, 3, 4, 6])  # 라지 1개 앞: 1이든 6이든 하나만 다시 굴리면 된다
	if g.count(false) != 1:
		return "라지 1개 앞인데 다시 굴릴 주사위가 하나가 아님: %s" % str(g)
	var y := Yacht.new(3, 3, 0)
	if y.hold_suggested():
		return "굴리기 전에 추천 고정이 됨"
	y.roll()
	y.hold_suggested()
	if y.held != Yacht.suggest(y.dice):
		return "hold_suggested가 추천과 다름"
	return ""


func _tags() -> String:
	var run := _fresh(11)
	run.phase = "deploy"
	var t := str(run.roster[0]["type"])
	run.roster.append(run.roster[0].duplicate(true))
	run.roster[-1]["c"] = -1
	run.roster[-1]["r"] = 0
	var tags := Inv.card_tags(run, {"kind": "unit", "id": t, "rarity": 0})
	var txt := str(tags)
	if not txt.contains(Data.t("pack.tag.merge")):
		return "짝이 있는데 승급 짝 띠가 없음: " + txt
	var demon := ""
	for id: String in Run.demon_types():
		if not Run.demon_def(id)["mats"].has("*tier2"):
			demon = id
			break
	var mat := str(Run.demon_def(demon)["mats"][0])
	run.pins.append(demon)
	tags = Inv.card_tags(run, {"kind": "unit", "id": mat, "rarity": 1})
	if not str(tags).contains(Data.t("unit.%s.name" % demon)):
		return "핑 찍은 악마 재료인데 제물 띠가 없음: %s %s" % [mat, str(tags)]
	tags = Inv.card_tags(run, {"kind": "unit", "id": t, "rarity": 0, "temper": t})
	if not str(tags).contains(Data.t("pack.tag.temper")):
		return "단련 띠가 없음"
	return ""


func _no_dud() -> String:
	var dup := 0
	var inst := 0
	var packs := 0
	for sd in 300:
		var run := _fresh(3000 + sd)
		run.gold = 9999
		run.phase = "deploy"
		for k in 4:
			var p: Dictionary = run.open_pack("house", sd % 5)
			packs += 1
			var seen := {}
			for c: Dictionary in p["cards"]:
				if str(c["kind"]) != "unit":
					if seen.has(str(c["id"])):
						dup += 1
					seen[str(c["id"])] = true
				if str(c["kind"]) == "install" and int(c.get("essence", 0)) > 0:
					inst += 1
	if dup > 0:
		return "같은 팩 안 중복 %d번 (%d팩)" % [dup, packs]
	if inst > 0:
		return "한도가 찬 뒤 설치물 카드가 정수로 녹음 %d번" % inst
	return "(%d팩)" % packs
