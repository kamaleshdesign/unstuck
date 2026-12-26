"use client";
import { useCallback, useEffect, useRef, useState } from "react";
import VoiceBar from "../VoiceBar";

const WORDS = "Cut the silences from this clip, add captions and make it vertical.".split(" ");
const STEPS = ["Cut the pauses", "Add captions", "Make it vertical"];
/** Where each kept part starts, how long it is, and where it lands once the pauses are gone. In percent. */
const CLIPS = [[6, 12, 0], [27, 9, 12], [44, 14, 21], [67, 8, 35], [83, 12, 43]];
/** 0 waiting, 1 listening, 2 cutting, 3 captions, 4 vertical, 5 done. Times in milliseconds. */
const TIMES = [[2600, 2], [3700, 3], [4600, 4], [5500, 5]];
const WORD_EVERY = 190;
// The words and times the app really shows. The pause count and lengths are from a run on a test clip.
const LINES = [
  "Say “Hey Unstuck”", "",
  "I found 6 pauses. This takes it from 0:22 to 0:12.",
  "Adding captions", "Making it vertical", "Your vertical clip with captions is ready.",
];

export default function Video() {
  // The finished picture is what shows without JavaScript and with reduced motion.
  const [at, setAt] = useState(5);
  const [said, setSaid] = useState(WORDS.length);
  const [ready, setReady] = useState(false);
  const level = useRef(0);
  const bar = useRef<HTMLDivElement>(null);
  const timers = useRef<ReturnType<typeof setTimeout>[]>([]);

  const stop = useCallback(() => { timers.current.forEach(clearTimeout); timers.current = []; level.current = 0; }, []);

  const play = useCallback(() => {
    stop();
    setAt(1); setSaid(0);
    const later = (ms: number, fn: () => void) => timers.current.push(setTimeout(fn, ms));
    WORDS.forEach((_, i) => later(200 + i * WORD_EVERY, () => { setSaid(i + 1); level.current = 0.35 + 0.5 * Math.abs(Math.sin(i * 2.1)); }));
    later(TIMES[0][0] - 100, () => { level.current = 0; });
    TIMES.forEach(([ms, next]) => later(ms, () => setAt(next)));
  }, [stop]);

  useEffect(() => {
    const motion = matchMedia("(prefers-reduced-motion: reduce)");
    setReady(true);
    if (motion.matches) return;
    setAt(0); setSaid(0);
    const view = new IntersectionObserver(([e]) => {
      // Wait for the voice bar: the whole scene is on screen by then.
      if (e.intersectionRatio >= 0.9) { view.disconnect(); play(); }
    }, { threshold: [0.9] });
    view.observe(bar.current!);
    return () => { view.disconnect(); stop(); };
  }, [play, stop]);

  const done = [at >= 3, at >= 4, at >= 5];
  return (
    <figure className="scene" data-at={at} data-ready={ready} data-cut={at >= 2} data-cap={at >= 3} data-tall={at >= 4}>
      <div className="mac">
        <div className="macmenu" aria-hidden="true"><b>Unstuck</b><i /><i /><i /></div>
        <p className="spoken"><span className="sr">You say: </span>{WORDS.map((w, i) => <span key={i} data-on={i < said}>{i === 0 && "“"}{w}{i < WORDS.length - 1 ? " " : "”"}</span>)}</p>
        <div className="editor" aria-hidden="true">
          <div className="edbar"><span>Test clip</span><time>{at >= 2 ? "0:12" : "0:22"}</time></div>
          <div className="edview">
            <svg viewBox="0 0 320 180" preserveAspectRatio="xMidYMid slice">
              <defs><linearGradient id="room" x1="0" y1="0" x2="1" y2="1"><stop stopColor="#f7b184" /><stop offset="1" stopColor="#8e9df0" /></linearGradient></defs>
              <rect width="320" height="180" fill="url(#room)" />
              <circle cx="62" cy="48" r="30" fill="#ffe3c4" opacity=".7" /><rect x="228" y="34" width="54" height="72" rx="6" fill="#fff" opacity=".35" />
              <path d="M112 180c0-42 20-62 48-62s48 20 48 62Z" fill="#2a2ca3" /><circle cx="160" cy="86" r="27" fill="#5a3a35" /><path d="M134 84c2-24 16-31 28-31s24 9 25 30c-14-3-27-10-33-18-3 9-10 16-20 19Z" fill="#1d1d2f" />
            </svg>
            <i className="side left" /><i className="side right" />
            <p className="caption"><span>here’s the plan</span></p>
          </div>
          <div className="timeline">
            {CLIPS.map(([start, width, end]) => (
              <span key={start} className="clip" style={{ left: `${start}%`, width: `${width}%`, "--move": end - start } as React.CSSProperties}>
                <i className="pic" /><i className="cap" /><i className="wave" />
              </span>
            ))}
          </div>
        </div>
        <div className="vdock" ref={bar}><VoiceBar
          listening={at === 1} busy={at >= 2 && at <= 4} speaking={at === 2 || at === 5}
          line={at === 1 ? WORDS.slice(0, said).join(" ") || "Listening" : LINES[at]}
          steps={STEPS.map((title, i) => ({ title, done: done[i] }))} showSteps={at >= 2}
          loops={STEPS.map((title, i) => ({ id: title, done: done[i] }))} level={level}
        /></div>
      </div>
      <figcaption className="sr">Unstuck cuts the pauses out of the clip, adds captions and turns it vertical.</figcaption>
      <button type="button" className="pill light again" onClick={play}>Play again</button>
    </figure>
  );
}
