// 시드 난수. 게임 규칙에서 쓰는 난수는 전부 여기서만 만든다(Math.random 금지).
const Rng = (() => {
  // 두 정수를 섞어 새 시드를 만든다(층마다 다른 시드를 뽑을 때 쓴다).
  function mix(a, b) {
    let h = ((a >>> 0) ^ 0x9e3779b9) >>> 0;
    h = Math.imul(h ^ (b >>> 0), 0x85ebca6b) >>> 0;
    h ^= h >>> 13;
    h = Math.imul(h, 0xc2b2ae35) >>> 0;
    h ^= h >>> 16;
    return h >>> 0;
  }
  function make(seed) {
    let s = (seed >>> 0) || 1;
    function next() { // mulberry32
      s = (s + 0x6d2b79f5) >>> 0;
      let t = s;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    }
    return {
      next,
      int: (n) => Math.floor(next() * n),
      range: (a, b) => a + next() * (b - a),
    };
  }
  return { make, mix };
})();
