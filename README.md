# 계약의 탑 (가제)

악마와 계약해 탑을 오르는 로그라이크 오토배틀러. Godot 4.8 프로젝트다(GDScript, Compatibility 렌더러).
이름은 가제다. 바꿀 때는 `data/meta.json`의 `name` 한 줄만 고치면 빌드 파일 이름까지 따라 바뀐다.

## 명령

| 할 일 | 명령 |
|---|---|
| Godot과 내보내기 템플릿 설치(리눅스) | `tools/setup_godot.sh` |
| 검증 + 스크린샷 + 웹·윈도우 내보내기 | `python tools/build.py` |
| 버전 올리고 같은 일 | `python tools/build.py --bump "바뀐 것 한 줄"` |
| 규칙 검증과 봇만 | `godot --headless --path . --script res://test/verify.gd -- 3000` |
| 웹판이 브라우저에서 열리는지 | `node test/web.js` |
| 직접 실행 | `godot --path .` (디버그 패널과 시드 고정: `godot --path . -- --seed=7 --debug`) |

빌드 순서: `tools/build.py` 통과 → `node test/web.js` 통과 → 커밋 → 푸시.

## 폴더

```
project.godot         Godot 프로젝트 설정(이름·버전은 build.py가 meta.json에서 옮겨 적음)
export_presets.cfg    내보내기 설정(Web, Windows)
data/meta.json        게임 이름, 버전
data/balance.json     수치는 여기에만 둔다
data/strings.json     화면 문구는 여기에만 둔다(대사 시트의 키와 같다)
src/data.gd           위 JSON을 읽는 곳, 문구 꺼내기 t()
src/logic/            화면을 모르는 규칙 코드: rng.gd(시드 난수), battle.gd(전투), run.gd(등반)
src/ui/               tokens.gd(색·글꼴·간격), main.gd(화면 흐름), arena.gd(쿼터뷰 전장), main.tscn
src/sound/sfx.gd      효과음
test/                 verify.gd(규칙 검증), bot.gd(시뮬 봇), shot.gd(스크린샷), web.js(웹판 확인), report.md(봇 리포트)
tools/                build.py, setup_godot.sh. 그림 후처리 도구도 여기에 둔다
assets/fonts          나눔명조, 나눔고딕(OFL). assets/raw는 받은 원본 그림, assets/processed는 후처리한 그림
design/               프로젝트 문서, 수치표(자동 생성)
dist/                 내보낸 빌드(git에는 넣지 않음)
proto-html/           HTML판 v.0.01. 규칙을 빨리 실험해 볼 때만 쓴다
```

## 규칙

- 버전은 `v.0.NN`. 콘텐츠를 추가해도 끝자리만 올린다. 가운데 자리는 단계가 바뀔 때만(프로토타입 통과, 아트 적용, 데모 공개).
- `src/logic/` 안에서는 `randf`, `randi` 같은 엔진 난수를 쓰지 않는다. 난수는 `Rng`로만 만든다. 그래야 같은 시드가 같은 판을 낸다.
- 시드 고정과 디버그 패널: 웹은 주소 뒤에 `?seed=7&debug`, 실행 파일은 `-- --seed=7 --debug`. 게임 중 F3으로도 디버그 패널을 여닫는다.
- 수치는 `balance.json`만, 문구는 `strings.json`만, 색·글꼴은 `tokens.gd`만 고친다. `design/수치표.md`는 빌드가 만든다.
- 봇은 막힘과 오류만 찾는다. 재미와 난이도는 사람이 직접 해 보고 판정한다.
- 화면은 지금 코드로 조립한다(`main.gd`). 그림이 들어오면 유닛은 `AnimatedSprite2D` + `SpriteFrames`로 바꾼다.
