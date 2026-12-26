"use client";
import { useCallback, useEffect, useRef, useState } from "react";

const WORD_EVERY = 190;

/**
 * Plays one spoken task. Phase 0 is waiting, 1 is listening, and each time in `times` starts the next
 * phase; the last one is the result. It plays once, when the scene is on top and its voice bar is in view.
 */
export function useScene(words: string[], times: number[], active: boolean) {
  const last = times.length + 1;
  // The result is what shows without JavaScript and with reduced motion.
  const [at, setAt] = useState(last);
  const [said, setSaid] = useState(words.length);
  const [ready, setReady] = useState(false);
  const [seen, setSeen] = useState(false);
  const level = useRef(0);
  const bar = useRef<HTMLDivElement>(null);
  const played = useRef(false);
  const timers = useRef<ReturnType<typeof setTimeout>[]>([]);

  const stop = useCallback(() => { timers.current.forEach(clearTimeout); timers.current = []; level.current = 0; }, []);

  const play = useCallback(() => {
    stop();
    played.current = true;
    setAt(1); setSaid(0);
    const later = (ms: number, fn: () => void) => timers.current.push(setTimeout(fn, ms));
    words.forEach((_, i) => later(200 + i * WORD_EVERY, () => { setSaid(i + 1); level.current = 0.35 + 0.5 * Math.abs(Math.sin(i * 2.1)); }));
    later(times[0] - 100, () => { level.current = 0; });
    times.forEach((ms, i) => later(ms, () => setAt(i + 2)));
  }, [stop, words, times]);

  useEffect(() => {
    setReady(true);
    if (matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    setAt(0); setSaid(0);
    const view = new IntersectionObserver(([e]) => setSeen(e.intersectionRatio >= 0.9), { threshold: [0.9] });
    view.observe(bar.current!);
    return () => { view.disconnect(); stop(); };
  }, [stop]);

  useEffect(() => { if (seen && active && !played.current) play(); }, [seen, active, play]);

  return { words, at, said, ready, last, level, bar, play };
}
