import { SarvamError } from "./sarvam";

/**
 * The computer helper's address, or null. It is only used when this site is opened on the same computer,
 * so a public copy of the app, or another device on the network, can never reach it.
 */
export function computerFor(req: Request): string | null {
  const url = process.env.COMPUTER_URL;
  const host = req.headers.get("host") ?? "", origin = req.headers.get("origin");
  if (!url || !/^(localhost|127\.0\.0\.1)(:\d+)?$/.test(host) || (origin && origin !== `http://${host}`)) return null;
  return url.replace(/\/$/, "");
}

export async function helper(url: string, path: string, body?: object): Promise<any> {
  let res: Response;
  try {
    res = await fetch(url + path, { method: body ? "POST" : "GET", headers: body && { "Content-Type": "application/json" }, body: body && JSON.stringify(body), cache: "no-store", signal: AbortSignal.timeout(body ? 55_000 : 3000) });
  } catch { throw new SarvamError(503, "The computer helper is not running. Start it with: npm run computer"); }
  if (!res.ok) throw new SarvamError(502, "The computer helper could not finish that. Try again.");
  return res.json();
}
