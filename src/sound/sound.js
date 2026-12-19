// 효과음 틀. 지금은 짧은 합성음뿐이고, 나중에 실제 소리 파일로 바꾼다.
const Sound = (() => {
  let ctx = null, on = true;
  const TONES = {
    hit: [220, 0.05, 'square', 0.04],
    skill: [440, 0.14, 'sawtooth', 0.06],
    death: [110, 0.22, 'triangle', 0.08],
    win: [660, 0.35, 'triangle', 0.08],
    lose: [82, 0.5, 'sine', 0.1],
    click: [520, 0.04, 'triangle', 0.04],
  };
  function play(name) {
    if (!on || !TONES[name]) return;
    try {
      ctx = ctx || new (window.AudioContext || window.webkitAudioContext)();
      const [freq, dur, wave, vol] = TONES[name];
      const osc = ctx.createOscillator(), gain = ctx.createGain();
      osc.type = wave;
      osc.frequency.value = freq;
      gain.gain.setValueAtTime(vol, ctx.currentTime);
      gain.gain.exponentialRampToValueAtTime(0.0001, ctx.currentTime + dur);
      osc.connect(gain).connect(ctx.destination);
      osc.start();
      osc.stop(ctx.currentTime + dur);
    } catch (e) { /* 소리를 못 내는 환경이면 조용히 넘어간다 */ }
  }
  return { play, toggle: () => (on = !on), isOn: () => on };
})();
