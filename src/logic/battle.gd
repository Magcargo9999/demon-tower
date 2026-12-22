extends RefCounted
## 자동 전투. 화면과 소리를 전혀 모르는 순수 로직이라 봇이 그대로 돌린다.
## 규칙(2026-12-20 퍼즐식, balance battle.puzzle): 층마다 정해진 적(정찰에서 다 보임)을 60초 안에 전멸시키면 승리,
##   시간이 끝나거나 아군이 전멸하면 패배. 판 중에는 양쪽 다 부활하지 않는다. 보스 층은 보스를 쓰러뜨리면 승리(120초).
##   마지막 10초는 전원 공격이 빨라진다. puzzle이 false면 옛 킬 점수전(부활·판정)으로 돈다.
## 스킬은 유닛마다 쿨타임(4~8초)이 돌면 다음 공격 대신 나간다. 언제 쓰고 누구를 노리고 언제 물러나는지는 지능 3구간이 정한다.
##   본능형: 가장 가까운 적, 쿨마다 즉시, 돌격. 전술형: 체력 낮은 적부터, 적이 2명 이상 모였을 때, 체력 30% 이하면 물러남.
##   책략형: 원거리 우선, 아군 스킬에 맞춰 연계, 수가 밀리면 진입하지 않음. (설계 문서 '지능별 AI가 60초 규칙에서 하는 일')
## 결사(혼 계약 없는 아군)는 공격력이 높지만 쓰러지면 그 판에 다시 나오지 않는다(설계 '영구 사망·설치물·맵 계승').
##   아군이 모두 쓰러지고 부활을 기다리는 유닛도 없으면 그 자리에서 판정패다. 적은 늘 부활한다.
## 스킬은 유닛마다 다르다(설계 문서 '기물 풀·조합·배치 전략' 기물 풀 표): 고블린 계통 돌진·기절, 해골 계통 관통·둔화·뼈 잡몹, 데빌 계통 화상·화염 장판·화염 길.
## 72악마(네임드)는 판당 한 번 궁극기를 쓴다. 언제 쓸지는 악마 AI가 정한다(확정 규칙). 수치는 전부 임시.
## 시너지 두 축(사용자 결정): 혈통 7 + 역할군 10. 같은 유닛은 한 번만 세고 2·4마리(버퍼만 2·3)에서 켜진다. 아군에만 붙는다.
##   피해는 물리(방어로 줄어듦)와 마법(저항으로 줄어듦) 두 가지. 화상·장판은 마법. 버퍼 3마리면 왕관 쓴 아군 한 명에게 버프를 몰아준다.
## 지능 회피(위임 결정): 예고 타일 위의 아군은 책략형이면 항상, 전술형이면 절반 확률로 비켜나고, 본능형은 무시한다.
## 10층 보스(balance bosses): 보스는 부활하지 않고, 쓰러뜨리면 전멸승. 시간(90초)이 끝나면 보스 체력을 절반 이상 깎았는지로 판정(가정).
##   1 벨보이장(사용자 선택 A+B): 1페이즈 벨이 울리면 그 벨의 십자 줄에 1.5초 예고 뒤 1초 기절, 2페이즈 벨 두 개가 울리며 손님 입장,
##   3페이즈 20초 뒤 마감 벨(남은 벨마다 전원 기절 1초와 손님 2명). 벨은 부술 수 있고 부서진 벨은 울리지 않는다.

const Rng := preload("res://src/logic/rng.gd")
const Data := preload("res://src/data.gd")
const Pips := preload("res://src/logic/pips.gd")
const Terrain := preload("res://src/logic/terrain.gd")
const Gear := preload("res://src/logic/gear.gd")


class Unit:
	extends RefCounted
	var id: int
	var type: String
	var team: int  # 0 아군, 1 적
	var x: float
	var y: float
	var home_y: float
	var hp: int
	var max_hp: int
	var atk: float
	var attack_range: float
	var atk_cd: float
	var move: float
	var cd := 0.0
	var skill_cd: float  # 스킬 쿨타임(초)
	var skill_t := 0.0  # 스킬까지 남은 초
	var hold := 0.0  # 스킬이 준비된 채 아낀 시간
	var skill_mult: float
	var intel := 1  # 지능 1~10
	var band := 0  # 0 본능형, 1 전술형, 2 책략형
	var soul := true  # 혼 계약(부활함). 결사는 false
	var gone := false  # 결사가 쓰러져 이 판에서 빠짐
	var rooted := 0.0  # 가시 함정에 묶여 못 움직이는 남은 초
	var skill_hit_tick := -100000  # 이 유닛이 마지막으로 스킬에 맞은 틱(책략형 연계용)
	var alive := true
	var respawn := 0.0  # 부활까지 남은 초
	var deaths := 0
	var kills := 0
	var saw := 0  # 2칸 안에서 본 아군 쓰러짐(무덤 해골 변이 조건)
	var pip := 0  # 주사위 눈(적은 0)
	var fx := {}  # 눈 → 효과 배율(편성 족보까지 반영)
	var skill: Dictionary = {}  # 고유 스킬 정의(kind: charge, spear, fire)
	var line := ""  # 계통(혈통 시너지에 센다)
	var stun := 0.0  # 기절 남은 초(움직이지도 치지도 못함)
	var slow := 0.0  # 둔화 남은 초
	var slow_mul := 1.0
	var burn := 0.0  # 화상 남은 초
	var burn_dps := 0.0
	var burn_src := -1
	var burn_acc := 0.0
	var shield := 0.0  # 말파스 궁극기: 받는 피해 감소 남은 초
	var shield_cut := 0.0
	var haste := 0.0  # 파이몬 궁극기: 공격 속도 증가 남은 초
	var haste_add := 0.0
	var revive_left := 0  # 혈통 해골 2: 판당 한 번 일어남
	var minion := false  # 뼈 잡몹(쓰러뜨려도 킬 점수 0, 부활하지 않음)
	var ttl := -1.0  # 잡몹이 사라지기까지 남은 초
	var named := false  # 72악마
	var ult: Dictionary = {}  # 궁극기 정의
	var ult_used := false
	var dealt := 0  # 이 판에 준 피해(결과 창 "가장 많이 때린 유닛")
	var taken := 0  # 이 판에 받은 피해(결과 창 "가장 많이 맞은 자리")
	var healed := 0  # 이 판에 실제로 채운 회복량(딜 순위 "회복")
	var owner := -1  # 소환된 잡몹을 부른 유닛 번호(딜 순위에서 부른 유닛 몫으로 합친다)
	var start := Vector2i.ZERO  # 처음 선 칸
	var boss := 0  # 10층 보스 번호(1~5). 화면은 Arena.boss_of로 읽는다
	var structure := false  # 움직이지도 치지도 않는 구조물(벨)
	var roles: Array = []  # 역할군(시너지에 센다)
	var magic := false  # 마법 피해(저항으로 줄어듦). 아니면 물리(방어로 줄어듦)
	var defv := 0.0  # 방어
	var resv := 0.0  # 저항
	var steal := 0.0  # 흡혈(준 피해의 비율만큼 회복)
	var taunt_t := 0.0  # 도발당해 taunt_by만 노리는 남은 초
	var taunt_by := -1
	var guard_t := 0.0  # 도발 중 받는 피해 감소 남은 초
	var guard_cut := 0.0
	var stealth := 0.0  # 은신 남은 초(적이 노리지 못함)
	var res_down := 0.0  # 저항 깎임 남은 초(마법 원딜 4)
	var barrier := 0.0  # 보호막(힐러 4, 넘친 회복)
	var buffs := {}  # 버프 건 유닛 종류 → {t, haste, power}
	var crowned := false  # 왕관(버퍼 3 몰아주기 대상)
	var dodge_t := 0.0  # 예고 타일을 비켜 가는 남은 초
	var dodge_to := Vector2.ZERO
	# ---- 장비·엔진·에픽(설계 명세 2~5절)
	var gear: Array = []  # 장비 키(Gear)
	var gx := {}  # 장비 효과 합계
	var skill_base := 0.0  # 쿨 가속 전 스킬 쿨
	var cdr := 0.0  # 장비 쿨 가속
	var engine := {}  # 72악마 엔진 능력(balance demons.types.*.engine)
	var stacks := 0  # 파이몬 무한 시전 중첩
	var mark_t := 0.0  # 사냥 표식 남은 초
	var mark_amp := 0.0
	var first_stun := 0.0  # 돌격(엘리고스·돌격 깃창): 첫 충돌 기절
	var repay_t := 0.0  # 안드로말리우스 되갚기: 이 유닛이 다시 되갚아 받을 수 있을 때까지 남은 초
	var cc_count := 0  # 이 유닛이 상대를 기절·속박시킨 횟수(뱀의 심판 대상 고르기)
	var hits_n := 0  # 평타 횟수(연타 장갑)
	var tick_a := 0.0  # 주기 효과 타이머(말파스 보호막, 성채 방패)
	var epic := false
	var chip_stack := 0  # 칩 삼키는 고블린: 런 내내 쌓인 처치 수
	var absorb := 0.0  # 빚쟁이 두목: 흡수한 공격력
	var tgt_id := -1  # 지금 노리는 적(암살자가 맞으면 다른 뒷줄로 옮길 때 쓴다)
	var avoid_id := -1  # 암살자: 잠깐 피할 적
	var hop_t := 0.0  # 암살자: avoid_id를 피하는 남은 초
	var hop_cd := 0.0  # 암살자: 다시 옮기기까지 남은 초
	var spawn_safe := 0.0  # 부활 직후 보호 남은 초(진영 끝에서 바로 맞지 않게)
	var hazard := false  # 하우스 함정(적 편 설치물, 킬·전멸 판정에 안 셈)
	var tile := false  # 바닥 함정(룰렛 바닥): 노릴 수도 밀 수도 없음
	var elite := false  # 정예(금빛 테)
	var haz_t := 0.0  # 함정 주기 남은 초
	var float_t := 0.0  # 부유칸에 떠 있는 남은 초(무적·정지)
	var elev_t := 0.0  # 엘리베이터 칸에 선 시간
	var elev_cd := 0.0  # 엘리베이터 다시 타기까지
	var spike_acc := 0.0  # 가시 바닥 피해 누적
	var last_hit_tick := -100000  # 마지막으로 공격한 틱(어둠 칸 은신이 풀리는 데 쓴다)
	# ---- 전투 개편(v.0.24): 기세·필살기, 적 역할, 보스 패턴
	var tier := 0  # 단계(하급 0, 중급 1, 상급 2, 72악마·보스 3)
	var mana := 0.0  # 기세(0~mana.max). 가득 차면 필살기
	var ult_left := 0  # 이 판에 남은 필살기 횟수
	var ult_full_tick := -1  # 기세가 가득 찬 틱(좋은 때를 기다린 시간)
	var front_cut := 0.0  # 방패 경비: 앞에서 오는 물리 피해 감소
	var snipe := false  # 저격 수금원: 체력이 가장 낮은 적을 노린다
	var fuse := false  # 칩 폭탄수: 붙으면 스스로 터진다
	var mid := false  # 중간 보스(맵 5층)
	var pat: Dictionary = {}  # 보스 패턴(내려찍기·줄 쓸기·부하·격노)
	var pat_t := 0.0
	var pat_i := 0
	var enraged := false
	var scale := 1.0  # 층 배율(부하를 부를 때 같은 배율로)
	var heal_acc := 0.0  # 성배 샘 회복 누적(1 미만 조각)

	func has_role(r: String) -> bool:
		return roles.has(r)

	## 움직임을 정하는 역할군(72악마는 첫 번째 역할).
	func prole() -> String:
		return str(roles[0]) if not roles.is_empty() else ""

	## 스킬 충전 비율(0~1). 화면의 스킬 막대에 쓴다.
	func skill_ratio() -> float:
		return clampf(1.0 - skill_t / skill_cd, 0.0, 1.0)

	## 기세 비율(0~1). 필살기가 없거나 다 썼으면 -1(화면이 막대를 안 그린다).
	func mana_ratio() -> float:
		if ult.is_empty() or ult_left <= 0:
			return -1.0
		return clampf(mana / float(Data.balance()["mana"]["max"]), 0.0, 1.0)


var seed_value: int
var rng: Rng
var tick := 0
var units: Array[Unit] = []
var events: Array[Dictionary] = []  # 이번 틱에 일어난 일(화면·소리용)
var score: Array[int] = [0, 0]  # [아군 킬, 적 킬]
var result := ""  # "" 진행 중, "win", "lose"
var wipe := false  # 적을 전멸시켜 이겼는가
var overtime := false  # 동점이라 다음 킬을 기다리는 중
var combo := {"kind": "none", "p": 0, "q": 0}  # 아군 편성 족보
var ally_wiped := false  # 결사가 모두 쓰러져 진 판
var installs: Array[Dictionary] = []  # 아군 설치물 {type, c, r, used(함정), count(제단)}
var altar_essence := 0  # 피의 제단에서 나온 정수
var gold_bonus := 0  # 처치 골드(칩 방패·칩 삼키는 고블린)
var essence_bonus := 0  # 제물 단도
var chip_gain := {}  # 아군 유닛 순번 → 이 판 처치(칩 삼키는 고블린 누적용)
var _fallen: Array[Vector2] = []
var holy_left := 0  # 소모품 성수병: 판당 첫 쓰러짐 한 번 일으킴
var no_seize := false  # 소모품 압류 해제 증서: 이 판 압류 구역 없음
var roll_bonus := 0  # 소모품 하우스 칩: 이기면 요트 굴림 +1
var _tar_cd := {}  # 타르 칸 번호 → 다시 불붙기까지 남은 초  # 쓰러진 자리(무덤 해골)
var _trap_seen := {}  # 함정마다 적이 밟을지 한 번만 정한다
var zones: Array[Dictionary] = []  # 화염 장판 {x, y, r, t, dps, src, team}
var lineage := {}  # 시너지 키(혈통·역할군) → 켜진 단계(2·3·4). 시너지가 꺼져 있으면 비어 있다
var crown_id := -1  # 왕관 쓴 아군(버퍼 3)
var boss_no := 0  # 이 판의 보스 번호(0이면 보스 층 아님)
var fw := 12  # 전장 가로(칸)
var fh := 6  # 전장 세로
var dc := 4  # 아군 배치 열
var terrain: Terrain  # 지형(명세 9절)
var puzzle := true  # 퍼즐식 전투(명세 8절): 양쪽 다 부활 없음, 승리·패배만
var _haz_warns: Array[Dictionary] = []  # 함정 예고 {t, id, kind, cells}
var boss_id := -1
var phase := 0  # 보스 페이즈 1~3
var bells: Array[int] = []  # 벨 유닛 번호
var _ring_t := 0.0
var _ring_next := 0
var timeline: Array[Dictionary] = []  # 1초마다 아군 기록 {id: [준 피해, 받은 피해, 회복]} (결과 창 누적 그래프)
var _warns: Array[Dictionary] = []  # 예고 중인 기믹 {t, kind, bell, cells}
var _close_t := -1.0  # 마감 벨까지 남은 초(3페이즈)
var _close_warned := false
var relics: Array = []  # 유물 id(런 끝까지, Run.relics)
var soul_stack := 0.0  # 유물 영혼 자루: 이 판 처치로 쌓인 아군 공격 배율
var shovel_used := false  # 유물 묘지기의 삽: 판당 한 번
var mid_no := 0  # 중간 보스 맵 번호+1(0이면 아님)
var encounter := ""  # 이번 층 편성 id(정찰·전투 시작 띠)


## 이 층의 적 구성을 시드로 정한다. 배치 화면에서 미리 보여 주는 데도 쓴다.
static func roll_enemies(floor_seed: int, floor_no: int) -> Array[Dictionary]:
	var b: Dictionary = Data.balance()["battle"]
	var r: Dictionary = Data.balance()["run"]
	var roll := Rng.new(Rng.mix(floor_seed, 0xe7e))
	var eff := strength_floor(floor_no)
	var per := int(r["floorsPerMap"])
	var map_no := (floor_no - 1) / per
	var in_map := (floor_no - 1) % per + 1
	var puzzle := bool(b.get("puzzle", false))
	var count := mini(int(r["enemyBase"]) + (eff - 1) / int(r["enemyEveryFloors"]), int(r["enemyMax"]))
	if puzzle:  # 퍼즐식: 맵별 [최소, 최대]를 맵 안 1~9층에 고르게
		var cm: Array = r["enemyCountByMap"][mini(map_no, r["enemyCountByMap"].size() - 1)]
		count = int(cm[0]) + roundi(float(int(cm[1]) - int(cm[0])) * float(mini(in_map, per - 1) - 1) / float(maxi(1, per - 2)))
	var scale: float = float(r["enemyStartScale"]) + float(r["enemyScalePerFloor"]) * (eff - 1)
	var sheet := sheet_of(floor_no)
	if not sheet.is_empty():  # 레벨 시트: 막 × 막 안 층(박자)으로 강도·적 수·정예를 정한다
		scale = float(sheet["scale"])
		count = int(sheet["count"])
	var fd := field_of(floor_no)
	var fw: int = fd.x
	var fh: int = fd.y
	var dc: int = fd.z
	var ter := terrain_of(floor_seed, floor_no)
	var blocked := Terrain.blocked_cells(ter)
	var cells: Array[Vector2i] = []
	for c in range(fw - dc, fw):
		for row in fh:
			if not blocked.has(Vector2i(c, row)):
				cells.append(Vector2i(c, row))
	var elites := 0
	if puzzle:
		var el: Dictionary = r["elite"]
		elites = 2 if in_map >= int(el["twoFrom"]) else (1 if in_map >= int(el["oneFrom"]) else 0)
	if not sheet.is_empty():
		elites = int(sheet["elites"])
	var bn := boss_of_floor(floor_no)
	var mid := mid_of_floor(floor_no)
	var bs: Dictionary = Data.balance()["bosses"]
	if bn > 0:
		count = int(bs["guards"])
		elites = 0
	elif mid != "":
		count = int(bs["mid"]["guards"])
		elites = 0
	# 층 편성: 편성마다 섞는 무게가 다르다(오토체스 몬스터 라운드처럼 층마다 위협이 다르다).
	var mix := {}
	for id: String in encounter_of(floor_seed, floor_no):
		var m: Dictionary = Data.balance()["encounters"]["list"][id]["mix"]
		for t: String in m:
			mix[t] = float(mix.get(t, 0.0)) + float(m[t])
	if mix.is_empty():
		mix = {"e_thug": 2.0, "e_guard": 1.0, "e_croupier": 1.0}
	var total := 0.0
	for t: String in mix:
		total += float(mix[t])
	var out: Array[Dictionary] = []
	var kinds: Array[String] = []
	for i in mini(count, cells.size()):
		var pick := roll.next() * total
		var type: String = mix.keys()[0]
		for t: String in mix:
			pick -= float(mix[t])
			if pick <= 0.0:
				type = t
				break
		kinds.append(type)
	# 진형: 편성마다 적이 서는 모양이 정해져 있다(정찰에서 보고 배치를 바꾸게). 없으면 아무 칸.
	var spots := _form_cells(roll, formation_of(floor_seed, floor_no) if bn == 0 and mid == "" else "", kinds, cells, fw, fh, dc)
	for i in kinds.size():
		var cell: Vector2i = spots[i]
		var type: String = kinds[i]
		# 적 지능은 층마다 흔들리고 맵이 깊어질수록 오른다. 함정을 살지 이걸 보고 정한다.
		var spread := int(Data.balance()["ai"]["enemyIntelSpread"])
		var intel := clampi(int(Data.balance()["units"][type]["int"]) + roll.int_below(spread * 2 + 1) - spread + map_no, 1, 10)
		var early: Array = r.get("earlyHp", [])
		var hp_mul: float = float(early[floor_no - 1]) if floor_no - 1 < early.size() else 1.0  # 첫 층들: 체력만 늘려 전투를 조금 길게
		var e := {"type": type, "x": cell.x + 0.5, "y": cell.y + 0.5, "scale": scale, "intel": intel, "hpMul": hp_mul}
		if puzzle:
			e["hpMul"] = hp_mul * float(r["enemyHpMul"])
			e["atkMul"] = float(r["enemyAtkMul"])
			if i < elites:  # 정예: 더 단단하고 세다(금빛 테)
				e["elite"] = true
				e["hpMul"] = float(e["hpMul"]) * float(r["elite"]["hpMul"])
				e["atkMul"] = float(e["atkMul"]) * float(r["elite"]["atkMul"])
		out.append(e)
	if bn > 0:  # 보스 층: 호위 몇 명 + 보스 (+ 벨보이장은 벨)
		var bd: Dictionary = bs[str(bn)]
		var at := Vector2(float(bd["at"][0]), float(bd["at"][1]))
		if bd.has("atRel"):
			at = Vector2(float(fw) * float(bd["atRel"][0]), float(fh) * float(bd["atRel"][1]))
		var boss_scale := scale * float(sheet.get("bossMul", 1.0))
		out.append({"type": bd["type"], "x": at.x, "y": at.y, "scale": boss_scale, "intel": int(Data.balance()["units"][bd["type"]]["int"]), "boss": bn})
		for p: Array in bd.get("bells", []):
			out.append({"type": "bell", "x": float(p[0]), "y": float(p[1]), "scale": scale, "intel": 1})
	elif mid != "":  # 맵 5층: 체력이 큰 중간 보스
		out.append({"type": mid, "x": float(fw) * float(bs["mid"]["at"]), "y": float(fh) * 0.5, "scale": scale * float(sheet.get("bossMul", 1.0)), "intel": int(Data.balance()["units"][mid]["int"]), "mid": map_no + 1})
	elif puzzle:
		out.append_array(_roll_hazards(roll, map_no, in_map, fw, fh, dc, ter))
	return out


## 이 층의 편성 id(1~2개). 보스·중간 보스 층도 호위를 이 편성에서 뽑는다.
## 맵 1의 1~4층은 그 층에 처음 열리는 편성을 먼저 보여 준다(하나씩 배우게). 6층부터는 두 편성을 섞는다.
static func encounter_of(floor_seed: int, floor_no: int) -> Array:
	var per := int(Data.balance()["run"]["floorsPerMap"])
	var map_no := (floor_no - 1) / per
	var in_map := (floor_no - 1) % per + 1
	var list: Dictionary = Data.balance()["encounters"]["list"]
	var avail: Array = []
	var fresh := ""
	for id: String in list:
		var f: Array = list[id]["from"]
		if map_no > int(f[0]) or (map_no == int(f[0]) and in_map >= int(f[1])):
			avail.append(id)
			if map_no == int(f[0]) and in_map == int(f[1]):
				fresh = id
	if avail.is_empty():
		return []
	var roll := Rng.new(Rng.mix(floor_seed, 0xe6c))
	var out: Array = []
	if fresh != "":
		out.append(fresh)
	var want := 2 if in_map >= 6 else 1
	var sheet := sheet_of(floor_no)
	if not sheet.is_empty():  # 레벨 시트: 쉬운 풀(막 첫 층·쉼)과 어려운 풀(슬레이 더 스파이어처럼), 섞는 편성 수
		want = int(sheet["mix"])
		var pool := str(sheet["pool"])
		var narrowed: Array = avail.filter(func(id: String) -> bool: return str(list[id].get("pool", "hard")) == pool)
		if not narrowed.is_empty():
			avail = narrowed
	while out.size() < mini(want, avail.size()):
		var id: String = avail[roll.int_below(avail.size())]
		if not out.has(id):
			out.append(id)
	return out


## 레벨 시트(balance levelSheet): 이 층의 박자·강도·적 수·정예·편성 풀. 시트가 없으면 빈 사전(옛 직선 공식).
## 강도 = 막 기준 강도(maps[m].scale) × 막 안 층 배율(floors[i].mul). 적 수 = 막 기준 + 층 가감(전장 칸 수까지).
static func sheet_of(floor_no: int) -> Dictionary:
	var ls: Dictionary = Data.balance().get("levelSheet", {})
	if ls.is_empty():
		return {}
	var per := int(Data.balance()["run"]["floorsPerMap"])
	var map_no := (floor_no - 1) / per
	var in_map := (floor_no - 1) % per + 1
	var mp: Dictionary = ls["maps"][mini(map_no, ls["maps"].size() - 1)]
	var fl: Dictionary = ls["floors"][mini(in_map, ls["floors"].size()) - 1]
	var start := float(mp.get("startMul", 1.0)) if in_map <= int(ls.get("startFloors", 2)) else 1.0  # 막 첫 층들: 계승 의식 뒤 힘이 다시 작다
	return {"beat": str(fl["beat"]), "scale": float(mp["scale"]) * float(fl["mul"]) * start * float(ls.get("mul", 1.0)),
		"count": maxi(1, int(mp["count"]) + int(fl.get("count", 0))), "elites": maxi(0, int(fl.get("elites", 0)) + int(mp.get("elites", 0)) if int(fl.get("elites", 0)) > 0 else 0),
		"pool": str(fl.get("pool", "hard")), "mix": int(fl.get("mix", 1)), "bossMul": float(mp.get("midMul", 1.0)) if in_map * 2 == per else float(mp.get("bossMul", 1.0))}


## 이 층 적의 진형(첫 편성의 form). 정찰 탭에 이름이 나온다.
static func formation_of(floor_seed: int, floor_no: int) -> String:
	var enc := encounter_of(floor_seed, floor_no)
	if enc.is_empty():
		return ""
	return str(Data.balance()["encounters"]["list"][enc[0]].get("form", ""))


## 진형대로 적이 설 칸을 고른다. kinds 순서대로 하나씩, 원하는 칸에서 가장 가까운 빈칸(cells에서 뺀다).
## wall 벽: 근접 앞·원거리 뒤, 가운데 줄로 모임 / pincer 집게: 위·아래 끝으로 갈라짐 / battery 포대: 원거리가 뒷줄 전체에 퍼짐
## rush 돌격: 전부 앞줄, 위아래로 넓게 / flank 측면: 근접이 맨 위·맨 아래 줄 앞쪽 / "" 아무 칸
static func _form_cells(roll: Rng, form: String, kinds: Array[String], cells: Array[Vector2i], fw: int, fh: int, dc: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if form == "":
		for i in kinds.size():
			out.append(cells.pop_at(roll.int_below(cells.size())))
		return out
	var front := fw - dc
	var back := fw - 1
	var mid_c := fw - dc + dc / 2
	var center := float(fh - 1) * 0.5 + float(roll.int_below(3) - 1) * 0.5
	var groups := [0, 0, 0]
	var depth: Array[int] = []
	for t: String in kinds:
		var d: Dictionary = Data.balance()["units"][t]
		var dep := 0 if str(d.get("role", "")) == "melee" else (2 if float(d.get("range", 1.0)) >= 3.0 else 1)
		depth.append(dep)
		groups[dep] += 1
	var seen := [0, 0, 0]
	for i in kinds.size():
		if cells.is_empty():
			break
		var dep := depth[i]
		var k: int = seen[dep]
		seen[dep] += 1
		var n: int = groups[dep]
		var col: int = [front, mid_c, back][dep]
		var row: float = center
		match form:
			"wall":
				row = center + (float(k) - float(n - 1) * 0.5)
			"pincer":
				var side := 1.0 if (i % 2 == 0) else -1.0
				row = center + side * (float(fh) * 0.5 - 1.0 - float(k / 2))
			"battery":
				if dep == 2:
					row = (float(k) + 0.5) * float(fh) / float(n) - 0.5
				else:
					row = center + (float(k) - float(n - 1) * 0.5)
			"rush":
				col = front
				row = (float(i) + 0.5) * float(fh) / float(kinds.size()) - 0.5
			"flank":
				if dep == 0:
					col = front
					row = 0.0 if (k % 2 == 0) else float(fh - 1)
					row += (1.0 if k % 2 == 0 else -1.0) * float(k / 2)
				else:
					row = center + (float(k) - float(n - 1) * 0.5)
		var want := Vector2i(clampi(col, front, back), clampi(roundi(row), 0, fh - 1))
		var best := 0
		var best_d := 1 << 30
		for j in cells.size():
			var dd: int = absi(cells[j].x - want.x) * 2 + absi(cells[j].y - want.y) * 3
			if dd < best_d:
				best_d = dd
				best = j
		out.append(cells.pop_at(best))
	return out


## 이 층의 중간 보스 유닛 종류(맵 5층, 아니면 "").
static func mid_of_floor(floor_no: int) -> String:
	var per := int(Data.balance()["run"]["floorsPerMap"])
	if (floor_no - 1) % per + 1 != per / 2:
		return ""
	var by: Array = Data.balance()["bosses"]["mid"]["byMap"]
	return str(by[mini((floor_no - 1) / per, by.size() - 1)])


## 층의 지형 칸 목록(시드로 정해짐). 보스·벨 자리는 비운다.
static func terrain_of(floor_seed: int, floor_no: int) -> Array:
	var fd := field_of(floor_no)
	var avoid: Array = []
	var bn := boss_of_floor(floor_no)
	if bn > 0:
		var bd: Dictionary = Data.balance()["bosses"][str(bn)]
		var spots: Array = [bd["at"]]
		spots.append_array(bd.get("bells", []))
		for p: Array in spots:
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					avoid.append(Vector2i(int(floorf(float(p[0]))) + dx, int(floorf(float(p[1]))) + dy))
	return Terrain.roll(floor_seed, floor_no, fd.x, fd.y, fd.z, avoid)


## 하우스 함정 배치: 맵마다 하나씩 새로 나오고(1맵 칩 지뢰 → 5맵 독촉 종), 층이 깊을수록 많이(최대 hazardMax).
## 가운데 열(양쪽 배치 구역 사이)에 놓는다. 체력은 층 배율을 따르지 않는다.
static func _roll_hazards(roll: Rng, map_no: int, in_map: int, fw: int, fh: int, dc: int, ter: Array = []) -> Array[Dictionary]:
	var r: Dictionary = Data.balance()["run"]
	var kinds: Array = []
	var by_map: Array = r["hazardsByMap"]
	for m in mini(map_no + 1, by_map.size()):
		kinds.append(by_map[m])
	var from: int = int(r["hazardFromInMap"][mini(map_no, r["hazardFromInMap"].size() - 1)])
	if in_map < from or kinds.is_empty():
		return []
	var n := clampi(1 + (in_map - from) / 3 + map_no / 2, 1, int(r["hazardMax"]))
	var busy := {}
	for e: Dictionary in ter:
		busy[Vector2i(int(e["c"]), int(e["r"]))] = true
	var cells: Array[Vector2i] = []
	for c in range(dc, fw - dc):
		for row in range(1, fh - 1):
			if not busy.has(Vector2i(c, row)):
				cells.append(Vector2i(c, row))
	var out: Array[Dictionary] = []
	var newest: String = kinds[-1]
	for i in n:
		if cells.is_empty():
			break
		var kind: String = newest if i == 0 else kinds[roll.int_below(kinds.size())]  # 그 맵의 새 함정은 꼭 하나
		var cell: Vector2i = cells.pop_at(roll.int_below(cells.size()))
		out.append({"type": kind, "x": cell.x + 0.5, "y": cell.y + 0.5, "scale": 1.0, "intel": 1})
	return out


## 이 층의 보스 번호(맵 마지막 층이고 규칙이 있는 보스만, 아니면 0).
static func boss_of_floor(floor_no: int) -> int:
	var per := int(Data.balance()["run"]["floorsPerMap"])
	if floor_no % per != 0:
		return 0
	var n := floor_no / per
	return n if (Data.balance()["bosses"] as Dictionary).has(str(n)) else 0


## 적 강도를 정하는 층. 새 맵의 처음 몇 층(완충 구간)은 앞 맵 중간 층 강도로 낮춘다.
static func strength_floor(floor_no: int) -> int:
	var per := int(Data.balance()["run"]["floorsPerMap"])
	var rt: Dictionary = Data.balance()["ritual"]
	var map_no := (floor_no - 1) / per
	var in_map := (floor_no - 1) % per + 1
	if map_no > 0 and in_map <= int(rt["bufferFloors"]):
		return (map_no - 1) * per + int(rt["bufferFromFloor"])
	return floor_no


## 하급 유닛 목록(적 구성과 층 보상에 쓴다).
static func lesser_types() -> Array:
	return types_of_tier(0)


static func types_of_tier(tier: int) -> Array:
	var out: Array = []
	for k: String in Data.balance()["units"]:
		var d: Dictionary = Data.balance()["units"][k]
		if int(d["tier"]) == tier and not d.get("minion", false) and not d.get("named", false) and not d.get("boss", false) and not d.get("epic", false) and not d.get("mutation", false) and not d.get("hybrid", false) and not d.get("enemy", false) and not d.get("install", false):
			out.append(k)
	return out


## floor_no: 전장 크기를 정하는 층. terrain_list: 지형 칸 목록(Terrain.roll / Battle.terrain_of).
## extra: {relics: 유물 id 목록, encounter: 편성 id}
func _init(battle_seed: int, allies: Array, enemies: Array, inst: Array = [], straight_len: int = 0, floor_no: int = 1, terrain_list: Array = [], extra: Dictionary = {}) -> void:
	seed_value = battle_seed & Rng.MASK
	relics = extra.get("relics", [])
	encounter = str(extra.get("encounter", ""))
	rng = Rng.new(seed_value)
	puzzle = bool(Data.balance()["battle"].get("puzzle", false))
	var fd := field_of(floor_no)
	fw = fd.x
	fh = fd.y
	dc = fd.z
	terrain = Terrain.new(self, terrain_list)
	for i: Dictionary in inst:
		installs.append({"type": i["type"], "c": int(i["c"]), "r": int(i["r"]), "used": false, "count": 0})
	var pips: Array = []
	for u: Dictionary in allies:
		var wild := bool(Data.balance()["units"][u["type"]].get("wildPip", false)) or bool(Gear.stats(u.get("gear", []), int(u.get("pip", 0))).get("wildPip", false))
		pips.append(-1 if wild else int(u.get("pip", 0)))
	combo = Pips.combo(pips, straight_len)
	lineage = lineage_of(allies)
	for u: Dictionary in allies:
		_spawn(0, u)
	for u: Dictionary in enemies:
		_spawn(1, u)
	_spawn_blocks()
	_start_relics()
	_start_synergy()
	_start_gear()
	_start_ambush()


func _spawn(team: int, src: Dictionary) -> void:
	var d: Dictionary = Data.balance()["units"][src["type"]]
	var scale: float = src.get("scale", 1.0)
	var u := Unit.new()
	u.id = units.size()
	u.type = src["type"]
	u.team = team
	u.x = src["x"]
	u.y = src["y"]
	u.home_y = u.y
	u.hp = roundi(float(d["hp"]) * scale * float(src.get("hpMul", 1.0)))
	u.max_hp = u.hp
	u.atk = float(d["atk"]) * scale * float(src.get("atkMul", 1.0))
	u.attack_range = d["range"]
	u.atk_cd = d["atkCd"]
	u.move = d["move"]
	u.skill_cd = float(d["skill"]["cd"])
	u.skill_mult = d["skill"]["mult"]
	u.skill = d["skill"]
	u.line = d.get("line", "")
	u.roles = d.get("roles", [])
	u.magic = str(d.get("dmg", "phys")) == "magic"
	u.defv = float(d.get("def", 0)) * scale
	u.resv = float(d.get("res", 0)) * scale
	u.steal = float(d.get("steal", 0.0))
	u.minion = bool(d.get("minion", false))
	u.named = bool(d.get("named", false))
	if u.named and Data.balance()["demons"]["types"].has(u.type):
		u.ult = Data.balance()["demons"]["types"][u.type]["ult"]
	u.start = Vector2i(int(floorf(u.x)), int(floorf(u.y)))
	u.structure = bool(d.get("structure", false))
	u.boss = int(src.get("boss", 0))
	if u.boss > 0:
		boss_no = u.boss
		boss_id = u.id
		phase = 1
		_ring_t = float(Data.balance()["bosses"][str(u.boss)].get("ringSec", 8.0))
	if u.type == "bell":
		bells.append(u.id)
	u.hazard = bool(d.get("hazard", false))
	u.tile = bool(d.get("tile", false))
	u.elite = bool(src.get("elite", false))
	u.tier = int(d.get("tier", 0))
	u.scale = scale
	u.front_cut = float(d.get("frontCut", 0.0))
	u.snipe = bool(d.get("snipe", false))
	u.fuse = bool(d.get("fuse", false))
	if not u.named and d.has("ult"):  # 필살기: 중급·상급·에픽·정예 적·보스(72악마는 demons 표)
		u.ult = d["ult"]
	if u.elite and u.ult.is_empty() and team == 1:  # 정예는 기본 필살기(주변 내려찍기)
		u.ult = Data.balance()["mana"].get("eliteUlt", {})
	u.ult_left = 0 if u.ult.is_empty() else 1
	if d.has("pattern"):
		u.pat = d["pattern"]
		u.pat_t = float(u.pat["every"]) * 0.6
	if team == 1 and (src.has("mid") or bool(d.get("mid", false))):
		u.mid = true
		mid_no = int(src.get("mid", 1))
		boss_id = u.id
	if u.hazard:
		u.haz_t = float(Data.balance()["hazards"][u.type].get("everySec", 0.0))
	u.intel = int(src.get("intel", d["int"]))
	u.band = band_of(u.intel)
	if team == 0:
		u.soul = bool(src.get("soul", true))
		if not u.soul:
			u.atk *= 1.0 + float(Data.balance()["contract"]["pactAtk"])
		u.pip = int(src.get("pip", 0))
		u.fx = Pips.effects([[u.pip, int(src.get("boost", 0))], [int(src.get("pip2", 0)), int(src.get("boost2", 0))], [int(src.get("pip3", 0)), 0]], combo)
		if u.line == "skeleton" and _lin("skeleton", 2, "revive", 0.0) > 0.0:
			u.revive_left = 1
		u.hp = roundi(u.hp * (1.0 + _pip(u, 4, "hp")))
		if u.has_role("tank"):
			u.hp = roundi(u.hp * (1.0 + _role("tank", 2, "hp", 0.0)))
		u.max_hp = u.hp
		u.crowned = bool(src.get("crown", false))
		u.move *= 1.0 + _pip(u, 5, "move")
		if combo["kind"] == "straight":
			u.skill_cd *= 1.0 - float(Data.balance()["combos"]["straightCdCut"])
		_apply_gear(u, src)
		var lv := int(src.get("lv", 0))  # 중복 카드 단련: 체력·공격 근소 상승
		if lv > 0:
			var tm := 1.0 + float(Data.balance()["packs"]["temper"]["step"]) * lv
			u.hp = roundi(u.hp * tm)
			u.max_hp = u.hp
			u.atk *= tm
		var tb: Array = Data.balance()["battle"].get("tierBoost", [1.0])  # 승급하면 확실히 세진다
		var tk := float(tb[mini(u.tier, tb.size() - 1)])
		u.hp = roundi(u.hp * tk)
		u.max_hp = u.hp
		u.atk *= tk
		if relics.has("heart"):  # 썩은 심장: 체력을 깎고 공격을 크게
			var rh: Dictionary = _relic("heart")
			u.hp = roundi(u.hp * (1.0 - float(rh["hpCut"])))
			u.max_hp = u.hp
			u.atk *= 1.0 + float(rh["atk"])
		if relics.has("fang"):
			u.steal += float(_relic("fang")["steal"])
		if relics.has("encore") and not u.ult.is_empty():
			u.ult_left += int(_relic("encore")["extra"])
		u.chip_stack = int(src.get("chips", 0))
		if u.chip_stack > 0:
			u.atk *= 1.0 + float(d.get("killAtkStack", 0.0)) * u.chip_stack
	u.epic = bool(d.get("epic", false))
	if u.named and Data.balance()["demons"]["types"].has(u.type):
		u.engine = Data.balance()["demons"]["types"][u.type].get("engine", {})
	u.skill_base = u.skill_cd
	if team == 0 and relics.has("hourglass") and u.skill_base < 50.0:
		u.skill_base *= 1.0 - float(_relic("hourglass")["cdCut"])
	u.skill_cd = _cd(u)
	u.skill_t = u.skill_cd * float(Data.balance()["ai"]["skillStartRatio"])
	units.append(u)


## 출전 유닛으로 켜지는 시너지 단계. 꺼져 있으면 빈 사전. {혈통·역할군 키: 단계}
static func lineage_of(allies: Array) -> Dictionary:
	var lg: Dictionary = Data.balance()["lineage"]
	if not bool(lg["enabled"]):
		return {}
	return lineage_levels(allies)


## 시너지 하나의 단계 목록(예: [2, 4], 버퍼 [2, 3]).
static func synergy_steps(key: String) -> Array:
	var lg: Dictionary = Data.balance()["lineage"]
	var tab: Dictionary = lg["lines"][key] if (lg["lines"] as Dictionary).has(key) else lg["roles"].get(key, {})
	var out: Array = []
	for k: String in tab:
		out.append(int(k))
	out.sort()
	return out


## 혈통과 역할군 전부의 수와 단계(화면에도 쓴다). 같은 유닛은 한 번만 센다.
## {key: {axis: "line"|"role", n, level, steps, next}}  next = 다음 단계 수(없으면 0)
static func synergy_count(allies: Array) -> Dictionary:
	var lg: Dictionary = Data.balance()["lineage"]
	var seen := {}
	var out := {}
	for line: String in lg["lines"]:
		out[line] = {"axis": "line", "n": 0, "level": 0}
		seen[line] = {}
	for r: String in lg["roles"]:
		out[r] = {"axis": "role", "n": 0, "level": 0}
		seen[r] = {}
	for u: Dictionary in allies:
		var d: Dictionary = Data.balance()["units"][u["type"]]
		var keys: Array = [str(d.get("line", ""))]
		keys.append_array(d.get("roles", []))
		for k: String in keys:
			if out.has(k) and not (seen[k] as Dictionary).has(u["type"]):
				seen[k][u["type"]] = true
				out[k]["n"] += 1
	for k: String in out:
		var steps := synergy_steps(k)
		var n: int = out[k]["n"]
		var level := 0
		var nxt := 0
		for st: int in steps:
			if n >= st:
				level = st
			elif nxt == 0:
				nxt = st
		out[k]["level"] = level
		out[k]["steps"] = steps
		out[k]["next"] = nxt
	return out


## 혈통만(예전 호출용). {line: {n, level, ...}}
static func lineage_count(allies: Array) -> Dictionary:
	var out := {}
	var c := synergy_count(allies)
	for k: String in c:
		if c[k]["axis"] == "line":
			out[k] = c[k]
	return out


static func lineage_levels(allies: Array) -> Dictionary:
	var out := {}
	var c := synergy_count(allies)
	for k: String in c:
		if int(c[k]["level"]) > 0:
			out[k] = int(c[k]["level"])
	return out


## 혈통 효과 값. 그 계통이 그 단계 이상 켜져 있지 않으면 기본값.
func _lin(line: String, level: int, key: String, fallback: float) -> float:
	if int(lineage.get(line, 0)) < level:
		return fallback
	return float(Data.balance()["lineage"]["lines"][line][str(level)].get(key, fallback))


## 역할군 효과 값. 켜져 있지 않으면 기본값.
func _role(role: String, level: int, key: String, fallback: float) -> float:
	if int(lineage.get(role, 0)) < level:
		return fallback
	return float(Data.balance()["lineage"]["roles"][role][str(level)].get(key, fallback))


## 아군 u가 그 역할군이고 그 단계가 켜졌나.
func _has(u: Unit, role: String, level: int) -> bool:
	return u.team == 0 and u.has_role(role) and int(lineage.get(role, 0)) >= level


## 판 시작: 왕관(버퍼 3)을 정하고, 암살자(2)는 숨은 채 적 뒷줄로 뛰어든다.
func _start_synergy() -> void:
	if _role("buffer", 3, "crown", 0.0) > 0.0:
		var best: Unit = null
		for u in units:
			if u.team == 0 and u.crowned:
				best = u
		if best == null:  # 정하지 않았으면 공격이 가장 센 아군(가정)
			for u in units:  # 버퍼가 아닌 아군 먼저
				if u.team != 0 or u.minion:
					continue
				if best == null or (best.has_role("buffer") and not u.has_role("buffer")) or (best.has_role("buffer") == u.has_role("buffer") and u.atk > best.atk):
					best = u
		for u in units:
			u.crowned = u == best
		if best != null:
			crown_id = best.id
	else:
		for u in units:
			u.crowned = false
	var hide := _role("assassin", 2, "stealth", 0.0)
	if hide <= 0.0:
		return
	var back: Unit = null
	for e in units:
		if e.team == 1 and not e.structure and (back == null or e.x > back.x):
			back = e
	for u in units:
		if _has(u, "assassin", 2):
			u.stealth = hide
			if back != null:
				u.x = back.x - 0.9
				u.y = clampf(back.y + (0.5 if u.id % 2 == 0 else -0.5), 0.3, float(fh) - 0.3)
				events.append({"type": "dash", "id": u.id, "fx": float(u.start.x) + 0.5, "fy": float(u.start.y) + 0.5})


## 지능 → 구간(0 본능형, 1 전술형, 2 책략형).
static func band_of(intel: int) -> int:
	var top: Array = Data.balance()["ai"]["bandTop"]
	if intel <= int(top[0]):
		return 0
	return 1 if intel <= int(top[1]) else 2


## 눈 효과 값(배율 반영). 그 눈이 없으면 0.
func _pip(u: Unit, pip: int, field: String) -> float:
	if not u.fx.has(pip):
		return 0.0
	return float(Data.balance()["pips"][str(pip)][field]) * float(u.fx[pip])


func _near_allies(u: Unit, radius: float) -> int:
	var n := 0
	for t in units:
		if t != u and t.alive and t.team == u.team and (t.x - u.x) * (t.x - u.x) + (t.y - u.y) * (t.y - u.y) <= radius * radius:
			n += 1
	return n


## 부활하는 자리: 자기 진영 끝 줄, 처음 섰던 세로 위치. w를 안 주면 1맵 크기.
static func respawn_x(team: int, w: int = 0) -> float:
	return 0.5 if team == 0 else float(w if w > 0 else field_of(1).x) - 0.5


func time_limit_ticks() -> int:
	var b: Dictionary = Data.balance()["battle"]
	var sec := int(Data.balance()["bosses"]["timeSec"]) if boss_no > 0 else (int(Data.balance()["bosses"]["mid"]["timeSec"]) if mid_no > 0 else int(b["timeLimitSec"]))
	return sec * int(b["tickRate"])


## 보스 체력을 얼마나 깎았나(0~1). 보스 층이 아니면 0.
func boss_cut() -> float:
	if boss_id < 0:
		return 0.0
	var bu := units[boss_id]
	return 1.0 - float(bu.hp) / float(bu.max_hp) if bu.alive else 1.0


## 남은 시간(초). 연장 중에는 0.
func time_left() -> float:
	return maxf(0.0, float(time_limit_ticks() - tick) / float(Data.balance()["battle"]["tickRate"]))


func frenzy() -> bool:
	return time_left() <= float(Data.balance()["battle"]["frenzySec"])


func _nearest_enemy(u: Unit) -> Unit:
	var best: Unit = null
	var best_d := INF
	for t in units:
		if not t.alive or t.team == u.team or t.stealth > 0.0 or t.tile:
			continue
		var d := sqrt((t.x - u.x) * (t.x - u.x) + (t.y - u.y) * (t.y - u.y))
		if t.hazard and d > 1.2:  # 함정은 바로 옆에서 길을 막을 때만 친다
			continue
		if d < best_d:
			best_d = d
			best = t
	return best


## 사거리. 아군이 망루 칸에 서 있으면 늘어난다.
func _range(u: Unit) -> float:
	if u.team == 0:
		for i in installs:
			if i["type"] == "tower" and int(floorf(u.x)) == i["c"] and int(floorf(u.y)) == i["r"]:
				return u.attack_range + float(Data.balance()["installs"]["types"]["tower"]["rangeAdd"]) + _scope(u) + terrain.range_add(u)
	return u.attack_range + _scope(u) + terrain.range_add(u)


## 망원 렌즈: 설치물 2칸 안이면 사거리 더.
func _scope(u: Unit) -> float:
	return float(u.gx.get("rangeNearInstall", 0.0)) if u.gx.has("rangeNearInstall") and _near_install(u, 2.0) else 0.0


## 적이 가시 함정 칸에 들어서면 지능에 따라 밟는다(판마다 한 번). 피해로는 죽지 않는다.
func _traps(u: Unit) -> void:
	if u.team != 1:
		return
	var d: Dictionary = Data.balance()["installs"]["types"]["spikes"]
	for k in installs.size():
		var i := installs[k]
		if i["type"] != "spikes" or i["used"] or int(floorf(u.x)) != i["c"] or int(floorf(u.y)) != i["r"]:
			continue
		var key := k * 1000 + u.id
		if _trap_seen.has(key):
			continue
		_trap_seen[key] = true
		if rng.next() >= float(d["stepChanceByBand"][u.band]):
			continue
		i["used"] = true
		u.rooted = float(d["rootSec"])
		var dmg := mini(int(d["dmg"]), u.hp - 1)
		u.hp -= dmg
		events.append({"type": "trap", "id": u.id, "dmg": dmg})


func _dist(a: Unit, b: Unit) -> float:
	return sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))


## 지능 구간에 따라 노릴 적을 고른다. 가장 가까운 적에서 조금 더 먼 곳까지만 본다(전장을 가로지르지 않게).
func _pick_target(u: Unit) -> Unit:
	if u.taunt_t > 0.0 and u.taunt_by >= 0 and units[u.taunt_by].alive:  # 도발당하면 그 유닛만
		return units[u.taunt_by]
	if u.snipe:  # 저격 수금원: 전장 어디든 체력이 가장 낮은 적
		var low: Unit = null
		for e in units:
			if e.alive and e.team != u.team and not e.structure and not e.tile and e.stealth <= 0.0 and (low == null or e.hp < low.hp):
				low = e
		if low != null:
			return low
	if u.team == 0 and u.band == 2 and str(Data.balance()["units"][u.type]["role"]) != "melee":
		var hz := _hazard_in_range(u)  # 책략형 원거리: 사거리 안의 함정(종·등·철창)을 먼저 부순다
		if hz != null:
			return hz
	if _follows_role(u):
		var rt := _role_target(u)
		if rt != null:
			return rt
	var near := _nearest_enemy(u)
	if near == null or u.band == 0:
		return near
	var ai: Dictionary = Data.balance()["ai"]
	var reach := _dist(u, near) + float(ai["midFocusReach"] if u.band == 1 else ai["highFocusReach"])
	var best := near
	var best_key := INF
	for t in units:
		if not t.alive or t.team == u.team or t.stealth > 0.0 or t.hazard or _dist(u, t) > reach:
			continue
		var key := float(t.hp) / float(t.max_hp)
		# 책략형은 원거리부터 노리되, 사거리 안에 들어온 적만(뒷줄로 뛰어들지 않는다).
		if u.band == 2 and Data.balance()["units"][t.type]["role"] == "ranged" and _dist(u, t) <= _range(u) + float(ai["highDiveReach"]):
			key -= 1.0
		if key < best_key:
			best_key = key
			best = t
	return best


func _count_alive(team: int) -> int:
	var n := 0
	for t in units:
		if t.alive and t.team == team:
			n += 1
	return n


## 준비된 스킬을 지금 쓸까. 본능형은 바로, 전술형은 적이 모였을 때, 책략형은 아군 스킬에 맞춰. 너무 오래 아끼면 쓴다.
func _use_skill(u: Unit, t: Unit) -> bool:
	if u.skill_t > 0.0:
		return false
	var ai: Dictionary = Data.balance()["ai"]
	if u.band == 0 or u.hold >= float(ai["holdMaxSec"]):
		return true
	var n := 0
	for e in units:
		if e.alive and e.team != u.team and _dist(u, e) <= _range(u) + float(ai["midSkillReach"]):
			n += 1
	if n >= int(ai["midSkillEnemies"]):
		return true
	if u.band == 1:
		return false
	# 책략형: 아군 스킬에 맞은 적에게 이어 쓰거나, 스킬 한 방으로 끝낼 수 있을 때 쓴다.
	if tick - t.skill_hit_tick <= int(float(ai["comboWindowSec"]) * float(Data.balance()["battle"]["tickRate"])):
		return true
	return float(t.hp) <= u.atk * u.skill_mult


## 다가가지 않고 버틸지(죽음에 대한 태도). 전술형은 체력이 낮으면, 책략형은 수가 밀리면 물러난다.
func _hold_back(u: Unit) -> bool:
	if u.band == 1:
		return float(u.hp) <= float(u.max_hp) * float(Data.balance()["ai"]["retreatHp"])
	if u.band == 2:
		return _count_alive(1 - u.team) > _count_alive(u.team)
	return false


# ---------------------------------------------------------------- 10층 보스

## 보스 페이즈와 기믹을 한 틱 진행한다. 화면에는 phase, warn, bell, closing 이벤트로 알린다.
func _boss_step(dt: float) -> void:
	var bu := units[boss_id]
	if not bu.alive:
		return
	var bd: Dictionary = Data.balance()["bosses"][str(boss_no)]
	var at: Array = Data.balance()["bosses"]["phaseAt"]
	var ratio := float(bu.hp) / float(bu.max_hp)
	var np := 1 if ratio > float(at[0]) else (2 if ratio > float(at[1]) else 3)
	if np > phase:
		phase = np
		events.append({"type": "phase", "id": bu.id, "n": phase})
		if phase == 3 and bd.has("closeAfterSec"):
			_close_t = float(bd["closeAfterSec"])
	if boss_no == 1:
		_bellboy(dt, bd)


func _live_bells() -> Array[Unit]:
	var out: Array[Unit] = []
	for i in bells:
		if units[i].alive:
			out.append(units[i])
	return out


## 벨보이장: 정해진 간격으로 살아 있는 벨을 돌아가며 울린다. 3페이즈엔 마감 벨.
func _bellboy(dt: float, bd: Dictionary) -> void:
	_ring_t -= dt
	if _ring_t <= 0.0:
		_ring_t = float(bd["ringSec"])
		var live := _live_bells()
		var n := mini(1 if phase == 1 else 2, live.size())
		for k in n:
			var bell := live[(_ring_next + k) % live.size()]
			if phase == 1:
				var cells: Array = []
				var bc := int(floorf(bell.x))
				var br := int(floorf(bell.y))
				for c in fw:
					cells.append([c, br])
				for r in fh:
					if r != br:
						cells.append([bc, r])
				_warns.append({"t": float(bd["warnSec"]), "kind": "cross", "bell": bell.id, "cells": cells})
				_dodge(cells, float(bd["warnSec"]))
				events.append({"type": "warn", "kind": "cross", "id": bell.id, "cells": cells, "sec": float(bd["warnSec"])})
			else:
				events.append({"type": "bell", "id": bell.id})
				_guests(bell, int(bd["guestsPerBell"]), bd)
		_ring_next += n
	if _close_t >= 0.0:
		_close_t -= dt
		if not _close_warned and _close_t <= float(bd["closeWarnSec"]):
			_close_warned = true
			if not _live_bells().is_empty():
				events.append({"type": "warn", "kind": "close", "id": boss_id, "cells": [], "sec": float(bd["closeWarnSec"])})
		if _close_t <= 0.0:
			_close_t = -1.0
			var live := _live_bells()
			if not live.is_empty():  # 남은 벨 하나마다 전원 기절 1초와 손님
				events.append({"type": "closing", "id": boss_id, "n": live.size()})
				for a in units:
					if a.alive and a.team == 0:
						_stun(a, float(bd["stunSec"]) * live.size(), units[boss_id])
				for bell in live:
					_guests(bell, int(bd["guestsPerBell"]), bd)


func _resolve_warn(w: Dictionary, bd: Dictionary) -> void:
	if w["kind"] in ["slam", "sweep"]:
		var src := units[int(w["src"])]
		if not src.alive:  # 예고 중에 쓰러진 보스는 내려찍지 못한다
			return
		events.append({"type": "slam", "id": src.id, "kind": w["kind"], "cells": w["cells"]})
		var bad := {}
		for c: Array in w["cells"]:
			bad[Vector2i(int(c[0]), int(c[1]))] = true
		for a in units:
			if a.alive and a.team != src.team and not a.structure and bad.has(Vector2i(int(floorf(a.x)), int(floorf(a.y)))):
				_deal(src, a, float(w["dmg"]), true, "splash")
				if a.alive:
					_stun(a, float(w["stun"]))
		return
	if w["kind"] != "cross":
		return
	var bell := units[int(w["bell"])]
	if not bell.alive:  # 예고 중에 부서진 벨은 울리지 않는다
		return
	events.append({"type": "bell", "id": bell.id})
	for a in units:
		if not a.alive or a.team != 0:
			continue
		var c := int(floorf(a.x))
		var r := int(floorf(a.y))
		for cell: Array in w["cells"]:
			if int(cell[0]) == c and int(cell[1]) == r:
				_stun(a, float(bd["stunSec"]), units[boss_id])
				break


## 지능 회피(위임 결정): 예고 칸 위 아군은 책략형이면 항상, 전술형이면 절반 확률로 가까운 안전한 칸으로 비켜난다.
func _dodge(cells: Array, sec: float) -> void:
	var bad := {}
	for c: Array in cells:
		bad[Vector2i(int(c[0]), int(c[1]))] = true
	var chance: Array = Data.balance()["ai"].get("dodgeByBand", [0.0, 0.5, 1.0])
	for a in units:
		if not a.alive or a.team != 0 or a.structure or not bad.has(Vector2i(int(floorf(a.x)), int(floorf(a.y)))):
			continue
		if rng.next() >= float(chance[a.band]):
			continue
		var best := Vector2(a.x, a.y)
		var best_d := INF
		for c in fw:
			for r in fh:
				if bad.has(Vector2i(c, r)) or blocked(c, r):
					continue
				var p := Vector2(c + 0.5, r + 0.5)
				var d := p.distance_to(Vector2(a.x, a.y))
				if d < best_d:
					best_d = d
					best = p
		if best_d <= a.move * sec:
			a.dodge_to = best
			a.dodge_t = sec
			events.append({"type": "dodge", "id": a.id})


## 벨 앞(가운데 쪽)으로 손님(소환 잡몹)이 들어온다. 살아 있는 손님은 guestMax까지.
func _guests(bell: Unit, n: int, bd: Dictionary) -> void:
	var alive := 0
	for u in units:
		if u.alive and u.type == str(bd["guestType"]):
			alive += 1
	var centre := Vector2(float(fw) * 0.5, float(fh) * 0.5)
	var dir := (centre - Vector2(bell.x, bell.y)).normalized()
	for k in n:
		if alive >= int(bd["guestMax"]):
			return
		var at := Vector2(bell.x, bell.y) + dir * 0.9 + Vector2(-dir.y, dir.x) * (0.4 * (k - (n - 1) * 0.5))
		_summon(1, str(bd["guestType"]), at, -1.0)
		alive += 1


## 아군 u가 설치물 근처(칸 수)에 있나(물리 원딜 4).
func _near_install(u: Unit, cells: float) -> bool:
	for i in installs:
		if Vector2(u.x, u.y).distance_to(Vector2(float(i["c"]) + 0.5, float(i["r"]) + 0.5)) <= cells:
			return true
	return false


## 원거리·중거리는 쏘는 사이사이 자리를 고친다(롤체처럼 가만히 서 있지 않게).
## 바짝 붙은 적이 있으면 뒤로 빠지고, 아니면 사거리의 일정 비율까지 다가가며 노리는 적과 줄을 맞춘다.
func _reposition(u: Unit, t: Unit, dist: float, reach: float, move: float, dt: float) -> void:
	var ai: Dictionary = Data.balance()["ai"]
	var threat := _nearest_enemy(u)
	var sx := 0.0
	var sy := 0.0
	if threat != null and _dist(u, threat) < float(ai["kiteDist"]):
		var d := maxf(0.01, _dist(u, threat))
		sx = (u.x - threat.x) / d
		sy = (u.y - threat.y) / d
	elif dist > reach * (float(ai["roleMove"]["markKeep"]) if u.prole() == "marksman" and _follows_role(u) else float(ai["rangedKeep"])) + 0.2:
		sx = (t.x - u.x) / dist
		sy = (t.y - u.y) / dist
	elif absf(t.y - u.y) > 0.8:
		sy = signf(t.y - u.y) * 0.6
	else:
		return
	var step_len := move * float(ai["repositionSpeed"]) * dt
	var nx := u.x + sx * step_len
	var ny := u.y + sy * step_len
	if Vector2(nx - t.x, ny - t.y).length() > reach:  # 물러나도 노리는 적은 사거리 안에 둔다
		return
	u.x = nx
	u.y = ny
	_clamp_to_field(u)
	_traps(u)


# ---------------------------------------------------------------- 하우스 함정(명세 8절)
# 적 편 설치물. 층 시작부터 깔려 있고 정찰에 보이며, 룰렛 바닥 말고는 부술 수 있다.
# 칩 지뢰(밟거나 부서지면 1칸 폭발), 압류 철창(길을 막고 뒤의 적은 원거리 피해 반감), 룰렛 바닥(3×3 중 한 칸 예고 뒤 폭발),
# 감시 등(같은 줄 아군 은신 해제·받는 피해 증가), 독촉 종(주기마다 주변 기절).

func _hazard_in_range(u: Unit) -> Unit:
	var best: Unit = null
	var best_d := INF
	for t in units:
		if not t.alive or not t.hazard or t.tile or t.team == u.team or t.type == "chipmine":
			continue
		var d := _dist(u, t)
		if d <= _range(u) and d < best_d:
			best_d = d
			best = t
	return best


## _deal에 더할 받는 피해 비율: 철창 엄폐(-), 감시 등 빛줄(+).
func _hazard_taken(src: Unit, t: Unit, kind: String) -> float:
	var add := 0.0
	if kind == "burn":
		return 0.0
	var hz: Dictionary = Data.balance()["hazards"]
	for h in units:
		if not h.alive or not h.hazard:
			continue
		if h.type == "cage" and h.team == t.team and h != t and _dist(src, t) > 1.5:
			# 철창이 t 가까이, src 쪽에 있으면 원거리 피해가 줄어든다
			if _dist(h, t) <= float(hz["cage"]["coverDist"]) and (h.x - t.x) * (src.x - t.x) > 0.0:
				add -= float(hz["cage"]["rangedCut"])
				break
	for h in units:
		if h.alive and h.type == "lamp" and t.team != h.team and int(floorf(t.y)) == int(floorf(h.y)):
			add += float(hz["lamp"]["takenAdd"])
			break
	return add


func _mine_blast(m: Unit) -> void:
	var d: Dictionary = Data.balance()["hazards"]["chipmine"]
	events.append({"type": "blast", "id": m.id, "x": m.x, "y": m.y, "r": float(d["radius"])})
	for a in units:
		if a.alive and a.team != m.team and not a.structure and _dist(a, m) <= float(d["radius"]):
			_deal(m, a, a.max_hp * float(d["dmgMaxHp"]), true, "splash")


func _hazard_step(dt: float) -> void:
	var hz: Dictionary = Data.balance()["hazards"]
	# 예고가 끝난 함정을 터뜨린다
	for w in _haz_warns:
		w["t"] = float(w["t"]) - dt
		if float(w["t"]) > 0.0:
			continue
		var h := units[int(w["id"])]
		if not h.alive:
			continue
		if w["kind"] == "dunbell":
			events.append({"type": "bell", "id": h.id})
			for a in units:
				if a.alive and a.team != h.team and not a.structure and _dist(a, h) <= float(hz["dunbell"]["radius"]):
					_stun(a, float(hz["dunbell"]["stunSec"]))
		elif w["kind"] == "roulette":
			var cell: Array = w["cells"][0]
			events.append({"type": "blast", "id": h.id, "r": 0.5, "x": float(cell[0]) + 0.5, "y": float(cell[1]) + 0.5})
			for a in units:
				if a.alive and a.team != h.team and not a.structure and int(floorf(a.x)) == int(cell[0]) and int(floorf(a.y)) == int(cell[1]):
					_deal(h, a, a.max_hp * float(hz["roulette"]["dmgMaxHp"]), true, "splash")
	_haz_warns = _haz_warns.filter(func(w: Dictionary) -> bool: return float(w["t"]) > 0.0)
	for h in units:
		if not h.alive or not h.hazard:
			continue
		match h.type:
			"chipmine":
				for a in units:
					if a.alive and a.team != h.team and not a.structure and not a.minion and _dist(a, h) <= float(hz["chipmine"]["trigger"]):
						h.hp = 0
						_kill(h, a)
						break
			"lamp":
				for a in units:
					if a.alive and a.team != h.team and a.stealth > 0.0 and int(floorf(a.y)) == int(floorf(h.y)):
						a.stealth = 0.0
			"dunbell", "roulette":
				h.haz_t -= dt
				if h.haz_t > 0.0:
					continue
				var d: Dictionary = hz[h.type]
				h.haz_t = float(d["everySec"])
				var cells: Array = []
				if h.type == "dunbell":
					var rr := int(ceilf(float(d["radius"])))
					for c in range(int(floorf(h.x)) - rr, int(floorf(h.x)) + rr + 1):
						for r in range(int(floorf(h.y)) - rr, int(floorf(h.y)) + rr + 1):
							if Vector2(c + 0.5, r + 0.5).distance_to(Vector2(h.x, h.y)) <= float(d["radius"]) and c >= 0 and r >= 0 and c < field_w() and r < field_h():
								cells.append([c, r])
				else:
					var size := int(d["size"])
					var c0 := int(floorf(h.x)) - size / 2
					var r0 := int(floorf(h.y)) - size / 2
					cells.append([clampi(c0 + rng.int_below(size), 0, field_w() - 1), clampi(r0 + rng.int_below(size), 0, field_h() - 1)])
				_haz_warns.append({"t": float(d["warnSec"]), "id": h.id, "kind": h.type, "cells": cells})
				_dodge(cells, float(d["warnSec"]))
				events.append({"type": "warn", "kind": h.type, "id": h.id, "cells": cells, "sec": float(d["warnSec"])})


## 이 판의 전장 크기(칸)와 아군 배치 열.
func field_w() -> int:
	return fw


func field_h() -> int:
	return fh


func deploy_cols() -> int:
	return dc


## 층의 전장 크기(명세 9절): Vector3i(가로, 세로, 배치 열). 맵 안에서는 같다.
static func field_of(floor_no: int) -> Vector3i:
	var per := int(Data.balance()["run"]["floorsPerMap"])
	var fs: Array = Data.balance()["battle"]["fields"]
	var f: Dictionary = fs[clampi((maxi(1, floor_no) - 1) / per, 0, fs.size() - 1)]
	return Vector3i(int(f["w"]), int(f["h"]), int(f["deploy"]))


# ---------------------------------------------------------------- 역할군별 움직임
# 설계 문서 4Fin7qrgzGAr6f51pCwTqg "원딜 둘로 나누기와 역할군별 움직임"(2026-12-20 사용자 지시).
# 암살자 배후 잡기, 평타 원딜 사거리 끝 카이팅, 스킬 원딜 자리 지키며 몰린 곳 노리기, 탱커 길목 막기,
# 힐러 체력 낮은 아군 곁, 버퍼 아군 많은 곳·왕관 따라가기, 통제 들어갔다 돌아오기, 공병 설치물 옆, 소환사 소환물 뒤.
# 본능형은 절반만(일정 시간마다 번갈아) 따르고, 전술·책략형은 그대로 따른다(책략형은 예고 칸도 피한다).

const NO_GOAL := Vector2(-999.0, -999.0)
const CARRIES := ["marksman", "mage", "healer", "buffer", "summoner", "engineer"]


func _follows_role(u: Unit) -> bool:
	if u.roles.is_empty() or u.minion or u.boss > 0 or u.structure:
		return false
	if u.band > 0:
		return true
	var period := int(float(Data.balance()["ai"]["roleMove"]["instinctPeriodSec"]) * float(Data.balance()["battle"]["tickRate"]))
	return (tick / maxi(1, period) + u.id) % 2 == 0


## 이 팀의 뒤쪽(자기 진영) 방향(x축 부호).
static func back_dir(team: int) -> float:
	return -1.0 if team == 0 else 1.0


## src가 t의 등 뒤에 있나(t의 진영 쪽).
func _behind(src: Unit, t: Unit) -> bool:
	return (src.x - t.x) * back_dir(t.team) > 0.2


func _role_target(u: Unit) -> Unit:
	match u.prole():
		"assassin":
			return _assassin_target(u)
		"mage":
			return _cluster_target(u)
		"control":
			return _cluster_target(u) if u.skill_t <= 0.0 else null
		"tank":
			var carry := _carry_of(u)
			if carry != null:
				var threat := _nearest_enemy(carry)
				if threat != null and _dist(threat, carry) <= float(Data.balance()["ai"]["roleMove"]["tankWatch"]):
					return threat
	return null


## 암살자가 노릴 적: 적 뒷줄일수록, 원딜·힐러·버퍼일수록 먼저. 방금 맞았으면 노리던 적은 잠깐 피한다.
func _assassin_target(u: Unit) -> Unit:
	var best: Unit = null
	var alt: Unit = null  # 피할 적을 뺀 가장 좋은 적
	var best_key := -INF
	var alt_key := -INF
	for e in units:
		if not e.alive or e.team == u.team or e.stealth > 0.0 or e.structure or e.hazard:
			continue
		var key := e.x * back_dir(e.team) + (3.0 if CARRIES.has(e.prole()) else 0.0) - _dist(u, e) * 0.15
		if key > best_key:
			best_key = key
			best = e
		if e.id != u.avoid_id and key > alt_key:
			alt_key = key
			alt = e
	# 맞았으면 다른 뒷줄 적으로 옮긴다. 남은 게 앞줄뿐이면 노리던 적을 그대로.
	if u.hop_t > 0.0 and best != null and best.id == u.avoid_id and alt != null and CARRIES.has(alt.prole()):
		return alt
	return best


## 적이 가장 많이 몰린 쪽(사거리 조금 밖까지).
func _cluster_target(u: Unit) -> Unit:
	var rm: Dictionary = Data.balance()["ai"]["roleMove"]
	var reach := _range(u) + float(rm["clusterReach"])
	var best: Unit = null
	var best_n := -1
	var best_d := INF
	for e in units:
		if not e.alive or e.team == u.team or e.stealth > 0.0 or e.hazard or _dist(u, e) > reach:
			continue
		var n := 0
		for o in units:
			if o.alive and o.team == e.team and _dist(o, e) <= float(rm["clusterRadius"]):
				n += 1
		var d := _dist(u, e)
		if n > best_n or (n == best_n and d < best_d):
			best_n = n
			best_d = d
			best = e
	return best


## 탱커가 지킬 아군: 우리 뒷줄의 딜러·지원(가장 뒤에 선 쪽).
func _carry_of(u: Unit) -> Unit:
	var best: Unit = null
	var best_key := -INF
	for a in units:
		if not a.alive or a.team != u.team or a == u or a.minion or a.structure or not CARRIES.has(a.prole()):
			continue
		var key := a.x * back_dir(a.team)
		if key > best_key:
			best_key = key
			best = a
	return best


## 역할군이 서고 싶은 자리. 없으면 NO_GOAL(평소처럼 다가가거나 쏘는 사이 자리 고치기).
## 지금 자리를 돌려주면 그 자리를 지킨다.
func _role_goal(u: Unit, t: Unit, dist: float, reach: float) -> Vector2:
	var rm: Dictionary = Data.balance()["ai"]["roleMove"]
	var back := back_dir(u.team)
	var here := Vector2(u.x, u.y)
	match u.prole():
		"assassin":
			var bd := back_dir(t.team)
			var behind := float(rm["behindDist"])
			if (u.x - t.x) * bd >= behind * 0.5:
				return Vector2(t.x + bd * behind, t.y)
			var side := signf(u.y - t.y)
			if side == 0.0:
				side = 1.0 if u.id % 2 == 0 else -1.0
			return Vector2(t.x + bd * behind, clampf(t.y + side * float(rm["flankY"]), 0.3, float(fh) - 0.3))
		"mage":
			return here if dist <= reach else NO_GOAL
		"tank":
			var carry := _carry_of(u)
			if carry == null:
				return NO_GOAL
			var threat := _nearest_enemy(carry)
			if threat == null or _dist(threat, carry) > float(rm["tankWatch"]):
				return NO_GOAL
			var v := Vector2(threat.x - carry.x, threat.y - carry.y)
			return Vector2(carry.x, carry.y) + v.normalized() * minf(float(rm["tankGuard"]), v.length() * 0.6)
		"healer":
			var low: Unit = null
			for a in units:
				if a.alive and a.team == u.team and a != u and not a.structure and not a.minion and (low == null or float(a.hp) / float(a.max_hp) < float(low.hp) / float(low.max_hp)):
					low = a
			if low == null:
				return NO_GOAL
			if _dist(u, low) <= float(rm["healerNear"]):
				return here if dist <= reach else NO_GOAL
			return Vector2(low.x + back * 0.8, low.y)
		"buffer":
			var anchor := Vector2.ZERO
			if crown_id >= 0 and units[crown_id].alive and units[crown_id].team == u.team and units[crown_id] != u:
				anchor = Vector2(units[crown_id].x, units[crown_id].y)
			else:
				var n := 0
				for a in units:
					if a.alive and a.team == u.team and a != u and not a.structure and not a.minion:
						anchor += Vector2(a.x, a.y)
						n += 1
				if n == 0:
					return NO_GOAL
				anchor /= float(n)
			var g := anchor + Vector2(back * float(rm["bufferBack"]), 0.0)
			return here if here.distance_to(g) <= 0.6 else g
		"control":
			if u.skill_t <= u.skill_cd * 0.5:  # 스킬이 반 넘게 차면 다시 들어간다
				return NO_GOAL
			var front := -INF
			for a in units:
				if a.alive and a.team == u.team and a != u and not a.minion and not a.structure:
					front = maxf(front, a.x * -back)
			if front == -INF:
				return NO_GOAL
			var gx := front * -back + back * float(rm["controlBack"])
			return Vector2(gx, u.y) if (u.x - gx) * back < 0.0 else NO_GOAL
		"engineer":
			if u.team != 0 or installs.is_empty():
				return NO_GOAL
			var best := NO_GOAL
			var best_d := INF
			for i in installs:
				var p := Vector2(float(i["c"]) + 0.5 + back * float(rm["engineerNear"]), float(i["r"]) + 0.5)
				if p.distance_to(Vector2(t.x, t.y)) <= reach + 0.3 and p.distance_to(here) < best_d:
					best_d = p.distance_to(here)
					best = p
			if best == NO_GOAL:
				return NO_GOAL
			return here if here.distance_to(best) <= 0.3 else best
		"summoner":
			var m := Vector2.ZERO
			var n := 0
			for a in units:
				if a.alive and a.minion and a.team == u.team:
					m += Vector2(a.x, a.y)
					n += 1
			if n == 0:
				return NO_GOAL
			var g := m / float(n) + Vector2(back * float(rm["summonerBack"]), 0.0)
			if g.distance_to(Vector2(t.x, t.y)) > reach:
				return NO_GOAL
			return here if here.distance_to(g) <= 0.4 else g
	return NO_GOAL


func _move_to(u: Unit, goal: Vector2, move: float, dt: float) -> void:
	goal = terrain.route(u, goal)
	var d := goal - Vector2(u.x, u.y)
	if d.length() < 0.1:
		return
	_advance(u, d / d.length(), minf(d.length(), move * dt))
	_traps(u)


## 방향 dir로 go만큼 간다. 막힌 칸(엄폐·무너진 바닥)이 앞이면 옆으로 비켜 돈다.
func _advance(u: Unit, dir: Vector2, go: float) -> void:
	if not terrain.is_empty():
		var side := 1.0 if u.id % 2 == 0 else -1.0
		for ang: float in [0.0, 0.7, -0.7, 1.4, -1.4]:
			var v := dir.rotated(ang * side)
			if not blocked(int(floorf(u.x + v.x * 0.45)), int(floorf(u.y + v.y * 0.45))):
				dir = v
				break
	u.x += dir.x * go
	u.y += dir.y * go
	_clamp_to_field(u)


func blocked(c: int, r: int) -> bool:
	return terrain.blocked(c, r)


func _clamp_to_field(u: Unit) -> void:
	u.x = minf(float(fw) - 0.2, maxf(0.2, u.x))
	u.y = minf(float(fh) - 0.2, maxf(0.2, u.y))
	if not u.tile and not u.structure:
		terrain.push_out(u)


func _kill(t: Unit, by: Unit) -> void:
	var b: Dictionary = Data.balance()["battle"]
	if holy_left > 0 and t.team == 0 and not t.minion and not t.structure:  # 성수병
		holy_left -= 1
		t.hp = maxi(1, roundi(t.max_hp * float(Gear.data()["consumables"]["holy"].get("hpRatio", 0.5))))
		events.append({"type": "revive", "id": t.id})
		return
	if relics.has("shovel") and not shovel_used and t.team == 0 and not t.minion and not t.structure:  # 묘지기의 삽
		shovel_used = true
		t.hp = maxi(1, roundi(t.max_hp * float(_relic("shovel")["hp"])))
		events.append({"type": "revive", "id": t.id})
		return
	if t.revive_left > 0:  # 혈통 해골 2: 첫 쓰러짐에 한 번 일어난다
		t.revive_left -= 1
		t.hp = maxi(1, roundi(t.max_hp * _lin("skeleton", 2, "revive", 0.2)))
		events.append({"type": "revive", "id": t.id})
		return
	if t.burn > 0.0 and by.team == 0:  # 혈통 데빌 4: 화상 걸린 적이 쓰러지면 주변으로 번진다
		var spread := _lin("devil", 4, "spread", 0.0)
		if spread > 0.0:
			for e in units:
				if e != t and e.alive and e.team == t.team and _dist(e, t) <= spread:
					_burn(by, e, t.burn, t.burn_dps)
	_on_kill(t, by)
	if relics.has("soulsack") and t.team == 1 and by.team == 0 and not t.minion and not t.hazard:  # 영혼 자루
		var rs: Dictionary = _relic("soulsack")
		soul_stack = minf(float(rs["max"]), soul_stack + float(rs["perKill"]))
		events.append({"type": "soul", "id": by.id, "n": roundi(soul_stack * 100.0)})
	t.hp = 0
	t.alive = false
	t.deaths += 1
	t.buffs.clear()
	t.taunt_t = 0.0
	t.barrier = 0.0
	_death_blast(t)
	t.gone = not t.soul or t.minion or t.boss > 0
	t.burn = 0.0
	t.stun = 0.0
	if t.gone:  # 피의 제단 옆에서 쓰러진 결사는 정수가 된다
		var ad: Dictionary = Data.balance()["installs"]["types"]["altar"]
		for i in installs:
			if i["type"] == "altar" and i["count"] < int(ad["maxPerBattle"]) and Vector2(t.x, t.y).distance_to(Vector2(i["c"] + 0.5, i["r"] + 0.5)) <= float(ad["radius"]):
				i["count"] += 1
				altar_essence += int(ad["essencePer"])
				events.append({"type": "altar", "id": t.id})
				break
	t.respawn = float(b["respawnSec"]) + (float(b["enemyRespawnAddSec"]) * (t.deaths - 1) if t.team == 1 else 0.0) - _pip(t, 5, "respawnCut")
	if puzzle:  # 퍼즐식: 판 중에는 아무도 다시 일어나지 않는다(혼 계약은 다음 판에 돌아온다)
		t.respawn = INF
	if t.type == "chipmine":
		_mine_blast(t)
	if by != t:  # 지형(가시·무너짐)으로 쓰러지면 누구의 처치도 아니다
		by.kills += 1
		if _has(by, "assassin", 4):  # 암살자 4: 처치하면 다시 은신
			by.stealth = _role("assassin", 4, "killStealth", 0.0)
		if not t.minion:  # 잡몹은 킬 점수 0
			score[by.team] += 1
	events.append({"type": "death", "id": t.id, "by": by.id, "gone": t.gone})
	if by != t and by.team == 0 and by.line == "goblin":  # 혈통 고블린 4: 고블린이 처치하면 다른 고블린 회복
		var heal := _lin("goblin", 4, "killHeal", 0.0)
		if heal > 0.0:
			for a in units:
				if a != by and a.alive and a.team == 0 and a.line == "goblin":
					a.hp = mini(a.max_hp, a.hp + roundi(a.max_hp * heal))


## 쓰러질 때 터지는 유닛: 불씨 양 계통(혈통 2면 범위 +1, 4면 화상)과 소환사 4의 아군 잡몹.
func _death_blast(t: Unit) -> void:
	var d: Dictionary = Data.balance()["units"][t.type]
	var r := 0.0
	var dmg := 0.0
	var burn := 0.0
	if d.has("blast"):
		r = float(d["blast"]["r"])
		dmg = t.atk * float(d["blast"]["mult"])
		if t.team == 0 and t.line == "sheep":
			r += _lin("sheep", 2, "blastAdd", 0.0)
			burn = _lin("sheep", 4, "blastBurn", 0.0)
	elif t.minion and t.team == 0 and _role("summoner", 4, "blast", 0.0) > 0.0:
		r = _role("summoner", 4, "blast", 0.0)
		dmg = t.atk * 2.0
	elif t.team == 0 and not t.minion and not t.structure and relics.has("bomb"):  # 화약 목걸이
		r = float(_relic("bomb")["r"])
		dmg = float(t.max_hp) * float(_relic("bomb")["maxHp"])
	if r <= 0.0:
		return
	events.append({"type": "blast", "id": t.id, "x": t.x, "y": t.y, "r": r})
	for e in units:
		if e.alive and e.team != t.team and (not e.structure or e.hazard) and _dist(t, e) <= r:
			_deal(t, e, dmg, true, "splash")
			if burn > 0.0:
				_burn(t, e, burn, t.atk * 0.35)


# ---------------------------------------------------------------- 피해·상태·스킬·궁극기

## 피해를 준다. 방어(물리)·저항(마법), 받는 쪽 눈 1(선봉)·방패·시너지를 반영하고, 준 피해·받은 피해를 센다.
## kind: hit(평타·스킬 주 대상), splash(곁가지), burn(화상, 마법)
func _deal(src: Unit, t: Unit, raw: float, skill: bool, kind: String = "hit") -> int:
	if not t.alive or t.spawn_safe > 0.0 or t.tile or t.float_t > 0.0:
		return 0
	var b: Dictionary = Data.balance()["battle"]
	var lg: Dictionary = Data.balance()["lineage"]
	var taken := 1.0
	taken += _hazard_taken(src, t, kind) + terrain.taken_add(src, t, kind)
	if kind != "burn" and src != t:
		src.last_hit_tick = tick
	var rm: Dictionary = Data.balance()["ai"]["roleMove"]
	if kind != "burn" and src.prole() == "assassin" and _behind(src, t):  # 암살자: 뒤에서 치면 더 아프다
		taken += float(rm["backstab"])
	if kind != "burn" and t.prole() == "assassin" and t.hop_cd <= 0.0 and t.tgt_id >= 0:  # 맞으면 다른 뒷줄 적 뒤로
		t.avoid_id = t.tgt_id
		t.hop_t = float(rm["hopSec"])
		t.hop_cd = float(rm["hopCd"])
	if t.fx.has(1) and tick <= int(Data.balance()["pips"]["1"]["sec"]) * int(b["tickRate"]):
		taken -= _pip(t, 1, "dmgTakenCut")
	var pierce := bool(Data.balance()["units"][src.type].get("pierceShield", false))  # 장부 태우는 악마: 보호막 무시
	if t.shield > 0.0 and not pierce:
		taken -= t.shield_cut
	if t.guard_t > 0.0 and not pierce:
		taken -= t.guard_cut
	if t.mark_t > 0.0:  # 사냥 표식
		taken += t.mark_amp
	taken -= float(t.gx.get("cut", 0.0))  # 성채 방패
	if t.front_cut > 0.0 and kind != "burn" and not src.magic and src != t and (src.x < t.x - 0.3 if t.team == 1 else src.x > t.x + 0.3):
		taken -= t.front_cut  # 방패 경비: 앞에서 오는 물리 피해(마법이나 뒤·옆은 그대로)
	if kind == "hit":
		taken -= 1.0 - _cage_cut(t, src)  # 철창 방벽 옆
	if kind != "burn" and src.gx.has("execBelow") and float(t.hp) < float(t.max_hp) * float(src.gx["execBelow"]):  # 처형 칼날
		raw *= float(src.gx["execMult"])
	if t.team == 1 and (t.stun > 0.0 or t.rooted > 0.0):  # 통제 4: 묶인 적은 더 아프다
		taken += _role("control", 4, "dmgTaken", 0.0)
	if t.team == 0 and t.line != "fur" and _lin("fur", 4, "between", 0.0) > 0.0 and _furs_near(t) >= 2:
		taken -= _lin("fur", 4, "between", 0.0)
	# 방어·저항: 피해 × K / (K + 값)
	var magic := kind == "burn" or src.magic
	var armor := t.resv if magic else t.defv
	if magic and t.res_down > 0.0:
		armor *= 1.0 - _role("mage", 4, "resDown", 0.3)
	var k := float(lg.get("armorK", 100))
	var dmg := maxi(1, roundi(raw * maxf(0.1, taken) * k / (k + maxf(0.0, armor))))
	if t.barrier > 0.0 and not pierce:  # 보호막이 먼저 받는다
		var soak := mini(dmg - 1, int(t.barrier))
		t.barrier -= soak
		dmg -= soak
	t.hp -= dmg
	src.dealt += dmg
	t.taken += dmg
	if t.ult_left > 0 and t.alive:  # 맞으면 기세가 찬다(잃은 체력 비율만큼)
		_gain_mana(t, float(dmg) / float(maxi(1, t.max_hp)) * float(Data.balance()["mana"]["takenK"]))
	if skill:
		t.skill_hit_tick = tick
		if _has(src, "mage", 4):
			t.res_down = _role("mage", 4, "sec", 3.0)
	if kind == "hit":
		events.append({"type": "hit", "from": src.id, "to": t.id, "dmg": dmg, "skill": skill})
	else:
		events.append({"type": kind, "from": src.id, "to": t.id, "dmg": dmg})
	if kind != "burn" and src.alive and src != t:
		var st := src.steal
		if src.team == 0 and src.line == "bat":
			st *= maxf(_lin("bat", 2, "stealMult", 1.0), _lin("bat", 4, "stealMult", 1.0))
		if _has(src, "bruiser", 2) and float(src.hp) < float(src.max_hp) * _role("bruiser", 2, "below", 0.5):
			st += _role("bruiser", 2, "steal", 0.0)
		if st > 0.0:
			src.hp = mini(src.max_hp, src.hp + roundi(dmg * st))
	if t.team == 0 and src.team == 1 and src.alive:
		if t.line == "fur" and t.guard_t > 0.0 and _lin("fur", 2, "reflect", 0.0) > 0.0 and kind == "hit":  # 털뭉치 2: 도발 중 반사
			_deal(t, src, dmg * _lin("fur", 2, "reflect", 0.0), false, "splash")
		if _has(t, "tank", 4) and src.alive:  # 탱커 4: 때린 적 둔화
			src.slow = _role("tank", 4, "slowSec", 2.0)
			src.slow_mul = 1.0 - _role("tank", 4, "slow", 0.3)
	if src.team != t.team:
		_on_hit(src, t, dmg, skill, kind)
	if src.team == 0 and t.team == 1 and skill and kind == "hit" and relics.has("chain"):  # 사슬 번개 반지: 스킬이 옆 적에게 튄다
		var rc: Dictionary = _relic("chain")
		var nb: Unit = null
		for e in units:
			if e != t and e.alive and e.team == 1 and not e.tile and _dist(e, t) <= float(rc["reach"]) and (nb == null or _dist(e, t) < _dist(nb, t)):
				nb = e
		if nb != null:
			events.append({"type": "chain", "from": t.id, "to": nb.id})
			_deal(src, nb, raw * float(rc["ratio"]), false, "splash")
	if t.team == 0 and src.team == 1 and kind == "hit" and relics.has("thorns") and src.alive and src.attack_range < 1.6:  # 가시 갑옷
		_deal(t, src, dmg * float(_relic("thorns")["ratio"]), false, "splash")
	if t.hp <= 0 and t.alive:
		_kill(t, src)
	return dmg


## t 근처(1.5칸)의 아군 털뭉치 수.
func _furs_near(t: Unit) -> int:
	var n := 0
	for a in units:
		if a.alive and a.team == t.team and a.line == "fur" and _dist(a, t) <= 1.5:
			n += 1
	return n


func _burn(src: Unit, t: Unit, sec: float, dps: float) -> void:
	if not t.alive:
		return
	t.burn = maxf(t.burn, sec)
	t.burn_dps = maxf(t.burn_dps, dps)
	t.burn_src = src.id


func _stun(t: Unit, sec: float, src: Unit = null) -> void:
	if src != null and _has(src, "control", 2):  # 통제 2: 묶는 시간 +50%
		sec *= _role("control", 2, "ccMult", 1.0)
	if t.alive and sec > 0.0 and t.float_t <= 0.0:
		t.stun = maxf(t.stun, sec)
		events.append({"type": "stun", "id": t.id, "sec": sec})
		if src != null:
			src.cc_count += 1
			_repay(t, sec, src, "stun")


## 안드로말리우스 엔진(되갚기): 기절·속박을 당한 쪽 편에 안드로말리우스가 살아 있으면 건 적에게 같은 시간만큼 되돌린다.
## 당한 유닛마다 engine.every초에 한 번. 되돌린 것은 다시 되돌아오지 않는다(src 없이 건다).
func _repay(t: Unit, sec: float, src: Unit, cc: String) -> void:
	if src == null or src == t or not src.alive or src.team == t.team or src.structure or t.repay_t > 0.0:
		return
	var an := _alive_engine(t.team, "repay")
	if an == null:
		return
	t.repay_t = float(an.engine["every"])
	if cc == "root":
		src.rooted = maxf(src.rooted, sec)
	elif src.float_t <= 0.0:
		src.stun = maxf(src.stun, sec)
	events.append({"type": "repay", "id": src.id, "from": t.id, "by": an.id, "cc": cc, "sec": sec})


## 스킬 한 방의 피해(눈 6 파멸 반영).
func _skill_dmg(u: Unit) -> float:
	var mage := _role("mage", 2, "skillDmg", 0.0) if _has(u, "mage", 2) else 0.0
	return u.atk * _power(u) * u.skill_mult * (1.0 + _pip(u, 6, "skillDmg") + mage + float(u.gx.get("skillDmg", 0.0))) * (1.0 + rng.in_range(-0.1, 0.1))


## 버프 합계. 백파이프 2가 켜지면 서로 다른 버프가 겹치고(합), 아니면 가장 센 것 하나.
func _buff_sum(u: Unit, field: String) -> float:
	var stack := u.team == 0 and _lin("piper", 2, "stack", 0.0) > 0.0
	var v := 0.0
	for k: String in u.buffs:
		var bf: Dictionary = u.buffs[k]
		v = v + float(bf[field]) if stack else maxf(v, float(bf[field]))
	return v


## 공격 배율(버프 공격력).
func _power(u: Unit) -> float:
	var p := 1.0 + _buff_sum(u, "power")
	if u.team == 0:
		p += _aura(u, "power") + soul_stack
	return p


## 회복. 힐러 2면 더 많이, 힐러 4면 넘친 만큼 보호막.
func _heal(src: Unit, a: Unit, amount: float) -> void:
	if not a.alive:
		return
	if _has(src, "healer", 2):
		amount *= 1.0 + _role("healer", 2, "heal", 0.0)
	var over := a.hp + roundi(amount) - a.max_hp
	src.healed += mini(roundi(amount), a.max_hp - a.hp)
	a.hp = mini(a.max_hp, a.hp + roundi(amount))
	if over > 0:  # 부에르: 넘친 회복이 공격력으로
		for bu in units:
			if bu.alive and bu.team == a.team and bu.engine.get("kind", "") == "overflow":
				var pw := minf(float(bu.engine["max"]), float(over) * float(bu.engine["ratio"]) / maxf(1.0, a.atk))
				_give_buff(a, "buer", {"t": float(bu.engine["sec"]), "haste": 0.0, "power": pw})
				break
	if over > 0 and _has(src, "healer", 4):
		a.barrier = minf(float(a.max_hp) * _role("healer", 4, "overShield", 0.0), a.barrier + over)


## 고유 스킬을 쓴다.
func _cast(u: Unit, t: Unit) -> void:
	var sk := u.skill
	u.skill_cd = _cd(u)
	u.skill_t = u.skill_cd
	u.hold = 0.0
	if u.engine.get("kind", "") == "cast" and u.stacks > 0:
		events.append({"type": "engine", "id": u.id, "n": u.stacks})
	match str(sk.get("kind", "")):
		"charge":
			# 돌진: 대상 바로 앞까지 달려가 박는다. 중급은 지나간 적을 밀치고, 상급은 착지 충격파.
			var dir := Vector2(t.x - u.x, t.y - u.y)
			var dist := dir.length()
			dir = dir / maxf(dist, 0.001)
			var from := Vector2(u.x, u.y)
			var go := maxf(0.0, dist - 0.8)
			u.x += dir.x * go
			u.y += dir.y * go
			_clamp_to_field(u)
			events.append({"type": "dash", "id": u.id, "fx": from.x, "fy": from.y})
			var knock := float(sk.get("knock", 0.0))
			if knock > 0.0:
				for e in units:
					if e == t or not e.alive or e.team == u.team:
						continue
					var rel := Vector2(e.x, e.y) - from
					var along := rel.dot(dir)
					if along > 0.0 and along < go + 0.8 and absf(rel.cross(dir)) < 0.7:
						var side := signf(rel.cross(dir)) if absf(rel.cross(dir)) > 0.01 else 1.0
						e.x += -dir.y * side * knock
						e.y += dir.x * side * knock
						_clamp_to_field(e)
						events.append({"type": "knock", "id": e.id})
			var stun := float(sk.get("stun", 0.0))
			if u.team == 0 and u.line == "goblin":
				stun = maxf(stun, _lin("goblin", 2, "stun", stun))
			_deal(u, t, _skill_dmg(u), true)
			_stun(t, stun, u)
			var quake := float(sk.get("quake", 0.0))
			if quake > 0.0:
				for e in units:
					if e.alive and e.team != u.team and e != t and _dist(u, e) <= quake:
						_deal(u, e, u.atk * float(sk.get("quakeMult", 0.8)), true, "splash")
		"spear":
			# 관통: 대상과 그 뒤 한 줄의 적을 꿰뚫는다. 중급은 둔화, 상급은 쓰러뜨린 자리에 뼈 잡몹.
			var dir := Vector2(t.x - u.x, t.y - u.y)
			var dist := dir.length()
			dir = dir / maxf(dist, 0.001)
			var hits: Array[Unit] = [t]
			var cand: Array = []
			for e in units:
				if not e.alive or e.team == u.team or e == t:
					continue
				var rel := Vector2(e.x - u.x, e.y - u.y)
				var along := rel.dot(dir)
				if along > 0.0 and along <= dist + float(sk.get("len", 2.0)) and absf(rel.cross(dir)) < 0.55:
					cand.append([along, e])
			cand.sort_custom(func(a: Array, c: Array) -> bool: return a[0] < c[0])
			for c in cand:
				if hits.size() >= int(sk.get("pierce", 2)):
					break
				hits.append(c[1])
			var dmg := _skill_dmg(u)
			for i in hits.size():
				var e: Unit = hits[i]
				var at := Vector2(e.x, e.y)
				_deal(u, e, dmg, true, "hit" if i == 0 else "splash")
				if float(sk.get("slow", 0.0)) > 0.0 and e.alive:
					e.slow = float(sk.get("slowSec", 2.0))
					e.slow_mul = 1.0 - float(sk["slow"])
				if not e.alive and str(sk.get("minion", "")) != "":
					var n := 1
					if u.team == 0 and u.line == "skeleton":
						n = int(_lin("skeleton", 4, "minions", 1.0))
					if _has(u, "summoner", 2):
						n += int(_role("summoner", 2, "extra", 0.0))
					n += int(u.gx.get("summonAdd", 0))  # 망자의 등불
					for k in n:
						_summon(u.team, str(sk["minion"]), at + Vector2(0.0, 0.3 * k), float(sk.get("minionSec", 5.0)), u)
						if _has(u, "summoner", 2):
							var m := units[-1]
							m.max_hp = roundi(m.max_hp * (1.0 + _role("summoner", 2, "hp", 0.0)))
							m.hp = m.max_hp
		"fire":
			# 불창: 대상과 그 뒤 1칸에 화상. 중급은 화염 장판, 상급은 가로 한 줄 화염 길.
			var mul := _lin("devil", 2, "burnMult", 1.0) if u.team == 0 and u.line == "devil" else 1.0
			var dps := u.atk * _power(u) * float(sk.get("burnDps", 0.35)) * mul
			var eng := _role("engineer", 2, "zoneMult", 1.0) if _has(u, "engineer", 2) else 1.0
			var sec := float(sk.get("burnSec", 3.0)) * eng
			var dir := Vector2(t.x - u.x, t.y - u.y).normalized()
			var behind := Vector2(t.x, t.y) + dir * float(sk.get("behind", 1.0))
			_deal(u, t, _skill_dmg(u), true)
			_burn(u, t, sec, dps)
			for e in units:
				if e.alive and e.team != u.team and e != t:
					if Vector2(e.x, e.y).distance_to(behind) <= 0.7:
						_burn(u, e, sec, dps)
					elif float(sk.get("row", 0.0)) > 0.0 and absf(e.y - t.y) < float(sk["row"]):
						_burn(u, e, sec, dps)
			if float(sk.get("zone", 0.0)) > 0.0:
				var zsec := float(sk.get("zoneSec", 3.0)) * eng
				if _has(u, "engineer", 4):  # 공병 4: 전투 끝까지 남음
					zsec = 999.0
				zones.append({"x": t.x, "y": t.y, "r": float(sk["zone"]), "t": zsec, "dps": u.atk * float(sk.get("zoneDps", 0.5)) * mul, "src": u.id, "team": u.team})
				events.append({"type": "zone", "x": t.x, "y": t.y, "r": float(sk["zone"]), "sec": zsec, "team": u.team})
			if float(sk.get("row", 0.0)) > 0.0:
				events.append({"type": "row", "y": t.y, "team": u.team})
		"leap":
			# 도약(박쥐): 체력 비율이 가장 낮은 적(뒷줄 우선)에게 뛰어들어 문다.
			var best := t
			var key := INF
			for e in units:
				if not e.alive or e.team == u.team or e.stealth > 0.0 or e.structure or _dist(u, e) > float(sk.get("reach", 4.0)):
					continue
				var kk := float(e.hp) / float(e.max_hp) - (0.5 if str(Data.balance()["units"][e.type]["role"]) != "melee" else 0.0)
				if kk < key:
					key = kk
					best = e
			var from := Vector2(u.x, u.y)
			var side := -1.0 if u.team == 0 else 1.0
			u.x = best.x + side * 0.6
			u.y = best.y
			_clamp_to_field(u)
			events.append({"type": "dash", "id": u.id, "fx": from.x, "fy": from.y})
			_deal(u, best, _skill_dmg(u), true)
		"tangle":
			# 털 엉킴: 주변 적을 묶고 문다.
			var sec := float(sk.get("root", 1.5))
			if _has(u, "control", 2):
				sec *= _role("control", 2, "ccMult", 1.0)
			for e in units:
				if e.alive and e.team != u.team and not e.structure and _dist(u, e) <= float(sk.get("radius", 1.5)):
					e.rooted = maxf(e.rooted, sec)
					events.append({"type": "root", "id": e.id, "sec": sec})
					u.cc_count += 1
					_repay(e, sec, u, "root")
					_deal(u, e, _skill_dmg(u), true, "hit" if e == t else "splash")
		"taunt":
			_taunt(u)
		"mend", "buff":
			_support(u)
		"turret":
			# 데블고블린: 앞 칸에 화염 포탑(설치물 취급, minionSec초, 2칸 사거리 불창)
			var side := 1.0 if u.team == 0 else -1.0
			_summon(u.team, str(sk["minion"]), Vector2(u.x + side * 0.9, u.y), float(sk.get("minionSec", 10.0)), u)
			var m := units[-1]
			m.atk = u.atk * 0.6
		"grave":
			# 무덤 해골: 쓰러진 자리(아군·적)에 뼈 잡몹, 최대 max마리
			var n := int(sk.get("max", 2)) + int(u.gx.get("summonAdd", 0))
			var spots: Array[Vector2] = []
			for k in range(_fallen.size() - 1, -1, -1):
				if spots.size() >= n:
					break
				spots.append(_fallen[k])
			while spots.size() < n:
				spots.append(Vector2(u.x + (0.8 if u.team == 0 else -0.8), u.y + 0.4 * spots.size()))
			for at in spots:
				_summon(u.team, str(sk["minion"]), at, float(sk.get("minionSec", 6.0)), u)
			_deal(u, t, _skill_dmg(u), true)
		"roulette":
			# 룰렛 마녀: 피해 2배 / 아군 회복 / 적 기절
			var roll := rng.int_below(3)
			events.append({"type": "roulette", "id": u.id, "n": roll})
			if roll == 0:
				_deal(u, t, _skill_dmg(u) * 2.0, true)
			elif roll == 1:
				_deal(u, t, _skill_dmg(u), true)
				var to: Array = []
				for a in units:
					if a.alive and a.team == u.team and not a.structure and _dist(u, a) <= 3.0:
						_heal(u, a, a.max_hp * float(sk.get("heal", 0.15)))
						to.append(a.id)
				events.append({"type": "heal", "id": u.id, "to": to})
			else:
				_deal(u, t, _skill_dmg(u), true)
				_stun(t, float(sk.get("stun", 1.2)), u)
		_:
			_deal(u, t, _skill_dmg(u), true)


## 도발(털뭉치): 주변 적이 이 유닛만 노리고, 그동안 받는 피해가 줄어든다.
func _taunt(u: Unit) -> void:
	var sk := u.skill
	var sec := float(sk.get("sec", 2.0))
	if _has(u, "control", 2):
		sec *= _role("control", 2, "ccMult", 1.0)
	var n := 0
	for e in units:
		if e.alive and e.team != u.team and not e.structure and _dist(u, e) <= float(sk.get("radius", 2.0)):
			e.taunt_t = sec
			e.taunt_by = u.id
			n += 1
	u.guard_t = sec
	u.guard_cut = float(sk.get("cut", 0.3))
	events.append({"type": "taunt", "id": u.id, "n": n, "sec": sec})


## 지원 스킬을 지금 쓸 수 있나(대상이 있나). 불씨 나눔은 다친 아군, 행진곡은 곁의 아군.
func _support_ready(u: Unit) -> bool:
	if u.skill_t > 0.0:
		return false
	var sk := u.skill
	var kind := str(sk.get("kind", ""))
	if kind == "buff" and _crown_for(u) != null:
		return true
	for a in units:
		if not a.alive or a.team != u.team or a.minion or a.structure or a == u or _dist(u, a) > float(sk.get("radius", 2.0)):
			continue
		if kind == "buff" or float(a.hp) < float(a.max_hp) * 0.8:
			return true
	return u.hold >= float(Data.balance()["ai"]["holdMaxSec"]) * 3.0


## 몰아주기(버퍼 3): 이 버퍼의 버프가 갈 왕관 쓴 아군. 없으면 null.
func _crown_for(u: Unit) -> Unit:
	if crown_id < 0 or not _has(u, "buffer", 3):
		return null
	var c := units[crown_id]
	return c if c.alive else null


## 불씨 나눔(자기 체력을 태워 주변 아군 회복) · 행진곡·북소리·지휘(주변 아군 공격 속도·공격력).
func _support(u: Unit) -> void:
	var sk := u.skill
	u.skill_cd = _cd(u)
	u.skill_t = u.skill_cd
	u.hold = 0.0
	var to: Array = []
	if str(sk.get("kind", "")) == "mend":
		u.hp = maxi(1, u.hp - roundi(u.max_hp * float(sk.get("selfBurn", 0.1))))
		for a in units:
			if a.alive and a.team == u.team and not a.structure and a != u and _dist(u, a) <= float(sk.get("radius", 2.0)):
				_heal(u, a, u.atk * u.skill_mult)
				to.append(a.id)
		events.append({"type": "heal", "id": u.id, "to": to})
		return
	var sec := float(sk.get("sec", 4.0)) + (_role("buffer", 2, "sec", 0.0) if _has(u, "buffer", 2) else 0.0)
	var mult := 1.0
	var crown := _crown_for(u)
	var targets: Array[Unit] = []
	if crown != null:
		targets.append(crown)
		mult += _role("buffer", 3, "crown", 0.0)
	else:
		for a in units:
			if a.alive and a.team == u.team and not a.minion and not a.structure and _dist(u, a) <= float(sk.get("radius", 2.0)):
				targets.append(a)
	mult *= 1.0 + float(u.gx.get("buffMult", 0.0))  # 마왕의 악보
	sec += float(u.gx.get("buffSec", 0.0))
	for a in targets:
		var m := mult * (_role("bruiser", 4, "buffMult", 1.0) if _has(a, "bruiser", 4) else 1.0)
		if _give_buff(a, u.type, {"t": sec, "haste": float(sk.get("haste", 0.0)) * m, "power": float(sk.get("power", 0.0)) * m}):
			to.append(a.id)
	events.append({"type": "buff", "id": u.id, "to": to, "crown": crown != null})


## 잡몹을 부른다(뼈 잡몹). 킬 점수 0, 부활하지 않고 시간이 지나면 사라진다.
## 딜 순위 표: 아군 유닛별 {id, type, dealt, taken, healed, kills}(유닛 순서대로).
## 잡몹은 부른 유닛 몫으로 합치고, 부른 이를 모르는 잡몹은 뺀다. 아군 설치물(포탑)은 한 줄로 남는다.
func ally_sheet() -> Array[Dictionary]:
	var by := {}
	var order: Array[int] = []
	for u in units:
		if u.team != 0 or u.hazard:
			continue
		var key := u.owner if u.minion and u.owner >= 0 else u.id
		if u.minion and u.owner < 0:
			continue
		if not by.has(key):
			by[key] = {"id": key, "type": units[key].type, "dealt": 0, "taken": 0, "healed": 0, "kills": 0}
			order.append(key)
		var row: Dictionary = by[key]
		row["dealt"] += u.dealt
		row["taken"] += u.taken
		row["healed"] += u.healed
		row["kills"] += u.kills
	var out: Array[Dictionary] = []
	for k in order:
		out.append(by[k])
	return out


func _sheet_sample() -> Dictionary:
	var out := {}
	for row in ally_sheet():
		out[int(row["id"])] = [int(row["dealt"]), int(row["taken"]), int(row["healed"])]
	return out


func _summon(team: int, type: String, at: Vector2, sec: float, by: Unit = null) -> void:
	_spawn(team, {"type": type, "x": at.x, "y": at.y, "soul": false, "scale": 1.0})
	var m := units[-1]
	m.minion = true
	m.owner = by.id if by != null else -1
	m.ttl = sec
	m.skill_t = 999.0
	_clamp_to_field(m)
	events.append({"type": "summon", "id": m.id})


## 72악마 궁극기: 판당 한 번. 조건이 맞을 때 쓰고, 너무 오래 기다리면 그냥 쓴다.
func _try_ult(u: Unit) -> void:
	if u.ult.is_empty() or u.ult_left <= 0 or not u.alive or u.stun > 0.0:
		return
	var mn: Dictionary = Data.balance()["mana"]
	var tr := float(Data.balance()["battle"]["tickRate"])
	if u.mana < float(mn["max"]):
		return
	if u.ult_full_tick < 0:
		u.ult_full_tick = tick
	var force := float(tick - u.ult_full_tick) / tr >= float(mn["holdMaxSec"])
	var ul := u.ult
	var foes: Array[Unit] = []
	var friends: Array[Unit] = []
	for e in units:
		if e.alive and not e.minion:
			if e.team == u.team:
				friends.append(e)
			else:
				foes.append(e)
	var go := false
	var hit: Array[Unit] = []
	match str(ul["kind"]):
		"heal", "shield":
			for a in friends:
				if float(a.hp) / a.max_hp < float(ul["when"]):
					go = true
			go = go or force
		"blast":
			var best: Array[Unit] = []
			for c in foes:
				var near: Array[Unit] = []
				for e in foes:
					if Vector2(e.x, e.y).distance_to(Vector2(c.x, c.y)) <= float(ul["radius"]):
						near.append(e)
				if near.size() > best.size():
					best = near
			hit = best
			go = best.size() >= int(ul["enemies"]) or (force and not best.is_empty())
		"lance":
			for e in foes:
				if absf(e.y - u.y) <= float(ul["band"]):
					hit.append(e)
			go = hit.size() >= int(ul["enemies"]) or (force and not hit.is_empty())
		"volley", "decree":
			hit = foes
			go = foes.size() >= int(ul["enemies"]) or (force and not foes.is_empty())
		"quake":
			for e in foes:
				if _dist(u, e) <= float(ul["radius"]):
					hit.append(e)
			go = hit.size() >= int(ul["enemies"]) or (force and not hit.is_empty())
		"frenzy":
			for e in foes:
				if _dist(u, e) <= _range(u) + 1.0:
					go = true
			go = go or force
		"coil":  # 뱀의 심판: 아군을 가장 많이 묶은 적, 없으면 공격이 가장 센 적
			var pick: Unit = null
			for e in foes:
				if e.structure:
					continue
				if pick == null or e.cc_count > pick.cc_count or (e.cc_count == pick.cc_count and e.atk > pick.atk):
					pick = e
			if pick != null:
				hit.append(pick)
			go = pick != null and (float(u.hp) / u.max_hp < float(ul["when"]) or pick.cc_count >= int(ul["cc"]) or force)
	if not go:
		return
	u.ult_left -= 1
	u.ult_used = u.ult_left <= 0
	u.mana = 0.0
	u.ult_full_tick = -1
	var ev := {"type": "ult", "id": u.id, "kind": str(ul["kind"])}
	if str(ul["kind"]) == "coil":
		ev["to"] = hit[0].id
	events.append(ev)
	match str(ul["kind"]):
		"heal":
			for a in friends:
				a.hp = mini(a.max_hp, a.hp + roundi(a.max_hp * float(ul["ratio"])))
		"shield":
			for a in friends:
				a.shield = float(ul["sec"])
				a.shield_cut = float(ul["cut"])
		"blast":
			for e in hit:
				_deal(u, e, u.atk * float(ul["mult"]), true, "splash")
				_burn(u, e, float(ul["burnSec"]), u.atk * 0.35)
		"lance":
			for e in hit:
				_deal(u, e, u.atk * float(ul["mult"]), true, "splash")
				_stun(e, float(ul["stun"]))
		"volley":
			for e in hit:
				_deal(u, e, u.atk * float(ul["mult"]), true, "splash")
		"decree":
			for e in hit:
				_deal(u, e, u.atk * float(ul["mult"]), true, "splash")
				_stun(e, float(ul["stun"]))
			for a in friends:
				a.haste = float(ul["sec"])
				a.haste_add = float(ul["haste"])
		"coil":
			for e in hit:
				e.rooted = maxf(e.rooted, float(ul["root"]))
				events.append({"type": "root", "id": e.id, "sec": float(ul["root"])})
				e.mark_t = maxf(e.mark_t, float(ul["root"]))
				e.mark_amp = maxf(e.mark_amp, float(ul["amp"]))
				_deal(u, e, u.atk * float(ul["mult"]), true, "splash")
		"quake":
			for e in hit:
				_deal(u, e, u.atk * float(ul["mult"]), true, "splash")
				_stun(e, float(ul["stun"]))
		"frenzy":
			u.haste = float(ul["sec"])
			u.haste_add = float(ul["haste"])
			u.steal += float(ul["steal"])


# ---------------------------------------------------------------- 전투 개편(v.0.24): 기세·유물·건축물·보스 패턴·기습

func _relic(id: String) -> Dictionary:
	return Data.balance()["relics"]["types"][id]


## 기세를 더한다(기세 수정 곁·모래시계 유물이면 더 빨리).
func _gain_mana(u: Unit, v: float) -> void:
	if u.ult_left <= 0:
		return
	var k := 1.0
	if u.team == 0:
		k += _aura(u, "mana")
		if relics.has("hourglass"):
			k += float(_relic("hourglass")["mana"])
	u.mana = minf(float(Data.balance()["mana"]["max"]), u.mana + v * k)


## 반경 안 버프 건축물(전쟁 북·피의 깃발·성배 샘·기세 수정)의 합.
func _aura(u: Unit, field: String) -> float:
	var v := 0.0
	var types: Dictionary = Data.balance()["installs"]["types"]
	for i in installs:
		var d: Dictionary = types.get(i["type"], {})
		if str(d.get("kind", "")) != "aura" or not d.has(field):
			continue
		if Vector2(u.x, u.y).distance_to(Vector2(float(i["c"]) + 0.5, float(i["r"]) + 0.5)) <= float(d["radius"]):
			v += float(d[field])
	return v


## 성배 샘: 반경 안 아군을 초마다 회복.
func _aura_step(dt: float) -> void:
	if installs.is_empty():
		return
	for u in units:
		if u.alive and u.team == 0 and not u.structure and u.hp < u.max_hp:
			var h := _aura(u, "healPerSec")
			if h > 0.0:
				u.heal_acc += float(u.max_hp) * h * dt
				if u.heal_acc >= 1.0:
					u.hp = mini(u.max_hp, u.hp + int(u.heal_acc))
					u.heal_acc -= float(int(u.heal_acc))


## 판 시작 유물: 쌍둥이 거울(가장 튼튼한 아군 복제), 거인의 허리띠(맨 앞 아군 체력 2배).
func _start_relics() -> void:
	if relics.has("belt"):
		var front: Unit = null
		for u in units:
			if u.team == 0 and not u.minion and not u.structure and (front == null or u.x > front.x):
				front = u
		if front != null:
			front.max_hp = roundi(front.max_hp * (1.0 + float(_relic("belt")["hp"])))
			front.hp = front.max_hp
	if relics.has("mirror"):
		var best: Unit = null
		for u in units:
			if u.team == 0 and not u.minion and not u.structure and (best == null or u.max_hp > best.max_hp):
				best = u
		if best != null:
			var k := float(_relic("mirror")["ratio"])
			_spawn(0, {"type": best.type, "x": best.x, "y": clampf(best.y + (0.8 if best.y < float(fh) * 0.5 else -0.8), 0.3, float(fh) - 0.3), "soul": true, "intel": best.intel})
			var m := units[-1]
			m.minion = true
			m.owner = best.id  # 거울 분신의 활약은 본체 몫
			m.max_hp = maxi(1, roundi(best.max_hp * k))
			m.hp = m.max_hp
			m.atk = best.atk * k
			m.ult = {}
			m.ult_left = 0
			events.append({"type": "summon", "id": m.id})


## 추심꾼(기습): 판이 시작되면 아군 맨 뒷줄 뒤로 뛰어든다(오토체스 늑대 라운드처럼 뒷줄을 지켜야 한다).
func _start_ambush() -> void:
	var back: Array[Unit] = []
	for a in units:
		if a.team == 0 and not a.minion and not a.structure:
			back.append(a)
	if back.is_empty():
		return
	back.sort_custom(func(p: Unit, q: Unit) -> bool: return p.x < q.x)
	var n := 0
	for u in units:
		if u.team != 1 or not bool(Data.balance()["units"][u.type].get("ambush", false)):
			continue
		var t := back[n % back.size()]
		n += 1
		var fx := u.x
		var fy := u.y
		u.x = maxf(0.3, t.x - 0.9)
		u.y = clampf(t.y + (0.45 if n % 2 == 0 else -0.45), 0.3, float(fh) - 0.3)
		u.tgt_id = t.id
		events.append({"type": "dash", "id": u.id, "fx": fx, "fy": fy})


## 예고 중인 기믹(벨·내려찍기·줄 쓸기)을 터뜨린다.
func _tick_warns(dt: float) -> void:
	if _warns.is_empty():
		return
	var bd: Dictionary = Data.balance()["bosses"].get(str(boss_no), {}) if boss_no > 0 else {}
	for w in _warns:
		w["t"] = float(w["t"]) - dt
		if float(w["t"]) <= 0.0:
			_resolve_warn(w, bd)
	_warns = _warns.filter(func(w: Dictionary) -> bool: return float(w["t"]) > 0.0)


## 보스 패턴(중간 보스·맵 보스 2~5, 정예 덩치): 정해진 순서로 내려찍기(아군이 가장 많이 모인 3×3)·
## 줄 쓸기(아군이 가장 많은 가로줄)·부하 부르기, 시간이 지나면 격노. 예고 칸은 지능 회피(_dodge)로 비켜 간다.
func _titan_step(dt: float) -> void:
	for u in units:
		if not u.alive or u.pat.is_empty():
			continue
		var p := u.pat
		if not u.enraged and float(tick) / float(Data.balance()["battle"]["tickRate"]) >= float(p["enrageSec"]):
			u.enraged = true
			u.atk *= 1.0 + float(p["enrageAtk"])
			u.haste = 9999.0
			u.haste_add = float(p["enrageHaste"])
			events.append({"type": "enrage", "id": u.id})
		if u.stun > 0.0:
			continue
		u.pat_t -= dt
		if u.pat_t > 0.0:
			continue
		u.pat_t = float(p["every"]) * (0.75 if u.enraged else 1.0)
		var seq: Array = p["seq"]
		var kind := str(seq[u.pat_i % seq.size()])
		u.pat_i += 1
		var foes: Array[Unit] = []
		for a in units:
			if a.alive and a.team != u.team and not a.structure and not a.minion:
				foes.append(a)
		if kind == "summon":
			var n := int(p["addN"])
			for k in n:
				var at := Vector2(u.x - 0.9, u.y + 0.8 * (k - (n - 1) * 0.5))
				_spawn(u.team, {"type": str(p["adds"]), "x": at.x, "y": at.y, "scale": u.scale, "hpMul": float(Data.balance()["run"]["enemyHpMul"]), "intel": 3})
				var m := units[-1]
				m.minion = true
				_clamp_to_field(m)
				events.append({"type": "summon", "id": m.id})
			continue
		if foes.is_empty():
			continue
		var cells: Array = []
		var mult := float(p["slamMult"])
		if kind == "slam":
			var best: Unit = foes[0]
			var best_n := -1
			for f in foes:
				var c := 0
				for g in foes:
					if absf(g.x - f.x) <= 1.5 and absf(g.y - f.y) <= 1.5:
						c += 1
				if c > best_n:
					best_n = c
					best = f
			var bc := int(floorf(best.x))
			var br := int(floorf(best.y))
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					if bc + dx >= 0 and bc + dx < fw and br + dy >= 0 and br + dy < fh:
						cells.append([bc + dx, br + dy])
		else:  # sweep: 아군이 가장 많은 가로줄 전체
			mult = float(p["sweepMult"])
			var rows := {}
			for f in foes:
				var r := int(floorf(f.y))
				rows[r] = int(rows.get(r, 0)) + 1
			var row := int(floorf(foes[0].y))
			for r: int in rows:
				if int(rows[r]) > int(rows.get(row, 0)):
					row = r
			for c in fw:
				cells.append([c, row])
		var sec := float(p["warnSec"])
		_warns.append({"t": sec, "kind": kind, "src": u.id, "cells": cells, "dmg": u.atk * mult, "stun": float(p["slamStun"])})
		_dodge(cells, sec)
		events.append({"type": "warn", "kind": kind, "id": u.id, "cells": cells, "sec": sec})



## 한 틱 진행한다.
func step() -> void:
	if result != "":
		return
	var b: Dictionary = Data.balance()["battle"]
	var dt := 1.0 / float(b["tickRate"])
	var variance_max: float = b["dmgVariance"]
	var separation: float = b["separation"]
	var cd_scale := 1.0 / (1.0 + float(b["frenzyAtkSpeed"])) if frenzy() else 1.0
	events.clear()
	tick += 1
	if tick % int(b["tickRate"]) == 0:
		timeline.append(_sheet_sample())

	for u in units:
		if u.alive or u.gone:
			continue
		u.respawn -= dt
		if u.respawn <= 0.0:
			u.alive = true
			u.hp = u.max_hp
			u.cd = 0.0
			u.skill_t = u.skill_cd * float(Data.balance()["ai"]["skillStartRatio"])
			u.hold = 0.0
			u.x = respawn_x(u.team, fw)
			u.y = u.home_y
			u.spawn_safe = float(Data.balance()["battle"]["respawnSafeSec"])
			u.stealth = maxf(u.stealth, u.spawn_safe)
			events.append({"type": "respawn", "id": u.id})

	# 화염 장판: 안에 선 적에게 화상을 건다.
	for z in zones:
		z["t"] = float(z["t"]) - dt
		for e in units:
			if e.alive and e.team != int(z["team"]) and Vector2(e.x, e.y).distance_to(Vector2(z["x"], z["y"])) <= float(z["r"]):
				_burn(units[int(z["src"])], e, 0.5, float(z["dps"]))
	zones = zones.filter(func(z: Dictionary) -> bool: return float(z["t"]) > 0.0)
	_tar_step(dt)
	if boss_no > 0:
		_boss_step(dt)
	_tick_warns(dt)
	_titan_step(dt)
	_aura_step(dt)
	_hazard_step(dt)
	terrain.step(dt)

	for u in units:
		if not u.alive:
			continue
		if u.minion and u.ttl >= 0.0:
			u.ttl -= dt
			if u.ttl <= 0.0:
				u.alive = false
				u.gone = true
				u.hp = 0
				events.append({"type": "expire", "id": u.id})
				continue
		if u.burn > 0.0:  # 화상: 0.5초마다 피해
			u.burn -= dt
			u.burn_acc += u.burn_dps * dt
			if u.burn_acc >= u.burn_dps * 0.5 or u.burn <= 0.0:
				var src := units[u.burn_src] if u.burn_src >= 0 else u
				var amount := u.burn_acc
				u.burn_acc = 0.0
				if amount >= 1.0:
					_deal(src, u, amount, false, "burn")
				if not u.alive:
					continue
			if u.burn <= 0.0:
				u.burn_dps = 0.0
		if u.shield > 0.0:
			u.shield -= dt
		if u.taunt_t > 0.0:
			u.taunt_t -= dt
		if u.guard_t > 0.0:
			u.guard_t -= dt
		if u.stealth > 0.0:
			u.stealth -= dt
		if u.hop_t > 0.0:
			u.hop_t -= dt
		if u.hop_cd > 0.0:
			u.hop_cd -= dt
		if u.spawn_safe > 0.0:
			u.spawn_safe -= dt
		if u.res_down > 0.0:
			u.res_down -= dt
		if u.repay_t > 0.0:
			u.repay_t -= dt
		if u.mark_t > 0.0:
			u.mark_t -= dt
			if u.mark_t <= 0.0:
				u.mark_amp = 0.0
		_gear_tick(u, dt)
		if not u.buffs.is_empty():
			for k: String in u.buffs.keys():
				u.buffs[k]["t"] = float(u.buffs[k]["t"]) - dt
				if float(u.buffs[k]["t"]) <= 0.0:
					u.buffs.erase(k)
			if u.buffs.is_empty() and u.stacks > 0:  # 버프가 다 풀리면 무한 시전 중첩도 풀린다
				u.stacks = 0
				u.skill_cd = _cd(u)
		if u.haste > 0.0:
			u.haste -= dt
		if u.slow > 0.0:
			u.slow -= dt
		if u.cd > 0.0:
			u.cd -= dt
		if u.skill_t > 0.0:
			u.skill_t -= dt
		else:
			u.hold += dt
		if u.rooted > 0.0:
			u.rooted -= dt
		if u.ult_left > 0:  # 기세: 시간으로도 조금씩 찬다
			_gain_mana(u, float(Data.balance()["mana"]["perSec"]) * dt)
		if u.stun > 0.0:
			u.stun -= dt
			continue
		if u.structure or u.float_t > 0.0:  # 부유칸에 뜬 동안은 아무것도 못 한다
			continue
		if u.dodge_t > 0.0:  # 예고 타일 밖으로 비켜 가는 중
			u.dodge_t -= dt
			var dv := u.dodge_to - Vector2(u.x, u.y)
			if dv.length() > 0.05:
				_advance(u, dv / dv.length(), minf(dv.length(), u.move * terrain.move_mul(u) * dt))
				continue
			u.dodge_t = 0.0
		_try_ult(u)
		if str(u.skill.get("kind", "")) in ["mend", "buff"] and _support_ready(u):
			_support(u)
			continue
		var t := _pick_target(u)
		if t == null:
			continue
		u.tgt_id = t.id
		var dx := t.x - u.x
		var dy := t.y - u.y
		var dist := sqrt(dx * dx + dy * dy)
		var reach := _range(u)
		var move := u.move * (u.slow_mul if u.slow > 0.0 else 1.0) * terrain.move_mul(u)
		var goal := _role_goal(u, t, dist, reach) if _follows_role(u) else NO_GOAL
		if u.team == 0 and float(tick) / float(b["tickRate"]) < _lin("piper", 4, "rushSec", 0.0):  # 백파이프 4: 시작 돌격
			move *= 1.0 + _lin("piper", 4, "rush", 0.0)
		# 돌진 스킬은 사거리 밖에서도 돌진 거리 안이면 바로 쓴다.
		if dist > reach and str(u.skill.get("kind", "")) == "charge" and u.rooted <= 0.0 and dist <= reach + float(u.skill.get("dash", 0.0)) and _use_skill(u, t):
			_cast(u, t)
			u.cd = u.atk_cd * cd_scale
			continue
		if dist > reach and u.rooted > 0.0:
			continue
		if dist > reach and goal != NO_GOAL:
			_move_to(u, goal, move, dt)
			continue
		if dist > reach:
			if _hold_back(u):
				# 자기 진영 쪽으로 물러난다(배치 구역 끝까지).
				var home := respawn_x(u.team, fw)
				var edge := float(dc)
				var limit := edge if u.team == 0 else float(fw) - edge
				if (u.team == 0 and u.x > limit) or (u.team == 1 and u.x < limit):
					u.x += signf(home - u.x) * move * dt
					_clamp_to_field(u)
				continue
			var step_len := minf(move * dt, dist - reach * 0.95)
			_advance(u, Vector2(dx, dy) / dist, step_len)
			_traps(u)
		elif u.cd <= 0.0:
			var speed := 1.0 + (u.haste_add if u.haste > 0.0 else 0.0) + _buff_sum(u, "haste")
			if _has(u, "marksman", 2):
				speed += _role("marksman", 2, "haste", 0.0)
			if _has(u, "marksman", 4) and _near_install(u, _role("marksman", 4, "nearInstall", 2.0)):
				speed += _role("marksman", 4, "haste", 0.0)
			var tri: Dictionary = Data.balance()["pips"]["3"]
			if u.fx.has(3) and _near_allies(u, float(tri["radius"])) >= int(tri["allies"]):
				speed += _pip(u, 3, "atkSpeed")
			if u.team == 0:
				speed += _aura(u, "haste")
				if relics.has("rage") and float(u.hp) < float(u.max_hp) * float(_relic("rage")["below"]):
					speed += float(_relic("rage")["haste"])
				if relics.has("bell") and float(tick) / float(b["tickRate"]) < float(_relic("bell")["sec"]):
					speed += float(_relic("bell")["haste"])
			u.cd = u.atk_cd * cd_scale / speed
			if u.fuse:  # 칩 폭탄수: 붙으면 스스로 터진다
				events.append({"type": "fuse", "id": u.id})
				_kill(u, u)
				continue
			if _use_skill(u, t):
				_cast(u, t)
				continue
			if u.ult_left > 0:
				_gain_mana(u, float(Data.balance()["mana"]["perHit"]))
			var hits := 1
			if u.fx.has(2) and rng.next() < _pip(u, 2, "chance"):
				hits = 2
			u.hits_n += 1
			if u.gx.has("extraEvery") and u.hits_n % int(u.gx["extraEvery"]) == 0:  # 연타 장갑
				hits += 1
			for h in hits:
				if not t.alive:
					break
				var variance := 1.0 + rng.in_range(-variance_max, variance_max)
				_deal(u, t, u.atk * _power(u) * variance, false)
				if u.team == 0 and relics.has("ember") and t.alive:  # 불씨 인장: 평타 화상
					_burn(u, t, float(_relic("ember")["sec"]), u.atk * float(_relic("ember")["dps"]))
		elif u.rooted <= 0.0 and goal != NO_GOAL:
			_move_to(u, goal, move, dt)
		elif u.rooted <= 0.0 and str(Data.balance()["units"][u.type]["role"]) != "melee":
			_reposition(u, t, dist, reach, move, dt)

	# 겹친 유닛을 서로 밀어낸다.
	var live: Array[Unit] = []
	for u in units:
		if u.alive:
			live.append(u)
	for i in live.size():
		for j in range(i + 1, live.size()):
			var a := live[i]
			var c := live[j]
			if a.tile or c.tile:
				continue
			var dx := c.x - a.x
			var dy := c.y - a.y
			var d := sqrt(dx * dx + dy * dy)
			if d >= separation:
				continue
			if d < 1e-6:
				dx = 1.0
				dy = 0.5 if a.id % 2 == 1 else -0.5
				d = sqrt(dx * dx + dy * dy)
			var push := (separation - d) / 2.0
			var ka := 0.0 if a.structure else (2.0 if c.structure else 1.0)  # 벨(구조물)은 밀리지 않는다
			var kc := 0.0 if c.structure else (2.0 if a.structure else 1.0)
			a.x -= dx / d * push * ka
			a.y -= dy / d * push * ka
			c.x += dx / d * push * kc
			c.y += dy / d * push * kc
			_clamp_to_field(a)
			_clamp_to_field(c)

	var enemies_left := false
	var allies_left := false
	for u in units:
		if u.alive and u.team == 1 and not u.minion:
			enemies_left = true
		if u.team == 0 and not u.minion and (u.alive if puzzle else not u.gone):
			allies_left = true
	var limit := time_limit_ticks()
	if boss_id >= 0:  # 보스·중간 보스 층: 보스를 쓰러뜨리면 승리(호위가 남아도), 못 쓰러뜨리면 패배
		if not units[boss_id].alive:
			result = "win"
			wipe = true
		elif not allies_left:
			result = "lose"
			ally_wiped = true
		elif tick >= limit:
			result = "lose" if puzzle else ("win" if boss_cut() >= float(Data.balance()["bosses"].get("judgeCut", 0.5)) else "lose")
		return
	if puzzle:  # 퍼즐식: 시간 안에 적을 전멸시키면 승리, 시간이 끝나거나 아군이 전멸하면 패배
		if not enemies_left:
			result = "win"
			wipe = true
		elif not allies_left:
			result = "lose"
			ally_wiped = true
		elif tick >= limit:
			result = "lose"
		return
	if not enemies_left:
		result = "win"
		wipe = true
	elif not allies_left:
		result = "lose"
		ally_wiped = true
	elif tick >= limit:
		if score[0] != score[1]:
			result = "win" if score[0] > score[1] else "lose"
		elif tick >= limit + int(b["overtimeSec"]) * int(b["tickRate"]):
			result = "lose"
		else:
			overtime = true



# ---------------------------------------------------------------- 장비·72악마 엔진·에픽(설계 명세 2~5절)

## 스킬 쿨: 장비 쿨 가속과 파이몬 무한 시전 중첩을 더하되 합계 cdrMax까지, 쿨은 cdMin초 아래로 안 내려간다.
func _cd(u: Unit) -> float:
	if u.skill_base >= 50.0:  # 스킬 없는 유닛(잡몹)
		return u.skill_base
	var caps: Dictionary = Data.balance()["engineCaps"]
	var cut := u.cdr
	if u.engine.get("kind", "") == "cast":
		cut += float(u.engine["cdPer"]) * u.stacks
	cut = minf(cut, float(caps["cdrMax"]))
	return maxf(minf(float(caps["cdMin"]), u.skill_base), u.skill_base * (1.0 - cut))


## 장비 능력치를 붙인다(아군만).
func _apply_gear(u: Unit, src: Dictionary) -> void:
	u.gear = src.get("gear", [])
	if u.gear.is_empty():
		return
	u.gx = Gear.stats(u.gear, u.pip)
	var g := u.gx
	u.hp = roundi(u.hp * (1.0 + float(g.get("hp", 0.0))))
	u.max_hp = u.hp
	u.atk *= 1.0 + float(g.get("atk", 0.0))
	u.defv += float(g.get("def", 0.0))
	u.resv += float(g.get("res", 0.0))
	u.attack_range += float(g.get("range", 0.0))
	u.steal += float(g.get("steal", 0.0))
	u.cdr = float(g.get("cdr", 0.0))
	if g.has("haste"):
		u.atk_cd /= 1.0 + float(g["haste"])


## 전투 시작 때 켜지는 장비·엔진: 수호 깃발, 그림자 망토, 고정 갑주(시작 도발), 돌격 깃창·엘리고스(시작 돌격).
func _start_gear() -> void:
	for u in units:
		if u.team != 0 or u.structure:
			continue
		var g := u.gx
		if g.has("auraHp"):
			for a in units:
				if a.team == 0 and a != u and not a.structure and _dist(u, a) <= float(g["auraR"]):
					var add := roundi(a.max_hp * float(g["auraHp"]))
					a.max_hp += add
					a.hp += add
		if g.has("stealthStart"):
			u.stealth = maxf(u.stealth, float(g["stealthStart"]))
		if g.has("tauntStart"):
			var n := 0
			for e in units:
				if e.team == 1 and not e.structure:
					e.taunt_t = float(g["tauntStart"])
					e.taunt_by = u.id
					n += 1
			u.guard_t = float(g["tauntStart"])
			u.guard_cut = 0.3
			events.append({"type": "taunt", "id": u.id, "n": n, "sec": float(g["tauntStart"])})
		if g.has("chargeStart"):
			_lance(u, float(g["chargeStart"]), float(g.get("chargeStun", 1.0)))
	for u in units:
		if u.team == 0 and u.engine.get("kind", "") == "lance":  # 엘리고스: 같은 가로줄 아군이 함께 돌격
			for a in units:
				if a.team == 0 and not a.structure and not a.minion and absf(a.y - u.y) <= float(u.engine["row"]) and a.first_stun <= 0.0:
					_lance(a, float(u.engine["dash"]), float(u.engine["stun"]))


func _lance(a: Unit, dash: float, stun: float) -> void:
	var from := Vector2(a.x, a.y)
	a.x += dash * (1.0 if a.team == 0 else -1.0)
	_clamp_to_field(a)
	a.first_stun = stun
	events.append({"type": "dash", "id": a.id, "fx": from.x, "fy": from.y})


## 버프를 건다. 한 유닛 버프 최대 buffMax개, 같은 버프는 시간만 늘어난다. 파이몬은 받을 때마다 중첩.
func _give_buff(a: Unit, key: String, bf: Dictionary) -> bool:
	var cap := int(Data.balance()["engineCaps"]["buffMax"])
	if not a.buffs.has(key) and a.buffs.size() >= cap:
		return false
	if a.buffs.has(key):
		bf["t"] = maxf(float(bf["t"]), float(a.buffs[key]["t"]))
	a.buffs[key] = bf
	if a.engine.get("kind", "") == "cast":
		a.stacks = mini(int(a.engine["max"]), a.stacks + 1)
		a.skill_cd = _cd(a)
		a.skill_t = minf(a.skill_t, a.skill_cd)
		events.append({"type": "engine", "id": a.id, "n": a.stacks})
	return true


func _alive_engine(team: int, kind: String) -> Unit:
	for u in units:
		if u.alive and u.team == team and u.engine.get("kind", "") == kind:
			return u
	return null


## 맞힌 뒤: 돌격 첫 충돌 기절, 사냥 표식(화살통·바르바토스), 불씨 단검·포탑 화상, 저주 렌즈, 가시 갑옷 반사, 아가레스 파동, 거인의 주먹.
func _on_hit(src: Unit, t: Unit, dmg: int, skill: bool, kind: String) -> void:
	if kind == "burn":
		return
	var d: Dictionary = Data.balance()["units"][src.type]
	if kind == "hit" and src.first_stun > 0.0:
		_stun(t, src.first_stun, src)
		src.first_stun = 0.0
	if src.gx.has("mark"):
		t.mark_t = float(src.gx["markSec"])
		t.mark_amp = maxf(t.mark_amp, float(src.gx["mark"]))
	if src.minion:
		var hunter := _alive_engine(src.team, "hunt")
		if hunter != null:
			t.mark_t = float(hunter.engine["sec"])
			t.mark_amp = maxf(t.mark_amp, float(hunter.engine["amp"]))
	if not skill and kind == "hit":
		if src.gx.has("burnSec"):
			_burn(src, t, float(src.gx["burnSec"]), src.atk * float(src.gx.get("burnMult", 0.25)))
		if d.has("burnSec"):
			_burn(src, t, float(d["burnSec"]), src.atk * float(d.get("burnDps", 0.3)))
		if src.gx.has("splash"):
			for e in units:
				if e != t and e.alive and e.team == t.team and not e.structure and _dist(e, t) <= float(src.gx["splashR"]):
					_deal(src, e, dmg * float(src.gx["splash"]), false, "splash")
	if skill and src.gx.has("resShred"):
		t.res_down = maxf(t.res_down, float(src.gx["resShredSec"]))
	if kind == "hit" and t.gx.has("reflect") and src.alive:
		_deal(t, src, dmg * float(t.gx["reflect"]), false, "splash")
	if kind == "hit" and src.engine.get("kind", "") == "quake" and (t.stun > 0.0 or t.rooted > 0.0):
		events.append({"type": "blast", "id": t.id, "x": t.x, "y": t.y, "r": float(src.engine["r"])})
		for e in units:
			if e != t and e.alive and e.team == t.team and not e.structure and _dist(e, t) <= float(src.engine["r"]):
				_deal(src, e, src.atk * float(src.engine["mult"]), false, "splash")
				_stun(e, float(src.engine["stun"]), src)


## 쓰러뜨림·쓰러짐에 붙는 것: 아몬 번짐, 처치 골드·누적, 다시 은신, 처치 회복, 제물 단도, 빚쟁이 두목 흡수, 아스타로트, 묘지기 가시.
func _on_kill(t: Unit, by: Unit) -> void:
	_fallen.append(Vector2(t.x, t.y))
	if _fallen.size() > 8:
		_fallen.pop_front()
	if t.burn > 0.0:
		var amon := _alive_engine(by.team, "spread")
		if amon != null and t.team != amon.team:
			for e in units:
				if e != t and e.alive and e.team == t.team and _dist(e, t) <= float(amon.engine["r"]):
					_burn(amon, e, float(amon.engine["sec"]), maxf(t.burn_dps, amon.atk * 0.35))
	if by.team == 0 and by != t:
		var bd: Dictionary = Data.balance()["units"][by.type]
		gold_bonus += int(by.gx.get("killGold", 0)) + int(bd.get("killGold", 0))
		if bd.has("killAtkStack"):
			chip_gain[by.id] = int(chip_gain.get(by.id, 0)) + 1
			by.atk *= 1.0 + float(bd["killAtkStack"])
		if by.gx.has("restealth"):
			by.stealth = maxf(by.stealth, float(by.gx["restealth"]))
		if by.skill.has("killHeal"):
			by.hp = mini(by.max_hp, by.hp + roundi(by.max_hp * float(by.skill["killHeal"])))
	if t.team == 0 and not t.minion:
		var sr := float(Data.balance()["mutations"]["skeleton_grave"].get("sawRadius", 2))
		for a in units:
			if a != t and a.alive and a.team == 0 and not a.minion and _dist(a, t) <= sr:
				a.saw += 1
		if t.gx.has("deathEssence"):
			essence_bonus += int(t.gx["deathEssence"])
			for a in units:
				if a.alive and a.team == 0 and a != t:
					a.atk *= 1.0 + float(t.gx.get("deathAtk", 0.0))
		if not t.soul:  # 결사가 쓰러짐
			for a in units:
				if not a.alive or a.team != 0 or a == t:
					continue
				var ad: Dictionary = Data.balance()["units"][a.type]
				if ad.has("absorbPact"):
					a.absorb += t.atk * float(ad["absorbPact"])
					a.atk += t.atk * float(ad["absorbPact"])
				if a.engine.get("kind", "") == "pactfall":
					for b2 in units:
						if b2.alive and b2.team == 0:
							b2.atk *= 1.0 + float(a.engine["atk"])
					events.append({"type": "engine", "id": a.id, "n": 1})
		if str(Data.balance()["units"][t.type].get("deathTrap", "")) != "":
			installs.append({"type": str(Data.balance()["units"][t.type]["deathTrap"]), "c": int(floorf(t.x)), "r": int(floorf(t.y)), "used": false, "count": 0, "extra": true})


## 주기 효과: 말파스 요새 보호막, 성채 방패 옆 보호막.
func _gear_tick(u: Unit, dt: float) -> void:
	var every := 0.0
	if u.engine.get("kind", "") == "fort":
		every = float(u.engine["every"])
	elif u.gx.has("adjShieldEvery"):
		every = float(u.gx["adjShieldEvery"])
	if every <= 0.0:
		return
	u.tick_a -= dt
	if u.tick_a > 0.0:
		return
	u.tick_a = every
	if u.engine.get("kind", "") == "fort":
		for a in units:
			if a.alive and a.team == u.team and not a.structure and _near_install(a, float(u.engine["r"])):
				a.barrier = maxf(a.barrier, a.max_hp * float(u.engine["shield"]))
	if u.gx.has("adjShieldEvery"):
		for a in units:
			if a.alive and a.team == u.team and a != u and not a.structure and _dist(a, u) <= 1.6:
				a.barrier = maxf(a.barrier, a.max_hp * float(u.gx["adjShield"]))

## 같은 시드가 같은 결과를 내는지 비교할 때 쓰는 요약 문자열.
func digest() -> String:
	var parts: PackedStringArray = []
	for u in units:
		parts.append("%d,%.4f,%.4f" % [u.hp, u.x, u.y])
	return "%d|%s|%d:%d|%s" % [tick, result, score[0], score[1], ";".join(parts)]


# ---------------------------------------------------------------- 서커스 설치물·전투 소모품

## 막기 설치물(돌벽·철창 방벽)은 아군 편 구조물 유닛으로 세운다. 적이 부술 수 있고, 말파스가 있으면 체력 2배.
func _spawn_blocks() -> void:
	var fort := 1.0
	for u in units:
		if u.team == 0 and u.engine.get("kind", "") == "fort":
			fort = float(u.engine.get("installHp", 1.0))
	for i in installs:
		var d: Dictionary = Data.balance()["installs"]["types"].get(i["type"], {})
		if str(d.get("kind", "")) != "block":
			continue
		var unit_type := str(d.get("unit", i["type"]))
		_spawn(0, {"type": unit_type, "x": float(i["c"]) + 0.5, "y": float(i["r"]) + 0.5, "hpMul": fort})
		units[-1].soul = true
		i["unit"] = units[-1].id


## 철창 방벽 옆(1칸)에 선 아군은 원거리 피해를 덜 받는다.
func _cage_cut(t: Unit, src: Unit) -> float:
	if t.team != 0 or src.attack_range < 1.5:
		return 1.0
	for i in installs:
		if i["type"] != "bars" or not i.has("unit") or not units[int(i["unit"])].alive:
			continue
		if Vector2(t.x, t.y).distance_to(Vector2(float(i["c"]) + 0.5, float(i["r"]) + 0.5)) <= 1.3:
			return 1.0 - float(Data.balance()["installs"]["types"]["bars"].get("rangedCut", 0.5))
	return 1.0


## 타르 웅덩이: 위의 적은 느려지고, 불붙은 적이 올라서면 불바다(아몬이 있으면 더 길고 세게).
func _tar_step(dt: float) -> void:
	var td: Dictionary = Data.balance()["installs"]["types"].get("tar", {})
	if td.is_empty():
		return
	var amon := _alive_engine(0, "spread")
	for k in installs.size():
		var i := installs[k]
		if i["type"] != "tar":
			continue
		_tar_cd[k] = maxf(0.0, float(_tar_cd.get(k, 0.0)) - dt)
		var center := Vector2(float(i["c"]) + 0.5, float(i["r"]) + 0.5)
		for e in units:
			if not e.alive or e.team != 1 or e.structure or Vector2(e.x, e.y).distance_to(center) > 0.7:
				continue
			e.slow = maxf(e.slow, 0.3)
			e.slow_mul = minf(e.slow_mul if e.slow > 0.3 else 1.0, 1.0 - float(td.get("slow", 0.4)))
			if e.burn > 0.0 and float(_tar_cd[k]) <= 0.0:
				var src: Unit = amon if amon != null else _first_ally()
				if src == null:
					continue
				var sec := float(amon.engine["tarSec"]) if amon != null else float(td.get("fireSec", 2.0))
				var dps := src.atk * float(amon.engine["tarDps"]) if amon != null else float(td.get("fireDps", 20.0))
				zones.append({"x": center.x, "y": center.y, "r": float(td.get("fireR", 1.2)), "t": sec, "dps": dps, "src": src.id, "team": 0})
				events.append({"type": "blast", "id": e.id, "x": center.x, "y": center.y, "r": float(td.get("fireR", 1.2))})
				_tar_cd[k] = sec + float(td.get("relight", 4.0))


func _first_ally() -> Unit:
	for u in units:
		if u.team == 0 and u.alive and not u.structure:
			return u
	return null


## 전투 소모품을 이 판에 쓴다(정비에서 골라 둔 것). ids: ["holy", "smoke", "release", "chip"]
func use_items(ids: Array) -> void:
	var cd: Dictionary = Gear.data()["consumables"]
	for id in ids:
		var d: Dictionary = cd.get(str(id), {})
		if d.has("revive"):
			holy_left += int(d["revive"])
		if d.has("stealthAll"):
			for u in units:
				if u.team == 0 and u.alive and not u.structure:
					u.stealth = maxf(u.stealth, float(d["stealthAll"]))
		if d.get("noSeize", false):
			no_seize = true
		if d.has("rollAdd"):
			roll_bonus += int(d["rollAdd"])
		events.append({"type": "item", "id": str(id)})
