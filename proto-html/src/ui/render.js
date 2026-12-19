// 쿼터뷰 전장 그리기. 지금은 도형과 글자뿐이고, 그림은 재미 확인 뒤에 얹는다.
const Render = (() => {
  const TW = 96, TH = 48, OX = 496, OY = 122; // 타일 크기와 전장 원점(무대 좌표)
  const BODY = 24;                             // 유닛 몸통 중심의 높이
  let ctx = null;
  const C = {};
  const drawn = new Map(); // 유닛 id → 화면용으로 부드럽게 따라가는 좌표
  const fx = [];

  function init(canvas) {
    ctx = canvas.getContext('2d');
    const cs = getComputedStyle(document.documentElement);
    for (const k of ['ink', 'ink-2', 'stone', 'stone-2', 'bone', 'bone-dim', 'gold', 'gold-bright', 'blood', 'blood-bright']) {
      C[k] = cs.getPropertyValue('--' + k).trim();
    }
    C.fontTitle = cs.getPropertyValue('--font-title').trim();
    C.fontBody = cs.getPropertyValue('--font-body').trim();
  }

  function toScreen(x, y) { return [OX + (x - y) * TW / 2, OY + (x + y) * TH / 2]; }
  function toField(sx, sy) {
    const a = (sx - OX) / (TW / 2), b = (sy - OY) / (TH / 2);
    return [(a + b) / 2, (b - a) / 2];
  }

  function poly(points) {
    ctx.beginPath();
    points.forEach(([x, y], i) => (i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)));
    ctx.closePath();
  }

  function drawField(deployOn, hover) {
    const B = BALANCE.battle;
    const W = B.fieldW, H = B.fieldH, D = 16;
    // 바닥 판의 옆면
    const [lx, ly] = toScreen(0, H), [bx, by] = toScreen(W, H), [rx, ry] = toScreen(W, 0);
    ctx.fillStyle = C['ink'];
    poly([[lx, ly], [bx, by], [rx, ry], [rx, ry + D], [bx, by + D], [lx, ly + D]]);
    ctx.fill();
    ctx.strokeStyle = C['stone-2'];
    ctx.lineWidth = 1;
    ctx.stroke();

    for (let c = 0; c < W; c++) {
      for (let r = 0; r < H; r++) {
        poly([toScreen(c, r), toScreen(c + 1, r), toScreen(c + 1, r + 1), toScreen(c, r + 1)]);
        ctx.fillStyle = (c + r) % 2 ? C['stone'] : C['stone-2'];
        ctx.globalAlpha = (c + r) % 2 ? 1 : 0.72;
        ctx.fill();
        ctx.globalAlpha = 1;
        const mine = c < B.deployCols, theirs = c >= W - B.deployCols;
        if (deployOn && mine) {
          ctx.fillStyle = C['gold'];
          ctx.globalAlpha = hover && hover[0] === c && hover[1] === r ? 0.42 : 0.13;
          ctx.fill();
          ctx.globalAlpha = 1;
        } else if (deployOn && theirs) {
          ctx.fillStyle = C['blood'];
          ctx.globalAlpha = 0.1;
          ctx.fill();
          ctx.globalAlpha = 1;
        }
        ctx.strokeStyle = C['ink'];
        ctx.lineWidth = 1;
        ctx.stroke();
      }
    }
    // 바깥 테두리
    poly([toScreen(0, 0), toScreen(W, 0), toScreen(W, H), toScreen(0, H)]);
    ctx.strokeStyle = C['gold'];
    ctx.globalAlpha = 0.55;
    ctx.lineWidth = 1.5;
    ctx.stroke();
    ctx.globalAlpha = 1;
  }

  // 역할은 형태로, 편은 색으로 구분한다: 근거리=네모, 중거리=마름모, 원거리=동그라미.
  function drawUnit(type, team, x, y, hpFrac, gaugeFrac, opts) {
    const role = BALANCE.units[type].role;
    const [sx, sy] = toScreen(x, y);
    const cy = sy - BODY;
    const ally = team === 0;
    ctx.globalAlpha = opts.alpha;

    ctx.fillStyle = 'rgba(0,0,0,0.45)';
    ctx.beginPath();
    ctx.ellipse(sx, sy, 20, 9, 0, 0, Math.PI * 2);
    ctx.fill();

    if (opts.selected) {
      ctx.strokeStyle = C['gold-bright'];
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.ellipse(sx, sy, 27, 13, 0, 0, Math.PI * 2);
      ctx.stroke();
    }

    ctx.beginPath();
    if (role === 'melee') ctx.roundRect(sx - 17, cy - 17, 34, 34, 6);
    else if (role === 'mid') { ctx.moveTo(sx, cy - 21); ctx.lineTo(sx + 21, cy); ctx.lineTo(sx, cy + 21); ctx.lineTo(sx - 21, cy); ctx.closePath(); }
    else ctx.arc(sx, cy, 18, 0, Math.PI * 2);
    ctx.fillStyle = opts.flash ? '#fff' : (ally ? C['bone'] : C['blood']);
    ctx.fill();
    ctx.lineWidth = 2.5;
    ctx.strokeStyle = ally ? C['gold'] : C['blood-bright'];
    ctx.stroke();

    ctx.fillStyle = ally ? C['ink'] : C['bone'];
    ctx.font = '700 17px ' + C.fontTitle;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(T('unit.' + type + '.mark'), sx, cy + 1);

    if (hpFrac !== null) {
      const w = 44, bx = sx - w / 2, by = cy - 34;
      ctx.fillStyle = C['ink'];
      ctx.fillRect(bx - 1, by - 1, w + 2, 8);
      ctx.fillStyle = ally ? C['gold'] : C['blood-bright'];
      ctx.fillRect(bx, by, w * Math.max(0, hpFrac), 4);
      ctx.fillStyle = C['gold-bright'];
      ctx.fillRect(bx, by + 5, w * Math.min(1, gaugeFrac), 1.5);
    }
    ctx.globalAlpha = 1;
  }

  function addFx(e, battle) {
    const from = battle.units[e.from], to = battle.units[e.to];
    const a = drawn.get(from.id) || from, b = drawn.get(to.id) || to;
    const [x1, y1] = toScreen(a.x, a.y), [x2, y2] = toScreen(b.x, b.y);
    const color = from.team === 0 ? C['gold-bright'] : C['blood-bright'];
    if (from.range > 1.5) fx.push({ kind: 'line', x1, y1: y1 - BODY, x2, y2: y2 - BODY, t: 0, life: e.skill ? 0.22 : 0.12, color, w: e.skill ? 4 : 2 });
    fx.push({ kind: 'ring', x: x2, y: y2 - BODY, t: 0, life: e.skill ? 0.3 : 0.16, r: e.skill ? 34 : 18, color });
    fx.push({ kind: 'num', x: x2, y: y2 - BODY - 30, t: 0, life: 0.6, text: String(e.dmg), color: to.team === 0 ? C['blood-bright'] : C['bone'], big: e.skill });
    if (e.skill) fx.push({ kind: 'num', x: x1, y: y1 - BODY - 46, t: 0, life: 0.7, text: T('unit.' + from.type + '.skill'), color, big: false });
    const d = drawn.get(to.id);
    if (d) d.flash = 0.08;
  }

  function drawFx(dt) {
    for (let i = fx.length - 1; i >= 0; i--) {
      const f = fx[i];
      f.t += dt;
      const k = f.t / f.life;
      if (k >= 1) { fx.splice(i, 1); continue; }
      ctx.globalAlpha = 1 - k;
      if (f.kind === 'line') {
        ctx.strokeStyle = f.color; ctx.lineWidth = f.w;
        ctx.beginPath(); ctx.moveTo(f.x1, f.y1); ctx.lineTo(f.x2, f.y2); ctx.stroke();
      } else if (f.kind === 'ring') {
        ctx.strokeStyle = f.color; ctx.lineWidth = 3 * (1 - k) + 1;
        ctx.beginPath(); ctx.arc(f.x, f.y, f.r * (0.4 + 0.6 * k), 0, Math.PI * 2); ctx.stroke();
      } else {
        ctx.fillStyle = f.color;
        ctx.font = '700 ' + (f.big ? 22 : 15) + 'px ' + C.fontBody;
        ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
        ctx.fillText(f.text, f.x, f.y - 22 * k);
      }
    }
    ctx.globalAlpha = 1;
  }

  // view: { run, selected, hover, dim }
  function draw(view, dt) {
    ctx.clearRect(0, 0, 1280, 720);
    const run = view.run;
    const deployOn = !!run && run.phase === 'deploy';
    ctx.globalAlpha = view.dim ? 0.5 : 1;
    drawField(deployOn, view.hover);
    ctx.globalAlpha = 1;
    if (!run) return;

    const list = [];
    if (run.battle) {
      for (const u of run.battle.units) {
        let d = drawn.get(u.id);
        if (!d) { d = { x: u.x, y: u.y, fade: 1, flash: 0 }; drawn.set(u.id, d); }
        const k = Math.min(1, dt * 16);
        d.x += (u.x - d.x) * k;
        d.y += (u.y - d.y) * k;
        if (!u.alive) d.fade = Math.max(0, d.fade - dt * 3);
        if (d.flash > 0) d.flash -= dt;
        if (d.fade <= 0) continue;
        list.push({ type: u.type, team: u.team, x: d.x, y: d.y, hp: u.hp / u.maxHp, gauge: u.gauge / u.gaugeMax, alpha: d.fade, flash: d.flash > 0, selected: false });
      }
    } else {
      run.roster.forEach((u, i) => list.push({ type: u.type, team: 0, x: u.c + 0.5, y: u.r + 0.5, hp: null, gauge: 0, alpha: 1, flash: false, selected: i === view.selected }));
      for (const u of run.enemies) list.push({ type: u.type, team: 1, x: u.x, y: u.y, hp: null, gauge: 0, alpha: 0.85, flash: false, selected: false });
    }
    list.sort((a, b) => (a.x + a.y) - (b.x + b.y));
    for (const u of list) drawUnit(u.type, u.team, u.x, u.y, u.hp, u.gauge, u);
    drawFx(dt);
  }

  function reset() { drawn.clear(); fx.length = 0; }

  return { init, draw, toField, toScreen, addFx, reset };
})();
