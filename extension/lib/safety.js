// Rules enforced by code. The model cannot talk its way past these.
const RISKY = /\b(send|submit|pay|buy|order|purchase|check ?out|delete|remove|discard|erase|clear|reset|post|publish|share|tweet|confirm|book|reserve|transfer|donate|subscribe|unsubscribe|follow|sign ?up|register|join|log ?out|sign ?out|log ?in|sign ?in|accept|agree|allow|authori[sz]e|approve|apply|install|download|upload|invite|cancel|save|update|finish|complete|done)\b/i;

/** Why this action needs a yes from the person, or null if it is free to run. */
export function reasonToAsk(action, el, { goal, links }) {
  if (action.type === "click") {
    if (!el) return null;
    if (el.submits) return "This sends a form.";
    if (RISKY.test(el.name)) return "This may be hard to undo.";
    // An icon with no label, or a label this list cannot read, could be anything.
    if (el.role !== "link" && !/[a-z0-9]/i.test(el.name)) return "This button has no readable label.";
  }
  if (action.type === "press_enter" && !el?.search) return "Pressing Enter here may send something.";
  if (action.type === "open") {
    const url = parseUrl(action.text);
    if (url && !isSearch(url) && !links.has(url.href) && !named(goal, url)) return "You did not mention this site.";
  }
  return action.risky ? "This may be hard to undo." : null;
}

export function parseUrl(text) {
  try {
    const url = new URL(/^https?:/i.test(text ?? "") ? text : `https://${text}`);
    return url.protocol === "http:" || url.protocol === "https:" ? url : null;
  } catch { return null; }
}
const isSearch = (u) => /^(www\.)?(google\.com|bing\.com|duckduckgo\.com)$/.test(u.hostname) && ["/", "/search"].includes(u.pathname);
/** "gmail" in the goal covers mail.google.com only if the site name itself was said. No extra data may ride along in the address. */
function named(goal, url) {
  const site = url.hostname.replace(/^www\./, "");
  const words = goal.toLowerCase();
  const said = words.includes(site) || (site.split(".")[0].length > 3 && words.includes(site.split(".")[0])) || (site === "mail.google.com" && words.includes("gmail"));
  return said && !url.search && url.pathname.length < 40;
}

/** A spoken or typed yes. Anything longer or unclear is not a yes. */
export const isYes = (t) => /^(yes|yeah|yep|ok|okay|sure|go ahead|do it|send it|yes,? (please|go ahead|do it|send it|submit it))[.!]*$/i.test(t.trim());
export const isNo = (t) => /^(no|nope|stop|don'?t|cancel|wait|no,? (don'?t|stop|thanks|wait))\b[^]*$/i.test(t.trim());
