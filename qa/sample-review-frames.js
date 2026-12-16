// Optional DevTools Snippet for private loopback review. Read-only, no network or game hooks.
(async () => {
  'use strict';
  if (location.protocol !== 'http:' || location.hostname !== '127.0.0.1' ||
      document.querySelector('#status') || !(document.querySelector('#canvas') instanceof HTMLCanvasElement)) {
    throw new Error('Open the already-running game at the loopback review address first.');
  }
  const warmupMs = 5000, sampleMs = 10000;
  const canvas = document.querySelector('#canvas');
  const dims = () => {
    const r = canvas.getBoundingClientRect();
    return { css: [Math.round(r.width), Math.round(r.height)], pixels: [canvas.width, canvas.height], dpr: devicePixelRatio };
  };
  const readable = () => !document.hidden && document.hasFocus();
  console.info('10-second rAF sample starts in 5 seconds. Focus the game and keep the scene and viewport unchanged.');
  await new Promise(done => setTimeout(done, warmupMs));
  if (!readable()) throw new Error('Game not focused at start. Repeat this sample.');
  const startDims = dims();
  const intervals = await new Promise((resolve, reject) => {
    let first, last, request;
    const values = [];
    const fail = () => {
      clearTimeout(timer);
      cancelAnimationFrame(request);
      reject(new Error('Sample interrupted, resized, or unfocused.'));
    };
    const timer = setTimeout(fail, sampleMs + 5000);
    const next = timestamp => {
      if (!readable() || JSON.stringify(dims()) !== JSON.stringify(startDims)) return fail();
      if (first === undefined) first = timestamp;
      if (last !== undefined && timestamp > last) values.push(timestamp - last);
      last = timestamp;
      if (timestamp - first < sampleMs) request = requestAnimationFrame(next);
      else { clearTimeout(timer); resolve(values); }
    };
    request = requestAnimationFrame(next);
  });
  if (intervals.length < 10) throw new Error('Too few rendered intervals; do not report a percentile.');
  const s = [...intervals].sort((a,b) => a-b);
  const round = n => Number(n.toFixed(1));
  const percentile = q => round(s[Math.ceil(s.length*q)-1]);
  console.table({
    sampledIntervals: s.length, approxRafHz: round(1000 * s.length / s.reduce((a,b) => a+b,0)),
    p50Ms: percentile(.50), p95Ms: percentile(.95), p99Ms: percentile(.99),
    over33ms: s.filter(n => n > 33.3).length,
    css: startDims.css.join('×'), framebuffer: startDims.pixels.join('×'), dpr: startDims.dpr,
  });
  console.info('rAF/display timing only, not GPU render time. Discard mixed-scene samples.');
})();
