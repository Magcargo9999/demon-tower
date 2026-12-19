// 빌드된 HTML에서 규칙 코드(LOGIC 구간)만 떼어 실행한다. 테스트와 봇은 실제 게임 코드를 그대로 돌린다.
const fs = require('fs');
const path = require('path');
const vm = require('vm');

const ROOT = path.resolve(__dirname, '..');

function buildPath() {
  const meta = JSON.parse(fs.readFileSync(path.join(ROOT, 'src/data/meta.json'), 'utf8'));
  return { meta, file: path.join(ROOT, 'dist', `${meta.name} v.${meta.version}.html`) };
}

function loadGame() {
  const { meta, file } = buildPath();
  const html = fs.readFileSync(file, 'utf8');
  const m = html.match(/\/\*<LOGIC>\*\/([\s\S]*?)\/\*<\/LOGIC>\*\//);
  if (!m) throw new Error('빌드 파일에 LOGIC 구간이 없습니다.');
  const code =
    'Math.random = () => { throw new Error("규칙 코드에서 Math.random을 썼습니다. Rng를 쓰세요."); };\n' +
    m[1] + '\n;({ META, BALANCE, Rng, Battle, Run });';
  const game = vm.runInNewContext(code, {}, { filename: 'LOGIC' });
  return { ...game, html, meta, file, logicSource: m[1] };
}

module.exports = { ROOT, buildPath, loadGame };
