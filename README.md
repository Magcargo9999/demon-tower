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
| 영상 원칙 개편 검사(짝 보정·꽝 방지·요트 추천·팩 띠, 수 초) | `godot --headless --path . --script res://test/principles.gd` |
| 끌어 놓기 보정 화면 검사 | `xvfb-run -a godot --path <절대경로> --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 --script res://test/snap_shot.gd` |
| 영상 기술 검사(층 편집기 적용·보스 고정·저장 형식, 수 초) | `godot --headless --path . --script res://test/tech.gd` |
| 층 편집기·행동 버퍼·아군 표시 화면 검사 | `xvfb-run -a godot --path <절대경로> --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 --script res://test/editor_shot.gd` (`buffer_shot.gd`, `ally_shot.gd`도 같은 방식) |
| 봇 플레이 녹화(실제 화면, GIF·MP4) | `xvfb-run -a godot --path <절대경로> --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 --script res://test/record.gd -- --seed=7 --floors=2` → `test/rec/7.gif`, `7.mp4` |
| 층 편집기 | 게임 안 F3 → 디버그 판 "층 편집기". 적·지형을 칸에 찍고 저장(이 기기), "JSON 복사" → `data/floors.json`에 붙이면 모두에게 적용 |
| 원화 다듬기(배경 제거·노멀맵) | `python tools/process_art.py` (원본은 `assets/raw/units`, 종류별 설정은 `data/art.json`) |
| 배경·설치물·앞 관람석·주사위·픽셀 FX 다시 그리기 | `python tools/make_bg.py`, `make_props.py`, `make_dice.py`, `make_fx.py` (시드 고정, 필요 패키지: numpy, opencv-python, scipy) |
| 소리 시안 가져오기 | `python tools/sync_audio.py` (`/mnt/project-files/sound/v0.2/wav` → `assets/audio/*.ogg`, ffmpeg 필요) |
| 빠른 화면 확인(개발용) | `xvfb-run -a godot --path <절대경로> --rendering-driver opengl3 --audio-driver Dummy --script res://test/peek.gd -- --seed=7 --only=battle` |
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
                      art.gd(그림 읽기), unit_view.gd(원화 한 장을 움직이는 유닛), fx.gd(픽셀 FX 재생), dice3d.gd(입체 주사위)
                      shaders/ unit(움직임·조명·피격·소멸), shadow, post(블룸·색 보정·비네트), fog
src/sound/sfx.gd      효과음과 음악(assets/audio에 파일이 있으면 그것을, 없으면 합성음)
data/art.json         유닛 종류 ↔ 원화 파일, 화면 키, 눈 위치, 흔들리는 부위. arena.json·fx.json·props.json·art_sizes.json은 도구가 만든다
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
- 화면은 코드로 조립한다(`main.gd`). 유닛은 원화 한 장을 셰이더로 움직인다(`unit_view.gd`). 부위별로 나눈 그림이 오면 뼈대 방식으로 바꿀 수 있다.
- 원화의 색과 형태는 바꾸지 않는다. 조명은 원화보다 밝아지지 않게 눌러 두었다(`unit.gdshader`).
- 전장 연출은 규칙 코드를 건드리지 않는다. `arena.gd`가 전투 이벤트(hit·death 등)를 받아 화면으로만 바꾼다.
