import { SarvamError } from "./sarvam";

const hits = new Map<string, number[]>();

/**
 * Picks the key for this request. Visitors share the app's key up to an hourly limit, or bring their own.
 * The count lives in this server's memory, so it slows abuse down but is not an exact quota.
 */
export function keyFor(req: Request): string {
  const own = req.headers.get("x-sarvam-key")?.trim();
  if (own) return own.slice(0, 200);
  const key = process.env.SARVAM_API_KEY;
  if (!key) throw new SarvamError(403, "No Sarvam key yet. Add yours in Settings.");
  const who = req.headers.get("x-forwarded-for")?.split(",")[0].trim() || "local";
  const hourAgo = Date.now() - 3_600_000;
  const recent = (hits.get(who) ?? []).filter((t) => t > hourAgo);
  if (recent.length >= Number(process.env.HOURLY_LIMIT || 80)) throw new SarvamError(429, "You have used this hour's free tries. Add your own Sarvam key in Settings to continue.");
  hits.set(who, [...recent, Date.now()]);
  if (hits.size > 5000) for (const [k, v] of hits) if (v.at(-1)! < hourAgo) hits.delete(k);
  return key;
}

export function failed(e: unknown) {
  if (!(e instanceof SarvamError)) console.error(e);
  const known = e instanceof SarvamError;
  return Response.json({ error: known ? e.message : "Something went wrong. Try again.", detail: known ? e.detail : undefined }, { status: known && e.status >= 400 ? e.status : 500 });
}
