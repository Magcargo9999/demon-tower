// 화면 흐름: 타이틀 → 배치 → 전투 → 결과 → (다음 층 / 다시 등반)
(() => {
  const $ = (id) => document.getElementById(id);
  const params = new URLSearchParams(location.search);
  const fixedSeed = params.has('seed') ? (Number(params.get('seed')) >>> 0) : null;
  const debugOn = params.has('debug');
  const SPEEDS = [1, 2, 3];

  let run = null, selected = -1, hover = null, speedIdx = 0, acc = 0, last = 0;

  function newSeed() {
    return fixedSeed !== null ? fixedSeed : ((Date.now() ^ (performance.now() * 1000)) >>> 0);
  }

  function fitStage() {
    const s = Math.min(innerWidth / 1280, innerHeight / 720);
    $('stage').style.setProperty('--s', s);
  }

  function setTexts() {
    document.querySelectorAll('[data-t]').forEach((el) => (el.textContent = T(el.dataset.t)));
    $('t-name').textContent = META.name;
    $('t-note').textContent = T('title.note', { v: META.version });
    $('ver').textContent = 'v.' + META.version;
  }

  function buildRoster() {
    const ul = $('roster');
    ul.textContent = '';
    run.roster.forEach((u, i) => {
      const role = BALANCE.units[u.type].role;
      const li = document.createElement('li');
      const card = document.createElement('button');
      card.className = 'card';
      card.dataset.idx = i;
      const mark = document.createElement('span');
      mark.className = 'mark ' + role;
      const b = document.createElement('b');
      b.textContent = T('unit.' + u.type + '.mark');
      mark.appendChild(b);
      const name = document.createElement('span');
      name.className = 'name';
      name.textContent = T('unit.' + u.type + '.name');
      const meta = document.createElement('span');
      meta.className = 'meta';
      meta.textContent = T('role.' + role) + ' · ' + T('unit.' + u.type + '.skill');
      const hp = document.createElement('span');
      hp.className = 'hp';
      hp.appendChild(document.createElement('i'));
      card.append(mark, name, meta, hp);
      card.addEventListener('click', () => {
        if (run.phase !== 'deploy') return;
        selected = selected === i ? -1 : i;
        Sound.play('click');
        refresh();
      });
      li.appendChild(card);
      ul.appendChild(li);
    });
  }

  // 단계가 바뀔 때마다 화면 글자와 버튼 상태를 맞춘다.
  function refresh() {
    const deploy = run.phase === 'deploy';
    $('hud-floor').textContent = T('hud.floor', { n: roman(run.floor) });
    $('hud-floor-max').textContent = T('hud.floorMax', { n: roman(BALANCE.run.floors) });
    $('hud-gold').textContent = T('hud.gold', { n: run.gold });
    $('btn-speed').textContent = T('hud.speed', { n: SPEEDS[speedIdx] });
    $('btn-sound').textContent = T(Sound.isOn() ? 'hud.soundOn' : 'hud.soundOff');
    $('hint').textContent = T(deploy ? 'deploy.hint' : 'battle.hint');
    $('btn-fight').textContent = T(deploy ? 'deploy.start' : 'battle.running');
    $('btn-fight').disabled = !deploy;
    $('ver').textContent = T('hud.seed', { v: META.version, seed: run.seed });
    document.querySelectorAll('#roster .card').forEach((card, i) => {
      card.disabled = !deploy;
      card.setAttribute('aria-pressed', String(deploy && i === selected));
      if (deploy) { card.classList.remove('dead'); card.querySelector('.hp i').style.transform = 'scaleX(1)'; }
    });
    if (deploy) $('hud-timer').firstElementChild.style.transform = 'scaleX(1)';

    const res = $('result');
    const ended = run.phase === 'won' || run.phase === 'over' || run.phase === 'clear';
    res.hidden = !ended;
    if (ended) {
      const kind = run.phase === 'won' ? 'win' : run.phase === 'clear' ? 'clear' : 'lose';
      res.className = kind;
      $('result-title').textContent = T('result.' + kind + '.title');
      $('result-body').textContent =
        kind === 'win' ? T('result.win.body', { gold: run.lastGold }) :
        kind === 'clear' ? T('result.clear.body', { n: BALANCE.run.floors }) :
        T(run.battle.timeout ? 'result.timeout.body' : 'result.lose.body', { n: roman(run.floor) });
      $('btn-result').textContent = T('result.' + kind + '.btn');
    }
  }

  function startRun() {
    run = Run.create(newSeed());
    selected = -1;
    acc = 0;
    Render.reset();
    $('title').hidden = true;
    $('game').hidden = false;
    buildRoster();
    refresh();
  }

  function stagePoint(ev) {
    const rect = $('arena').getBoundingClientRect();
    return [(ev.clientX - rect.left) * 1280 / rect.width, (ev.clientY - rect.top) * 720 / rect.height];
  }
  function cellAt(ev) {
    const [sx, sy] = stagePoint(ev);
    const [fx, fy] = Render.toField(sx, sy);
    return [Math.floor(fx), Math.floor(fy)];
  }

  function onArenaClick(ev) {
    if (!run || run.phase !== 'deploy') return;
    const [c, r] = cellAt(ev);
    const at = run.roster.findIndex((u) => u.c === c && u.r === r);
    if (selected < 0) {
      if (at >= 0) { selected = at; Sound.play('click'); }
    } else if (at === selected) {
      selected = -1;
    } else if (Run.moveUnit(run, selected, c, r)) {
      selected = -1;
      Sound.play('click');
    }
    refresh();
  }

  function onBattleTick() {
    const battle = run.battle;
    for (const e of battle.events) {
      if (e.type === 'hit') { Render.addFx(e, battle); Sound.play(e.skill ? 'skill' : 'hit'); }
      else if (e.type === 'death') Sound.play('death');
    }
  }

  function updateBattleHud() {
    const battle = run.battle;
    const limit = BALANCE.battle.timeLimitSec * BALANCE.battle.tickRate;
    $('hud-timer').firstElementChild.style.transform = 'scaleX(' + Math.max(0, 1 - battle.tick / limit) + ')';
    document.querySelectorAll('#roster .card').forEach((card, i) => {
      const u = battle.units[i]; // 아군은 편성 순서대로 먼저 들어간다
      card.querySelector('.hp i').style.transform = 'scaleX(' + (u.hp / u.maxHp) + ')';
      card.classList.toggle('dead', !u.alive);
    });
  }

  function frame(now) {
    const dt = Math.min(0.1, (now - last) / 1000 || 0);
    last = now;
    if (run && run.phase === 'battle') {
      const tickLen = 1 / BALANCE.battle.tickRate;
      acc += dt * SPEEDS[speedIdx] * Debug.speed();
      while (acc >= tickLen && run.phase === 'battle') {
        acc -= tickLen;
        Run.tick(run);
        onBattleTick();
      }
      updateBattleHud();
      if (run.phase !== 'battle') {
        Sound.play(run.phase === 'over' ? 'lose' : 'win');
        refresh();
      }
    }
    Render.draw({ run, selected, hover: run && run.phase === 'deploy' && selected >= 0 ? hover : null, dim: !run }, dt);
    if (debugOn) Debug.update(run);
    requestAnimationFrame(frame);
  }

  function init() {
    setTexts();
    fitStage();
    addEventListener('resize', fitStage);
    Render.init($('arena'));
    if (debugOn) Debug.init($('debug'));

    $('btn-start').addEventListener('click', () => { Sound.play('click'); startRun(); });
    $('btn-fight').addEventListener('click', () => {
      if (Run.startBattle(run)) { selected = -1; acc = 0; Render.reset(); Sound.play('click'); refresh(); }
    });
    $('btn-result').addEventListener('click', () => {
      Sound.play('click');
      if (run.phase === 'won') { Run.nextFloor(run); Render.reset(); refresh(); }
      else startRun();
    });
    $('btn-speed').addEventListener('click', () => { speedIdx = (speedIdx + 1) % SPEEDS.length; refresh(); });
    $('btn-sound').addEventListener('click', () => { Sound.toggle(); refresh(); });
    $('arena').addEventListener('click', onArenaClick);
    $('arena').addEventListener('mousemove', (ev) => {
      const [c, r] = cellAt(ev);
      hover = Run.canPlace(c, r) ? [c, r] : null;
    });

    // 스크린샷 검사와 디버그에서 현재 상태를 읽는 창구
    window.__game = { state: () => run && { phase: run.phase, floor: run.floor, gold: run.gold, seed: run.seed, roster: run.roster.map((u) => [u.c, u.r]) }, cellToStage: (c, r) => Render.toScreen(c + 0.5, r + 0.5) };
    requestAnimationFrame(frame);
  }

  init();
})();
