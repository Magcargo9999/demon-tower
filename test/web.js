// 웹판 확인. 내보낸 dist/web을 임시 서버로 띄워 브라우저에서 실제로 열리고 시작 버튼이 눌리는지 본다.
// 사용법: node test/web.js  (처음 한 번 npm i playwright && npx playwright install chromium)
const http = require('http');
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const WEB = path.join(__dirname, '..', 'dist', 'web');
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png' };

(async () => {
  const server = http.createServer((req, res) => {
    const file = path.join(WEB, decodeURIComponent(req.url.split('?')[0]).replace(/^\/$/, '/index.html'));
    if (!file.startsWith(WEB) || !fs.existsSync(file)) { res.writeHead(404); return res.end(); }
    res.writeHead(200, { 'Content-Type': TYPES[path.extname(file)] || 'application/octet-stream' });
    fs.createReadStream(file).pipe(res);
  }).listen(0);
  const url = `http://127.0.0.1:${server.address().port}/?seed=7&debug`;
  const problems = [];
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  page.on('console', (m) => { if (m.type() === 'error') problems.push('콘솔 오류: ' + m.text()); });
  page.on('pageerror', (e) => problems.push('실행 오류: ' + e.message));
  await page.goto(url);
  await page.waitForTimeout(12000);
  fs.mkdirSync(path.join(__dirname, 'shots'), { recursive: true });
  await page.screenshot({ path: path.join(__dirname, 'shots', 'web-1-타이틀.png') });
  await page.mouse.click(173, 489); // 등반 시작 버튼
  await page.waitForTimeout(1500);
  await page.screenshot({ path: path.join(__dirname, 'shots', 'web-2-배치.png') });
  await browser.close();
  server.close();
  if (problems.length) { console.log('문제 ' + problems.length + '건\n' + problems.join('\n')); process.exit(1); }
  console.log('웹판: 콘솔 오류 0개. 스크린샷 test/shots/web-*.png');
})();
