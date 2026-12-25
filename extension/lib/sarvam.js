// Every Sarvam API call. The key belongs to the person using the extension and stays in their browser.
export class SarvamError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}

async function call(path, body, signal) {
  const { key, base } = await chrome.storage.local.get(["key", "base"]);
  if (!key) throw new SarvamError(403, "Add your Sarvam API key in Settings first.");
  for (let attempt = 0; ; attempt++) {
    const form = body instanceof FormData;
    let res;
    try {
      res = await fetch((base || "https://api.sarvam.ai") + path, {
        method: "POST",
        headers: { "api-subscription-key": key, ...(form ? {} : { "Content-Type": "application/json" }) },
        body: form ? body : JSON.stringify(body),
        signal: AbortSignal.any([signal ?? new AbortController().signal, AbortSignal.timeout(45_000)]),
      });
    } catch (e) {
      if (signal?.aborted) throw e;
      throw new SarvamError(0, e.name === "TimeoutError" ? "Sarvam took too long to answer. Try again." : "Could not reach Sarvam. Check your connection.");
    }
    if (res.ok) return res.json();
    console.warn("Sarvam", path, res.status, (await res.text()).slice(0, 300));
    if ((res.status === 429 || res.status === 503) && attempt < 2) {
      await new Promise((r) => setTimeout(r, 1000 * 2 ** attempt));
      continue;
    }
    throw new SarvamError(res.status, {
      402: "Your Sarvam credits have run out.",
      403: "Sarvam did not accept the API key. Check it in Settings.",
      429: "Sarvam is limiting requests. Wait a minute, then try again.",
    }[res.status] ?? `Sarvam returned an error (${res.status}). Try again.`);
  }
}

/** Saaras: speech to text. At most 30 seconds. */
export async function transcribe(blob, signal) {
  const form = new FormData();
  form.append("file", new Blob([blob], { type: "audio/webm" }), "speech.webm");
  form.append("model", "saaras:v4");
  form.append("mode", "transcribe");
  form.append("language_code", "en-IN");
  return ((await call("/speech-to-text", form, signal)).transcript ?? "").trim();
}

/** Bulbul: text to an audio URL. */
export async function speech(text, signal) {
  const out = await call("/text-to-speech", {
    text: text.slice(0, 600), language_code: "en-IN", model: "bulbul:v4-flash",
    speaker: "simran_en_customer", output_audio_codec: "mp3",
  }, signal);
  return `data:audio/mpeg;base64,${out.audios[0]}`;
}

/** Sarvam-105B: JSON that follows the schema and passes `usable`. */
export async function decide(system, user, schema, usable, signal) {
  // Thinking shares the token budget with the answer, so later tries turn it off.
  for (const reasoning_effort of ["low", null, null]) {
    const out = await call("/v2/chat/completions", {
      model: "sarvam-105b",
      messages: [{ role: "system", content: system }, { role: "user", content: user }],
      temperature: 0.1, max_tokens: 4000, reasoning_effort,
      response_format: { type: "json_schema", json_schema: { name: "next_move", schema, strict: true } },
    }, signal);
    try {
      const answer = JSON.parse(out.choices?.[0]?.message?.content ?? "");
      if (usable(answer)) return answer;
    } catch { /* cut-off answer: try again */ }
  }
  throw new SarvamError(502, "Sarvam-105B did not give a clear next step. Try saying the task another way.");
}
