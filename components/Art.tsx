// Original line art, all drawn from the same idea: one thread, looped.
const f = (n: number) => n.toFixed(1);

/** A flourish of loops that shrink away from the middle. */
export function Ornament({ className = "" }: { className?: string }) {
  let d = "";
  for (let i = 0; i <= 900; i++) {
    const u = i / 450 - 1, fade = Math.exp(-(Math.abs(u) ** 1.7) * 3.4), a = Math.abs(u) * Math.PI * 8.4;
    d += `${i ? "L" : "M"}${f(150 + u * 146 + Math.sign(u) * fade * 17 * Math.sin(a))} ${f(38 - fade * 15 * (1 - Math.cos(a)))}`;
  }
  return <svg className={`ornament ${className}`} viewBox="0 0 300 46" aria-hidden="true"><path d={d} fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinejoin="round" /><circle cx="150" cy="24" r="2.6" fill="currentColor" />{[-1, 1].flatMap((s) => [30, 56, 80].map((x, i) => <circle key={`${s}${x}`} cx={150 + s * x} cy={12 + i * 7} r={2 - i * 0.4} fill="currentColor" />))}</svg>;
}

/** A closed kolam-like loop with `n` petals and a dot in each. */
export function Rosette({ n = 8, k = 0.42, className = "" }: { n?: number; k?: number; className?: string }) {
  let d = "";
  for (let i = 0; i <= 720; i++) {
    const t = (i / 720) * Math.PI * 2;
    d += `${i ? "L" : "M"}${f(50 + 31 * (Math.cos(t) + k * Math.cos((n - 1) * t + Math.PI)))} ${f(50 + 31 * (Math.sin(t) - k * Math.sin((n - 1) * t + Math.PI)))}`;
  }
  return <svg className={`rosette ${className}`} viewBox="0 0 100 100" aria-hidden="true"><path d={`${d}Z`} fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinejoin="round" />{Array.from({ length: n }, (_, i) => { const a = ((i + 0.5) / n) * Math.PI * 2; return <circle key={i} cx={f(50 + 35 * Math.cos(a))} cy={f(50 + 35 * Math.sin(a))} r="1.5" fill="currentColor" />; })}<circle cx="50" cy="50" r="2.4" fill="currentColor" /></svg>;
}

function arch(cx: number, w: number, top: number, bottom: number, lobes: number) {
  const r = w / 2, base = top + r * 0.95, at = (i: number) => { const a = Math.PI * (1 - i / lobes); return [cx + r * Math.cos(a), base - r * 0.95 * Math.sin(a)]; };
  let d = `M${f(cx - r)} ${bottom}V${f(base)}`;
  for (let i = 1; i <= lobes; i++) { const [x, y] = at(i), [px, py] = at(i - 1), s = Math.hypot(x - px, y - py) * 0.56; d += `A${f(s)} ${f(s)} 0 0 1 ${f(x)} ${f(y)}`; }
  return `${d}V${bottom}Z`;
}
/** Doorways inside doorways. The permission card stands in the last one. */
export function Doorway() {
  return <svg className="doorway" viewBox="0 0 600 620" preserveAspectRatio="xMidYMax slice" aria-hidden="true">
    <defs>{["#8e9df0", "#a9b6f6", "#c8d2fb", "#eef1ff"].map((c, i) => <linearGradient key={c} id={`door${i}`} x1="0" y1="0" x2="0" y2="1"><stop stopColor={c} /><stop offset="1" stopColor={["#b9c4f9", "#cfd8fc", "#e4e9fe", "#ffffff"][i]} /></linearGradient>)}</defs>
    <rect width="600" height="620" fill="url(#door0)" />
    <path d={arch(300, 570, 60, 620, 7)} fill="url(#door1)" /><path d={arch(300, 500, 116, 620, 7)} fill="url(#door2)" /><path d={arch(300, 430, 172, 620, 7)} fill="url(#door3)" />
  </svg>;
}

export const Sparkle = ({ className = "" }: { className?: string }) => <svg className={`sparkle ${className}`} viewBox="0 0 20 20" aria-hidden="true"><path d="M10 0C10.8 6 14 9.200 20 10 14 10.800 10.800 14 10 20 9.200 14 6 10.800 0 10 6 9.200 9.200 6 10 0Z" fill="currentColor" /></svg>;

const ICONS = {
  reply: "M4 5.500h16v11H10l-4 3.500v-3.500H4zM8 9.500h8M8 12.700h5",
  plan: "M4.500 6h15v14h-15zM4.500 10h15M8.500 3.500V7M15.500 3.500V7M8.500 14h3",
  compare: "M4 5h16v14H4zM4 9.500h16M10 5v14M15 5v14",
  hand: "M12 3.500 19 6.500v5c0 4.500-3 7.500-7 9-4-1.500-7-4.500-7-9v-5zM9 12l2.200 2.200L15.200 10",
  stop: "M12 3.500a8.500 8.500 0 1 0 0 17 8.500 8.500 0 0 0 0-17zM9 9h6v6H9z",
  home: "M4 5h16v11H4zM9 20h6M12 16v4",
  key: "M8 15.500a4 4 0 1 1 3.500-6H20v3.500h-2v2.500h-3V13h-3.500A4 4 0 0 1 8 15.500zM8 11.500h.01",
};
export type IconName = keyof typeof ICONS;
export const Icon = ({ name }: { name: IconName }) => <svg className="icon" viewBox="0 0 24 24" aria-hidden="true"><path d={ICONS[name]} fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" /></svg>;
