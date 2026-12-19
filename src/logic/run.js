// 탑 등반 한 판의 상태. 단계: deploy(배치) → battle(전투) → won(승리) / over(패배) / clear(완주)
const Run = (() => {
  function floorSeed(run) { return Rng.mix(run.seed, run.floor); }

  function create(seed) {
    const R = BALANCE.run;
    const run = {
      seed: seed >>> 0, floor: 1, gold: 0, phase: 'deploy', battle: null, enemies: [], lastGold: 0,
      roster: R.startUnits.map((type, i) => ({ type, c: R.startCells[i][0], r: R.startCells[i][1] })),
    };
    run.enemies = Battle.rollEnemies(floorSeed(run), run.floor);
    return run;
  }

  function canPlace(c, r) {
    const B = BALANCE.battle;
    return Number.isInteger(c) && Number.isInteger(r) && c >= 0 && c < B.deployCols && r >= 0 && r < B.fieldH;
  }

  // 배치 단계에서 유닛을 옮긴다. 그 칸에 다른 유닛이 있으면 자리를 맞바꾼다.
  function moveUnit(run, idx, c, r) {
    if (run.phase !== 'deploy' || !run.roster[idx] || !canPlace(c, r)) return false;
    const me = run.roster[idx];
    const other = run.roster.find((u) => u !== me && u.c === c && u.r === r);
    if (other) { other.c = me.c; other.r = me.r; }
    me.c = c; me.r = r;
    return true;
  }

  function startBattle(run) {
    if (run.phase !== 'deploy') return false;
    const allies = run.roster.map((u) => ({ type: u.type, x: u.c + 0.5, y: u.r + 0.5 }));
    run.battle = Battle.create(floorSeed(run), allies, run.enemies);
    run.phase = 'battle';
    return true;
  }

  function tick(run) {
    if (run.phase !== 'battle') return;
    Battle.step(run.battle);
    const result = run.battle.result;
    if (!result) return;
    if (result === 'win') {
      run.lastGold = BALANCE.run.goldPerFloor * run.floor;
      run.gold += run.lastGold;
      run.phase = run.floor >= BALANCE.run.floors ? 'clear' : 'won';
    } else {
      run.phase = 'over';
    }
  }

  function nextFloor(run) {
    if (run.phase !== 'won') return false;
    run.floor++;
    run.battle = null;
    run.enemies = Battle.rollEnemies(floorSeed(run), run.floor);
    run.phase = 'deploy';
    return true;
  }

  return { create, canPlace, moveUnit, startBattle, tick, nextFloor };
})();
