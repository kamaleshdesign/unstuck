import { failed, keyFor } from "@/lib/guard";
import { transcribe } from "@/lib/sarvam";

export const maxDuration = 60;

export async function POST(req: Request) {
  try {
    const type = req.headers.get("content-type")?.split(";")[0] ?? "";
    const ext = ({ "audio/webm": "webm", "audio/mp4": "mp4" } as Record<string, string>)[type];
    const audio = await req.arrayBuffer();
    if (!ext || !audio.byteLength || audio.byteLength > 1_500_000) return Response.json({ error: "That recording could not be used. Try again." }, { status: 400 });
    return Response.json({ text: await transcribe(keyFor(req), new Blob([audio], { type }), ext) });
  } catch (e) { return failed(e); }
}
