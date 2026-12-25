"use client";
import { useCallback, useEffect, useRef, useState } from "react";
import { run, type Approval } from "@/lib/agent";
import { nextMove, ownKey, say, askComputer } from "@/lib/client";
import { isNo, isYes } from "@/lib/safety";
import { DESK_KEY, emptyDesk, SAMPLES, START_KEY, type Sample } from "@/lib/samples";
import type { Step } from "@/lib/types";
import { Icon } from "./Art";
import SayBox from "./SayBox";
import Steps from "./Steps";

type View = "idle" | "working" | "ask" | "approve" | "done" | "stopped" | "failed";

export default function Workspace() {
  const [view, setView] = useState<View>("idle");
  const [title, setTitle] = useState("What are you putting off?");
  const [status, setStatus] = useState("");
  const [steps, setSteps] = useState<Step[]>([]);
  const [approval, setApproval] = useState<Approval | null>(null);
  const [voice, setVoice] = useState(true);
  const [deskId, setDeskId] = useState(0); // 0 until this browser's saved desk is ready to load.
  const frame = useRef<HTMLIFrameElement>(null);
  const task = useRef<AbortController | null>(null);
  const answer = useRef<((t: string) => void) | null>(null);
  const player = useRef<HTMLAudioElement | null>(null);
  const speaking = useRef(0);
  const voiceOn = useRef(true);
  const level = useRef(0);
  const pending = useRef<string | null>(null);

  const hush = () => { speaking.current++; player.current?.pause(); };
  const speak = async (text: string) => {
    hush();
    if (!voiceOn.current) return;
    const mine = speaking.current;
    try {
      const url = URL.createObjectURL(await say(text));
      if (mine !== speaking.current) return;
      player.current ??= new Audio();
      player.current.src = url;
      player.current.onended = () => URL.revokeObjectURL(url);
      await player.current.play();
    } catch (e) { console.warn("voice", e); } // The words are on screen, so silence is not a failure.
  };

  const start = useCallback(async (goal: string) => {
    if (task.current) return;
    const mine = (task.current = new AbortController());
    const signal = mine.signal, began = Date.now();
    const desk = () => { const c = frame.current?.contentWindow?.unstuck; if (!c) throw new Error("The desk did not load. Refresh the page."); return c; };
    const waitFor = () => new Promise<string>((resolve, reject) => {
      const stopped = () => { answer.current = null; reject(signal.reason); };
      signal.addEventListener("abort", stopped, { once: true });
      answer.current = (t) => { signal.removeEventListener("abort", stopped); answer.current = null; hush(); resolve(t); };
    });
    const work = (s = "") => { setApproval(null); setView("working"); setTitle("Working on it"); setStatus(s); };

    setSteps([]); work(goal); void speak("On it.");
    try {
      const text = await run({
        goal, desk, signal, next: nextMove, computer: askComputer,
        ui: {
          steps: setSteps, status: setStatus,
          async ask(q) { setView("ask"); setTitle(q); setStatus(""); void speak(q); const a = await waitFor(); work(); return a; },
          async approve(a) {
            setApproval(a); setView("approve"); setTitle("Shall I do this?"); setStatus("");
            void speak(`${a.label.replace(/[“”]/g, "")}. Shall I go ahead?`);
            for (;;) {
              const t = await waitFor();
              if (isYes(t) || isNo(t)) { work(); return isYes(t); }
              setStatus(`I heard “${t}”. Please say yes or no.`);
            }
          },
        },
      });
      const s = Math.max(1, Math.round((Date.now() - began) / 1000));
      const took = s < 60 ? `${s} second${s === 1 ? "" : "s"}` : `${Math.floor(s / 60)} min ${s % 60} s`;
      setSteps((x) => x.map((y) => ({ ...y, done: true })));
      setView("done"); setTitle("You are unstuck"); setStatus(`${/[.!?]$/.test(text) ? text : `${text}.`} That took ${took}.`);
      void speak(text);
    } catch (e) {
      if (signal.aborted) { setView("stopped"); setTitle("Stopped"); setStatus("What is on the desk is yours to edit."); }
      else { console.error(e); setView("failed"); setTitle("I got stuck"); setStatus(e instanceof Error ? e.message : "Try again."); }
    }
    setApproval(null);
    task.current = null;
  }, []);

  const stop = () => { hush(); task.current?.abort(); };

  /** Puts new content on the desk, then reloads it. The task starts once the desk is ready. */
  const load = useCallback((goal: string, desk?: Sample["desk"]) => {
    if (desk) localStorage.setItem(DESK_KEY, JSON.stringify({ ...emptyDesk(), ...desk }));
    pending.current = goal;
    setDeskId((n) => n + 1);
  }, []);

  useEffect(() => {
    voiceOn.current = localStorage.getItem("unstuck-quiet") !== "1";
    setVoice(voiceOn.current);
    const saved = sessionStorage.getItem(START_KEY);
    sessionStorage.removeItem(START_KEY);
    const s = saved ? JSON.parse(saved) : null;
    if (s?.task) load(s.task, s.desk); else setDeskId((n) => n || 1);
    const esc = (e: KeyboardEvent) => { if (e.key === "Escape" && task.current) stop(); };
    addEventListener("keydown", esc);
    return () => { removeEventListener("keydown", esc); stop(); };
  }, [load]);

  // Reminders set through the computer helper. They wait until the current task is over.
  useEffect(() => {
    let timer: ReturnType<typeof setTimeout>, over = false;
    const check = async () => {
      if (!task.current) {
        const r = await fetch("/api/computer").then((x) => x.json()).catch(() => null);
        if (over || r?.on === false) return;
        if (r?.due?.length && !task.current) { const text = r.due.join(". "); setView("idle"); setSteps([]); setTitle(text); setStatus("Want to start on it now? Say the task."); void speak(text); }
      }
      timer = setTimeout(check, 10_000);
    };
    void check();
    return () => { over = true; clearTimeout(timer); };
  }, []);

  async function deskReady() {
    for (let i = 0; i < 50 && !frame.current?.contentWindow?.unstuck; i++) await new Promise((r) => setTimeout(r, 100));
    const goal = pending.current;
    pending.current = null;
    if (goal) void start(goal);
  }

  const running = view === "working" || view === "ask" || view === "approve";
  const idle = !running && view !== "done";
  return (
    <div className="work">
      <header className="bar">
        <a className="logo" href="/">Unstuck</a>
        <Steps steps={steps} busy={view === "working"} finished={view === "done"} level={level} />
        <div className="barend">
          <button className="textbtn" aria-pressed={voice} onClick={() => { voiceOn.current = !voice; setVoice(!voice); localStorage.setItem("unstuck-quiet", voice ? "1" : "0"); hush(); }}>{voice ? "Voice on" : "Voice off"}</button>
          <KeySettings />
        </div>
      </header>
      <main className="frame">{deskId > 0 && <iframe key={deskId} ref={frame} src="/desk" title="Your desk" onLoad={deskReady} />}</main>
      <div className="dockwrap">
        {approval && <div className="ask">
          <h2>{approval.label}</h2><p>{approval.why}</p>
          {approval.content.length > 0 && <dl tabIndex={0} aria-label="What will be shared">{approval.content.map((f, i) => <div key={i}><dt>{f.name}</dt><dd>{f.value}</dd></div>)}</dl>}
          <div className="askbtns"><button className="pill dark" onClick={() => answer.current?.("yes")}>Yes, do it</button><button className="pill light" onClick={() => answer.current?.("no")}>No</button></div>
        </div>}
        <section className="dock" aria-label="Talk to Unstuck" data-view={view}>
          <div className="now">
            <div><h1 aria-live="polite">{title}</h1><p aria-live="polite">{status}</p></div>
            {running && <button className="pill stop" onClick={stop}>Stop</button>}
          </div>
          {idle && <p className="samples"><span>Watch an example</span>{SAMPLES.map((s) => <button key={s.id} onClick={() => load(s.task, s.desk)}><Icon name={s.id} />{s.short}</button>)}</p>}
          {view !== "working" && <SayBox key={running ? "answer" : "task"} level={level} onListen={hush}
            onSay={(t) => { if (answer.current) answer.current(t); else void start(t); }}
            label={running ? "Your answer" : "Your task"} placeholder={running ? "Your answer" : "Say or type a task"} button={running ? "Answer" : "Start"} />}
          
        </section>
      </div>
    </div>
  );
}

function KeySettings() {
  const dialog = useRef<HTMLDialogElement>(null);
  const [key, setKey] = useState("");
  return <>
    <button className="textbtn" onClick={() => { setKey(ownKey.get()); dialog.current?.showModal(); }}>Settings</button>
    <dialog ref={dialog} className="dialog" aria-labelledby="keytitle">
      <form method="dialog" onSubmit={() => ownKey.set(key.trim())}>
        <h2 id="keytitle">Use your own Sarvam key</h2>
        <p>Only needed after the free tries run out. The key is kept in this browser. It passes through this app to Sarvam and is not saved on the server.</p>
        <label>Sarvam API key<input type="password" autoComplete="off" value={key} onChange={(e) => setKey(e.target.value)} /></label>
        <div className="askbtns"><button className="pill dark">Save</button><button type="button" className="pill light" onClick={() => dialog.current?.close()}>Cancel</button></div>
      </form>
    </dialog>
  </>;
}
