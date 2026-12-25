import { computerFor } from "@/lib/computer";
import { failed, keyFor } from "@/lib/guard";
import { COMPUTER, describe, schemaFor, SYSTEM, typesFor } from "@/lib/prompt";
import { decide } from "@/lib/sarvam";
import type { Move } from "@/lib/types";

export const maxDuration = 60;

// The prompt and schema stay on the server, so this route can only be used for desk tasks.
export async function POST(req: Request) {
  try {
    const raw = await req.text();
    if (raw.length > 60_000) return Response.json({ error: "There is too much text on the desk. Shorten it and try again." }, { status: 413 });
    const b = JSON.parse(raw);
    const s = (v: unknown, n: number) => (typeof v === "string" ? v.slice(0, n) : "");
    const goal = s(b.goal, 1000).trim();
    if (!goal || !Array.isArray(b.elements)) return Response.json({ error: "Say what you want done first." }, { status: 400 });
    const computer = computerFor(req) !== null, types = typesFor(computer);
    const answer = await decide(keyFor(req), computer ? SYSTEM + COMPUTER : SYSTEM, describe({
      goal, now: s(b.now, 60), tool: s(b.tool, 20),
      log: (Array.isArray(b.log) ? b.log : []).slice(-40).map((l: unknown) => s(l, 1200)),
      elements: b.elements.slice(0, 80),
    }), schemaFor(computer), (a) => Array.isArray(a?.actions) && a.actions.length > 0 && a.actions.every((x: any) => types.includes(x?.type)));
    const move: Move = {
      steps: (Array.isArray(answer.steps) ? answer.steps : []).slice(0, 5).map((x: any) => ({ title: s(x?.title, 80), done: x?.done === true })).filter((x: any) => x.title),
      actions: answer.actions.slice(0, 40).map((x: any) => ({ type: x.type, id: Number.isInteger(x.id) ? x.id : null, text: typeof x.text === "string" ? x.text.slice(0, 4000) : null, risky: x.risky === true })),
    };
    return Response.json(move);
  } catch (e) { return failed(e); }
}
