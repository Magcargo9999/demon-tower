extends Node
## 효과음 틀. 지금은 코드로 만든 짧은 합성음뿐이고, 나중에 실제 소리 파일로 바꾼다.

const RATE := 22050
# 이름: [주파수, 길이(초), 음량, 파형(0 사인, 1 사각, 2 톱니)]
const TONES := {
	"hit": [220.0, 0.05, 0.10, 1],
	"skill": [440.0, 0.14, 0.14, 2],
	"death": [110.0, 0.22, 0.20, 0],
	"win": [660.0, 0.35, 0.20, 0],
	"lose": [82.0, 0.5, 0.25, 0],
	"click": [520.0, 0.04, 0.10, 0],
}

var on := true
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	for tone: String in TONES:
		_streams[tone] = _make(TONES[tone])
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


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
	if not on or not _streams.has(tone):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[tone]
	p.play()
