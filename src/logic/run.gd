extends RefCounted
## 탑 등반 한 판의 상태.
## 단계: deploy(정비·배치) → battle(전투) → won(승리) / lost(판정패, 목숨 1 감소) → yacht(요트) → deploy … / over(목숨 소진) / clear(완주)
## 맵 끝(10층마다) 보스 층은 요트 뒤에 ritual(계승 의식)을 거쳐 다음 맵 첫 층 deploy로 간다.
## 편성(roster)의 유닛은 전장 칸(c, r)에 있거나 대기석에 있다. 대기석이면 c = -1, r = 대기석 번호.

const Rng := preload("res://src/logic/rng.gd")
const Battle := preload("res://src/logic/battle.gd")
const Data := preload("res://src/data.gd")
const Pips := preload("res://src/logic/pips.gd")
const Yacht := preload("res://src/logic/yacht.gd")
const Gear := preload("res://src/logic/gear.gd")
const Cards := preload("res://src/logic/cards.gd")
const Levels := preload("res://src/logic/levels.gd")

var seed_value: int
var floor_no := 1
var gold := 0
var lives := 0
var last_gold := 0
var last_base := 0  # 이번 층 기본 수입(잭팟 한도 계산용)
var essence := 0  # 공물 정수
var yacht: Yacht = null
var last_lost: Array = []  # 이번 판에 잃은 결사 유닛 종류
var last_yacht := {}  # 마지막 요트 결과 {kind, units, lost, essence, gold, payout, interest}
var choices: Array[Dictionary] = []  # 이번 층을 마치고 고를 수 있는 유닛(3택 1) {type, pip}
var phase := "deploy"
var battle: Battle = null
var enemies: Array[Dictionary] = []
var terrain: Array = []  # 이번 층 지형 칸 목록(층 시드로 정해짐, 저장하지 않음)
var roster: Array[Dictionary] = []  # {type, pip, boost, pip2, boost2, intel, soul(혼 계약), c, r}  pip2는 상급의 둘째 눈(없으면 0)
var installs: Array[Dictionary] = []  # 놓은 설치물 {type, c, r, paid}. 맵 안에서 층이 바뀌어도 남는다
var shop: Array[String] = []  # 이번 층 상점에 진열된 설치물 종류
var last_altar := 0  # 이번 판 피의 제단 정수
var last_boss := 0  # 이번 판 보스 처치 추가 골드(정수는 bossEssence)
var battle_ids: Array[int] = []  # 편성 순서 → 전투 유닛 id(출전하지 않았으면 -1)
var perks: Array[String] = []  # 산 퍽 id(런 끝까지 유지)
var perk_offer: Array[String] = []  # 이번 계승 의식에 나온 퍽 3개
var keep: Array[Dictionary] = []  # (옛 계승 칸, 쓰지 않음)
var ritual_slots := 0
var relics: Array[String] = []  # 유물(맵을 깰 때마다 하나, 런 끝까지)
var heir := -1  # 유물 의식: 다음 맵으로 데려갈 유닛 번호(무작위, -1이면 없음)
var relic_offer := ""  # 유물 의식: 이번에 받을 유물
var boss_wipe := false  # 이번 보스를 전멸 승리로 잡았는가(계승 칸 +1)
var map_intro := {}  # 새 맵 첫 정비에 띄울 소개 {map, kept, essence, gold}. 비었으면 띄우지 않는다
var _layout: Array = []  # 이번 층 정비를 시작할 때의 유닛 자리 [c, r] (배치 초기화용)
var slots_bought := 0  # 상점에서 산 출전 칸 수
var essence_bought := 0  # 이번 층 상점에서 산 정수 수
var last_stats := {}  # 지난 전투의 배치 단서 {heat: {"c,r": 받은 피해}, hot: [c, r], hotTaken, top, topDealt, topKills}
var last_demon := ""  # 마지막으로 부른 72악마(화면 연출용)
var pins: Array[String] = []  # 핑 찍은 72악마(최대 3, HUD 핑 줄에 뜬다)
var gear_bag: Array[String] = []  # 아직 붙이지 않은 ♦ 장비(재료 m1~m6, 완성 cAB)
var items: Array[String] = []  # 소모품(전투·요트 공유 3칸)
var armed: Array[String] = []  # 다음 전투에 쓰려고 골라 둔 전투 소모품(items 안의 것)
var opened: Array[Dictionary] = []  # 막 깐 카드(화면이 보여 주고 비운다)
var pending_packs: Array[String] = []  # 받았지만 아직 안 깐 무료 팩(시작 공통팩 "start", 간부 금고 팩 "vault")
var packs_bought := 0  # 이번 층에 산 하우스 팩 수
var last_pack := {}  # 방금 깐 팩 {src, series, cards:[gain_card 결과...]}. 화면이 밀랍 개봉 연출로 보여 준다.
var pity := 0  # 에픽 없이 깐 팩 수(상점 + 금고)
var house_packs := 0  # 이번 런에 깐 하우스 팩 수(첫 팩 짝 보장용)
var golden_chip := false  # 요트 족보가 나오면 다음 팩 에픽 확정
var bans: Array[String] = []  # 메인 화면에서 금지한 카드(이번 런 뽑기에서 뺌)
var free_contracts := 0  # 시작 퍽 "외상 계약"
var bonus_slots := 0  # 시작 퍽 "예약석"
var meta_stats := {"floors": 0, "bosses": 0, "bound_only_floors": 0, "yacht_hands": 0, "no_demon_boss20": 0, "clean_streak": 0, "streak": 0, "demon_used": 0, "demons": 0, "made": []}  # 메인 화면 정산서·청구서용
var heirloom := false  # 시작 퍽 "상속된 납 주사위"(첫 요트에서 한 번)
var meta_pins: Array[String] = []  # 메인 화면에서 고정한 카드(1~10층 안 팩에 한 번씩 나옴)
var setup := {}  # 메인 화면(VIP 테이블)에서 받은 런 설정 {perks, bans, pins}
var yacht_used: Array[String] = []  # 이번 요트에서 쓴 아이템(같은 판 두 번 금지용 기록)
var yacht_mirror := false  # 거울 동전: 잭팟이 0배면 건 돈 절반 환급


func _init(run_seed: int, run_setup: Dictionary = {}) -> void:
	seed_value = run_seed & Rng.MASK
	var r: Dictionary = Data.balance()["run"]
	lives = int(r["lives"])
	var roll := Rng.new(Rng.mix(seed_value, 0x9195))
	for i in r["startUnits"].size():
		var cell: Array = r["startCells"][i]
		roster.append(_unit(r["startUnits"][i], 1 + roll.int_below(6), int(cell[0]), int(cell[1])))
		roster[-1]["soul"] = true  # 시작 3마리는 계약을 맺은 채 온다
	_apply_setup(run_setup)
	_roll_floor()
	_roll_shop()
	# 시작 공통팩(무료, 유닛·함정·장비·소모품 5장 한 번에). 첫 정비 화면이 밀랍을 떼고 깐다(open_pending).
	pending_packs.append("start")
	_save_layout()


## 층의 적과 지형을 뽑고, 막힌 칸에 선 유닛·설치물을 비킨다.
func _roll_floor() -> void:
	# 층 편집기로 손으로 짠 층이면 그걸로 바꾼다(src/logic/levels.gd).
	enemies = Levels.enemies(floor_no, Battle.roll_enemies(_floor_seed(), floor_no))
	terrain = Levels.terrain(floor_no, Battle.terrain_of(_floor_seed(), floor_no))
	var blocked := Battle.Terrain.blocked_cells(terrain)
	for u in roster:
		if int(u["c"]) >= 0 and blocked.has(Vector2i(int(u["c"]), int(u["r"]))):
			u["c"] = -1
			u["r"] = -1
			var at := _free_unit_cell()
			if at.x >= 0:
				u["c"] = at.x
				u["r"] = at.y
	for it in installs:
		if blocked.has(Vector2i(int(it["c"]), int(it["r"]))):
			var at := _free_install_cell()
			it["c"] = at.x
			it["r"] = at.y


## 유닛을 세울 빈 칸(배치 구역 앞줄부터).
func _free_unit_cell() -> Vector2i:
	for c in range(deploy_cols() - 1, -1, -1):
		for r in field_h():
			if can_place(c, r) and unit_at(c, r) < 0:
				return Vector2i(c, r)
	return Vector2i(-1, -1)


## 이 층의 적 편성 id(정찰·전투 시작 띠). 보스 층은 호위 편성.
func encounter() -> Array:
	return Battle.encounter_of(_floor_seed(), floor_no)


## 이 층이 중간 보스 층이면 그 유닛 종류(아니면 "").
func mid_boss() -> String:
	return Battle.mid_of_floor(floor_no)


## 이 층의 전장 크기와 아군 배치 열(맵마다 넓어진다).
func field_w() -> int:
	return Battle.field_of(floor_no).x


func field_h() -> int:
	return Battle.field_of(floor_no).y


func deploy_cols() -> int:
	return Battle.field_of(floor_no).z


static func _unit(type: String, pip: int, c: int, r: int) -> Dictionary:
	var u := {"type": type, "pip": pip, "boost": 0, "pip2": 0, "boost2": 0, "soul": false, "intel": int(Data.balance()["units"][type]["int"]), "c": c, "r": r, "gear": []}
	var d: Dictionary = Data.balance()["units"][type]
	if d.get("epic", false):  # 에픽: 낙인 눈은 정해져 있고 둘째 칸이 있다
		u["pip"] = int(d.get("pip", pip))
		u["pip2"] = pip if int(d.get("pip", 0)) != pip else (pip % 6) + 1
	return u


func _floor_seed() -> int:
	return Rng.mix(seed_value, floor_no)


## 아군 배치 구역 안이고 막힌 칸(엄폐)이 아닌가.
func can_place(c: int, r: int) -> bool:
	if c < 0 or c >= deploy_cols() or r < 0 or r >= field_h():
		return false
	for e: Dictionary in terrain:
		if int(e["c"]) == c and int(e["r"]) == r and Battle.Terrain.BLOCKING.has(e["k"]):
			return false
	return true


func deploy_slots() -> int:
	return int(Data.balance()["run"]["deploySlots"]) + slots_bought + bonus_slots


static func bench_slots() -> int:
	return int(Data.balance()["run"]["benchSlots"])


func deployed_count() -> int:
	var n := 0
	for u in roster:
		if u["c"] >= 0:
			n += 1
	return n


## 그 자리에 있는 유닛의 편성 번호. 없으면 -1. 대기석은 c = -1.
func unit_at(c: int, r: int) -> int:
	for i in roster.size():
		if roster[i]["c"] == c and roster[i]["r"] == r:
			return i
	return -1


## 정비 단계에서 유닛을 전장 칸(c ≥ 0) 또는 대기석(c = -1, r = 대기석 번호)으로 옮긴다.
## 그 자리에 다른 유닛이 있으면 자리를 맞바꾼다. 출전 칸이 가득 차면 대기석에서 빈 칸으로는 못 나간다.
func move_unit(idx: int, c: int, r: int) -> bool:
	if phase != "deploy" or idx < 0 or idx >= roster.size():
		return false
	var to_bench := c == -1
	if to_bench:
		if r < 0 or r >= bench_slots():
			return false
	elif not can_place(c, r):
		return false
	var me := roster[idx]
	var other := unit_at(c, r)
	if other == idx:
		return false
	if other < 0 and me["c"] < 0 and not to_bench and deployed_count() >= deploy_slots():
		return false
	if other >= 0:
		roster[other]["c"] = me["c"]
		roster[other]["r"] = me["r"]
	me["c"] = c
	me["r"] = r
	return true


func start_battle() -> bool:
	if phase != "deploy" or deployed_count() == 0:
		return false
	var allies: Array[Dictionary] = []
	battle_ids.clear()
	var crown := crown_index()
	for i in roster.size():
		var u := roster[i]
		if u["c"] >= 0:
			battle_ids.append(allies.size())
			allies.append({"type": u["type"], "pip": u["pip"], "boost": u["boost"], "pip2": u["pip2"], "boost2": u["boost2"], "pip3": int(u.get("pip3", 0)), "intel": u["intel"], "soul": u["soul"], "x": u["c"] + 0.5, "y": u["r"] + 0.5, "crown": i == crown,
				"gear": u.get("gear", []), "chips": int(u.get("chips", 0)), "lv": int(u.get("lv", 0))})
		else:
			battle_ids.append(-1)
	battle = Battle.new(_floor_seed(), allies, enemies, installs, int(Data.balance()["perks"]["straight3Len"]) if has_perk("straight3") else 0, floor_no, terrain, {"relics": relics.duplicate(), "encounter": ",".join(encounter())})
	if not armed.is_empty():  # 골라 둔 전투 소모품을 쓴다
		battle.use_items(armed)
		for id in armed:
			items.erase(id)
		armed.clear()
	map_intro = {}
	phase = "battle"
	return true


func _free_bench_slot() -> int:
	for s in bench_slots():
		if unit_at(-1, s) < 0:
			return s
	return -1


func tick() -> void:
	if phase != "battle":
		return
	battle.step()
	if battle.result == "":
		return
	var r: Dictionary = Data.balance()["run"]
	var base := int(r["incomeBase"]) + (floor_no - 1) / int(r["incomeEveryFloors"]) + (int(Data.balance()["relics"]["types"]["purse"]["gold"]) if relics.has("purse") else 0)
	last_base = base
	var win := battle.result == "win"
	if win:
		var diff := 0 if battle.puzzle else maxi(0, battle.score[0] - battle.score[1])  # 퍼즐식엔 킬 점수가 없다
		last_gold = base + mini(int(r["killDiffMaxGold"]), diff / int(r["killDiffPer"]))
		if battle.wipe:
			last_gold += roundi(base * float(r["wipeBonusMult"]))
	else:
		last_gold = base  # 판정패의 수입 절반 감액은 뺐다(2026-12-20)
		lives -= 1
	_collect_stats()
	_meta_tally(win)
	# 유닛 이력(교환 확인 창의 "아까운 제물"): 출전한 판 수와 킬
	for i in roster.size():
		var bid := battle_ids[i]
		if bid >= 0:
			roster[i]["fights"] = int(roster[i].get("fights", 0)) + 1
			roster[i]["kills"] = int(roster[i].get("kills", 0)) + battle.units[bid].kills
			roster[i]["saw"] = int(roster[i].get("saw", 0)) + battle.units[bid].saw
			if battle.chip_gain.has(bid):  # 칩 삼키는 고블린: 런 끝까지 공격력 누적
				roster[i]["chips"] = int(roster[i].get("chips", 0)) + int(battle.chip_gain[bid])
	# 쓰러진 결사 유닛은 런에서 사라진다.
	last_lost.clear()
	for i in range(roster.size() - 1, -1, -1):
		var id := battle_ids[i]
		if id >= 0 and battle.units[id].gone:
			last_lost.push_front(roster[i]["type"])
			roster.remove_at(i)
			battle_ids.remove_at(i)
	if has_perk("ledger"):  # 퍽 "피의 장부": 쓰러진 결사 1마리당 골드
		last_gold += last_lost.size() * int(Data.balance()["perks"]["ledgerGold"])
	last_boss = 0
	if is_boss_floor():
		boss_wipe = win and battle.wipe
		if win:  # 보스 처치 보너스(밸런스 제안값)
			last_boss = int(r["bossGold"])
			last_gold += last_boss
			essence += int(r["bossEssence"])
	last_gold += battle.gold_bonus  # 처치 골드(칩 방패·칩 삼키는 고블린)
	gold += last_gold
	last_altar = battle.altar_essence + battle.essence_bonus
	essence += last_altar
	# 이기면 전리품 카드 3장 중 1(♣ 설치물 / ♦ 장비·소모품 / ♥ 퍽, 유닛 없음). 지면 없다.
	choices.clear()
	if lives > 0 and win:
		var roll := Rng.new(Rng.mix(_floor_seed(), 0x91f7))
		for c: Dictionary in Cards.loot(roll, int(Gear.data()["loot"]["offer"]), perks, bans, Cards.series(Cards.series_of_floor(floor_no))):
			choices.append(c)
	if lives <= 0:
		phase = "over"
	elif floor_no >= int(r["floors"]):
		phase = "clear"
	else:
		phase = "won" if win else "lost"


## 메인 화면 정산서(VIP 테이블 settle)에 넘길 기록을 쌓는다.
func _meta_tally(win: bool) -> void:
	var ms := meta_stats
	var all_bound := true
	var fielded := 0
	for i in roster.size():
		if battle_ids[i] < 0:
			continue
		fielded += 1
		if roster[i]["soul"]:
			all_bound = false
		if Data.balance()["demons"]["types"].has(str(roster[i]["type"])):
			ms["demon_used"] = 1
	if not win:
		ms["streak"] = 0
		return
	ms["floors"] = int(ms["floors"]) + 1
	ms["streak"] = int(ms["streak"]) + 1
	ms["clean_streak"] = maxi(int(ms["clean_streak"]), int(ms["streak"]))
	if all_bound and fielded > 0:
		ms["bound_only_floors"] = int(ms["bound_only_floors"]) + 1
	if is_boss_floor():
		ms["bosses"] = int(ms["bosses"]) + 1
		if floor_no == 20 and int(ms["demon_used"]) == 0:
			ms["no_demon_boss20"] = 1


## 정산서에 넘길 값(vip_table.settle). run_end = "over" / "clear" / "quit".
func meta_result() -> Dictionary:
	var out := {}
	for k: String in ["floors", "bosses", "bound_only_floors", "yacht_hands", "no_demon_boss20", "clean_streak"]:
		out[k] = int(meta_stats[k])
	out["demons"] = int(meta_stats.get("demons", 0))
	out["made"] = (meta_stats.get("made", []) as Array).duplicate()  # 이번 런에 처음 만들어 본 유닛(승급·변이·혼혈·72악마) → 메인 화면 해금 조건
	out["run_end"] = phase if phase in ["over", "clear"] else "quit"
	return out


## 결과 창의 배치 단서: 처음 선 칸별로 받은 피해, 가장 많이 때린 유닛.
func _collect_stats() -> void:
	var heat := {}
	var hot := [-1, -1]
	var hot_taken := 0
	var top := ""
	var top_dealt := 0
	var top_kills := 0
	for i in roster.size():
		var id := battle_ids[i]
		if id < 0:
			continue
		var u := battle.units[id]
		var key := "%d,%d" % [roster[i]["c"], roster[i]["r"]]
		heat[key] = int(heat.get(key, 0)) + u.taken
		if int(heat[key]) > hot_taken:
			hot_taken = int(heat[key])
			hot = [roster[i]["c"], roster[i]["r"]]
		if u.dealt > top_dealt:
			top_dealt = u.dealt
			top_kills = u.kills
			top = u.type
	last_stats = {"heat": heat, "hot": hot, "hotTaken": hot_taken, "top": top, "topDealt": top_dealt, "topKills": top_kills}


## 출전한 유닛 종류 목록(시너지 계산용). extra를 주면 그 유닛을 더한 것처럼.
func deployed_allies(extra: String = "", without: int = -1) -> Array:
	var out: Array = []
	for i in roster.size():
		if int(roster[i]["c"]) >= 0 and i != without:
			out.append({"type": roster[i]["type"]})
	if extra != "":
		out.append({"type": extra})
	return out


## 버퍼 3(몰아주기)이 켜졌나.
func crown_active() -> bool:
	return int(Battle.synergy_count(deployed_allies()).get("buffer", {}).get("level", 0)) >= 3


## 왕관 쓴 출전 유닛 번호(정하지 않았으면 버퍼가 아닌 아군 중 공격이 가장 센 아군, 가정). 몰아주기가 꺼져 있으면 -1.
func crown_index() -> int:
	if not bool(Data.balance()["lineage"]["enabled"]) or not crown_active():
		return -1
	var best := -1
	var best_atk := -1.0
	for i in roster.size():
		var u := roster[i]
		if int(u["c"]) < 0:
			continue
		if bool(u.get("crown", false)):
			return i
		var d: Dictionary = Data.balance()["units"][u["type"]]
		var atk := float(d["atk"]) * (1.0 if u["soul"] else 1.0 + float(Data.balance()["contract"]["pactAtk"]))
		if (d.get("roles", []) as Array).has("buffer"):  # 버퍼끼리 몰아주면 헛되니 버퍼 아닌 아군 먼저
			atk -= 10000.0
		if atk > best_atk:
			best_atk = atk
			best = i
	return best


## 왕관을 다른 출전 유닛에게 옮긴다(배치 단계에서만).
func set_crown(idx: int) -> bool:
	if phase != "deploy" or idx < 0 or idx >= roster.size() or int(roster[idx]["c"]) < 0 or not crown_active():
		return false
	for u in roster:
		u.erase("crown")
	roster[idx]["crown"] = true
	return true


## 지금 출전한 유닛들의 편성 족보.
func deploy_combo() -> Dictionary:
	var pips: Array = []
	for u in roster:
		if u["c"] >= 0:
			pips.append(u["pip"])
	return Pips.combo(pips)


## 이번 전투 결과로 정해지는 다음 요트 굴림 횟수.
func yacht_rolls() -> int:
	if battle == null or battle.result == "":
		return 0
	var key := "wipe" if battle.wipe else battle.result
	return int(Data.balance()["yachtRolls"][key]) + (battle.roll_bonus if battle.result == "win" else 0) + (int(Data.balance()["relics"]["types"]["dice"]["rolls"]) if relics.has("dice") else 0)


# ---------------------------------------------------------------- 승급

## 두 유닛을 합칠 수 있는가: 정비 단계, 서로 다른 유닛, 같은 종류, 다음 등급이 있음.
func can_merge(a: int, b: int) -> bool:
	if phase != "deploy" or a == b or a < 0 or b < 0 or a >= roster.size() or b >= roster.size():
		return false
	return merge_result(str(roster[a]["type"]), str(roster[b]["type"])) != ""


## 두 종류를 합치면 나오는 일반 결과(변이 선택지는 merge_options). 못 합치면 "".
## 같은 종류 → next. 데블고블린 조합식(서로 다른 계통 중급). 변이 중급 + 같은 계통(같은 next) 일반 중급·변이 → 상급.
static func merge_result(ta: String, tb: String) -> String:
	var u: Dictionary = Data.balance()["units"]
	var mu: Dictionary = Data.balance()["mutations"]
	if ta == tb and u[ta].has("next") and not u[ta].get("epic", false):
		return str(u[ta]["next"])
	for m: String in mu:
		if mu[m] is Dictionary and mu[m].has("recipe"):
			var rc: Array = mu[m]["recipe"]
			if (rc[0] == ta and rc[1] == tb) or (rc[0] == tb and rc[1] == ta):
				return m
	var up: Dictionary = mu.get("upgrade", {})
	for pair in [[ta, tb], [tb, ta]]:
		var m: String = pair[0]
		var o: String = pair[1]
		if up.has(m):
			var target := str(up[m])
			if o == m or str(u[o].get("next", "")) == target or str(up.get(o, "")) == target:
				return target
	return ""


## 승급 때 고를 수 있는 결과: 첫째가 일반, 조건을 채운 변이가 뒤에 붙는다.
func merge_options(a: int, b: int) -> Array:
	var ta := str(roster[a]["type"])
	var tb := str(roster[b]["type"])
	var base := merge_result(ta, tb)
	if base == "":
		return []
	var out: Array = [base]
	if ta != tb:
		return out
	var mu: Dictionary = Data.balance()["mutations"]
	for m: String in mu:
		if not (mu[m] is Dictionary) or str(mu[m].get("from", "")) != ta:
			continue
		var ok := false
		for x in [roster[a], roster[b]]:
			if mu[m].has("killsAtLeast") and int(x.get("kills", 0)) >= int(mu[m]["killsAtLeast"]):
				ok = true
			if mu[m].has("sawFallAtLeast") and int(x.get("saw", 0)) >= int(mu[m]["sawFallAtLeast"]):
				ok = true
		if ok:
			out.append(m)
	return out


## 승급 결과를 미리 계산한다. keep: 중급에서 서로 다른 눈 중 남길 눈(0이면 아직 안 고름).
## {type, slots, pip, boost, pip2, boost2, intel(두 재료 중 높은 값 +1), choose: 고를 눈 목록(고를 것이 없으면 빈 배열), dropped: 사라지는 눈}
func merge_preview(a: int, b: int, keep: int = 0, pick: String = "") -> Dictionary:
	var ua := roster[a]
	var ub := roster[b]
	var opts := merge_options(a, b)
	var next: String = pick if pick != "" and opts.has(pick) else str(opts[0])
	var tier := int(Data.balance()["units"][next]["tier"])
	var slots := int(Data.balance()["merge"]["pipSlots"][tier])
	var mx := int(Data.balance()["merge"]["boostMax"])
	var intel := mini(int(Data.balance()["merge"]["intMax"]), maxi(ua["intel"], ub["intel"]) + 1)
	var out := {"type": next, "options": opts, "slots": slots, "pip": 0, "boost": 0, "pip2": 0, "boost2": 0, "intel": intel, "soul": ua["soul"] or ub["soul"], "choose": [], "dropped": 0}
	if ua["pip"] == ub["pip"]:
		out["pip"] = ua["pip"]
		out["boost"] = mini(mx, maxi(ua["boost"], ub["boost"]) + 1)
	elif slots >= 2 or has_perk("twin"):  # 퍽 "쌍둥이 낙인": 중급도 두 눈을 남긴다
		out["pip"] = ub["pip"]
		out["boost"] = ub["boost"]
		out["pip2"] = ua["pip"]
		out["boost2"] = ua["boost"]
	else:
		out["choose"] = [ub["pip"], ua["pip"]]
		if keep == ub["pip"] or keep == ua["pip"]:
			var src := ub if keep == ub["pip"] else ua
			out["pip"] = keep
			out["boost"] = src["boost"]
			out["dropped"] = ua["pip"] if keep == ub["pip"] else ub["pip"]
	return out


## a를 b에 겹쳐 승급한다. 결과는 b의 자리에 선다. 고를 눈이 있는데 keep이 틀리면 거절.
## pick: 변이를 고르면 그 키(merge_options 안). 결과는 b의 장비를 그대로 달고, a의 장비는 가방으로 돌아온다.
func merge(a: int, b: int, keep: int = 0, pick: String = "") -> bool:
	if not can_merge(a, b):
		return false
	var p := merge_preview(a, b, keep, pick)
	if p["pip"] == 0:
		return false
	var ub := roster[b]
	_refund_gear(roster[a])
	roster[b] = {"type": p["type"], "pip": p["pip"], "boost": p["boost"], "pip2": p["pip2"], "boost2": p["boost2"], "intel": p["intel"], "soul": p["soul"], "c": ub["c"], "r": ub["r"],
		"fights": maxi(int(roster[a].get("fights", 0)), int(ub.get("fights", 0))), "kills": int(roster[a].get("kills", 0)) + int(ub.get("kills", 0)),
		"saw": int(roster[a].get("saw", 0)) + int(ub.get("saw", 0)), "gear": ub.get("gear", []).duplicate(),
		"lv": maxi(int(roster[a].get("lv", 0)), int(ub.get("lv", 0)))}
	roster.remove_at(a)
	_note_made(str(p["type"]))
	return true


## 이번 런에 만들어 본 유닛을 적는다(메인 화면 해금 조건: 변이·혼혈 발견, 상급 처음 만들기 등).
func _note_made(type: String) -> void:
	var made: Array = meta_stats.get("made", [])
	if not made.has(type):
		made.append(type)
	meta_stats["made"] = made


## 혼 계약 값(골드). 등급마다 다르고 한 번 맺으면 영구다.
func contract_cost(idx: int) -> int:
	var tier := mini(2, int(Data.balance()["units"][roster[idx]["type"]]["tier"]))
	var cost := int(Data.balance()["contract"]["cost"][tier])
	if Data.balance()["units"][roster[idx]["type"]].get("epic", false):
		cost = int(Data.balance()["epics"]["contractCost"])
	if free_contracts > 0:
		return 0
	return ceili(cost / 2.0) if has_perk("halfPact") else cost


func can_contract(idx: int) -> bool:
	return phase == "deploy" and idx >= 0 and idx < roster.size() and not roster[idx]["soul"] and gold >= contract_cost(idx)


func contract(idx: int) -> bool:
	if not can_contract(idx):
		return false
	gold -= contract_cost(idx)
	free_contracts = maxi(0, free_contracts - 1)
	roster[idx]["soul"] = true
	return true


func can_take() -> bool:
	return not choices.is_empty()


## 전리품 3장 중 하나를 가진다. 둘 곳이 없으면 정수로 바뀐다(헛카드 없음).
func pick_reward(i: int) -> bool:
	if not phase in ["won", "lost"] or i < 0 or i >= choices.size():
		return false
	gain_card(choices[i])
	choices.clear()
	return true


## 전리품을 안 고르고 넘기면 골드.
func skip_reward() -> bool:
	if not phase in ["won", "lost"] or choices.is_empty():
		return false
	gold += int(Cards.pk()["skipGold"])
	choices.clear()
	return true


## 결과 창에서 요트로 넘어간다.
func to_yacht() -> bool:
	if not phase in ["won", "lost"]:
		return false
	choices.clear()
	yacht = Yacht.new(Rng.mix(_floor_seed(), 0x7ac), yacht_rolls(), last_base * int(Data.balance()["yacht"]["betMaxIncomeMult"]))
	phase = "yacht"
	return true


func yacht_roll() -> bool:
	if phase != "yacht":
		return false
	if yacht.rolled == 0:
		yacht.bet = mini(yacht.bet, gold)
		gold -= yacht.bet
	var ok := yacht.roll()
	if ok and heirloom and yacht.rolled == 1:
		heirloom = false
		var cnt := {}
		for v in yacht.dice:
			cnt[v] = int(cnt.get(v, 0)) + 1
		var best: int = yacht.dice[0]
		for v in cnt:
			if int(cnt[v]) > int(cnt[best]) or (int(cnt[v]) == int(cnt[best]) and int(v) > best):
				best = int(v)
		var lo := 0
		for j in yacht.dice.size():
			if yacht.dice[j] != best and (yacht.dice[lo] == best or yacht.dice[j] < yacht.dice[lo]):
				lo = j
		yacht.dice[lo] = best
		yacht.held[lo] = true
	return ok


func interest() -> int:
	var y: Dictionary = Data.balance()["yacht"]
	var mx := int(Data.balance()["perks"]["usuryInterestMax"]) if has_perk("usury") else int(y["interestMax"])
	return mini(mx, gold / int(y["interestPer"]))


## 잭팟 배율. 퍽 "도박사의 손"이 있으면 요트·포카드 배율이 오른다.
func jackpot_mult(kind: String) -> float:
	var g: Dictionary = Data.balance()["perks"]["gamblerJackpot"]
	if has_perk("gambler") and g.has(kind):
		return float(g[kind])
	return float(Data.balance()["yacht"]["jackpot"].get(kind, 0))


## 지금 족보로 받을 것을 미리 계산한다(화면의 "지금 멈추면"과 받기가 같은 계산을 쓴다).
func yacht_preview() -> Dictionary:
	var y: Dictionary = Data.balance()["yacht"]
	var kind := yacht.kind()
	var rw: Dictionary = y["rewards"].get(kind, {})
	var units := int(rw.get("lesser", 0)) + int(rw.get("mid", 0)) + int(rw.get("high", 0))
	var tier := 2 if rw.has("high") else (1 if rw.has("mid") else 0)
	var free := 0
	for s in bench_slots():
		if unit_at(-1, s) < 0:
			free += 1
	var payout := roundi(yacht.bet * jackpot_mult(kind)) if yacht.bet > 0 else 0
	return {"kind": kind, "units": mini(units, free), "lost": maxi(0, units - free), "essence": int(rw.get("essence", 0)), "gold": int(rw.get("gold", 0)),
		"payout": payout, "interest": interest() if yacht.bet == 0 else 0, "pip": Yacht.main_pip(yacht.dice), "tier": tier}


## 지금 족보로 받고 다음 층으로 간다. 한 번도 굴리지 않았으면 받을 수 없다.
func yacht_take() -> bool:
	if phase != "yacht" or yacht.rolled == 0:
		return false
	var p := yacht_preview()
	var types: Array = unlocked_types(int(p["tier"]))
	var roll := Rng.new(Rng.mix(_floor_seed(), 0x5e1))
	for i in p["units"]:
		roster.append(_unit(types[roll.int_below(types.size())], p["pip"], -1, _free_bench_slot()))
	essence += p["essence"]
	gold += p["gold"] + p["payout"] + p["interest"]
	if yacht_mirror and yacht.bet > 0 and p["payout"] == 0:  # 거울 동전
		gold += int(yacht.bet * float(Gear.data()["consumables"]["mirror"]["refund"]))
	yacht_mirror = false
	yacht_used.clear()
	if str(p["kind"]) != "none":
		meta_stats["yacht_hands"] = int(meta_stats["yacht_hands"]) + 1
	if p["kind"] == str(Cards.pk()["goldenChip"]):
		golden_chip = true
	last_yacht = p
	phase = "won"
	if is_boss_floor() and floor_no < int(Data.balance()["run"]["floors"]):
		_begin_ritual()
		return true
	return next_floor()


func next_floor() -> bool:
	if phase != "won" and phase != "lost":
		return false
	choices.clear()
	yacht = null
	floor_no += 1
	packs_bought = 0
	battle = null
	_roll_floor()
	_roll_shop()
	_save_layout()
	phase = "deploy"
	return true


## 정비를 시작할 때의 자리를 적어 둔다.
func _save_layout() -> void:
	_layout.clear()
	for u in roster:
		_layout.append([u["c"], u["r"]])


## 유닛 자리를 이번 층 정비를 시작할 때로 되돌릴 수 있는가. 승급으로 유닛 수가 바뀌면 못 한다.
func can_reset_layout() -> bool:
	if phase != "deploy" or _layout.size() != roster.size():
		return false
	for i in roster.size():
		if roster[i]["c"] != _layout[i][0] or roster[i]["r"] != _layout[i][1]:
			return true
	return false


func reset_layout() -> bool:
	if not can_reset_layout():
		return false
	for i in roster.size():
		roster[i]["c"] = _layout[i][0]
		roster[i]["r"] = _layout[i][1]
	return true


# ---------------------------------------------------------------- 설치물

func _roll_shop() -> void:
	var d: Dictionary = Data.balance()["installs"]
	var pool: Array = d["pool"].duplicate()
	var roll := Rng.new(Rng.mix(_floor_seed(), 0x5409))
	shop.clear()
	for i in mini(int(d["shopSlots"]), pool.size()):
		shop.append(pool.pop_at(roll.int_below(pool.size())))
	essence_bought = 0


# ---------------------------------------------------------------- 출전 칸(상점은 없앴다. 기물은 하우스 팩으로만)

func owned_count(type: String) -> int:
	var n := 0
	for u in roster:
		if u["type"] == type:
			n += 1
	return n


## 다음 출전 칸 값. 더 살 수 없으면 -1.
func slot_cost() -> int:
	var sh: Dictionary = Data.balance()["shop"]
	var costs: Array = sh["deployCosts"]
	if deploy_slots() >= int(sh["deployMax"]) or slots_bought >= costs.size():
		return -1
	return int(costs[slots_bought])


func can_buy_slot() -> bool:
	return phase == "deploy" and slot_cost() > 0 and gold >= slot_cost()


func buy_slot() -> bool:
	if not can_buy_slot():
		return false
	gold -= slot_cost()
	slots_bought += 1
	return true


## 상점 정수 한 개 값과 이번 층에 더 살 수 있는 수.
func essence_cost() -> int:
	return int(Data.balance()["shop"]["essenceCost"])


func essence_left() -> int:
	return maxi(0, int(Data.balance()["shop"]["essencePerFloor"]) - essence_bought)


func can_buy_essence() -> bool:
	return phase == "deploy" and essence_left() > 0 and gold >= essence_cost()


func buy_essence() -> bool:
	if not can_buy_essence():
		return false
	gold -= essence_cost()
	essence_bought += 1
	essence += 1
	return true


# ---------------------------------------------------------------- 유닛 녹이기

## 녹이면 받는 것 {essence, gold}. 값은 계승 환산과 같다(하급 금화 1, 중급 정수 1, 상급 정수 2).
static func melt_value(type: String) -> Dictionary:
	var sh: Dictionary = Data.balance()["shop"]
	var t := mini(2, int(Data.balance()["units"][type]["tier"]))
	var es: Array = sh["meltEssence"]
	var e := int(es[mini(t, es.size() - 1)])
	return {"essence": e, "gold": int(sh["meltGoldLow"]) if t == 0 else 0}


## 정비 중 언제든. 72악마는 녹일 수 없고, 마지막 한 마리도 녹일 수 없다.
func can_melt(idx: int) -> bool:
	return phase == "deploy" and idx >= 0 and idx < roster.size() and not is_named(roster[idx]["type"]) and not is_epic(roster[idx]["type"]) and roster.size() > 1


func melt(idx: int) -> bool:
	if not can_melt(idx):
		return false
	var v := melt_value(roster[idx]["type"])
	essence += int(v["essence"])
	gold += int(v["gold"])
	_refund_gear(roster[idx])
	roster.remove_at(idx)
	_save_layout()
	return true


# ---------------------------------------------------------------- 72악마 교환

static func demon_types() -> Array:
	return Data.balance()["demons"]["order"]


static func demon_def(id: String) -> Dictionary:
	return Data.balance()["demons"]["types"][id]


## 조합식 재료를 지금 가진 유닛에 맞춰 본다. 대기석 유닛을 먼저 쓴다.
## {mats: [{type, idx(-1이면 없음)}], have, essence, essence_ok, locked(아직 얻을 수 없는 재료), ready}
func demon_state(id: String) -> Dictionary:
	var d := demon_def(id)
	var used := {}
	var mats: Array = []
	var have := 0
	for m: String in d["mats"]:
		var pick := -1
		for pass_bench in [true, false]:
			for i in roster.size():
				if used.has(i) or not _mat_ok(str(roster[i]["type"]), m):
					continue
				if (roster[i]["c"] < 0) == pass_bench:
					pick = i
					break
			if pick >= 0:
				break
		if pick >= 0:
			used[pick] = true
			have += 1
		mats.append({"type": m, "idx": pick})
	var locked := false
	var sealed := bans.has(id)  # 메인 화면 마도서에서 아직 해금 안 됐거나 금지한 악마
	for m: String in d["mats"]:
		if not m.begins_with("*") and not Data.balance()["units"].has(m):
			locked = true
	var ess := int(d["essence"])
	return {"mats": mats, "have": have, "essence": ess, "essence_ok": essence >= ess, "locked": locked or sealed, "sealed": sealed,
		"ready": phase == "deploy" and not locked and not sealed and have == mats.size() and essence >= ess}


## 재료 칸 m에 이 유닛을 바칠 수 있나. "*tier2" = 상급 아무거나(에픽·72악마 제외).
static func _mat_ok(type: String, m: String) -> bool:
	if m == "*tier2":
		var d: Dictionary = Data.balance()["units"][type]
		return int(d["tier"]) == 2 and not d.get("epic", false) and not d.get("named", false)
	return type == m


## 72악마를 부른다: 재료를 바치고 정수를 낸다. 악마는 첫 재료 자리에 서고, 재료의 눈을 물려받는다.
func exchange(id: String) -> bool:
	var st := demon_state(id)
	if not st["ready"]:
		return false
	var a: Dictionary = roster[st["mats"][0]["idx"]]
	var b: Dictionary = roster[st["mats"][1]["idx"]]
	var roll := Rng.new(Rng.mix(_floor_seed(), 0xde70 + demon_types().find(id)))
	var u := _unit(id, int(a["pip"]), int(a["c"]), int(a["r"]))
	u["pip2"] = int(b["pip"])
	u["pip3"] = 1 + roll.int_below(6)
	u["soul"] = true  # 72악마는 항상 혼 계약
	var idx: Array = [st["mats"][0]["idx"], st["mats"][1]["idx"]]
	_refund_gear(a)
	_refund_gear(b)
	idx.sort()
	roster.remove_at(idx[1])
	roster.remove_at(idx[0])
	roster.append(u)
	essence -= int(st["essence"])
	last_demon = id
	meta_stats["demons"] = int(meta_stats.get("demons", 0)) + 1
	_note_made(id)
	_save_layout()
	return true


## 교환하면 출전 편성이 어떻게 바뀌나(계약서 탭의 "부르면 깨지는 것").
## {combo: [전, 후], lineage: {line: [전 단계, 후 단계, 전 수, 후 수]}}
func exchange_preview(id: String) -> Dictionary:
	var st := demon_state(id)
	var before: Array = []
	var after: Array = []
	var gone := {}
	for m: Dictionary in st["mats"]:
		if int(m["idx"]) >= 0:
			gone[int(m["idx"])] = true
	for i in roster.size():
		if roster[i]["c"] >= 0:
			before.append(roster[i])
			if not gone.has(i):
				after.append(roster[i])
	var first := int(st["mats"][0]["idx"])
	if first >= 0 and roster[first]["c"] >= 0:
		after.append({"type": id, "pip": roster[first]["pip"]})
	var pb: Array = []
	var pa: Array = []
	for u: Dictionary in before:
		pb.append(u["pip"])
	for u: Dictionary in after:
		pa.append(u["pip"])
	var lb := Battle.lineage_count(before)
	var la := Battle.lineage_count(after)
	var lin := {}
	for line: String in lb:
		lin[line] = [lb[line]["level"], la[line]["level"], lb[line]["n"], la[line]["n"]]
	return {"combo": [Pips.combo(pb), Pips.combo(pa)], "lineage": lin}


## 지금 부를 수 있는 72악마 수(계약서 탭의 빨간 숫자).
func demons_ready() -> int:
	var n := 0
	for id: String in demon_types():
		if demon_state(id)["ready"]:
			n += 1
	return n


func toggle_pin(id: String) -> bool:
	if pins.has(id):
		pins.erase(id)
		return true
	if pins.size() >= 3 or not Data.balance()["demons"]["types"].has(id):
		return false
	pins.append(id)
	return true


static func is_named(type: String) -> bool:
	return bool(Data.balance()["units"][type].get("named", false))


static func is_epic(type: String) -> bool:
	return bool(Data.balance()["units"][type].get("epic", false))


func map_no() -> int:
	return (floor_no - 1) / int(Data.balance()["run"]["floorsPerMap"])


func install_limit() -> int:
	var lim: Array = Data.balance()["installs"]["limitByMap"]
	return int(lim[mini(map_no(), lim.size() - 1)]) + (int(Data.balance()["perks"]["architectAdd"]) if has_perk("architect") else 0)


func is_boss_floor() -> bool:
	return floor_no % int(Data.balance()["run"]["floorsPerMap"]) == 0


static func install_cost(type: String) -> int:
	return int(Data.balance()["installs"]["types"][type]["cost"])


func install_at(c: int, r: int) -> int:
	for i in installs.size():
		if installs[i]["c"] == c and installs[i]["r"] == r:
			return i
	return -1


## 설치물을 놓을 빈 칸: 유닛도 설치물도 없는 칸을 먼저, 없으면 설치물만 없는 칸.
func _free_install_cell() -> Vector2i:
	var fallback := Vector2i(-1, -1)
	for c in deploy_cols():
		for r in field_h():
			if install_at(c, r) >= 0 or not can_place(c, r):
				continue
			if unit_at(c, r) < 0:
				return Vector2i(c, r)
			if fallback.x < 0:
				fallback = Vector2i(c, r)
	return fallback


func can_buy(i: int) -> bool:
	return phase == "deploy" and i >= 0 and i < shop.size() and gold >= install_cost(shop[i]) and installs.size() < install_limit() and _free_install_cell().x >= 0


func buy(i: int) -> bool:
	if not can_buy(i):
		return false
	var cell := _free_install_cell()
	var type := shop[i]
	gold -= install_cost(type)
	installs.append({"type": type, "c": cell.x, "r": cell.y, "paid": install_cost(type)})
	shop.remove_at(i)
	return true


func move_install(i: int, c: int, r: int) -> bool:
	if phase != "deploy" or i < 0 or i >= installs.size() or not can_place(c, r):
		return false
	var other := install_at(c, r)
	if other >= 0 and other != i:
		return false
	installs[i]["c"] = c
	installs[i]["r"] = r
	return true


func sell_value(i: int) -> int:
	return int(installs[i]["paid"] * float(Data.balance()["installs"]["sellRatio"]))


func sell(i: int) -> bool:
	if phase != "deploy" or i < 0 or i >= installs.size():
		return false
	gold += sell_value(i)
	installs.remove_at(i)
	return true


# ---------------------------------------------------------------- 맵 전환과 계승 의식

func has_perk(id: String) -> bool:
	return perks.has(id)


static func perk_cost(id: String) -> int:
	return int(Data.balance()["perks"]["types"][id]["cost"])


## 유물 의식(맵 끝 보스 층 요트 뒤, 2026-12-21 사용자 지시): 가진 유닛 중 무작위 하나와 아직 없는 유물 하나만 다음 맵으로.
## 나머지 유닛·설치물·장비·소모품·금화는 남기지 않는다(정수는 72악마 공물이라 남는다). 새 맵은 그 맵 시리즈 시작 공통팩으로 연다.
func _begin_ritual() -> void:
	keep.clear()
	perk_offer.clear()
	choices.clear()
	yacht = null
	phase = "ritual"
	var roll := Rng.new(Rng.mix(_floor_seed(), 0x9e2c))
	var cand: Array = []
	for i in roster.size():
		if not is_named(roster[i]["type"]):
			cand.append(i)
	heir = int(cand[roll.int_below(cand.size())]) if not cand.is_empty() else -1
	var pool: Array = []
	for id: String in Data.balance()["relics"]["pool"]:
		if not relics.has(id):
			pool.append(id)
	relic_offer = str(pool[roll.int_below(pool.size())]) if not pool.is_empty() else ""


static func relic_ids() -> Array:
	return Data.balance()["relics"]["pool"]


func can_finish_ritual() -> bool:
	return phase == "ritual"


## 의식을 마친다: 데려갈 유닛 하나(장비는 그대로)와 유물 하나만 들고 다음 맵 첫 층으로.
func finish_ritual() -> bool:
	if not can_finish_ritual():
		return false
	var names: Array = []
	var new_roster: Array[Dictionary] = []
	if heir >= 0 and heir < roster.size():
		var u: Dictionary = roster[heir]
		u["soul"] = true  # 살아남은 하나는 계약을 맺은 채
		u["c"] = -1
		u["r"] = 0
		new_roster.append(u)
		names.append(["u", u["type"]])
	if relic_offer != "":
		relics.append(relic_offer)
		names.append(["r", relic_offer])
	roster = new_roster
	installs.clear()
	gear_bag.clear()
	items.clear()
	armed.clear()
	gold = 0
	heir = -1
	relic_offer = ""
	keep.clear()
	perk_offer.clear()
	boss_wipe = false
	phase = "won"
	next_floor()
	# 새 맵 시작 공통팩(그 맵 시리즈). 데려온 유닛은 앞줄 가운데에.
	pending_packs.append("start")
	if not roster.is_empty():
		var at := _free_unit_cell()
		roster[0]["c"] = at.x
		roster[0]["r"] = at.y
	_save_layout()
	map_intro = {"map": map_no(), "kept": names, "essence": 0, "gold": 0}
	return true


# ---------------------------------------------------------------- 저장(맵 첫 층 정비에서만)

func can_save() -> bool:
	return phase == "deploy"


func to_save() -> Dictionary:
	return {"v": 1, "seed": seed_value, "floor": floor_no, "gold": gold, "lives": lives, "essence": essence, "slots": slots_bought, "pins": pins.duplicate(),
		"roster": roster.duplicate(true), "installs": installs.duplicate(true), "perks": perks.duplicate(), "intro": map_intro.duplicate(true),
		"bag": gear_bag.duplicate(), "items": items.duplicate(), "pity": pity, "housePacks": house_packs, "chip": golden_chip, "pending": pending_packs.duplicate(), "bans": bans.duplicate(), "metaPins": meta_pins.duplicate(), "setup": setup.duplicate(true),
		"freeContracts": free_contracts, "bonusSlots": bonus_slots, "heirloom": heirloom, "meta": meta_stats.duplicate(), "gilded": Cards.gilded.duplicate(), "relics": relics.duplicate()}


## 저장본으로 런을 되살린다. 적과 상점은 시드로 다시 만든다(같은 층이면 같은 결과).
static func from_save(d: Dictionary) -> RefCounted:
	var run = (load("res://src/logic/run.gd") as GDScript).new(int(d["seed"]))
	run.floor_no = int(d["floor"])
	run.gold = int(d["gold"])
	run.lives = int(d["lives"])
	run.essence = int(d["essence"])
	run.slots_bought = int(d.get("slots", 0))
	for id: String in d.get("pins", []):
		run.pins.append(id)
	run.roster.clear()
	for u: Dictionary in d["roster"]:
		var x := {}
		for k: String in u:
			x[k] = u[k] if u[k] is bool else int(u[k]) if (u[k] is float or u[k] is int) else (u[k].duplicate() if u[k] is Array else u[k])
		run.roster.append(x)
	run.installs.clear()
	for it: Dictionary in d["installs"]:
		run.installs.append({"type": it["type"], "c": int(it["c"]), "r": int(it["r"]), "paid": int(it["paid"])})
	run.perks.clear()
	for p: String in d["perks"]:
		run.perks.append(p)
	run.map_intro = d.get("intro", {})
	run.gear_bag.clear()
	run.items.clear()
	run.bans.clear()
	run.meta_pins.clear()
	for g: String in d.get("bag", []):
		run.gear_bag.append(g)
	for g: String in d.get("items", []):
		run.items.append(g)
	run.pity = int(d.get("pity", 0))
	run.house_packs = int(d.get("housePacks", 0))
	run.pending_packs.clear()
	for g: String in d.get("pending", []):
		run.pending_packs.append(g)
	run.golden_chip = bool(d.get("chip", false))
	for g: String in d.get("bans", []):
		run.bans.append(g)
	for g: String in d.get("metaPins", []):
		run.meta_pins.append(g)
	run.setup = d.get("setup", {})
	run.free_contracts = int(d.get("freeContracts", 0))
	run.bonus_slots = int(d.get("bonusSlots", 0))
	run.heirloom = bool(d.get("heirloom", false))
	run.relics.clear()
	for g: String in d.get("relics", []):
		run.relics.append(g)
	var ms: Dictionary = d.get("meta", {})
	for k: String in ms:
		run.meta_stats[k] = (ms[k] as Array).duplicate() if ms[k] is Array else int(ms[k])
	Cards.gilded = (d.get("gilded", []) as Array).duplicate()
	run.opened.clear()
	run._roll_floor()
	run._roll_shop()
	run._save_layout()
	run.phase = "deploy"
	return run



# ---------------------------------------------------------------- 메인 화면 런 설정

## VIP 테이블에서 받은 설정 {perks, bans, pins}. 카드 키는 바인더 키라 런 키로 옮긴다.
## 메인 화면(VIP 테이블)에서 받은 설정. {perks, bans, pins: 바인더 카드 키, locked: 마도서에 없는 카드 키, gilded: 금박 카드 키}
## locked는 금지와 같이 이번 런 뽑기(유닛 상점·카드팩·전리품)에서 빠지고, gilded는 1.5배 잘 나온다.
func _apply_setup(d: Dictionary) -> void:
	setup = d.duplicate(true)
	for k in d.get("bans", []) + d.get("locked", []):
		var id := meta_key(str(k))
		if id != "" and not bans.has(id):
			bans.append(id)
	for k in d.get("pins", []):
		var id := meta_key(str(k))
		if id != "":
			meta_pins.append(id)
	var g: Array = []
	for k in d.get("gilded", []):
		var id := meta_key(str(k))
		if id != "":
			g.append(id)
	Cards.gilded = g
	for k in d.get("perks", []):
		_start_perk(str(k))


## 시작 퍽(♥ 카드). 수치는 봇 초안.
func _start_perk(k: String) -> void:
	var roll := Rng.new(Rng.mix(seed_value, 0x57a7 + k.hash() % 9973))
	match k:
		"prepaid":  # 선불 칩: 시작 골드 +4
			gold += 4
		"regular":  # 단골 손님: 하급 2마리를 더 받아 5마리 중 3마리를 골라 내보낸다
			for i in 2:
				var slot := _free_bench_slot()
				if slot >= 0:
					var ok := unlocked_types(0)
					roster.append(_unit(str(ok[roll.int_below(ok.size())]), 1 + roll.int_below(6), -1, slot))
		"ace":  # 숨긴 에이스: 요트 아이템 1개
			var pool: Array = Cards.consumable_pool(0).filter(func(id: String) -> bool: return not is_battle_item(id))
			if not pool.is_empty() and items.size() < int(Gear.data()["carry"]):
				items.append(str(pool[roll.int_below(pool.size())]))
		"credit":  # 외상 계약: 첫 혼 계약 무료
			free_contracts += 1
		"reserved":  # 예약석: 출전 칸 +1
			bonus_slots += 1
		"heirloom":  # 상속된 납 주사위: 첫 요트 첫 굴림 뒤 가장 낮은 주사위 하나를 가장 많은 눈으로 맞춰 고정
			heirloom = true


## 바인더(data/cards.json) 카드 키 → 런 카드 키. 이름이 같은 키는 그대로 쓰고, 다른 것만 적는다.
## "" = 런에 아직 없는 카드(족보 위조 등)거나 시작 퍽(♥, _start_perk가 다룸).
const META_MAP := {
	"bat": "batimp", "ember": "emberlamb", "vamp": "vampbat", "sheep": "flameram", "inferno": "hellsheep",
	"roulette": "epic_roulette", "ledger": "epic_ledger", "boss": "epic_boss", "chipg": "epic_chip",
	"dealer": "epic_dealer", "keeper": "epic_keeper", "cage": "banner", "wall": "drum", "upgrade": "",
	"prepaid": "", "regular": "", "ace": "", "credit": "", "reserved": "", "heirloom": "", "banseal": "", "pinseal": "",
}


## 이번 런에 나와도 되는 그 등급 일반 유닛(메인 화면에서 해금 안 된 것·금지한 것은 bans에 들어 있다).
## 하급·중급은 기본 계통(고블린·해골·데블)이 늘 열려 있어 비지 않는다. 혹시 비면 기본 계통으로.
func unlocked_types(tier: int) -> Array:
	var pool: Array = Battle.types_of_tier(tier)
	var ok: Array = pool.filter(func(t: String) -> bool: return not bans.has(t))
	if ok.is_empty():
		ok = pool.filter(func(t: String) -> bool: return str(Data.balance()["units"][t].get("line", "")) in ["goblin", "skeleton", "devil"])
	return ok if not ok.is_empty() else pool


## 아직 한 번도 써 보지 못한 유닛·72악마(마도서에 없음, 이번 런에서도 아직 못 만듦). 화면에서 실루엣으로만 보인다.
## 금지(마도서에 있지만 이번 런에서 뺀 것)는 이미 본 것이라 실루엣이 아니다.
func unseen(type: String) -> bool:
	if (meta_stats.get("made", []) as Array).has(type):
		return false
	for k in setup.get("locked", []):
		if meta_key(str(k)) == type:
			return true
	return false


static func meta_key(k: String) -> String:
	if META_MAP.has(k):
		return str(META_MAP[k])
	if Cards.kind_of(k) != "" or Data.balance()["demons"]["types"].has(k):
		return k
	return ""


# ---------------------------------------------------------------- 카드: 전리품·카드팩

## 카드 하나를 가진다. 둘 곳이 없거나 겹치면 단련(같은 유닛 스탯 근소 상승)이나 정수로 바뀐다.
## 돌려주는 값: 실제로 얻은 것 {card..., essence(바뀐 정수), temper(단련된 유닛 이름 키, 없으면 "")}
func gain_card(c: Dictionary) -> Dictionary:
	var out := c.duplicate()
	out["essence"] = 0
	out["temper"] = ""
	var dup: Array = Cards.pk()["dupEssence"]
	match str(c["kind"]):
		"unit":
			var id := str(c["id"])
			var slot := _free_bench_slot()
			var epic := bool(Data.balance()["units"][id].get("epic", false))
			if (epic and owned_count(id) > 0) or slot < 0:
				# 중복 카드: 같은 종류 유닛 하나를 단련한다(단련이 가장 낮은 것부터). 단련할 곳이 없으면 정수.
				if temper(id):
					out["temper"] = id
				else:
					out["essence"] = int(dup[mini(int(c["rarity"]), dup.size() - 1)])
			else:
				roster.append(_unit(id, maxi(1, int(c.get("pip", 1))), -1, slot))
				if _layout.size() == roster.size() - 1:  # 배치 초기화가 새 유닛 때문에 꺼지지 않게
					_layout.append([roster[-1]["c"], roster[-1]["r"]])
				if int(c.get("pip", 0)) == 0:
					roster[-1]["pip"] = int(Data.balance()["units"][id].get("pip", 1))
				roster[-1]["lv"] = meta_temper(id)
				_layout.append([-1, slot])
		"install":
			var cell := _free_install_cell()
			if installs.size() >= install_limit() or cell.x < 0:
				out["essence"] = int(dup[mini(int(c["rarity"]), dup.size() - 1)])
			else:
				installs.append({"type": str(c["id"]), "c": cell.x, "r": cell.y, "paid": install_cost(str(c["id"]))})
		"gear":
			gear_bag.append(str(c["id"]))
		"item":
			if items.size() >= int(Gear.data()["carry"]):
				out["essence"] = int(dup[mini(int(c["rarity"]), dup.size() - 1)])
			else:
				items.append(str(c["id"]))
		"perk":
			if perks.has(str(c["id"])):
				out["essence"] = int(Cards.pk()["perkDupEssence"])
			else:
				perks.append(str(c["id"]))
	essence += int(out["essence"])
	return out


## 단련 한도.
static func temper_max() -> int:
	return int(Cards.pk()["temper"]["max"])


## 단련 한 단계당 체력·공격 배율.
static func temper_step() -> float:
	return float(Cards.pk()["temper"]["step"])


## 이 종류 유닛 하나를 단련 +1(단련이 가장 낮은 것). 할 곳이 없으면 false.
func temper(type: String) -> bool:
	var best := -1
	for i in roster.size():
		if roster[i]["type"] == type and int(roster[i].get("lv", 0)) < temper_max():
			if best < 0 or int(roster[i].get("lv", 0)) < int(roster[best].get("lv", 0)):
				best = i
	if best < 0:
		return false
	roster[best]["lv"] = int(roster[best].get("lv", 0)) + 1
	return true


## 메인 화면 마도서 사본으로 받은 시작 단련(setup.temper, 런 키 → 단계).
func meta_temper(type: String) -> int:
	return mini(temper_max(), int(setup.get("temper", {}).get(type, 0)))


## 팩 하나를 깐다. src: start(시작 공통팩) / house(하우스 팩, series = 시리즈 번호) / vault(간부 금고 팩).
## 카드 여러 장을 한 번에 가진다. 돌려주는 값 = last_pack {src, series, cards}. 깐 카드는 opened에도 쌓인다.
func open_pack(src: String, series := -1) -> Dictionary:
	var pd: Dictionary = Cards.pk()
	if series < 0:
		# 시작 공통팩: 첫 막은 정해진 시리즈, 의식 뒤 새 막은 그 막 시리즈
		series = int(pd["start"]["series"]) if src == "start" and floor_no <= int(Data.balance()["run"]["floorsPerMap"]) else Cards.series_of_floor(floor_no)
	var ser := Cards.series(series)
	var roll := Rng.new(Rng.mix(Rng.mix(seed_value, 0xca7d), floor_no * 1000 + pity * 31 + opened.size() * 7 + packs_bought + series * 131 + (11 if src == "vault" else 0) + (500 if src == "start" else 0)))
	var odds: Array = pd["vault"]["rarity"] if src == "vault" else pd["rarity"]
	var kinds: Array = []
	match src:
		"start":
			kinds = (pd["start"]["cards"] as Array).duplicate()
		"vault":
			for k in int(pd["vault"].get("cards", 1)):
				kinds.append("")
		_:
			for k in int(pd["house"]["cards"]):
				kinds.append(str(pd["house"]["firstKind"]) if k == 0 else "")
	var counts := src != "start"
	var cards: Array = []
	var got_epic := false
	Cards.pairs = single_types()  # 짝 보정(cards.gd): 한 마리만 가진 유닛이 잘 나온다
	var first_pair := src == "house" and house_packs == 0 and bool(pd.get("firstPair", false))
	if src == "house":
		house_packs += 1
	var drawn: Array = []  # 이 팩에서 이미 나온 비유닛 카드(같은 팩 안 중복 = 꽝 방지)
	for i in kinds.size():
		var kind: String = kinds[i]
		var rarity := 0 if src == "start" else Cards._rarity(roll, odds)
		if kind == "" and src != "start" and rarity < 2:
			kind = _pack_kind(roll)  # pack_card 안에서 굴리던 것을 여기서(설치물 한도 반영)
		var last := i == kinds.size() - 1
		if counts and not got_epic and last and (pity + 1 >= int(pd["pity"]) or golden_chip and src == "house"):
			rarity = 2  # 천장·황금 칩: 팩 마지막 장을 에픽으로
			if src == "house" and golden_chip:
				golden_chip = false
		var c: Dictionary
		if floor_no <= 10 and not meta_pins.is_empty() and rarity < 2 and src != "start":  # 고정한 카드는 1~10층 안에 한 번
			var id: String = meta_pins.pop_front()
			var k := Cards.kind_of(id)
			c = Cards.card(k, id, 1, 1 + roll.int_below(6)) if k != "" else Cards.pack_card(roll, rarity, perks, bans, ser, kind)
		elif first_pair and kind == "unit" and rarity < 2 and _pair_pick(ser, rarity) != "":
			c = Cards.card("unit", _pair_pick(ser, rarity), rarity, 1 + roll.int_below(6))  # 런 첫 하우스 팩: 짝이 맞는 기쁨을 일찍
			first_pair = false
		else:
			c = Cards.pack_card(roll, rarity, perks, bans + drawn, ser, kind)
			for alt in ["consumable", "material", "unit"]:  # 후보가 바닥나 같은 카드가 또 나오면 다른 종류로
				if not drawn.has(str(c["id"])):
					break
				c = Cards.pack_card(roll, rarity, perks, bans + drawn, ser, alt)
		if c["id"] == "":
			continue
		if str(c["kind"]) != "unit":
			drawn.append(str(c["id"]))
		if int(c["rarity"]) >= 2:
			got_epic = true
		if counts:
			pity = 0 if int(c["rarity"]) >= 2 else pity + 1
		var n0 := roster.size()
		var got := gain_card(c)
		if src == "start" and roster.size() > n0:  # 시작 공통팩 유닛은 혼 계약을 맺은 채, 빈 출전 칸이 있으면 바로 전장에
			roster[-1]["soul"] = true
			if deployed_count() < deploy_slots():
				var at := _free_unit_cell()
				if at.x >= 0:
					roster[-1]["c"] = at.x
					roster[-1]["r"] = at.y
		got["src"] = src
		got["series"] = series
		opened.append(got)
		cards.append(got)
	Cards.pairs = []
	last_pack = {"src": src, "series": series, "cards": cards}
	return last_pack


## 팩 한 장의 종류(kinds 무게). 설치물 한도가 찼으면 설치물은 빼고 굴린다(받자마자 정수로 녹는 꽝 방지).
func _pack_kind(roll: Rng) -> String:
	var w: Dictionary = (Cards.pk()["kinds"] as Dictionary).duplicate()
	if installs.size() >= install_limit():
		w.erase("install")
	return Cards._weighted(roll, w)


## 한 마리만 가진(짝이 없는) 일반 유닛 종류. 에픽·네임드·72악마·금지(잠김)는 뺀다.
func single_types() -> Array:
	var n := {}
	for u: Dictionary in roster:
		var t := str(u["type"])
		if is_epic(t) or is_named(t) or bans.has(t):  # 금지·잠긴 유닛은 보정하지 않는다
			continue
		n[t] = int(n.get(t, 0)) + 1
	var out: Array = []
	for t: String in n:
		if int(n[t]) == 1:
			out.append(t)
	out.sort()
	return out


## 첫 하우스 팩 짝 보장: 이 시리즈·이 희귀도에서 나올 수 있는 것 중 짝이 없는 유닛(시드로 하나). 없으면 "".
func _pair_pick(ser: Dictionary, rarity: int) -> String:
	var pool: Array = []
	for t: String in Cards.series_units(ser, mini(rarity, 1)):
		if Cards.pairs.has(t) and not bans.has(t):
			pool.append(t)
	if pool.is_empty():
		return ""
	return str(pool[Rng.new(Rng.mix(seed_value, 0x9a1e)).int_below(pool.size())])


## 받아 둔 무료 팩 하나를 깐다(시작 팩·간부 금고 팩). 없으면 빈 사전.
func open_pending() -> Dictionary:
	if pending_packs.is_empty() or phase == "ritual":  # 금고 팩은 새 맵 첫 정비에서 깐다(의식에서 까면 계승에 휘말림)
		return {}
	return open_pack(pending_packs.pop_front())


func pack_cost() -> int:
	return int(Cards.pk()["cost"])


func packs_left() -> int:
	return maxi(0, int(Cards.pk()["perFloor"]) - packs_bought)


## 정비 하우스 팩 탭 카운터에 놓인 시리즈 번호들(이번 맵 먼저, 그다음 앞 맵들).
func counter_series() -> Array:
	var now := Cards.series_of_floor(floor_no)
	var out: Array = [now]
	for k in int(Cards.pk()["counterBack"]):
		if now - 1 - k >= 0:
			out.append(now - 1 - k)
	return out


func can_buy_pack(series := -1) -> bool:
	return phase == "deploy" and packs_left() > 0 and gold >= pack_cost() and (series < 0 or counter_series().has(series))


## 하우스 팩을 사서 바로 깐다. series를 안 주면 이번 맵 시리즈.
func buy_pack(series := -1) -> Dictionary:
	if series < 0:
		series = Cards.series_of_floor(floor_no)
	if not can_buy_pack(series):
		return {}
	gold -= pack_cost()
	packs_bought += 1
	return open_pack("house", series)


## 천장까지 남은 팩 수.
func pity_left() -> int:
	return maxi(0, int(Cards.pk()["pity"]) - pity)


# ---------------------------------------------------------------- ♦ 장비

## 녹이기·승급 재료·72악마 제물로 쓰는 유닛의 장비는 가방으로 돌아온다.
func _refund_gear(u: Dictionary) -> void:
	for g in Gear.refund(u.get("gear", [])):
		gear_bag.append(str(g))
	u["gear"] = []


## 가방의 장비를 유닛에 붙일 수 있나(정비 단계, 칸이 남았거나 재료끼리 합쳐질 때). 72악마·에픽도 붙일 수 있다.
func can_attach(bag_i: int, idx: int) -> bool:
	if phase != "deploy" or bag_i < 0 or bag_i >= gear_bag.size() or idx < 0 or idx >= roster.size():
		return false
	return not Gear.attach(roster[idx].get("gear", []), gear_bag[bag_i]).is_empty()


## 붙이면 고정. 재료가 이미 있으면 완성 장비로 합쳐진다. 붙인 뒤의 장비 배열을 돌려준다.
func attach_gear(bag_i: int, idx: int) -> Array:
	if not can_attach(bag_i, idx):
		return []
	var out := Gear.attach(roster[idx].get("gear", []), gear_bag[bag_i])
	roster[idx]["gear"] = out
	gear_bag.remove_at(bag_i)
	return out


# ---------------------------------------------------------------- 소모품

static func item_def(id: String) -> Dictionary:
	return Gear.data()["consumables"].get(id, {})


static func is_battle_item(id: String) -> bool:
	return str(item_def(id).get("kind", "")) == "battle"


## 전투 소모품을 다음 전투에 쓰도록 골라 두거나 푼다(정비 단계).
func toggle_arm(i: int) -> bool:
	if phase != "deploy" or i < 0 or i >= items.size() or not is_battle_item(items[i]):
		return false
	var id := items[i]
	if armed.count(id) >= items.count(id):
		armed.erase(id)
		return true
	if armed.has(id) and armed.count(id) < items.count(id):
		armed.append(id)
		return true
	if armed.has(id):
		armed.erase(id)
		return true
	armed.append(id)
	return true


func is_armed(i: int) -> bool:
	if i < 0 or i >= items.size():
		return false
	var id := items[i]
	var nth := 0
	for k in i:
		if items[k] == id:
			nth += 1
	return armed.count(id) > nth


## 요트 아이템을 쓸 수 있나. use: now(바로) / die(주사위 하나) / set(주사위 하나를 원하는 눈) / brand(주사위 눈을 유닛 낙인으로) / passive(거울 동전).
func can_use_yacht_item(i: int) -> bool:
	if phase != "yacht" or yacht == null or i < 0 or i >= items.size():
		return false
	var d := item_def(items[i])
	if str(d.get("kind", "")) != "yacht":
		return false
	match str(d.get("use", "")):
		"now":
			if d.get("sacrifice", false):
				return _blood_victim() >= 0
			return true
		"passive":
			return not yacht_mirror
		_:
			return yacht.rolled > 0


## 피 주사위로 바칠 대기석 결사 유닛(가장 낮은 등급 먼저). 없으면 -1.
func _blood_victim() -> int:
	var best := -1
	var best_t := 99
	for i in roster.size():
		var u := roster[i]
		if int(u["c"]) >= 0 or bool(u["soul"]) or is_named(u["type"]):
			continue
		var t := int(Data.balance()["units"][u["type"]]["tier"])
		if t < best_t:
			best_t = t
			best = i
	return best


## 요트 아이템 쓰기. die: 주사위 번호, val: 바꿀 눈(lead는 +1/-1, hand는 1~6), unit: brand가 낙인을 바꿀 유닛 번호.
func use_yacht_item(i: int, die: int = -1, val: int = 0, unit := -1) -> bool:
	if not can_use_yacht_item(i):
		return false
	var id := items[i]
	var d := item_def(id)
	match str(d.get("use", "")):
		"now":
			if d.get("sacrifice", false):
				var v := _blood_victim()
				_refund_gear(roster[v])
				roster.remove_at(v)
			yacht.rolls_left += int(d.get("rollAdd", 1))
		"passive":
			yacht_mirror = true
		"die":
			if die < 0 or die >= yacht.dice.size():
				return false
			if d.get("twoface", false):
				yacht.twoface = die
			else:
				yacht.dice[die] = clampi(yacht.dice[die] + (1 if val >= 0 else -1), 1, 6)
		"set":
			if die < 0 or die >= yacht.dice.size() or val < 1 or val > 6:
				return false
			yacht.dice[die] = val
		"brand":
			if die < 0 or die >= yacht.dice.size() or unit < 0 or unit >= roster.size() or is_named(roster[unit]["type"]):
				return false
			roster[unit]["pip"] = yacht.dice[die]
	items.remove_at(i)
	yacht_used.append(id)
	return true
