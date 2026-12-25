import type { Tool } from "./prompt";
import type { Action, El } from "./types";

// Turns the model's result into fields on the desk. Whatever can be checked is checked here, not left to the model.
type Out = { label: string; text: string }[];
const clean = (v: unknown, n: number) => (typeof v === "string" ? v.trim().slice(0, n) : "");
const toMin = (t: string) => { const m = /^(\d{1,2}):(\d\d)$/.exec(t); return m && +m[1] < 24 && +m[2] < 60 ? +m[1] * 60 + +m[2] : null; };
const toTime = (n: number) => `${String(Math.floor(n / 60)).padStart(2, "0")}:${String(n % 60).padStart(2, "0")}`;

export function reply(a: any, got = ""): Out | null {
  // A leftover "[Your name]" must never reach a real message.
  const lines = clean(a.reply, 4000).replace(/[ \t]*\[[^\]\n]{1,40}\]/g, "").replace(/\n{3,}/g, "\n\n").trim().split("\n");
  // The person answers this message, so it must not be signed by whoever sent it.
  const sender = got.trim().split("\n").slice(-2).join(" ").toLowerCase().split(/[^\p{L}]+/u).filter((w) => w.length > 2);
  const sign = lines.at(-1)!.toLowerCase().split(/[^\p{L}]+/u).filter(Boolean);
  if (lines.length > 2 && sign.length < 6 && !/\b(thank|regards|soon|you)/i.test(lines.at(-1)!) && sign.some((w) => sender.includes(w))) lines.pop();
  const text = lines.join("\n").trim();
  return !text ? null : [{ label: "Subject", text: clean(a.subject, 120).replace(/\[[^\]\n]{1,40}\]/g, "").trim() }, { label: "Your reply", text }];
}

/** Steps run one after another, the first is tiny, and they fit before the end time. */
export function plan(a: any, now: string): Out | null {
  const [, today, clock] = /(\d{4}-\d\d-\d\d) (\d\d:\d\d)/.exec(now) ?? [];
  if (!today) return null;
  const nowMin = toMin(clock)!, soon = Math.min(Math.ceil((nowMin + 1) / 15) * 15, 1435);
  const given = toMin(clean(a.start, 5));
  const steps = [1, 2, 3, 4, 5].map((i) => ({
    step: clean(a[`step_${i}`], 90), day: /^\d{4}-\d\d-\d\d$/.test(a[`day_${i}`]) && a[`day_${i}`] >= today ? a[`day_${i}`] as string : today,
    start: 0, minutes: Math.min(Math.max(Math.round(Number(a[`minutes_${i}`])) || 15, 1), 240),
  })).filter((s) => s.step);
  if (steps.length < 2) return null;
  steps[0].minutes = Math.min(steps[0].minutes, 5);

  // An end time only counts when it leaves room for real work.
  const first = given ?? soon, spare = Math.round(Number(a.minutes_free)) || 0, by = toMin(clean(a.finish_by, 5)) ?? (spare > 0 ? first + spare : null);
  const end = by && by >= first + 15 ? by : null;
  const oneDay = steps.every((s) => s.day === steps[0].day);
  if (oneDay && end) {
    // Too long for the time they have: shorten the later steps evenly, in fives.
    const rest = steps.slice(1), room = end - first - steps[0].minutes, sum = rest.reduce((n, s) => n + s.minutes, 0);
    if (sum > room) for (const s of rest) s.minutes = Math.max(5, Math.floor((s.minutes * room) / sum / 5) * 5);
  }
  let day = "", free = 0;
  for (const s of steps) {
    if (s.day < day) s.day = day;
    if (s.day !== day) { day = s.day; free = given ?? (day === today ? soon : 540); }
    s.start = free;
    free = s.start + s.minutes;
  }
  const kept = steps.filter((s) => s.start + s.minutes <= (oneDay && end ? end : 1440));
  if (kept.length < 2) return null;
  return [{ label: "What has to get done", text: clean(a.task, 90) }, ...Array.from({ length: 5 }, (_, i) => kept[i]).flatMap((s, i) => [
    { label: `Start ${i + 1}`, text: s ? toTime(s.start) : "" }, { label: `Step ${i + 1}`, text: s?.step ?? "" },
    { label: `Day ${i + 1}`, text: s?.day ?? "" }, { label: `Minutes ${i + 1}`, text: s ? String(s.minutes) : "" },
  ])];
}

/** Every number in the table must appear in what the person gave. Otherwise the cell says "Not given". */
export function compare(a: any, source: string): Out | null {
  const names: string[] = [a.name_1, a.name_2, a.name_3].map((n) => clean(n, 40)).filter(Boolean);
  if (names.length < 2) return null;
  const numbers = (t: string) => t.replace(/(\d),(?=\d)/g, "$1").match(/\d+(\.\d+)?/g) ?? [];
  const known = new Set(numbers(source));
  const honest = (t: string) => numbers(t).every((n) => known.has(n));
  const rows = [1, 2, 3, 4, 5, 6].map((i) => clean(a[`fact_${i}`], 300).split("|").map((c) => c.trim())).map((r) => [r[0].slice(0, 40), ...names.map((_, i) => { const v = (r[i + 1] ?? "").slice(0, 80); return v && honest(v) ? v : "Not given"; })])
    .filter((r) => r[0] && r.slice(1).some((v) => v !== "Not given"));
  const said = clean(a.best, 40).toLowerCase(), best = names.find((n) => n.toLowerCase() === said) ?? names.find((n) => said && (said.includes(n.toLowerCase()) || n.toLowerCase().includes(said)));
  const why = clean(a.why, 400);
  if (rows.length < 2 || !best || !why || !honest(why)) return null;
  return [
    ...[0, 1, 2].map((i) => ({ label: `Option ${i + 1} name`, text: names[i] ?? "" })),
    ...Array.from({ length: 6 }, (_, i) => [0, 1, 2, 3].map((j) => ({ label: j ? `Row ${i + 1} option ${j}` : `Row ${i + 1} label`, text: rows[i]?.[j] ?? "" }))).flat(),
    { label: "Best pick and why", text: why.toLowerCase().startsWith(best.toLowerCase()) ? why : `${best}. ${why}` },
  ];
}

/** The button that sends or saves, only when the person used a word for it. */
export function finishButton(tool: Tool, said: string): string | null {
  if (tool === "Reply") return /\b(send|gmail)\b/i.test(said) ? "Open in Gmail" : null;
  if (!/\b(save|download|export|calendar|csv|spreadsheet)\b/i.test(said)) return null;
  return tool === "Plan" ? "Download calendar file" : "Download table";
}

/** Writes only the fields that change. */
export function write(out: Out, elements: El[]): Action[] {
  return out.flatMap(({ label, text }) => {
    const el = elements.find((e) => e.name === label && e.role !== "button");
    return el && el.value !== text ? [{ type: "type" as const, id: el.id, text, risky: false }] : [];
  });
}

const spoken = (t: string) => { const [h, m] = t.split(":").map(Number); return `${h % 12 || 12}${m ? `:${String(m).padStart(2, "0")}` : ""} ${h < 12 ? "AM" : "PM"}`; };

/** What to say at the end, taken from the finished desk so it is always true. */
export function summary(tool: Tool, out: Out, written: string): string {
  const get = (l: string) => out.find((o) => o.label === l)?.text ?? "";
  if (tool === "Plan") return `Your plan starts at ${spoken(get("Start 1"))}. First step: ${get("Step 1").replace(/[.!]+$/, "")}.`;
  if (tool === "Compare") return `${get("Best pick and why").split(". ")[0]} suits you best. The reason is on the desk.`;
  return written || "Your message is ready on the desk.";
}
