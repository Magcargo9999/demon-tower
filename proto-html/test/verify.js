// 빌드 검증. 사용법: node test/verify.js [판 수]
// 빌드 파일, 규칙 코드, 문구 키를 검사하고 봇을 돌려 test/report.md에 리포트를 쓴다.
const fs = require('fs');
const path = require('path');
const { ROOT, loadGame } = require('./load');
const { simulate, reportMarkdown } = require('./bot');

const RUNS = Number(process.argv[2]) || 3000;
let failed = 0;
function check(name, fn) {
  try {
    const note = fn();
    console.log('통과  ' + name + (note ? '  (' + note + ')' : ''));
  } catch (e) {
    failed++;
    console.log('실패  ' + name + '\n      ' + e.message);
  }
}
function assert(cond, msg) { if (!cond) throw new Error(msg); }

const game = loadGame();
const { BALANCE, Rng, Battle, Run, html, meta } = game;
const strings = JSON.parse(fs.readFileSync(path.join(ROOT, 'src/data/strings.json'), 'utf8'));

check('빌드 파일 이름과 용량', () => {
  assert(/^0\.\d\d$/.test(meta.version), '버전 형식이 0.NN이 아님: ' + meta.version);
  const size = fs.statSync(game.file).size;
  assert(size <= meta.maxBuildBytes, `용량 초과: ${size}`);
  assert(html.includes(`v.${meta.version}`), '빌드 파일 안에 버전 표시가 없음');
  return `${path.basename(game.file)}, ${size.toLocaleString()}바이트`;
});

check('단일 파일: 바깥 주소를 불러오지 않음', () => {
  const m = html.match(/(?:src|href)\s*=\s*["']?\s*(?:https?:)?\/\/|@import|url\(\s*["']?https?:/i);
  assert(!m, '바깥 자원 참조 발견: ' + (m && m[0]));
});

check('CHANGELOG에 현재 버전이 있음', () => {
  const log = fs.readFileSync(path.join(ROOT, 'CHANGELOG.md'), 'utf8');
  assert(log.includes(`v.${meta.version} `), `CHANGELOG.md에 v.${meta.version} 줄이 없음`);
});

check('수치: 전부 0 이상의 유한한 수', () => {
  let n = 0;
  (function walk(v, where) {
    if (typeof v === 'number') { n++; assert(Number.isFinite(v) && v >= 0, `${where} = ${v}`); }
    else if (v && typeof v === 'object') for (const k in v) walk(v[k], where + '.' + k);
  })(BALANCE, 'BALANCE');
  for (const [k, u] of Object.entries(BALANCE.units)) {
    for (const f of ['hp', 'atk', 'range', 'atkCd', 'move']) assert(u[f] > 0, `${k}.${f}가 0 이하`);
    assert(['melee', 'mid', 'ranged'].includes(u.role), `${k}.role이 잘못됨`);
  }
  const cells = BALANCE.run.startCells.map(String);
  assert(new Set(cells).size === BALANCE.run.startUnits.length, '시작 칸이 겹치거나 수가 맞지 않음');
  for (const [c, r] of BALANCE.run.startCells) assert(Run.canPlace(c, r), `시작 칸 (${c},${r})이 배치 구역 밖`);
  return n + '개';
});

check('문구: 코드가 쓰는 키가 strings.json에 모두 있음', () => {
  const used = new Set();
  for (const m of html.matchAll(/\bT\(\s*'([^']+)'\s*[,)]/g)) used.add(m[1]);
  for (const m of html.matchAll(/data-t="([^"]+)"/g)) used.add(m[1]);
  for (const m of html.matchAll(/key:\s*'(debug\.[^']+)'/g)) used.add(m[1]);
  for (const id of Object.keys(BALANCE.units)) for (const f of ['name', 'mark', 'skill']) used.add(`unit.${id}.${f}`);
  for (const r of ['melee', 'mid', 'ranged']) used.add('role.' + r);
  for (const k of ['win', 'lose', 'clear']) for (const f of ['title', 'btn']) used.add(`result.${k}.${f}`);
  const missing = [...used].filter((k) => !(k in strings));
  assert(!missing.length, '없는 키: ' + missing.join(', '));
  const unused = Object.keys(strings).filter((k) => !used.has(k) && !html.includes(`'${k}'`));
  assert(!unused.length, '쓰지 않는 키: ' + unused.join(', '));
  return used.size + '개';
});

check('시드: 같은 시드는 같은 전투, 다른 시드는 다른 전투', () => {
  const fight = (seed) => {
    const run = Run.create(seed);
    Run.startBattle(run);
    while (run.phase === 'battle') Run.tick(run);
    return Battle.digest(run.battle);
  };
  for (const seed of [1, 7, 12345, 4294967295]) assert(fight(seed) === fight(seed), `시드 ${seed}의 결과가 매번 다름`);
  const kinds = new Set([1, 2, 3, 4, 5, 6, 7, 8].map(fight));
  assert(kinds.size > 1, '시드를 바꿔도 전투가 똑같음');
  const a = Rng.make(42), b = Rng.make(42);
  for (let i = 0; i < 100; i++) assert(a.next() === b.next(), '난수열이 다름');
});

check('배치: 구역 밖은 거절, 겹치면 자리 맞바꿈', () => {
  const run = Run.create(1);
  const [a, b] = run.roster;
  assert(!Run.moveUnit(run, 0, BALANCE.battle.deployCols, 0), '배치 구역 밖으로 옮겨짐');
  assert(!Run.moveUnit(run, 0, 0, -1), '전장 밖으로 옮겨짐');
  const before = [a.c, a.r];
  assert(Run.moveUnit(run, 0, b.c, b.r), '자리 맞바꿈이 거절됨');
  assert(b.c === before[0] && b.r === before[1], '맞바꾼 상대의 자리가 틀림');
  Run.startBattle(run);
  assert(!Run.moveUnit(run, 0, 0, 0), '전투 중에 배치가 바뀜');
});

let rep;
check(`봇 ${RUNS}판: 막힘과 오류 없음`, () => {
  rep = simulate(game, RUNS);
  fs.writeFileSync(path.join(__dirname, 'report.md'), reportMarkdown(game, rep));
  assert(!rep.problems.length, `${rep.problems.length}건. 첫 번째: 시드 ${rep.problems[0] && rep.problems[0].seed}, ${rep.problems[0] && rep.problems[0].what}`);
  return `전투 ${rep.battles}회`;
});

if (rep) console.log('\n' + reportMarkdown(game, rep));
console.log(failed ? `\n실패 ${failed}건` : '\n전부 통과');
process.exit(failed ? 1 : 0);
