const f = (n: number) => n.toFixed(1);

/** A closed kolam-like loop with `n` petals and a dot in each. */
function Rosette({ n, k, className = "" }: { n: number; k: number; className?: string }) {
  let d = "";
  for (let i = 0; i <= 720; i++) {
    const t = (i / 720) * Math.PI * 2;
    d += `${i ? "L" : "M"}${f(50 + 31 * (Math.cos(t) + k * Math.cos((n - 1) * t + Math.PI)))} ${f(50 + 31 * (Math.sin(t) - k * Math.sin((n - 1) * t + Math.PI)))}`;
  }
  return <svg className={`rosette ${className}`} viewBox="0 0 100 100" aria-hidden="true"><path d={`${d}Z`} fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinejoin="round" />{Array.from({ length: n }, (_, i) => { const a = ((i + 0.5) / n) * Math.PI * 2; return <circle key={i} cx={f(50 + 35 * Math.cos(a))} cy={f(50 + 35 * Math.sin(a))} r="1.5" fill="currentColor" />; })}<circle cx="50" cy="50" r="2.4" fill="currentColor" /></svg>;
}

const MODELS = [
  { name: "Saaras", art: "hear", n: 12, k: 0.3, line: "Hears you. Speak the way you would to a friend.", rows: ["Your task", "Your answers", "Your yes or no"] },
  { name: "Sarvam-105B", art: "think", n: 8, k: 0.42, line: "Works out what to do next, one small move at a time.", rows: ["Splits the task into steps", "Picks each move on your Mac", "Asks when something is missing"] },
  { name: "Bulbul", art: "talk", n: 6, k: 0.6, line: "Talks back, so you can keep your eyes on your work.", rows: ["Asks its questions", "Asks for your yes", "Tells you when it is done"] },
];

export default function Models() {
  return (
    <section className="models" aria-labelledby="models-title">
      <h2 id="models-title">Three Sarvam models, one conversation</h2>
      <div className="modelgrid">{MODELS.map((m) => <article key={m.name}>
        <div className={`tile ${m.art}`}><Rosette n={m.n} k={m.k} className="far" /><Rosette n={m.n} k={m.k} /></div>
        <h3>{m.name}</h3><p>{m.line}</p><ul>{m.rows.map((r) => <li key={r}>{r}</li>)}</ul></article>)}</div>
      <p className="later">Other providers and open source models will be supported in a future version.</p>
    </section>
  );
}
