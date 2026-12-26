import { REPO } from "./Header";

export default function Hero() {
  return (
    <section className="hero">
      <h1>Say the task. Your Mac starts it.</h1>
      <p className="lead">Unstuck is a voice agent for your Mac. Say Hey Unstuck, and it opens your apps and edits your video.</p>
      <a className="pill dark" href={REPO}>See it on GitHub</a>
    </section>
  );
}
