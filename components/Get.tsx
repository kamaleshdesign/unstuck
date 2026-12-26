import { FIGMA_PROVEN } from "./flags";
import { DOWNLOAD } from "./Header";

export default function Get() {
  return (
    <section className="get" aria-labelledby="get-title">
      <h2 id="get-title">Say “Hey Unstuck”, or hold control, option and space.</h2>
      <p>You need an Apple silicon Mac with macOS 15 or later, and a Sarvam API key. Video needs DaVinci Resolve Studio 21.1.{FIGMA_PROVEN && " Design needs the Figma desktop app."}</p>
      <a className="pill dark" href={DOWNLOAD}>Download for Mac</a>
      <ol className="install">
        <li>Open Unstuck.dmg and drag Unstuck into Applications.</li>
        <li>Open Unstuck. The first time, your Mac will stop it.</li>
        <li>Go to System Settings, Privacy &amp; Security, and choose Open Anyway.</li>
      </ol>
      <p>Next: every app on your Mac.</p>
    </section>
  );
}
