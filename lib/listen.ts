/** Records one spoken sentence and stops by itself when the person goes quiet. */
export async function listen({ onLevel, signal }: { onLevel: (l: number) => void; signal: AbortSignal }): Promise<Blob | null> {
  const stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true } });
  const audio = new AudioContext();
  const meter = audio.createAnalyser();
  meter.fftSize = 1024;
  audio.createMediaStreamSource(stream).connect(meter);
  const wave = new Float32Array(meter.fftSize);
  const mimeType = ["audio/webm;codecs=opus", "audio/mp4"].find((t) => MediaRecorder.isTypeSupported(t));
  const rec = new MediaRecorder(stream, { mimeType, audioBitsPerSecond: 48_000 });
  try {
    const blob = new Promise<Blob>((r) => (rec.ondataavailable = (e) => r(e.data)));
    rec.start();
    const began = performance.now();
    let spoke = false, last = began, floor = 0.01;
    await new Promise<void>((done) => {
      const timer = setInterval(() => {
        meter.getFloatTimeDomainData(wave);
        const level = Math.sqrt(wave.reduce((s, v) => s + v * v, 0) / wave.length), now = performance.now();
        onLevel(Math.min(1, level * 8));
        floor = Math.min(0.03, floor * 0.98 + Math.min(level, floor * 2) * 0.02); // Slowly learns the room noise.
        if (level > Math.max(0.015, floor * 2.5)) { spoke = true; last = now; }
        // Saaras takes at most 30 seconds.
        if (signal.aborted || now - began > 28_000 || (spoke && now - last > 1600) || (!spoke && now - began > 7000)) { clearInterval(timer); done(); }
      }, 60);
    });
    rec.stop();
    const out = await blob;
    return spoke ? out : null;
  } finally {
    onLevel(0);
    stream.getTracks().forEach((t) => t.stop());
    void audio.close();
  }
}
