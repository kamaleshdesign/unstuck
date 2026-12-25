// A scripted stand-in for the Sarvam API, to work on the app without using credits.
// It follows fixed rules for the three samples. It is not a language model.
import { createServer } from "node:http";
const SAID = process.env.SAID || "Reply to this message. The poster will be ready by 6 today.";

const number = (rows) => Object.assign({}, ...rows.map((r, i) => Object.fromEntries(Object.entries(r).map(([k, v]) => [`${k}_${i + 1}`, v]))));
function result(kind, p) {
  const goal = p.match(/^TASK: (.*)$/m)[1], day = p.match(/^NOW: .*?(\d{4}-\d\d-\d\d)/m)[1];
  if (kind === "pick") {
    if (/remind|open notes/i.test(goal)) return { tool: "Computer", instruction: goal };
    return { tool: /plan/i.test(goal) ? "Plan" : /compare/i.test(goal) ? "Compare" : "Reply", instruction: "" };
  }
  if (kind === "plan") return {
    question: "", task: "Update my portfolio", finish_by: "20:00", summary: "Your evening is planned. It starts at 6 with a 5 minute step.",
    start: "18:00", ...number([["Open the portfolio file", "18:00", 5], ["Pick three projects to show", "18:05", 20], ["Write one line for each", "18:25", 30], ["Replace the old images", "18:55", 45]].map(([step, , minutes]) => ({ step: `${step} | ${minutes}` }))),
  };
  if (kind === "compare") return {
    question: "", name_1: "Kite 14", name_2: "Anvil 15", name_3: "Reed 13", best: "Reed 13", summary: "Reed 13 suits daily carrying best. The full table is on the desk.",
    why: "It is the lightest and its battery lasts longest, which matters most if you carry it every day.",
    ...number([["Price", "₹58,990", "₹84,500", "₹71,250"], ["Weight", "1.3 kg", "2.2 kg", "1.1 kg"], ["Battery", "11 hours", "6 hours", "14 hours"], ["Memory", "16 GB", "16 GB", "32 GB"], ["Storage", "512 GB", "1 TB", "512 GB"]].map((r) => ({ fact: r.join(" | ") }))),
  };
  return { question: "", subject: "Pongal poster", reply: "Hi Meena,\n\nThe Pongal poster will be ready by 6 today.\n\nThanks for your patience.\n[Your name]", summary: "Your reply to Meena is ready on the desk." };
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
  const kind = body.response_format.json_schema.name, m = result(kind, body.messages.at(-1).content);
  console.log("chat", kind);
  setTimeout(() => send({ choices: [{ message: { content: JSON.stringify(m) } }] }), 400);
}).listen(4020, () => console.log("Mock Sarvam on http://localhost:4020"));
