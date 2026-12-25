import type { Move } from "./types";

const KEY = "unstuck-key";
export const ownKey = { get: () => localStorage.getItem(KEY) ?? "", set: (k: string) => (k ? localStorage.setItem(KEY, k) : localStorage.removeItem(KEY)) };

async function post(path: string, body: BodyInit, type: string, signal?: AbortSignal) {
  const key = ownKey.get();
  let res: Response;
  try {
    res = await fetch(path, { method: "POST", body, signal, headers: { "Content-Type": type, ...(key ? { "x-sarvam-key": key } : {}) } });
  } catch (e) {
    if (signal?.aborted) throw e;
    throw new Error("Could not reach Unstuck. Check your connection.");
  }
  if (!res.ok) throw new Error((await res.json().catch(() => null))?.error ?? "Something went wrong. Try again.");
  return res;
}
export const nextMove = async (body: object, signal: AbortSignal): Promise<Move> => (await post("/api/next", JSON.stringify(body), "application/json", signal)).json();
export const askComputer = async (body: { id: string; text: string }, signal: AbortSignal): Promise<{ text: string; pending: boolean }> => (await post("/api/computer", JSON.stringify(body), "application/json", signal)).json();
export const hear = async (b: Blob): Promise<string> => (await (await post("/api/hear", b, b.type.split(";")[0])).json()).text;
export const say = async (text: string): Promise<Blob> => (await post("/api/say", JSON.stringify({ text }), "application/json")).blob();
