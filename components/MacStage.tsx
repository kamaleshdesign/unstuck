import Video from "./scenes/Video";

/** The drawn Mac that obeys a voice. Everything the page says about features is shown here. */
export default function MacStage() {
  return (
    <section className="macstage" aria-labelledby="macstage-title">
      <h2 id="macstage-title" className="sr">What Unstuck does</h2>
      <Video />
    </section>
  );
}
