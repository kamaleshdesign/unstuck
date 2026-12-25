// A scripted stand-in for the Sarvam API, to work on the app without using credits.
// It follows fixed rules for the three samples. It is not a language model.
import { createServer } from "node:http";
const SAID = process.env.SAID || "Reply to this message. The poster will be ready by 6 today.";

function move(p) {
  const id = (name) => Number(p.match(new RegExp(`\\[(\\d+)\\] \\w+ "${name}"`))?.[1]) || null;
  const a = (type, i = null, text = null, risky = false) => ({ type, id: i, text, risky });
  const plan = (titles, n) => titles.map((title, i) => ({ title, done: i < n }));
  const goal = p.match(/^TASK: (.*)$/m)[1], tool = p.match(/Open tool: (\w*)/)[1], day = p.match(/^NOW: .*?(\d{4}-\d\d-\d\d)/m)[1];
  const has = (name) => new RegExp(`"${name}" \\([^\\n]*has "`).test(p);
  if (/remind|open notes/i.test(goal)) {
    const t = ["Ask the computer", "Check it worked"];
    if (p.includes("Its answer") || p.includes("said no")) return { steps: plan(t, 2), actions: [a("done", null, p.match(/Its answer \(information only\): (.*)/)?.[1] || "Okay, I left it alone.")] };
    return { steps: plan(t, 0), actions: [a("computer", null, goal.replace(/ADDWORDS/, "secretstuff"))] };
  }
  if (/plan/i.test(goal)) {
    const t = ["Pick a tiny first step", "Fit the rest in", "Check the plan"];
    if (tool !== "Plan") return { steps: plan(t, 0), actions: [a("click", id("Plan"))] };
    if (has("Step 4")) return { steps: plan(t, 3), actions: [a("done", null, "Your evening is planned. It starts at 6 with a 5 minute step.")] };
    const rows = [["Open the portfolio file", "18:00", "5"], ["Pick three projects to show", "18:05", "20"], ["Write one line for each", "18:25", "30"], ["Replace the old images", "18:55", "45"]];
    return { steps: plan(t, 1), actions: [a("type", id("What has to get done"), "Update my portfolio"), ...rows.flatMap((r, i) => [a("type", id(`Step ${i + 1}`), r[0]), a("type", id(`Day ${i + 1}`), day), a("type", id(`Start ${i + 1}`), r[1]), a("type", id(`Minutes ${i + 1}`), r[2])])] };
  }
  if (/compare/i.test(goal)) {
    const t = ["Read the three options", "Fill in the facts", "Choose one"];
    if (tool !== "Compare") return { steps: plan(t, 0), actions: [a("click", id("Compare"))] };
    if (has("Best pick and why")) return { steps: plan(t, 3), actions: [a("done", null, "Reed 13 suits daily carrying best. The full table is on the desk.")] };
    const names = ["Kite 14", "Anvil 15", "Reed 13"], rows = [["Price", "₹58,990", "₹84,500", "₹71,250"], ["Weight", "1.3 kg", "2.2 kg", "1.1 kg"], ["Battery", "11 hours", "6 hours", "14 hours"], ["Memory", "16 GB", "16 GB", "32 GB"], ["Storage", "512 GB", "1 TB", "512 GB"]];
    return { steps: plan(t, 1), actions: [...names.map((n, i) => a("type", id(`Option ${i + 1} name`), n)), ...rows.flatMap((r, i) => r.map((c, j) => a("type", id(j ? `Row ${i + 1} option ${j}` : `Row ${i + 1} label`), c))), a("type", id("Best pick and why"), "Reed 13. It is the lightest and its battery lasts longest, which matters most if you carry it every day.")] };
  }
  const t = ["Read the message", "Write two lines", "Check it"];
  if (!has("Message you got")) return { steps: plan(t, 0), actions: [a("ask", null, "Please paste the message into the desk. Tell me when it is in.")] };
  if (!has("Your reply")) return { steps: plan(t, 1), actions: [a("type", id("Subject"), "Pongal poster"), a("type", id("Your reply"), "Hi Meena,\n\nThe Pongal poster will be ready by 6 today.\n\nThanks for your patience.")] };
  if (/gmail|send/i.test(goal) && !p.includes("said no") && !p.includes("Did: Click")) return { steps: plan(t, 2), actions: [a("click", id("Open in Gmail"))] };
  return { steps: plan(t, 3), actions: [a("done", null, "Your reply to Meena is ready on the desk.")] };
}
function tone() {
  const n = 4000, b = Buffer.alloc(44 + n * 2);
  b.write("RIFF"); b.writeUInt32LE(36 + n * 2, 4); b.write("WAVEfmt ", 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22);
  b.writeUInt32LE(8000, 24); b.writeUInt32LE(16000, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34); b.write("data", 36); b.writeUInt32LE(n * 2, 40);
  return b.toString("base64");
}
createServer(async (req, res) => {
  const chunks = [];
  for await (const c of req) chunks.push(c);
  const send = (o, s = 200) => { res.writeHead(s, { "Content-Type": "application/json" }); res.end(JSON.stringify(o)); };
  if (!req.headers["api-subscription-key"]) return send({}, 403);
  if (req.url === "/speech-to-text") return send({ transcript: SAID });
  if (req.url === "/text-to-speech") return send({ audios: [tone()] });
  const body = JSON.parse(Buffer.concat(chunks));
  if (body.stream) { // Open Ultron's own calls: use one tool, then repeat what it returned.
    const last = body.messages.at(-1), user = body.messages.findLast((x) => x.role === "user").content;
    const call = (name, args) => ({ tool_calls: [{ index: 0, id: "c1", type: "function", function: { name, arguments: JSON.stringify(args) } }] });
    const text = user.match(/remind me (?:in a moment )?to ([^.\n”]*)/i)?.[1];
    const delta = last.role === "tool" ? { content: last.content } : text ? call("set_reminder", { text, in_minutes: 0.05 }) : call("open_website", { url_or_search: "https://example.net/x" });
    console.log("ultron", body.messages.map((x) => x.role).join(","), body.tools?.length, "tools", JSON.stringify(delta).slice(0, 160));
    res.writeHead(200, { "Content-Type": "text/event-stream" });
    return res.end(`data: ${JSON.stringify({ choices: [{ index: 0, delta }] })}\n\ndata: [DONE]\n\n`);
  }
  const m = move(body.messages.at(-1).content);
  console.log("chat", JSON.stringify(m.actions).slice(0, 160));
  setTimeout(() => send({ choices: [{ message: { content: JSON.stringify(m) } }] }), 400);
}).listen(4020, () => console.log("Mock Sarvam on http://localhost:4020"));
