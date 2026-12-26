"use client";
import Scene from "./Scene";
import { useScene } from "./useScene";

const WORDS = "Cut the silences from this clip, add captions and make it vertical.".split(" ");
const TIMES = [2600, 3700, 4600, 5500];
const STEPS = ["Cut the pauses", "Add captions", "Make it vertical"];
/** Where each kept part starts, how long it is, and where it lands once the pauses are gone. In percent. */
const CLIPS = [[6, 12, 0], [27, 9, 12], [44, 14, 21], [67, 8, 35], [83, 12, 43]];
// The words and times the app really shows. The pause count and lengths are from a run on a test clip.
const LINES = [
  "I found 6 pauses. This takes it from 0:22 to 0:12.",
  "Adding captions", "Making it vertical", "Your vertical clip with captions is ready.",
];

export default function Video({ active }: { active: boolean }) {
  const scene = useScene(WORDS, TIMES, active);
  const { at } = scene;
  return (
    <Scene scene={scene} active={active} steps={STEPS} done={Math.max(0, at - 2)} lines={LINES} spoken={[2, 5]}
      summary="Unstuck cuts the pauses out of the clip, adds captions and turns it vertical.">
      <div className="editor" data-cut={at >= 2} data-cap={at >= 3} data-tall={at >= 4}>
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
    </Scene>
  );
}
