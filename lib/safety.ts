import type { Action, El } from "./types";

// Enforced by code. The model cannot talk its way past this.
const RISKY = /\b(send|submit|pay|buy|order|delete|remove|clear|reset|post|publish|share|confirm|book|download|save|open in|email)\b/i;

/** Why this action needs a yes from the person, or null if it is free to run. */
export function reasonToAsk(a: Action, el: El | undefined): string | null {
  if (a.type !== "click" || !el) return null;
  if (/open in gmail/i.test(el.name)) return "This opens a Gmail draft. You still press Send there.";
  if (/download/i.test(el.name)) return "This saves a file on your device.";
  if (el.submits || RISKY.test(el.name) || !/[a-z0-9]/i.test(el.name) || a.risky) return "This may be hard to undo.";
  return null;
}

const PLAIN = new Set("open search find file website site app web weather check today tomorrow tonight morning evening monday tuesday wednesday thursday friday saturday sunday the and for about calendar event reminder remind reminders set add list show cancel remember please".split(" "));

/** Why a computer instruction needs a yes: it contains something the person did not say themselves. */
export function reasonToAskComputer(text: string, said: string): string | null {
  const words = (t: string) => t.toLowerCase().match(/[\p{L}]{3,}|\d{5,}/gu) ?? [];
  const theirs = new Set(words(said));
  if (/https?:|www\./i.test(text) && !said.toLowerCase().includes(text.toLowerCase().match(/(?:https?:\/\/|www\.)\S+/)![0])) return "This opens an address you did not mention.";
  return words(text).every((w) => theirs.has(w) || PLAIN.has(w)) ? null : "This uses words you did not say, so check it first.";
}

/** A clear yes. Anything longer or unsure is not a yes. */
export const isYes = (t: string) => /^(yes|yeah|yep|ok|okay|sure|go ahead|do it|open it|save it|yes,? (please|go ahead|do it|open it|save it))[.!]*$/i.test(t.trim());
export const isNo = (t: string) => /^(no|nope|stop|don'?t|cancel|wait)\b/i.test(t.trim());
