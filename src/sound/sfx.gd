extends Node
## 소리 창구. 효과음과 배경음악을 여기서만 튼다.
## assets/audio에 파일이 있으면 그걸 쓰고(사운드 담당 시안을 tools/sync_audio.py로 가져온 것),
## 없으면 코드로 만든 짧은 임시음을 튼다. 그래서 소리 파일이 하나도 없어도 게임은 돈다.
## 평타 소리는 한꺼번에 4개까지만, 스킬·처치 소리가 날 때는 음악을 잠깐 낮춘다.

const RATE := 22050
const DIR := "res://assets/audio/"
# 임시 합성음. 이름: [주파수, 길이(초), 음량, 파형(0 사인, 1 사각, 2 톱니)]
const TONES := {
	"hit": [220.0, 0.05, 0.10, 1],
	"skill": [440.0, 0.14, 0.14, 2],
	"death": [110.0, 0.22, 0.20, 0],
	"win": [660.0, 0.35, 0.20, 0],
	"lose": [82.0, 0.5, 0.25, 0],
	"click": [520.0, 0.04, 0.10, 0],
	"dice": [900.0, 0.03, 0.12, 1],
	"roll": [300.0, 0.12, 0.10, 2],
	"coin": [1200.0, 0.08, 0.10, 0],
	"hold": [700.0, 0.05, 0.10, 0],
}
# 게임 속 이름 → 파일 이름(sfx_ 뒤), 음량 보정(dB, 사운드 v0.4부터 파일 안에서 4단계로 맞춰 0), 음높이 흔들림, 종류("hit"는 동시 4개 제한, "big"은 음악을 낮춤)
const FILES := {
	"hit": ["hit_melee", 0.0, 0.08, "hit"],
	"hit_melee": ["hit_melee", 0.0, 0.08, "hit"],
	"hit_mid": ["hit_mid", 0.0, 0.08, "hit"],
	"hit_ranged": ["hit_range", 0.0, 0.08, "hit"],
	"skill": ["skill", 0.0, 0.04, "big"],
	"death": ["kill", 0.0, 0.05, "big"],
	"win": ["win", 0.0, 0.0, "big"],
	"wipe": ["wipe", 0.0, 0.0, "big"],
	"lose": ["lose", 0.0, 0.0, "big"],
	"click": ["click", 0.0, 0.03, ""],
	"dice": ["dice_land", 0.0, 0.12, ""],
	"roll": ["dice_roll", 0.0, 0.05, ""],
	"hold": ["hold", 0.0, 0.03, ""],
	"coin": ["coin", 0.0, 0.05, ""],
	"chips": ["chips", 0.0, 0.03, ""],
	"jackpot": ["jackpot", 0.0, 0.0, "big"],
	"multiply": ["multiply", 0.0, 0.0, ""],
	"tick": ["score_tick", 0.0, 0.0, ""],
	"contract": ["contract", 0.0, 0.0, "big"],   # 72악마 계약(밀랍 도장)
	"sponsor": ["sponsor", 0.0, 0.0, "big"],     # 성좌 후원 알림
	"merge": ["merge", 0.0, 0.0, "big"],     # 합성 "빠밤"
	"twinkle": ["twinkle", 0.0, 0.06, ""],   # 합칠 짝에 끌어다 댈 때 반짝
	"respawn": ["respawn", 0.0, 0.05, ""],
	"press": ["press", 0.0, 0.04, ""],       # 버튼·기물을 누르는 순간(떼면 원래 소리)
	"deny": ["deny", 0.0, 0.0, ""],          # 못 누르는 버튼
	"boss_bell": ["boss_bell", 0.0, 0.03, "big"],
	"boss_phase": ["boss_phase", 0.0, 0.0, "big"],
	"closing": ["closing", 0.0, 0.0, "big"],
	"warn": ["warn", 0.0, 0.04, ""],         # 1초 전 예고 칸
	"heal": ["heal", 0.0, 0.05, ""],
	"buff": ["buff", 0.0, 0.04, ""],
	"taunt": ["taunt", 0.0, 0.04, ""],
	"blast": ["blast", 0.0, 0.05, "big"],
	"stun": ["stun", 0.0, 0.06, ""],
	"dodge": ["dodge", 0.0, 0.08, ""],
	"pack_open": ["pack_open", 0.0, 0.0, "big"],   # 카드팩 뜯기
	"summon": ["summon", 0.0, 0.05, ""],
	"ult": ["ult", 0.0, 0.0, "big"],
}
const MUSIC_DB := 0.0   # 사운드 v0.4: 효과음과의 비율이 파일 안에 들어 있음
const DUCK_DB := {"ult": 18.0, "jackpot": 14.0, "boss_phase": 12.0, "merge": 9.0, "boss_bell": 8.0}   # 사운드 시안 엔진 값(기본 7)

var on := true:
	set(v):
		on = v
		_apply_mute()

var _streams: Dictionary = {}
var _tones: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _hit_players: Array[AudioStreamPlayer] = []
var _next := 0
var _next_hit := 0
var _music: Array[AudioStreamPlayer] = []
var _music_now := ""
var _music_idx := 0
var _duck := 0.0
var _duck_db := 7.0


func _ready() -> void:
	for tone: String in TONES:
		_tones[tone] = _make(TONES[tone])
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_hit_players.append(p)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.volume_db = -60.0
		add_child(p)
		_music.append(p)


func _file(file: String) -> AudioStream:
	if not _streams.has(file):
		var path := DIR + file + ".ogg"
		_streams[file] = load(path) if ResourceLoader.exists(path) else null
	return _streams[file]


func _make(spec: Array) -> AudioStreamWAV:
	var n := int(RATE * float(spec[1]))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var phase := fmod(i * float(spec[0]) / RATE, 1.0)
		var v := sin(phase * TAU)
		if spec[3] == 1:
			v = 1.0 if phase < 0.5 else -1.0
		elif spec[3] == 2:
			v = phase * 2.0 - 1.0
		var envelope := pow(1.0 - float(i) / n, 2.0)
		data.encode_s16(i * 2, int(v * envelope * float(spec[2]) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav


func play(tone: String) -> void:
	if not on:
		return
	var spec: Array = FILES.get(tone, [])
	var stream: AudioStream = _file("sfx_" + str(spec[0])) if not spec.is_empty() else null
	var db := float(spec[1]) if not spec.is_empty() else 0.0
	var vary := float(spec[2]) if not spec.is_empty() else 0.0
	var kind := str(spec[3]) if not spec.is_empty() else ""
	if stream == null:
		# 파일이 없으면 임시음. 세부 이름(hit_mid 등)은 기본 이름으로 떨어진다
		var base := tone.get_slice("_", 0)
		stream = _tones.get(tone, _tones.get(base, null))
		db = 0.0
		if stream == null:
			return
	var p: AudioStreamPlayer
	if kind == "hit":
		p = _hit_players[_next_hit]
		_next_hit = (_next_hit + 1) % _hit_players.size()
	else:
		p = _players[_next]
		_next = (_next + 1) % _players.size()
	p.stream = stream
	p.volume_db = db
	p.pitch_scale = 1.0 + randf_range(-vary, vary)
	p.play()
	if kind == "big":
		var depth := float(DUCK_DB.get(tone, 7.0))
		if _duck <= 0.05 or depth >= _duck_db:
			_duck_db = depth
		_duck = 1.0


## 배경음악을 바꾼다("calm" 정비, "battle" 전투, "casino" 요트, "" 끔). 같은 곡이면 그대로 둔다.
func music(track: String) -> void:
	if track == _music_now:
		return
	_music_now = track
	_music_idx = 1 - _music_idx
	var p := _music[_music_idx]
	var stream: AudioStream = _file("music_" + track) if track != "" else null
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	p.stream = stream
	p.volume_db = -60.0
	if stream != null and on:
		p.play()


func _apply_mute() -> void:
	for p in _music:
		if not on:
			p.stop()
		elif p == _music[_music_idx] and p.stream != null and not p.playing:
			p.play()


func _process(delta: float) -> void:
	_duck = maxf(0.0, _duck - delta * 1.6)
	for i in _music.size():
		var p := _music[i]
		var target := (MUSIC_DB - _duck_db * _duck) if (i == _music_idx and p.stream != null) else -60.0
		p.volume_db = move_toward(p.volume_db, target, delta * (40.0 if target > p.volume_db else 55.0))
		if i != _music_idx and p.playing and p.volume_db <= -59.0:
			p.stop()
