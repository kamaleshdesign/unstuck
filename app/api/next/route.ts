import { compare, finishButton, plan, reply, summary, write } from "@/lib/compose";
import { computerFor } from "@/lib/computer";
import { failed, keyFor } from "@/lib/guard";
import { describe, FILL, pick, type Tool } from "@/lib/prompt";
import { decide } from "@/lib/sarvam";
import type { Action, El, Move } from "@/lib/types";

export const maxDuration = 60;

const STEPS: Record<Tool, string[]> = {
  Reply: ["Read what you have", "Write the message", "Check it"],
  Plan: ["Find a tiny first step", "Fit the rest in", "Check the times"],
  Compare: ["Read the options", "Line up the facts", "Pick one"],
};
const s = (v: unknown, n: number) => (typeof v === "string" ? v.slice(0, n) : "");
const act = (type: Action["type"], id: number | null = null, text: string | null = null): Action => ({ type, id, text, risky: false });
const send = (tool: Tool | null, done: number, ...actions: Action[]) =>
  Response.json({ steps: tool ? STEPS[tool].map((title, i) => ({ title, done: i < done })) : [], actions } satisfies Move);

// The prompts and schemas stay on the server, so this route can only be used for desk tasks.
export async function POST(req: Request) {
  try {
    const raw = await req.text();
    if (raw.length > 60_000) return Response.json({ error: "There is too much text on the desk. Shorten it and try again." }, { status: 413 });
    const b = JSON.parse(raw);
    const goal = s(b.goal, 1000).trim(), now = s(b.now, 60), open = s(b.tool, 20) as Tool;
    if (!goal || !Array.isArray(b.elements)) return Response.json({ error: "Say what you want done first." }, { status: 400 });
    const elements = b.elements.slice(0, 80).map((e: any): El => ({ ...e, name: s(e?.name, 100), value: s(e?.value, 4000) }));
    const log: string[] = (Array.isArray(b.log) ? b.log : []).slice(-40).map((l: unknown) => s(l, 1500));
    const last = log.at(-1) ?? "", value = (name: string) => elements.find((e: El) => e.name === name)?.value.trim() ?? "";

    // These endings are certain, so no model decides them.
    if (last.startsWith("Its answer")) return send(null, 0, act("done", null, last.replace(/^[^:]*: /, "")));
    if (last.startsWith("The person said no to")) return send(null, 0, act("done", null, "Okay, I left that. What is on the desk is ready for you."));
    if (last.includes("Click “Open in Gmail”") && last.startsWith("Did")) return send("Reply", 3, act("done", null, "Your draft is ready in Gmail. Read it, then press Send there."));
    if (last.includes("Click “Download") && last.startsWith("Did")) return send(open, 3, act("done", null, "Your file is saved."));

    const key = keyFor(req), user = describe({ goal, now, log, elements });
    let tool = open;
    if (!log.some((l) => /^Did: Click “(Reply|Plan|Compare)”/.test(l) || l.startsWith("You asked"))) {
      const computer = computerFor(req) !== null, names = ["Reply", "Plan", "Compare", ...(computer ? ["Computer"] : [])];
      const choice = await decide(key, pick(computer), user, (a) => (names.includes(a?.tool) ? a : null));
      if (choice.tool === "Computer") return send(null, 0, act("computer", null, s(choice.instruction, 500).trim() || goal));
      tool = choice.tool;
    }
    if (tool !== open) {
      const tab = elements.find((e: El) => e.name === tool && e.role === "button");
      if (tab) return send(tool, 0, act("click", tab.id));
    }

    const asked = log.filter((l) => l.startsWith("You asked")).length;
    const said = [goal, ...log.filter((l) => l.startsWith("The person answered: ")).map((l) => l.slice(21))].join("\n");
    if (!asked && tool === "Reply" && !value("Message you got") && !value("Your reply") && /\b(reply|respond|answer)\b/i.test(goal) && goal.length < 90)
      return send(tool, 0, act("ask", null, "Please paste the message into the desk. Tell me when it is in."));
    if (!asked && tool === "Compare" && !value("Option 2 details") && goal.length < 120)
      return send(tool, 0, act("ask", null, "Please paste what you know about each option into the desk. Tell me when it is in."));

    const source = `${said}\n${elements.map((e: El) => e.value).join("\n")}`;
    const result = await decide(key, FILL[tool], user, (a) => {
      const question = s(a?.question, 200).trim();
      if (question && asked < 2) return { question, out: null, said: "" };
      const out = tool === "Reply" ? reply(a, value("Message you got")) : tool === "Plan" ? plan(a, now, said) : compare(a, source);
      return out && { question: "", out, said: s(a.summary, 240).trim() };
    });
    if (!result.out) return send(tool, 0, act("ask", null, result.question));
    const button = finishButton(tool, said), el = button && elements.find((e: El) => e.name === button);
    return send(tool, 1, ...write(result.out, elements), el ? act("click", el.id) : act("done", null, summary(tool, result.out, result.said)));
  } catch (e) { return failed(e); }
}
