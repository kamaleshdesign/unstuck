import { run } from "./lib/agent.js";
import { createLine } from "./lib/line.js";
import { listen } from "./lib/listen.js";
import { isNo, isYes } from "./lib/safety.js";
import { speech, transcribe } from "./lib/sarvam.js";

const $ = (id) => document.getElementById(id);
const line = createLine($("line"));
const el = (tag, props = {}, ...kids) => { const n = Object.assign(document.createElement(tag), props); n.append(...kids); return n; };
const EXAMPLES = ["Reply to this mail and say the poster will be ready by 6", "Fill in this form with my details", "Compare the laptops on this page in a table"];

let task = null;    // AbortController of the running task
let hearing = null; // AbortController of the open microphone
let waiting = null; // Set while a question or approval is open: receives what the person says or types
let player = null;

const say = (title, status = "") => { $("title").textContent = title; $("status").textContent = status; };
const clearBody = () => $("body").replaceChildren();

async function speak(text) {
  player?.pause();
  if ($("sound").getAttribute("aria-pressed") !== "true") return;
  try {
    const mine = (player = new Audio());
    const url = await speech(text);
    if (player === mine) { mine.src = url; await mine.play(); }
  } catch (e) { console.warn("voice", e); } // The words are on screen, so a silent voice is not a failure.
}

function controls() {
  $("mic").textContent = hearing ? "Listening. Tap to finish" : waiting ? "Answer by voice" : "Say it";
  $("mic").hidden = !!task && !waiting;
  $("form").hidden = !!task && !waiting;
  $("stop").hidden = !task;
  $("text").placeholder = waiting ? "or type your answer" : "or type it";
}

function idle() {
  say("What are you putting off?");
  line.progress = 0;
  $("steps").replaceChildren();
  $("body").replaceChildren(el("p", { className: "hint", textContent: "For example" }),
    ...EXAMPLES.map((t) => el("button", { className: "example", textContent: t, onclick: () => { $("text").value = t; $("text").focus(); } })));
  controls();
}

function showSteps(steps) {
  $("steps").replaceChildren(...steps.map((s) => el("li", { className: s.done ? "done" : "", textContent: s.title })));
  line.progress = 0.12 + 0.75 * (steps.filter((s) => s.done).length / steps.length);
}

/** Opens a question. Resolves with the answer, or rejects when the task is stopped. */
function waitFor(signal) {
  return new Promise((resolve, reject) => {
    const end = (fn) => (v) => { signal.removeEventListener("abort", stopped); hearing?.abort(); waiting = null; line.busy = true; clearBody(); controls(); fn(v); };
    const stopped = () => end(reject)(signal.reason);
    signal.addEventListener("abort", stopped);
    line.busy = false;
    waiting = end(resolve);
    controls();
  });
}

const ui = {
  steps: showSteps,
  status: (t) => say("Working on it", t),
  async ask(question) {
    say(question);
    speak(question);
    const answer = await waitFor(task.signal);
    say("Working on it");
    return answer;
  },
  async approve({ label, why, site, content, address }) {
    say("Shall I do this?");
    $("body").replaceChildren(el("div", { className: "approve" },
      el("b", { textContent: label }), el("p", { textContent: `${site ? `On ${site}. ` : ""}${why}` }),
      ...(address ? [el("p", { className: "value", textContent: address })] : []),
      ...content.map((f) => el("div", { className: "value" }, el("small", { textContent: f.name || "Text" }), f.value)),
      el("div", { className: "pair" },
        el("button", { className: "yes", textContent: "Yes, do it", onclick: () => waiting?.("yes") }),
        el("button", { className: "line", textContent: "No", onclick: () => waiting?.("no") }))));
    speak(`${label.replace(/[“”]/g, "")}. Shall I go ahead?`);
    for (;;) {
      const card = $("body").firstChild;
      const answer = await waitFor(task.signal);
      if (isYes(answer) || isNo(answer)) { say("Working on it"); return isYes(answer); }
      $("body").replaceChildren(card);
      say("Shall I do this?", `I heard “${answer}”. Please say yes or no.`);
    }
  },
};

async function start(goal) {
  const { key, about } = await chrome.storage.local.get(["key", "about"]);
  if (!key) return chrome.runtime.openOptionsPage();
  // The tab parameter lets tests run the panel in a tab of its own.
  const tabId = Number(new URLSearchParams(location.search).get("tab")) || (await chrome.tabs.query({ active: true, currentWindow: true }))[0].id;
  const mine = (task = new AbortController());
  const began = Date.now();
  clearBody(); $("steps").replaceChildren();
  say("Working on it", goal);
  line.progress = 0.08; line.busy = true;
  controls();
  speak("On it.");
  try {
    const { text, table } = await run({ goal, about, tabId, ui, signal: mine.signal });
    const time = span(Date.now() - began);
    document.querySelectorAll("#steps li").forEach((li) => (li.className = "done"));
    line.progress = 1;
    say("Unstuck", text);
    $("body").replaceChildren(el("p", { className: "time", textContent: `That took ${time}.` }), ...(table ? [tableView(table)] : []));
    speak(`${text} That took ${time}.`);
  } catch (e) {
    clearBody();
    if (mine.signal.aborted) { say("Stopped", "Nothing more will happen on the page."); line.progress = 0; }
    else { console.error(e); say("I got stuck", e.message || "Something went wrong. Try again."); }
  }
  task = null; line.busy = false;
  controls();
}

function span(ms) {
  const s = Math.max(1, Math.round(ms / 1000)), m = Math.floor(s / 60);
  const part = (n, w) => `${n} ${w}${n === 1 ? "" : "s"}`;
  return m ? `${part(m, "minute")}${s % 60 ? ` ${part(s % 60, "second")}` : ""}` : part(s, "second");
}

function tableView({ columns, rows }) {
  const copy = el("button", { className: "line", textContent: "Copy table" });
  copy.onclick = async () => {
    await navigator.clipboard.writeText([columns, ...rows].map((r) => r.join("\t")).join("\n"));
    copy.textContent = "Copied";
  };
  return el("div", {}, el("div", { className: "scroll", tabIndex: 0 }, el("table", {},
    el("thead", {}, el("tr", {}, ...columns.map((c) => el("th", { textContent: c, scope: "col" })))),
    el("tbody", {}, ...rows.map((r) => el("tr", {}, ...r.map((c) => el("td", { textContent: c })))))) ), copy);
}

function submit(text) {
  text = text.trim();
  if (!text) return;
  $("text").value = "";
  if (waiting) waiting(text); else if (!task) start(text);
}

$("mic").onclick = async () => {
  if (hearing) return hearing.abort();
  player?.pause();
  const mine = (hearing = new AbortController());
  const forAnswer = waiting;
  controls();
  try {
    const blob = await listen({ signal: mine.signal, onLevel: (l) => (line.level = l) });
    if (waiting !== forAnswer) return; // Answered with a button meanwhile.
    if (!blob) return void ($("status").textContent = "I did not hear anything. Try again.");
    $("status").textContent = "Writing down what you said";
    const text = await transcribe(blob);
    if (waiting !== forAnswer) return;
    if (text) submit(text); else $("status").textContent = "I did not catch that. Try again.";
  } catch (e) {
    // The panel cannot show Chrome's microphone question, so a full page asks once.
    if (e.name === "NotAllowedError") chrome.tabs.create({ url: "settings.html#mic" });
    else $("status").textContent = e.name === "NotFoundError" ? "No microphone found." : e.message;
  } finally { if (hearing === mine) hearing = null; controls(); }
};
$("form").onsubmit = (e) => { e.preventDefault(); submit($("text").value); };
$("stop").onclick = () => { player?.pause(); task?.abort(); };
$("settings").onclick = () => chrome.runtime.openOptionsPage();
$("sound").onclick = () => {
  const on = $("sound").getAttribute("aria-pressed") !== "true";
  setSound(on); chrome.storage.local.set({ quiet: !on });
  if (!on) player?.pause();
};
const setSound = (on) => { $("sound").setAttribute("aria-pressed", on); $("sound").textContent = on ? "Voice on" : "Voice off"; };
addEventListener("keydown", (e) => { if (e.key === "Escape" && task) $("stop").click(); });

setSound(!(await chrome.storage.local.get("quiet")).quiet);
idle();
