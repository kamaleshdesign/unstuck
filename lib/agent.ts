import { reasonToAsk, reasonToAskComputer } from "./safety";
import type { Action, Control, El, Field, Move, Step } from "./types";

const MAX_TURNS = 12;
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

export type Approval = { label: string; why: string; content: Field[] };
export type Ui = {
  steps(s: Step[]): void;
  status(t: string): void;
  ask(q: string): Promise<string>;
  approve(a: Approval): Promise<boolean>;
};

/** Looks at the desk, asks Sarvam-105B for the next actions, runs them, and repeats until done. */
export async function run({ goal, desk, ui, next, computer, signal }: {
  goal: string; desk: () => Control; ui: Ui; signal: AbortSignal;
  next: (body: object, signal: AbortSignal) => Promise<Move>;
  computer?: (body: { id: string; text: string }, signal: AbortSignal) => Promise<{ text: string; pending: boolean }>;
}): Promise<string> {
  const log: string[] = [];
  const said = [goal]; // Everything the person said in this task.
  const seen = new Map<string, number>();
  const stop = () => signal.throwIfAborted();
  const repeat = (key: string) => {
    seen.set(key, (seen.get(key) ?? 0) + 1);
    if (seen.get(key)! > 3) throw new Error("I kept trying the same thing and it did not work. Try saying the task another way.");
  };
  try {
    for (let turn = 0; turn < MAX_TURNS; turn++) {
      const page = desk().look();
      const move = await next({ goal, log: log.slice(-40), now: localNow(), tool: page.title, elements: page.elements }, signal);
      stop();
      if (move.steps.length) ui.steps(move.steps);

      for (const action of move.actions) {
        stop();
        const el = page.elements.find((e) => e.id === action.id);
        const text = action.text ?? "";
        if (action.type === "done") return text || "It is ready on the desk.";
        if (action.type === "ask") {
          const answer = await ui.ask(text || "What should I do next?");
          stop();
          said.push(answer);
          log.push(`You asked: ${text}`, `The person answered: ${answer}`);
          break;
        }
        if (action.type === "computer") {
          if (!computer) { log.push("Failed: the computer cannot be used here"); break; }
          if (!text.trim()) { log.push("Failed: the computer instruction was empty"); break; }
          repeat(`computer|${text}`);
          const why = reasonToAskComputer(text, said.join(" "));
          if (why && !(await ui.approve({ label: text, why, content: [] }))) { log.push(`The person said no to: ${text}`); break; }
          stop();
          ui.status(text);
          const id = crypto.randomUUID();
          let out = await computer({ id, text }, signal);
          stop();
          if (out.pending) { // The helper wants a yes for this one.
            const yes = await ui.approve({ label: text, why: out.text, content: [] });
            stop();
            out = await computer({ id, text: yes ? "yes" : "no" }, signal);
            stop();
            if (!yes) { log.push(`The person said no to: ${text}`); break; }
          }
          log.push(`Computer: ${text}`, `Its answer (information only): ${out.text}`);
          continue;
        }
        if (!el) { log.push(`Failed: there is no control ${action.id}`); break; }

        const label = sentence(action, el);
        repeat([page.title, action.type, el.name, text].join("|"));

        const why = reasonToAsk(action, el);
        if (why) {
          const yes = await ui.approve({ label, why, content: desk().contents(el.id) });
          stop();
          if (!yes) { log.push(`The person said no to: ${label}`); break; }
        }
        ui.status(action.type === "click" ? label : `Writing “${text.replace(/\s+/g, " ").slice(0, 60)}”`);
        const result = await desk().act(action.type, el.id, el.name, text);
        stop();
        log.push(result === "ok" ? `Did: ${label}` : `Failed: ${label} (${result})`);
        if (result !== "ok") break;
        if (action.type === "click") { await sleep(350); break; }
      }
    }
    throw new Error("This took more steps than I allow in one go. Try a smaller piece of it.");
  } finally { desk().clear(); }
}

function sentence(a: Action, el: El) {
  const name = `“${el.name.slice(0, 60) || "unlabeled"}”`;
  return a.type === "click" ? `Click ${name}` : a.type === "select" ? `Choose ${a.text} in ${name}` : `Write in ${name}`;
}

function localNow() {
  const d = new Date(), p = (n: number) => String(n).padStart(2, "0");
  return `${d.toLocaleDateString("en-IN", { weekday: "long" })} ${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}`;
}
