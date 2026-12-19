// 화면 문구는 전부 strings.json의 키로 꺼낸다. 대사 시트의 "키" 칸과 같은 값이다.
function T(key, vars) {
  let s = STRINGS[key];
  if (s === undefined) { console.error('문구 키 없음: ' + key); return key; }
  if (vars) for (const k in vars) s = s.split('{' + k + '}').join(vars[k]);
  return s;
}
function roman(n) {
  const table = [[10, 'X'], [9, 'IX'], [5, 'V'], [4, 'IV'], [1, 'I']];
  let out = '';
  for (const [v, sym] of table) while (n >= v) { out += sym; n -= v; }
  return out;
}
