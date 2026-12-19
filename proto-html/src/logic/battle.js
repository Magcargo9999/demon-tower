// 자동 전투 틀(임시 규칙). 화면과 소리를 전혀 모르는 순수 로직이라 봇이 그대로 돌린다.
// 임시 규칙: 가장 가까운 적에게 다가가 사거리 안이면 평타, 평타를 정해진 횟수만큼 치면 스킬 1회.
const Battle = (() => {
  // 이 층의 적 구성을 시드로 정한다. 배치 화면에서 미리 보여 주는 데도 쓴다.
  function rollEnemies(seed, floor) {
    const B = BALANCE.battle, R = BALANCE.run;
    const rng = Rng.make(Rng.mix(seed, 0xe7e));
    const types = Object.keys(BALANCE.units);
    const count = Math.min(R.enemyBase + Math.floor((floor - 1) / R.enemyEveryFloors), R.enemyMax);
    const scale = R.enemyStartScale + R.enemyScalePerFloor * (floor - 1);
    const cells = [];
    for (let c = B.fieldW - B.deployCols; c < B.fieldW; c++) {
      for (let r = 0; r < B.fieldH; r++) cells.push([c, r]);
    }
    const out = [];
    for (let i = 0; i < count; i++) {
      const cell = cells.splice(rng.int(cells.length), 1)[0];
      out.push({ type: types[rng.int(types.length)], x: cell[0] + 0.5, y: cell[1] + 0.5, scale });
    }
    return out;
  }

  function spawn(state, team, u) {
    const d = BALANCE.units[u.type];
    const scale = u.scale || 1;
    const hp = Math.round(d.hp * scale);
    state.units.push({
      id: state.units.length, type: u.type, team, x: u.x, y: u.y,
      hp, maxHp: hp, atk: d.atk * scale, range: d.range, atkCd: d.atkCd, move: d.move,
      cd: 0, gauge: 0, gaugeMax: d.skill.gauge, skillMult: d.skill.mult, alive: true,
    });
  }

  function create(seed, allies, enemies) {
    const state = { seed: seed >>> 0, rng: Rng.make(seed), tick: 0, units: [], events: [], result: null, timeout: false };
    for (const u of allies) spawn(state, 0, u);
    for (const u of enemies) spawn(state, 1, u);
    return state;
  }

  function nearestEnemy(state, u) {
    let best = null, bestD = Infinity;
    for (const t of state.units) {
      if (!t.alive || t.team === u.team) continue;
      const d = Math.hypot(t.x - u.x, t.y - u.y);
      if (d < bestD) { bestD = d; best = t; }
    }
    return best;
  }

  function clampToField(u) {
    const B = BALANCE.battle;
    u.x = Math.min(B.fieldW - 0.2, Math.max(0.2, u.x));
    u.y = Math.min(B.fieldH - 0.2, Math.max(0.2, u.y));
  }

  // 한 틱 진행한다. 이번 틱에 일어난 일은 state.events에 담긴다(화면·소리용).
  function step(state) {
    if (state.result) return state;
    const B = BALANCE.battle;
    const dt = 1 / B.tickRate;
    state.events.length = 0;
    state.tick++;

    for (const u of state.units) {
      if (!u.alive) continue;
      if (u.cd > 0) u.cd -= dt;
      const t = nearestEnemy(state, u);
      if (!t) continue;
      const dx = t.x - u.x, dy = t.y - u.y;
      const dist = Math.hypot(dx, dy);
      if (dist > u.range) {
        const stepLen = Math.min(u.move * dt, dist - u.range * 0.95);
        u.x += (dx / dist) * stepLen;
        u.y += (dy / dist) * stepLen;
        clampToField(u);
      } else if (u.cd <= 0) {
        const skill = u.gauge >= u.gaugeMax;
        const variance = 1 + state.rng.range(-B.dmgVariance, B.dmgVariance);
        const dmg = Math.max(1, Math.round(u.atk * variance * (skill ? u.skillMult : 1)));
        u.gauge = skill ? 0 : u.gauge + 1;
        u.cd = u.atkCd;
        t.hp -= dmg;
        state.events.push({ type: 'hit', from: u.id, to: t.id, dmg, skill });
        if (t.hp <= 0) {
          t.hp = 0;
          t.alive = false;
          state.events.push({ type: 'death', id: t.id });
        }
      }
    }

    // 겹친 유닛을 서로 밀어낸다.
    const live = state.units.filter((u) => u.alive);
    for (let i = 0; i < live.length; i++) {
      for (let j = i + 1; j < live.length; j++) {
        const a = live[i], b = live[j];
        let dx = b.x - a.x, dy = b.y - a.y;
        let d = Math.hypot(dx, dy);
        if (d >= B.separation) continue;
        if (d < 1e-6) { dx = 1; dy = (a.id % 2) ? 0.5 : -0.5; d = Math.hypot(dx, dy); }
        const push = (B.separation - d) / 2;
        a.x -= (dx / d) * push; a.y -= (dy / d) * push;
        b.x += (dx / d) * push; b.y += (dy / d) * push;
        clampToField(a); clampToField(b);
      }
    }

    const alliesLeft = state.units.some((u) => u.alive && u.team === 0);
    const enemiesLeft = state.units.some((u) => u.alive && u.team === 1);
    if (!enemiesLeft) state.result = 'win';
    else if (!alliesLeft) state.result = 'lose';
    else if (state.tick >= B.timeLimitSec * B.tickRate) { state.result = 'lose'; state.timeout = true; }
    return state;
  }

  // 같은 시드가 같은 결과를 내는지 비교할 때 쓰는 요약 문자열.
  function digest(state) {
    return state.tick + '|' + state.result + '|' +
      state.units.map((u) => [u.hp, u.x.toFixed(4), u.y.toFixed(4)].join(',')).join(';');
  }

  return { rollEnemies, create, step, digest };
})();
