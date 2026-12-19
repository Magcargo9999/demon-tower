# 계약의 탑 (가제)

악마와 계약해 탑을 오르는 로그라이크 오토배틀러. 산출물은 단일 HTML 파일 하나다.
이름은 가제다. 바꿀 때는 `src/data/meta.json`의 `name` 한 줄만 고치면 빌드 파일 이름까지 따라 바뀐다.

## 명령

| 할 일 | 명령 |
|---|---|
| 빌드 | `python build.py` |
| 버전 올리고 빌드 | `python build.py --bump "바뀐 것 한 줄"` |
| 규칙 검증 + 봇 3,000판 | `node test/verify.js` (판 수를 바꾸려면 `node test/verify.js 10000`) |
| 화면 검증 + 스크린샷 | `node test/shot.js` (처음 한 번 `npm i playwright && npx playwright install chromium`) |

빌드 순서: 빌드 → verify 통과 → shot 통과 → 커밋 → 푸시.

## 폴더

```
src/
  index.html          화면 뼈대
  main.js             화면 흐름(타이틀 → 배치 → 전투 → 결과)
  data/meta.json      게임 이름, 버전, 빌드 용량 상한
  data/balance.json   수치는 여기에만 둔다
  data/strings.json   화면 문구는 여기에만 둔다(대사 시트의 키와 같다)
  logic/              화면을 모르는 규칙 코드: rng.js(시드 난수), battle.js(전투), run.js(등반)
  ui/                 tokens.css(색·글꼴·간격), style.css, render.js(쿼터뷰 전장), debug.js, text.js
  sound/sound.js      효과음
build.py              src를 합쳐 dist/[이름] v.0.NN.html 을 만든다
test/                 verify.js(검증), bot.js(시뮬 봇), shot.js(스크린샷), report.md(봇 리포트)
tools/                그림 후처리 등 도구(아직 비어 있음)
assets/raw, processed 받은 원본 그림 / 후처리한 그림(아직 비어 있음)
design/               프로젝트 문서, 수치표(자동 생성)
dist/                 버전별 빌드 파일
docs/index.html       GitHub Pages용 최신 빌드
```

## 규칙

- 버전은 `v.0.NN`. 콘텐츠를 추가해도 끝자리만 올린다. 가운데 자리는 단계가 바뀔 때만(프로토타입 통과, 아트 적용, 데모 공개).
- `logic/` 안에서는 `Math.random`을 쓰지 않는다. 난수는 `Rng`로만 만든다. 그래야 같은 시드가 같은 판을 낸다.
- 주소 뒤에 `?seed=7`을 붙이면 그 시드로 고정된다. `?debug`를 붙이면 수치 슬라이더가 뜬다. 둘 다 쓰려면 `?seed=7&debug`.
- 수치는 `balance.json`만, 문구는 `strings.json`만 고친다. `design/수치표.md`는 빌드가 만든다.
- 봇은 막힘과 오류만 찾는다. 재미와 난이도는 사람이 직접 해 보고 판정한다.
