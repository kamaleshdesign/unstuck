"use client";
import { createContext, useContext, useEffect } from "react";
import VoiceBar from "../VoiceBar";
import type { useScene } from "./useScene";

/** Lets the Mac know when the sentence on screen has been carried out. */
export const Finished = createContext<() => void>(() => {});

type Props = {
  scene: ReturnType<typeof useScene>; active: boolean;
  steps: string[];
  /** How many steps are finished. */
  done: number;
  /** What the voice bar says from phase 2 on, one line for each phase. */
  lines: string[];
  /** Phases in which Unstuck is talking, not just working. */
  spoken: number[];
  /** What happened, for people who cannot see the picture. */
  summary: string;
  children: React.ReactNode;
};

/** One sentence said to the drawn Mac, and what the Mac does with it. */
export default function Scene({ scene, active, steps, done, lines, spoken, summary, children }: Props) {
  const { words, at, said, ready, last, level, bar } = scene;
  const finished = useContext(Finished);
  useEffect(() => { if (ready && active && at === last) finished(); }, [ready, active, at, last, finished]);
  return (
    <figure className="scene" data-at={at} data-ready={ready} data-active={active}>
      <div className="mac">
        <div className="macmenu" aria-hidden="true"><b>Unstuck</b><i /><i /><i /></div>
        <p className="spoken"><span className="sr">You say: </span>{words.map((w, i) => <span key={i} data-on={i < said}>{i === 0 && "“"}{w}{i < words.length - 1 ? " " : "”"}</span>)}</p>
        <div className="macdesk" aria-hidden="true">{children}</div>
        <div className="vdock" ref={bar}>
          <VoiceBar
            listening={at === 1} busy={at >= 2 && at < last} speaking={spoken.includes(at)}
            line={at === 0 ? "Say “Hey Unstuck”" : at === 1 ? words.slice(0, said).join(" ") || "Listening" : lines[at - 2]}
            steps={steps.map((title, i) => ({ title, done: i < done }))} showSteps={at >= 2}
            loops={steps.map((title, i) => ({ id: title, done: i < done }))} level={level}
          />
        </div>
      </div>
      <figcaption className="sr">{summary}</figcaption>
    </figure>
  );
}
