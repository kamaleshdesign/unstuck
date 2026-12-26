import Thread, { type Loop } from "./Thread";

type Props = {
  listening: boolean; busy: boolean; speaking: boolean; line: string;
  steps: { title: string; done: boolean }[]; showSteps: boolean;
  loops: Loop[]; level: React.RefObject<number>;
};

/** The voice bar, drawn the way the app draws it. It is a picture: nothing here can be pressed. */
export default function VoiceBar({ listening, busy, speaking, line, steps, showSteps, loops, level }: Props) {
  return (
    <div className="vbar" aria-hidden="true">
      <ul className="vsteps" data-on={showSteps}>{steps.map((s) => <li key={s.title} data-done={s.done}>{s.title}</li>)}</ul>
      <div className="vmain">
        <span className="vmic" data-on={listening}>
          <svg viewBox="0 0 24 24"><rect x="9" y="3" width="6" height="11" rx="3" fill="currentColor" /><path d="M5.5 11.5a6.5 6.5 0 0 0 13 0M12 18v3" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" /></svg>
        </span>
        <div className="vmid">
          <Thread className="vthread" loops={loops} busy={busy} level={level} />
          <p className="vline" data-speaking={speaking} data-listening={listening}><span>{line}</span></p>
        </div>
        <span className="vend" data-busy={busy}>{busy ? "Stop" : "Close"}</span>
      </div>
    </div>
  );
}
