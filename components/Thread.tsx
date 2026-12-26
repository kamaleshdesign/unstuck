"use client";
import { useEffect, useRef } from "react";

export type Loop = { id: string; done: boolean };
type Props = {
  loops: Loop[]; busy?: boolean; className?: string;
  /** 0 to 1, how loud the voice is. */
  level?: React.RefObject<number>;
  /** 0 to 1, how far the whole thread is pulled straight. */
  pull?: React.RefObject<number>;
};

/** The Unstuck thread. One knot per unfinished step; finishing a step pulls its knot straight. */
export default function Thread({ loops, busy = false, className, level, pull }: Props) {
  const svg = useRef<SVGSVGElement>(null);
  const now = useRef({ loops, busy });
  const wake = useRef(() => {});
  useEffect(() => { now.current = { loops, busy }; wake.current(); }, [loops, busy]);

  useEffect(() => {
    const el = svg.current!, path = el.querySelector("path")!;
    const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
    const tight = new Map<string, number>(); // How knotted each loop looks now, easing towards its target.
    let voice = 0, tension = 0, frame = 0, W = 0, H = 0;

    const draw = (ms: number) => {
      if (!W) { frame = 0; return; } // Not laid out yet: there is nothing to draw on.
      const { loops, busy } = now.current, count = loops.length || 1, time = still ? 0 : ms / 1000;
      const l = level?.current ?? 0, p = pull?.current ?? 0;
      voice += (l - voice) * 0.25;
      tension += (p - tension) * (still ? 1 : 0.12);
      const active = loops.findIndex((x) => !x.done);
      let moving = busy || voice > 0.004 || l > 0 || Math.abs(p - tension) > 0.002;

      const slot = W / count, size = Math.min(H / 170, 1.35, slot / 330);
      const knots = loops.map((x, i) => {
        const goal = x.done ? 0 : 1, was = tight.get(x.id) ?? 0, k = still ? goal : was + (goal - was) * 0.055;
        tight.set(x.id, k);
        if (Math.abs(goal - k) > 0.003) moving = true;
        // The knot being worked on tugs back and forth.
        return { centre: slot * (i + 0.5), k: k * (1 - tension), tug: busy && i === active ? 0.5 * Math.sin(time * 2.4) : 0, flip: i % 2 ? -1 : 1 };
      });

      let d = "";
      const reach = 150 * size, wide = Math.max(size, 0.3);
      const wind = size < 0.5 ? 11.5 : 18.2; // Fewer loops when there is little room.

      for (let s = 0; s <= W; s += 1.2) {
        let x = s, y = H / 2;
        for (const n of knots) {
          const u = ((s - n.centre) / reach) * n.flip;
          if (Math.abs(u) > 1.6) continue;
          const near = Math.exp(-(Math.abs(u) ** 2.6) * 2.2) * n.k, a = u * wind + n.tug;
          x += n.flip * near * wide * (74 * Math.sin(a) + 36 * Math.sin(a * 0.42 + 1));
          y += near * H * (0.3 * Math.cos(a + 0.3) + 0.17 * Math.sin(a * 0.42));
        }
        y += voice * H * 0.3 * Math.sin(s / 17 - time * 13) * Math.sin((Math.PI * s) / W) ** 2;
        d += `${s ? "L" : "M"}${x.toFixed(1)} ${y.toFixed(1)}`;
      }
      path.setAttribute("d", d);
      frame = moving && !still ? requestAnimationFrame(draw) : 0;
    };
    wake.current = () => { if (!frame) frame = requestAnimationFrame(draw); };

    const size = new ResizeObserver(([e]) => {
      W = e.contentRect.width; H = e.contentRect.height;
      el.setAttribute("viewBox", `0 0 ${W} ${H}`);
      wake.current();
    });
    size.observe(el);
    // Voice and scroll change without a re-render, so check them now and then.
    let lastPull = 0;
    const t = setInterval(() => {
      const p = pull?.current ?? 0;
      if ((level?.current ?? 0) > 0 || p !== lastPull) { lastPull = p; wake.current(); }
    }, 60);
    return () => { cancelAnimationFrame(frame); frame = 0; clearInterval(t); size.disconnect(); };
  }, [level, pull]);

  return <svg ref={svg} className={`thread ${className ?? ""}`} aria-hidden="true"><path /></svg>;
}
