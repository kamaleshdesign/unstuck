"use client";
import { useEffect, useRef, useState } from "react";
import { hear } from "@/lib/client";
import { listen } from "@/lib/listen";

type Props = { onSay: (text: string) => void; placeholder: string; label: string; button: string; level?: React.RefObject<number>; onListen?: () => void };

/** One box to speak or type into. */
export default function SayBox({ onSay, placeholder, label, button, level, onListen }: Props) {
  const [text, setText] = useState("");
  const [state, setState] = useState<"ready" | "listening" | "writing">("ready");
  const [note, setNote] = useState("");
  const mic = useRef<AbortController | null>(null);
  const alive = useRef(true);
  useEffect(() => { alive.current = true; return () => { alive.current = false; mic.current?.abort(); }; }, []);

  const send = (t: string) => { if (t.trim()) { setText(""); setNote(""); onSay(t.trim()); } };

  async function talk() {
    if (state === "listening") return mic.current?.abort();
    if (state === "writing") return;
    onListen?.();
    mic.current = new AbortController();
    setNote(""); setState("listening");
    try {
      const blob = await listen({ signal: mic.current.signal, onLevel: (l) => { if (level) level.current = l; } });
      if (!alive.current) return;
      if (!blob) { setNote("I did not hear anything. Try again."); return; }
      setState("writing");
      const said = await hear(blob);
      if (!alive.current) return;
      if (said) send(said); else setNote("I did not catch that. Try again.");
    } catch (e) {
      const name = e instanceof Error ? e.name : "";
      setNote(name === "NotAllowedError" ? "The microphone is blocked. Allow it from the address bar, or type instead."
        : name === "NotFoundError" ? "No microphone found. Type instead." : e instanceof Error ? e.message : "Try again.");
    } finally { if (alive.current) setState("ready"); }
  }

  return (
    <div className="saybox">
      <form onSubmit={(e) => { e.preventDefault(); send(text); }}>
        <button type="button" className="mic" data-on={state === "listening"} onClick={talk} disabled={state === "writing"} aria-label={state === "listening" ? "Finish speaking" : "Speak"}>
          <svg viewBox="0 0 24 24" aria-hidden="true">{state === "listening" ? <rect x="7" y="7" width="10" height="10" rx="2" fill="currentColor" /> : <g fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round"><rect x="9" y="3" width="6" height="11" rx="3" fill="currentColor" stroke="none" /><path d="M5.5 11.5a6.5 6.5 0 0 0 13 0M12 18v3" /></g>}</svg>
        </button>
        <input aria-label={label} value={text} onChange={(e) => setText(e.target.value)} disabled={state !== "ready"}
          placeholder={state === "listening" ? "Listening…" : state === "writing" ? "Writing down what you said…" : placeholder} />
        <button className="pill dark">{button}</button>
      </form>
      <p className="saynote" role="status">{note}</p>
    </div>
  );
}
