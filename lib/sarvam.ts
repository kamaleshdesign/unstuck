export class SarvamError extends Error {
  constructor(public status: number, message: string, public detail?: string) { super(message); }
}

const MESSAGES: Record<number, string> = {
  402: "The Sarvam credits for this app have run out.",
  403: "Sarvam did not accept the API key.",
  429: "Sarvam is limiting requests. Wait a minute, then try again.",
};

async function call(key: string, path: string, body: FormData | object): Promise<any> {
  const form = body instanceof FormData;
  for (let attempt = 0; ; attempt++) {
    let res: Response;
    try {
      res = await fetch((process.env.SARVAM_BASE_URL || "https://api.sarvam.ai") + path, {
        method: "POST",
        headers: { "api-subscription-key": key, ...(form ? {} : { "Content-Type": "application/json" }) },
        body: form ? body : JSON.stringify(body),
        signal: AbortSignal.timeout(40_000),
      });
    } catch { throw new SarvamError(504, "Sarvam took too long to answer. Try again."); }
    if (res.ok) return res.json();
    console.warn("Sarvam", path, res.status, (await res.text()).slice(0, 200));
    if ((res.status === 429 || res.status === 503) && attempt < 2) {
      await new Promise((r) => setTimeout(r, 1000 * 2 ** attempt));
      continue;
    }
    throw new SarvamError(res.status, MESSAGES[res.status] ?? "Sarvam returned an error. Try again.");
  }
}

/** Saaras: speech to text. At most 30 seconds. */
export async function transcribe(key: string, audio: Blob, ext: string): Promise<string> {
  const form = new FormData();
  form.append("file", audio, `speech.${ext}`);
  form.append("model", "saaras:v4");
  form.append("mode", "transcribe");
  form.append("language_code", "en-IN");
  return ((await call(key, "/speech-to-text", form)).transcript ?? "").trim();
}

/** Bulbul: text to MP3 bytes. */
export async function speech(key: string, text: string): Promise<Buffer> {
  const out = await call(key, "/text-to-speech", {
    text, language_code: "en-IN", model: "bulbul:v4-flash", speaker: "simran_en_customer", output_audio_codec: "mp3",
  });
  if (!out.audios?.[0]) throw new SarvamError(502, "No audio came back.");
  return Buffer.from(out.audios[0], "base64");
}

/** Sarvam-105B: JSON that follows the schema and passes `usable`. */
export async function decide<T>(key: string, ask: { name: string; system: string; schema: object }, user: string, usable: (a: any) => T | null): Promise<T> {
  let nudge = "";
  const tries: string[] = []; // Field names and sizes only, never the person's text.
  // Thinking shares the token budget with the answer, so the last try turns it off.
  for (const reasoning_effort of ["low", "low", null]) {
    const out = await call(key, "/v2/chat/completions", {
      model: "sarvam-105b",
      messages: [{ role: "system", content: ask.system }, { role: "user", content: user + nudge }],
      temperature: nudge ? 0.6 : 0.2, max_tokens: 4000, reasoning_effort,
      response_format: { type: "json_schema", json_schema: { name: ask.name, schema: ask.schema, strict: true } },
    });
    let answer: any = null;
    try {
      answer = JSON.parse(out.choices?.[0]?.message?.content ?? "");
      const good = usable(answer);
      if (good) return good;
    } catch { /* cut-off answer: try again */ }
    const empty = answer && typeof answer === "object" ? Object.keys(answer).filter((k) => k !== "question" && !answer[k]) : [];
    nudge = `\n\nYour last answer could not be used.${empty.length ? ` These were empty: ${empty.join(", ")}.` : ""} Write the full result now.`;
    tries.push(`${ask.name} ${out.choices?.[0]?.finish_reason} ${out.usage?.completion_tokens ?? "?"} tokens, empty: ${empty.join(" ") || "none"}`);
  }
  console.warn("Sarvam answers not usable:", tries);
  throw new SarvamError(502, "I could not work out the next step. Try saying the task another way.", tries.join(" / "));
}
