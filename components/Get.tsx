import { FIGMA_PROVEN } from "./flags";
import { REPO } from "./Header";

export default function Get() {
  return (
    <section className="get" aria-labelledby="get-title">
      <h2 id="get-title">Say “Hey Unstuck”, or hold control, option and space.</h2>
      <p>You need an Apple silicon Mac with macOS 15 or later, and a Sarvam API key. Video needs DaVinci Resolve Studio 21.1.{FIGMA_PROVEN && " Design needs the Figma desktop app."}</p>
      <a className="pill dark" href={REPO}>See it on GitHub</a>
      <p className="models">Hears with Saaras, thinks with Sarvam-105B, speaks with Bulbul.</p>
      <p>Next: every app on your Mac.</p>
    </section>
  );
}
