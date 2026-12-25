// The line in the panel: a knot when you are stuck, straight when you are done.
export function createLine(path) {
  const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
  let target = 0, shown = 0, level = 0, shownLevel = 0, busy = false, frame = 0;
  const W = 320, H = 150, N = 220;
  function draw(ms) {
    shown += (target - shown) * (still ? 1 : 0.07);
    shownLevel += (level - shownLevel) * 0.25;
    const knot = (1 - shown) ** 1.4, time = still ? 0 : ms / 1000;
    let d = "";
    for (let i = 0; i <= N; i++) {
      const t = i / N, mid = Math.sin(Math.PI * t) ** 1.5;
      const a = t * Math.PI * 2;
      const drift = busy ? time * 0.7 : 0;
      const x = 12 + (W - 24) * t + mid * knot * (74 * Math.sin(a * 4 + drift) + 30 * Math.sin(a * 7 + 1));
      const y = H / 2 + mid * (knot * (44 * Math.cos(a * 5 + 0.6 + drift) + 20 * Math.sin(a * 9 + 2)) + shownLevel * 34 * Math.sin(a * 11 - time * 14));
      d += `${i ? "L" : "M"}${x.toFixed(1)} ${y.toFixed(1)}`;
    }
    path.setAttribute("d", d);
    const moving = Math.abs(target - shown) > 0.002 || shownLevel > 0.005 || level > 0 || busy;
    frame = moving && !still ? requestAnimationFrame(draw) : 0;
  }
  const wake = () => { if (!frame) frame = requestAnimationFrame(draw); };
  wake();
  return {
    set progress(p) { target = Math.max(0, Math.min(1, p)); wake(); },
    set level(l) { level = l; wake(); },
    set busy(b) { busy = b; wake(); },
  };
}
