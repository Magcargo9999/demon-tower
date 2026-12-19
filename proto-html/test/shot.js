// 화면 검증. 사용법: node test/shot.js
// 실제 빌드 파일을 브라우저로 열어 끝까지 눌러 보고, 스크린샷을 test/shots/에 남긴다.
// 기준: 콘솔 오류 0개, 글자 넘침 0개. 화면 크기는 1280×720과 960×540 두 가지.
const fs = require('fs');
const path = require('path');
const { pathToFileURL } = require('url');
const { buildPath } = require('./load');
const { chromium } = require('playwright');

const SHOTS = path.join(__dirname, 'shots');
const problems = [];

// 글자가 자기 상자를 넘치는 요소를 찾는다.
async function overflow(page, label) {
  const bad = await page.evaluate(() => {
    const out = [];
    for (const el of document.querySelectorAll('#stage *')) {
      if (!el.offsetParent || !el.textContent.trim() || el.children.length) continue;
      if (getComputedStyle(el).display === 'inline') continue;
      if (el.scrollWidth > el.clientWidth + 1 || el.scrollHeight > el.clientHeight + 1) out.push((el.id || el.className) + ': ' + el.textContent.trim());
    }
    const stage = document.getElementById('stage').getBoundingClientRect();
    for (const el of document.querySelectorAll('#stage button, #stage h1, #stage h2, #stage p, #stage li')) {
      if (!el.offsetParent) continue;
      const r = el.getBoundingClientRect();
      if (r.left < stage.left - 1 || r.right > stage.right + 1 || r.top < stage.top - 1 || r.bottom > stage.bottom + 1) out.push('무대 밖: ' + (el.id || el.className));
    }
    return out;
  });
  for (const b of bad) problems.push(`[${label}] 글자 넘침: ${b}`);
}

async function playThrough(browser, file, size, query, tag) {
  const page = await browser.newPage({ viewport: size });
  page.on('console', (m) => { if (m.type() === 'error') problems.push(`[${tag}] 콘솔 오류: ${m.text()}`); });
  page.on('pageerror', (e) => problems.push(`[${tag}] 실행 오류: ${e.message}`));
  const shot = async (name) => {
    await overflow(page, tag + ' ' + name);
    await page.screenshot({ path: path.join(SHOTS, `${tag}-${name}.png`) });
  };
  const state = () => page.evaluate(() => window.__game.state());
  const clickCell = async (c, r) => {
    const box = await page.locator('#arena').boundingBox();
    const [sx, sy] = await page.evaluate(([c, r]) => window.__game.cellToStage(c, r), [c, r]);
    await page.mouse.click(box.x + sx * box.width / 1280, box.y + sy * box.height / 720);
  };

  await page.goto(pathToFileURL(file).href + query);
  await shot('1-타이틀');

  await page.click('#btn-start');
  let s = await state();
  if (s.phase !== 'deploy') problems.push(`[${tag}] 시작 후 배치 단계가 아님: ${s.phase}`);

  // 첫 유닛을 눌러 고른 뒤 (0,5) 칸으로 옮긴다.
  await clickCell(s.roster[0][0], s.roster[0][1]);
  await page.mouse.move(10, 10);
  await shot('2-배치');
  await clickCell(0, 5);
  s = await state();
  if (s.roster[0][0] !== 0 || s.roster[0][1] !== 5) problems.push(`[${tag}] 눌러서 옮긴 자리가 틀림: ${s.roster[0]}`);

  await page.click('#btn-fight');
  await page.waitForTimeout(2200);
  await shot('3-전투');
  await page.click('#btn-speed');
  await page.click('#btn-speed');

  // 한 판이 끝날 때까지(패배 또는 완주) 계속 진행한다.
  let lastFloor = 0;
  for (let i = 0; i < 12; i++) {
    await page.waitForFunction(() => window.__game.state().phase !== 'battle', null, { timeout: 60000 });
    s = await state();
    if (s.phase === 'won' && !lastFloor) await shot('4-승리');
    lastFloor = s.floor;
    if (s.phase !== 'won') break;
    await page.click('#btn-result');
    await page.click('#btn-fight');
  }
  await page.waitForTimeout(300);
  await shot(s.phase === 'clear' ? '5-완주' : '5-패배');
  if (!['over', 'clear'].includes(s.phase)) problems.push(`[${tag}] 판이 끝나지 않음: ${s.phase}`);

  await page.click('#btn-result');
  s = await state();
  if (s.phase !== 'deploy' || s.floor !== 1) problems.push(`[${tag}] 다시 시작이 1층 배치로 돌아가지 않음`);
  await page.close();
  return lastFloor;
}

(async () => {
  const { file } = buildPath();
  fs.rmSync(SHOTS, { recursive: true, force: true });
  fs.mkdirSync(SHOTS, { recursive: true });
  const browser = await chromium.launch();
  const a = await playThrough(browser, file, { width: 1280, height: 720 }, '?seed=7', '1280');
  const b = await playThrough(browser, file, { width: 960, height: 540 }, '?seed=7&debug', '960-debug');
  if (a !== b) problems.push(`같은 시드인데 끝난 층이 다름: ${a}층, ${b}층`);
  await browser.close();
  console.log(`스크린샷 ${fs.readdirSync(SHOTS).length}장: test/shots/`);
  console.log(`시드 7로 끝난 층: ${a}`);
  if (problems.length) { console.log('문제 ' + problems.length + '건\n' + problems.join('\n')); process.exit(1); }
  console.log('콘솔 오류 0개, 글자 넘침 0개');
})();
