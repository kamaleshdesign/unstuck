import type { Sample } from "./samples";
import type { El, Move, Step } from "./types";

// The landing page demo: the real desk and the real pointer, with the choices written down in advance. No AI is called.
type Line = [field: string, text: string | null];
type Script = { steps: string[]; turns: Line[][]; end: string };

const SCRIPTS: Record<Sample["id"], Script> = {
  reply: {
    steps: ["Read the message", "Write two lines", "Check it"],
    turns: [[["Subject", "Pongal poster"]], [["Your reply", "Hi Meena,\n\nThe Pongal poster will be ready by 6 today, before the printer closes.\n\nThanks for waiting."]]],
    end: "The reply is ready to send.",
  },
  plan: {
    steps: ["Pick a tiny first step", "Fit the rest in", "Check the plan"],
    turns: [
      [["What has to get done", "Update my portfolio"], ["Start 1", "18:00"], ["Step 1", "Open the portfolio file"], ["Day 1", "DAY"], ["Minutes 1", "5"]],
      [["Start 2", "18:05"], ["Step 2", "Pick three projects to show"], ["Day 2", "DAY"], ["Minutes 2", "20"], ["Start 3", "18:25"], ["Step 3", "Write one line for each"], ["Day 3", "DAY"], ["Minutes 3", "30"], ["Start 4", "18:55"], ["Step 4", "Replace the old images"], ["Day 4", "DAY"], ["Minutes 4", "45"]],
    ],
    end: "The evening starts with a 5 minute step.",
  },
  compare: {
    steps: ["Read the options", "Fill in the facts", "Choose one"],
    turns: [
      [["Option 1 name", "Kite 14"], ["Option 2 name", "Anvil 15"], ["Option 3 name", "Reed 13"]],
      [["Row 1 label", "Price"], ["Row 1 option 1", "₹58,990"], ["Row 1 option 2", "₹84,500"], ["Row 1 option 3", "₹71,250"], ["Row 2 label", "Weight"], ["Row 2 option 1", "1.3 kg"], ["Row 2 option 2", "2.2 kg"], ["Row 2 option 3", "1.1 kg"], ["Row 3 label", "Battery"], ["Row 3 option 1", "11 hours"], ["Row 3 option 2", "6 hours"], ["Row 3 option 3", "14 hours"]],
      [["Best pick and why", "Reed 13. It is the lightest and lasts longest, which matters most when you carry it every day."]],
    ],
    end: "Reed 13 suits daily carrying best.",
  },
};

export const firstSteps = (id: Sample["id"]): Step[] => SCRIPTS[id].steps.map((title) => ({ title, done: false }));

/** Stands in for the server: returns the next written-down move. */
export function demoMoves(id: Sample["id"]) {
  const s = SCRIPTS[id];
  const d = new Date(), day = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
  let turn = 0;
  return async (body: object, signal: AbortSignal): Promise<Move> => {
    await new Promise((r) => setTimeout(r, turn ? 350 : 900));
    signal.throwIfAborted();
    const elements = (body as { elements: El[] }).elements, lines = s.turns[turn];
    const steps = s.steps.map((title, i) => ({ title, done: i < turn }));
    turn++;
    if (!lines) return { steps: steps.map((x) => ({ ...x, done: true })), actions: [{ type: "done", id: null, text: s.end, risky: false }] };
    return { steps, actions: lines.map(([field, text]) => ({ type: "type", id: elements.find((e) => e.name === field)?.id ?? null, text: text === "DAY" ? day : text, risky: false })) };
  };
}
