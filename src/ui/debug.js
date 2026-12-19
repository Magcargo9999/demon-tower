// 주소 뒤에 ?debug 를 붙이면 뜨는 조정 패널. 한 번에 하나만 바꾸고 다시 해 본다.
const Debug = (() => {
  let speedMult = 1, stateEl = null;
  const SLIDERS = [
    { key: 'debug.speed', min: 0.25, max: 4, step: 0.25, get: () => speedMult, set: (v) => (speedMult = v) },
    { key: 'debug.timeLimit', min: 10, max: 90, step: 5, get: () => BALANCE.battle.timeLimitSec, set: (v) => (BALANCE.battle.timeLimitSec = v) },
    { key: 'debug.enemyScale', min: 0, max: 0.5, step: 0.01, get: () => BALANCE.run.enemyScalePerFloor, set: (v) => (BALANCE.run.enemyScalePerFloor = v) },
    { key: 'debug.variance', min: 0, max: 0.5, step: 0.05, get: () => BALANCE.battle.dmgVariance, set: (v) => (BALANCE.battle.dmgVariance = v) },
  ];
  function init(el) {
    el.hidden = false;
    const h = document.createElement('h3');
    h.textContent = T('debug.title');
    el.appendChild(h);
    for (const s of SLIDERS) {
      const label = document.createElement('label');
      const name = document.createElement('span'), val = document.createElement('span');
      name.textContent = T(s.key);
      val.textContent = s.get();
      label.append(name, val);
      const input = document.createElement('input');
      Object.assign(input, { type: 'range', min: s.min, max: s.max, step: s.step, value: s.get() });
      input.addEventListener('input', () => { s.set(Number(input.value)); val.textContent = input.value; });
      el.append(label, input);
    }
    stateEl = document.createElement('p');
    const note = document.createElement('p');
    note.textContent = T('debug.note');
    el.append(stateEl, note);
  }
  function update(run) {
    if (!stateEl || !run) return;
    stateEl.textContent = T('debug.state', { seed: run.seed, floor: run.floor, tick: run.battle ? run.battle.tick : 0, phase: run.phase });
  }
  return { init, update, speed: () => speedMult };
})();
