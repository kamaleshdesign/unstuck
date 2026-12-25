import { failed, keyFor } from "@/lib/guard";
import { speech } from "@/lib/sarvam";

export const maxDuration = 60;

export async function POST(req: Request) {
  try {
    const { text } = await req.json();
    if (typeof text !== "string" || !text.trim()) return Response.json({ error: "Nothing to say." }, { status: 400 });
    const audio = await speech(keyFor(req), text.slice(0, 400));
    return new Response(new Uint8Array(audio), { headers: { "Content-Type": "audio/mpeg" } });
  } catch (e) { return failed(e); }
}
