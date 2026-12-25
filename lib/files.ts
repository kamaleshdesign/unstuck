import type { DeskState } from "./samples";

const escape = (t: string) => t.replace(/[\\;,]/g, "\\$&").replace(/\r?\n/g, "\\n");
const stamp = (d: Date) => d.toISOString().replace(/[-:]|\.\d{3}/g, "");

/** Calendar lines may hold 75 bytes. Longer ones continue on a new line that starts with a space. */
function fold(line: string) {
  const out: string[] = [];
  let part = "", size = 0;
  for (const ch of line) {
    const n = new TextEncoder().encode(ch).length;
    if (size + n > 74) { out.push(part); part = " "; size = 1; }
    part += ch; size += n;
  }
  return [...out, part].join("\r\n");
}

export function calendarFile(plan: DeskState["plan"]) {
  const now = stamp(new Date());
  const events = plan.flatMap((p) => {
    const start = new Date(`${p.day}T${p.start}`);
    if (Number.isNaN(+start)) return [];
    const end = new Date(+start + Math.min(Math.max(Number(p.minutes) || 15, 1), 600) * 60_000);
    return ["BEGIN:VEVENT", `UID:${crypto.randomUUID()}@unstuck`, `DTSTAMP:${now}`, `DTSTART:${stamp(start)}`, `DTEND:${stamp(end)}`, `SUMMARY:${escape(p.step)}`,
      "BEGIN:VALARM", "ACTION:DISPLAY", "TRIGGER:PT0M", `DESCRIPTION:${escape(p.step)}`, "END:VALARM", "END:VEVENT"];
  });
  return ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Unstuck//EN", ...events, "END:VCALENDAR", ""].map(fold).join("\r\n");
}

export function tableFile(s: DeskState, options: number) {
  // A leading = + - @ would run as a formula in a spreadsheet.
  const cell = (v: string) => `"${(/^[=+\-@\t]/.test(v) ? `'${v}` : v).replace(/"/g, '""')}"`;
  const rows = [["", ...s.names.slice(0, options)], ...s.rows.filter((r) => r.some(Boolean)).map((r) => r.slice(0, options + 1)), ...(s.verdict ? [["Best pick", s.verdict]] : [])];
  return "\uFEFF" + rows.map((r) => r.map(cell).join(",")).join("\r\n");
}
