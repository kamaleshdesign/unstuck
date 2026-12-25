import type { Step } from "@/lib/types";
import Thread from "./Thread";

const IDLE = [{ id: "idle", done: false }];

/** The thread with each step's name under its knot. */
export default function Steps({ steps, busy, finished, level }: { steps: Step[]; busy: boolean; finished: boolean; level?: React.RefObject<number> }) {
  const current = steps.findIndex((s) => !s.done);
  return (
    <div className="steps">
      <Thread busy={busy} level={level} loops={steps.length ? steps.map((s) => ({ id: s.title, done: s.done })) : finished ? [{ id: "idle", done: true }] : IDLE} />
      {steps.length > 0 && <ol style={{ gridTemplateColumns: `repeat(${steps.length}, minmax(0, 1fr))` }}>
        {steps.map((s, i) => <li key={s.title} data-now={i === current || (current < 0 && i === steps.length - 1)} data-done={s.done}>{s.title}{s.done && <span className="sr">, done</span>}</li>)}
      </ol>}
    </div>
  );
}
