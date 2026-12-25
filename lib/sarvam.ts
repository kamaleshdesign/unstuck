export class SarvamError extends Error {
  constructor(public status: number, message: string) { super(message); }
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
export async function decide(key: string, system: string, user: string, schema: object, usable: (a: any) => boolean): Promise<any> {
  // Thinking shares the token budget with the answer, so the second try turns it off.
  for (const reasoning_effort of ["low", null]) {
    const out = await call(key, "/v2/chat/completions", {
      model: "sarvam-105b",
      messages: [{ role: "system", content: system }, { role: "user", content: user }],
      temperature: 0.1, max_tokens: 4000, reasoning_effort,
      response_format: { type: "json_schema", json_schema: { name: "next_move", schema, strict: true } },
    });
    try {
      const answer = JSON.parse(out.choices?.[0]?.message?.content ?? "");
      if (usable(answer)) return answer;
    } catch { /* cut-off answer: try again */ }
  }
  throw new SarvamError(502, "I could not work out the next step. Try saying the task another way.");
}
