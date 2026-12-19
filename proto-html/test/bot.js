// 시뮬레이션 봇. 막힘과 오류만 찾는다. 재미와 난이도는 판정하지 않는다.
// 한 판 = 시드 하나로 1층부터 패배하거나 완주할 때까지. 배치는 매 층 무작위(시드 고정).

function playRun(game, seed) {
  const { BALANCE, Rng, Run } = game;
  const B = BALANCE.battle;
  const tickCap = B.timeLimitSec * B.tickRate + 5;
  const rng = Rng.make(Rng.mix(seed, 0xb07));
  const run = Run.create(seed);
  const out = { seed, floor: 1, phase: '', battles: [], problems: [] };

  while (run.phase === 'deploy') {
    run.roster.forEach((_, i) => Run.moveUnit(run, i, rng.int(B.deployCols), rng.int(B.fieldH)));
    const cells = new Set(run.roster.map((u) => u.c + ',' + u.r));
    if (cells.size !== run.roster.length) out.problems.push(`${run.floor}층: 같은 칸에 유닛이 겹침`);

    Run.startBattle(run);
    let ticks = 0;
    while (run.phase === 'battle' && ticks <= tickCap) {
      Run.tick(run);
      ticks++;
      for (const u of run.battle.units) {
        if (!Number.isFinite(u.x) || !Number.isFinite(u.y) || !Number.isFinite(u.hp)) {
          out.problems.push(`${run.floor}층 ${ticks}틱: 유닛 ${u.id}의 값이 숫자가 아님`);
          run.phase = 'error';
          break;
        }
        if (u.x < 0 || u.x > B.fieldW || u.y < 0 || u.y > B.fieldH) {
          out.problems.push(`${run.floor}층 ${ticks}틱: 유닛 ${u.id}가 전장 밖으로 나감`);
          run.phase = 'error';
          break;
        }
      }
    }
    if (run.phase === 'battle') { out.problems.push(`${run.floor}층: ${ticks}틱이 지나도 전투가 끝나지 않음`); break; }
    if (run.phase === 'error') break;
    out.battles.push({ floor: run.floor, ticks, timeout: run.battle.timeout, result: run.battle.result });
    if (run.phase === 'won') Run.nextFloor(run);
  }
  out.floor = run.floor;
  out.phase = run.phase;
  out.gold = run.gold;
  return out;
}

function simulate(game, runs, firstSeed = 1) {
  const B = game.BALANCE.battle;
  const rep = { runs, problems: [], battles: 0, timeouts: 0, clears: 0, reached: {}, lengths: [] };
  for (let i = 0; i < runs; i++) {
    const seed = firstSeed + i;
    let r;
    try {
      r = playRun(game, seed);
    } catch (e) {
      rep.problems.push({ seed, what: '오류: ' + e.message });
      continue;
    }
    for (const p of r.problems) rep.problems.push({ seed, what: p });
    for (const b of r.battles) {
      rep.battles++;
      if (b.timeout) rep.timeouts++;
      rep.lengths.push(b.ticks / B.tickRate);
    }
    if (r.phase === 'clear') rep.clears++;
    const key = r.phase === 'clear' ? '완주' : r.floor + '층';
    rep.reached[key] = (rep.reached[key] || 0) + 1;
  }
  rep.lengths.sort((a, b) => a - b);
  return rep;
}

function pct(n, total) { return total ? (n * 100 / total).toFixed(1) + '%' : '-'; }

function reportMarkdown(game, rep) {
  const q = (p) => (rep.lengths.length ? rep.lengths[Math.min(rep.lengths.length - 1, Math.floor(rep.lengths.length * p))].toFixed(1) : '-');
  const lines = [
    `# 봇 리포트 (v.${game.meta.version})`, '',
    '> 봇은 막힘과 오류만 찾는다. 아래 숫자는 재미나 난이도 판정이 아니다.', '',
    '| 항목 | 값 |', '|---|---|',
    `| 판 수 | ${rep.runs} |`,
    `| 전투 수 | ${rep.battles} |`,
    `| 막힘·오류 | ${rep.problems.length} |`,
    `| 전투 길이(초) 최소 / 중앙 / 90% / 최대 | ${q(0)} / ${q(0.5)} / ${q(0.9)} / ${q(1)} |`,
    `| 제한 시간에 걸린 전투 | ${rep.timeouts} (${pct(rep.timeouts, rep.battles)}) |`,
    `| 완주한 판 | ${rep.clears} (${pct(rep.clears, rep.runs)}) |`,
    '', '## 판이 끝난 곳', '', '| 끝난 곳 | 판 수 | 비율 |', '|---|---|---|',
  ];
  for (const key of Object.keys(rep.reached).sort()) lines.push(`| ${key} | ${rep.reached[key]} | ${pct(rep.reached[key], rep.runs)} |`);
  if (rep.problems.length) {
    lines.push('', '## 막힘·오류 (주소 뒤에 ?seed=값 을 붙이면 같은 판이 나온다)', '', '| 시드 | 내용 |', '|---|---|');
    for (const p of rep.problems.slice(0, 30)) lines.push(`| ${p.seed} | ${p.what} |`);
  }
  return lines.join('\n') + '\n';
}

module.exports = { playRun, simulate, reportMarkdown };
