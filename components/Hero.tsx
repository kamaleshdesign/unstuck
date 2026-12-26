import { FIGMA_PROVEN } from "./flags";

export default function Hero() {
  return (
    <section className="hero">
      <h1>Say the task. Your Mac starts it.</h1>
      <p className="lead">Unstuck is a voice agent for your Mac. Say Hey Unstuck, and it {FIGMA_PROVEN ? "opens your apps, edits your video and designs in Figma." : "opens your apps and edits your video."}</p>
    </section>
  );
}
