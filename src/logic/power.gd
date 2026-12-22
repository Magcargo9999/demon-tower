extends RefCounted
## 위력: 유닛이 얼마나 센지를 숫자 하나로. 위력 = √(초당 피해 × 버티는 체력).
## 초당 피해 = 평타(공격력 ÷ 공격 간격) + 스킬(공격력 × 배율 ÷ 재사용). 버티는 체력 = 체력 × (1 + 방어·저항 평균 ÷ 방어 상수).
## 지원 역할은 피해 대신 회복·버프·잡몹으로 일하니 초당 피해에 역할 배율을 곱한다(가정: 봇 성적으로 다시 맞출 것).
## 배치 전 카드(대기석·팩)는 종류·단련·계약으로, 전장의 유닛은 실제 능력치(층 배율·장비·유물 포함)로 잰다.

const Data := preload("res://src/data.gd")

const SUPPORT := {"healer": 1.6, "buffer": 1.5, "summoner": 1.3, "engineer": 1.1, "control": 1.1}


static func _score(atk: float, atk_cd: float, mult: float, skill_cd: float, hp: float, defv: float, resv: float, roles: Array) -> int:
	var dps := atk / maxf(0.2, atk_cd)
	if skill_cd < 50.0:  # 스킬 없는 잡몹·설치물은 재사용 99
		dps += atk * mult / maxf(0.5, skill_cd)
	var k := float(Data.balance()["lineage"].get("armorK", 100))
	var ehp := hp * (1.0 + (defv + resv) * 0.5 / k)
	var role := 1.0
	for r in roles:
		role = maxf(role, float(SUPPORT.get(str(r), 1.0)))
	return roundi(sqrt(maxf(0.0, dps * role * ehp)))


## 카드·대기석의 위력: 종류, 단련 단계, 혼 계약 여부(필멸 계약이면 공격 +pactAtk).
static func of_type(type: String, lv: int = 0, soul: bool = true) -> int:
	var d: Dictionary = Data.balance()["units"].get(type, {})
	if d.is_empty() or not d.has("skill"):
		return 0
	var tb: Array = Data.balance()["battle"].get("tierBoost", [1.0])
	var tk := float(tb[mini(int(d.get("tier", 0)), tb.size() - 1)])
	var tm := 1.0 + float(Data.balance()["packs"]["temper"]["step"]) * lv
	var atk := float(d["atk"]) * tk * tm * (1.0 if soul else 1.0 + float(Data.balance()["contract"]["pactAtk"]))
	return _score(atk, float(d["atkCd"]), float(d["skill"].get("mult", 1.0)), float(d["skill"].get("cd", 99.0)), float(d["hp"]) * tk * tm, float(d.get("def", 0)), float(d.get("res", 0)), d.get("roles", []))


## 전장에 선 유닛의 위력(Battle.Unit). 지금 남은 체력이 아니라 최대 체력으로 잰다.
static func of_unit(u) -> int:
	return _score(u.atk, u.atk_cd, u.skill_mult, u.skill_cd, float(u.max_hp), u.defv, u.resv, u.roles)


## 배치 화면의 적(run.enemies 한 칸): 층 배율(scale·hpMul·atkMul)을 넣는다. 적은 단계 배율을 받지 않는다.
static func of_enemy(e: Dictionary) -> int:
	var d: Dictionary = Data.balance()["units"].get(str(e.get("type", "")), {})
	if d.is_empty() or not d.has("skill") or bool(d.get("hazard", false)):
		return 0
	var sc := float(e.get("scale", 1.0))
	var atk := float(d["atk"]) * sc * float(e.get("atkMul", 1.0))
	var hp := float(d["hp"]) * sc * float(e.get("hpMul", 1.0))
	return _score(atk, float(d["atkCd"]), float(d["skill"].get("mult", 1.0)), float(d["skill"].get("cd", 99.0)), hp, float(d.get("def", 0)) * sc, float(d.get("res", 0)) * sc, d.get("roles", []))
