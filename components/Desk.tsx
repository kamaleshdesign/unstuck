"use client";
import { useEffect, useState } from "react";
import { Icon, type IconName } from "@/components/Art";
import { createControl } from "@/lib/control";
import { calendarFile, tableFile } from "@/lib/files";
import { DESK_KEY, emptyDesk, SAMPLES, type DeskState } from "@/lib/samples";
import type { Control } from "@/lib/types";

declare global { interface Window { unstuck?: Control } }

/** On the landing page the desk shows an example and never touches the visitor's own work. */
const demo = () => SAMPLES.find((x) => x.id === new URLSearchParams(location.search).get("demo"));
function read(): DeskState {
  const example = demo();
  if (example) return { ...emptyDesk(), ...example.desk };
  try { return { ...emptyDesk(), ...JSON.parse(localStorage.getItem(DESK_KEY) ?? "{}") }; } catch { return emptyDesk(); }
}
const swap = <T,>(list: T[], i: number, v: T) => list.map((x, j) => (j === i ? v : x));

export default function Desk() {
  const [s, setS] = useState<DeskState | null>(null);
  const [note, setNote] = useState<React.ReactNode>(null);
  useEffect(() => { setS(read()); window.unstuck = createControl(); }, []);
  useEffect(() => {
    if (!s) return;
    document.body.dataset.tool = s.tool;
    if (demo()) return;
    try { localStorage.setItem(DESK_KEY, JSON.stringify(s)); } catch { /* Private mode: the desk still works, it is just not saved. */ }
  }, [s]);
  if (!s) return null;
  const set = (p: Partial<DeskState>) => setS((old) => ({ ...old!, ...p }));

  function save(name: string, type: string, text: string) {
    const a = document.createElement("a");
    a.href = URL.createObjectURL(new Blob([text], { type }));
    a.download = name;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 10_000);
    setNote(`Saved ${name}.`);
  }
  async function copy(text: string) {
    try { await navigator.clipboard.writeText(text); setNote("Copied."); } catch { setNote("Copy did not work. Select the text and copy it."); }
  }
  function gmail() {
    const url = `https://mail.google.com/mail/?${new URLSearchParams({ view: "cm", su: s!.subject, body: s!.reply })}`;
    const win = window.open(url, "_blank");
    if (win) win.opener = null;
    setNote(win ? "Opened a Gmail draft in a new tab." : <>Your browser blocked the new tab. <a href={url} target="_blank" rel="noreferrer">Open the Gmail draft</a></>);
  }

  const tools = ["Reply", "Plan", "Compare"] as const;
  const shown = s.details[2] || s.names[2] ? 3 : 2;
  const planned = s.plan.filter((p) => p.step && p.day && p.start);
  const best = s.verdict ? s.names.findIndex((n) => n && s.verdict.toLowerCase().startsWith(n.toLowerCase())) : -1;
  return (
    <div className="desk" data-demo={!!demo()}>
      {!demo() && <header className="desktabs">{tools.map((t) => <button key={t} aria-pressed={s.tool === t} onClick={() => { set({ tool: t }); setNote(null); }}><Icon name={t.toLowerCase() as IconName} />{t}</button>)}</header>}

      {s.tool === "Reply" && <section className="letters">
        <label className="paper got"><span>Message you got</span>
          <textarea value={s.message} onChange={(e) => set({ message: e.target.value })} placeholder="Paste the message here" /></label>
        <div className="paper reply">
          <label><span>Subject</span><input data-out value={s.subject} onChange={(e) => set({ subject: e.target.value })} placeholder="What it is about" /></label>
          <label className="fill"><span>Your reply</span><textarea data-out value={s.reply} onChange={(e) => set({ reply: e.target.value })} placeholder="Unstuck writes here. You can change anything." /></label>
          <div className="acts"><button className="pill dark" disabled={!s.reply} onClick={gmail}>Open in Gmail</button><button className="pill light" disabled={!s.reply} onClick={() => copy(s.reply)}>Copy reply</button></div>
        </div>
      </section>}

      {s.tool === "Plan" && <section className="paper day">
        <label className="dayhead"><span>What has to get done</span><input value={s.goal} onChange={(e) => set({ goal: e.target.value })} placeholder="Name the task" /></label>
        <div className="slots">
          <div className="slot heads" aria-hidden="true"><span>Start</span><span>Step</span><span>Day</span><span>Minutes</span></div>
          {s.plan.map((p, i) => {
            const put = (x: Partial<typeof p>) => set({ plan: swap(s.plan, i, { ...p, ...x }) });
            // A longer step takes more room, like on a calendar.
            const room = 60 + Math.min(Number(p.minutes) || 0, 90) * 0.75;
            return <div className="slot" key={i} data-set={!!p.step} style={{ minHeight: room }}>
              <input data-out type="time" aria-label={`Start ${i + 1}`} value={p.start} onChange={(e) => put({ start: e.target.value })} />
              <input data-out className="what" aria-label={`Step ${i + 1}`} value={p.step} onChange={(e) => put({ step: e.target.value })} placeholder={i ? "" : "A step of five minutes or less"} />
              <input data-out type="date" aria-label={`Day ${i + 1}`} value={p.day} onChange={(e) => put({ day: e.target.value })} />
              <input data-out type="number" min={1} max={600} aria-label={`Minutes ${i + 1}`} value={p.minutes} onChange={(e) => put({ minutes: e.target.value })} /><span className="unit" aria-hidden="true">min</span>
            </div>;
          })}
        </div>
        <div className="acts"><button className="pill dark" disabled={!planned.length} onClick={() => save("unstuck-plan.ics", "text/calendar", calendarFile(planned))}>Download calendar file</button></div>
      </section>}

      {s.tool === "Compare" && <section className="paper choice">
        <div className="gridwrap"><div className="grid" data-cols={shown}>
          <span className="corner">Paste what you know about each option</span>
          {s.details.map((d, i) => <textarea key={`d${i}`} className="slip" data-best={best === i} aria-label={`Option ${i + 1} details`} value={d} onChange={(e) => set({ details: swap(s.details, i, e.target.value) })} placeholder={i === 2 ? "Third option, if you have one" : `Option ${i + 1}`} />)}
          <span className="corner pick">{best >= 0 && `Best pick: ${s.names[best]}`}</span>
          {s.names.map((n, i) => <input key={`n${i}`} data-out={i < shown || undefined} className="head" data-best={best === i} aria-label={`Option ${i + 1} name`} placeholder="Name" value={n} onChange={(e) => set({ names: swap(s.names, i, e.target.value) })} />)}
          {s.rows.flatMap((r, i) => r.map((c, j) => <input key={`${i}-${j}`} data-out={j <= shown || undefined} className={j ? "cell" : "rowhead"} data-best={j > 0 && best === j - 1}
            aria-label={j ? `Row ${i + 1} option ${j}` : `Row ${i + 1} label`} value={c} onChange={(e) => set({ rows: swap(s.rows, i, swap(r, j, e.target.value)) })} />))}
        </div></div>
        <label className="verdict"><span>Best pick and why</span><textarea data-out rows={2} value={s.verdict} onChange={(e) => set({ verdict: e.target.value })} placeholder="The choice, in one or two lines" /></label>
        <div className="acts"><button className="pill dark" disabled={!s.rows.some((r) => r[0])} onClick={() => save("unstuck-table.csv", "text/csv", tableFile(s, shown))}>Download table</button></div>
      </section>}
      <p className="desknote" role="status">{note}</p>
    </div>
  );
}
