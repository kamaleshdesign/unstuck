"use client";
import { useEffect, useRef, useState } from "react";
import { run } from "@/lib/agent";
import { demoMoves, firstSteps } from "@/lib/demo";
import { SAMPLES, type Sample } from "@/lib/samples";
import type { Step } from "@/lib/types";
import { useStart } from "./Hero";
import { Icon, Ornament } from "./Art";
import Steps from "./Steps";

/** A scripted run of the real desk on the landing page. */
export default function Stage() {
  const start = useStart();
  const [id, setId] = useState<Sample["id"]>("reply");
  const [round, setRound] = useState(0); // 0 until the stage is on screen.
  const [steps, setSteps] = useState<Step[]>(firstSteps("reply"));
  const [busy, setBusy] = useState(false);
  const [end, setEnd] = useState("");
  const box = useRef<HTMLDivElement>(null);
  const frame = useRef<HTMLIFrameElement>(null);
  const job = useRef<AbortController | null>(null);

  useEffect(() => {
    const seen = new IntersectionObserver(([e]) => { if (e.isIntersecting) { setRound((n) => n || 1); seen.disconnect(); } }, { threshold: 0.35 });
    seen.observe(box.current!);
    return () => { seen.disconnect(); job.current?.abort(); };
  }, []);

  function show(next: Sample["id"]) {
    job.current?.abort();
    setId(next); setSteps(firstSteps(next)); setEnd(""); setBusy(false); setRound((n) => n + 1);
  }

  async function play() {
    const mine = (job.current = new AbortController());
    for (let i = 0; i < 50 && !frame.current?.contentWindow?.unstuck; i++) await new Promise((r) => setTimeout(r, 100));
    if (mine.signal.aborted) return;
    setBusy(true);
    try {
      const text = await run({
        goal: "demo", signal: mine.signal, next: demoMoves(id), desk: () => frame.current!.contentWindow!.unstuck!,
        ui: { steps: setSteps, status() {}, ask: async () => "", approve: async () => false },
      });
      setEnd(text);
    } catch (e) { if (!mine.signal.aborted) console.error(e); }
    if (job.current === mine) setBusy(false);
  }

  const sample = SAMPLES.find((s) => s.id === id)!;
  return (
    <div className="stage" ref={box}>
      <div className="stagepick" role="group" aria-label="Choose an example">
        {SAMPLES.map((s) => <button key={s.id} aria-pressed={s.id === id} onClick={() => show(s.id)}><Icon name={s.id} />{s.short}</button>)}
      </div>
      <div className="stagein"><Ornament />
      <p className="stagesaid">“{sample.task}”</p>
      <Steps steps={steps} busy={busy} finished={!!end} />
      <div className="stagedesk">{round > 0 && <iframe key={round} ref={frame} src={`/desk?demo=${id}`} title={`Example: ${sample.short}`} onLoad={play} tabIndex={-1} />}</div>
      <div className="stageend"><p role="status">{end || "A scripted example on the real desk"}</p>
        <button className="pill light" onClick={() => start(sample.task, sample.desk)}>Run it with Sarvam</button></div></div>
    </div>
  );
}
