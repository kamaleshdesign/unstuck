import { computerFor, helper } from "@/lib/computer";
import { failed } from "@/lib/guard";

export const maxDuration = 60;
const off = () => Response.json({ error: "Using the computer only works when Unstuck runs on it." }, { status: 404 });

/** Asks the helper to do one thing, or answers its yes or no question. */
export async function POST(req: Request) {
  const url = computerFor(req);
  if (!url || !req.headers.get("content-type")?.startsWith("application/json")) return off();
  try {
    const b = await req.json();
    if (typeof b.text !== "string" || !b.text.trim() || typeof b.id !== "string") return Response.json({ error: "Nothing to do." }, { status: 400 });
    const out = await helper(url, "/ask", { id: b.id.slice(0, 64), text: b.text.slice(0, 1000) });
    return Response.json({ text: String(out.text ?? "").slice(0, 1500), pending: out.pending === true });
  } catch (e) { return failed(e); }
}

/** Reminders that are due now. */
export async function GET(req: Request) {
  const url = computerFor(req);
  if (!url) return Response.json({ on: false, due: [] });
  try { return Response.json({ on: true, due: (await helper(url, "/reminders")).due }); }
  catch { return Response.json({ on: true, due: [] }); }
}
