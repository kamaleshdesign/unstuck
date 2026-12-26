/** The question the app asks before it exports, with its own words. A picture: nothing here can be pressed. */
export default function YesCard() {
  return (
    <section className="charge" aria-labelledby="charge-title">
      <div className="yescard" role="img" aria-label="Unstuck asks: Export “Test clip - Unstuck 1.mp4” to Movies, Unstuck Exports? The choices are Yes and No.">
        <p className="q">Export “Test clip - Unstuck 1.mp4” to Movies, Unstuck Exports?</p>
        <p className="answers"><span className="yes">Yes</span><span className="no">No</span><small>Say it, or press Return or Esc.</small></p>
      </div>
      <h2 id="charge-title">It asks before it sends, saves over or deletes anything.</h2>
    </section>
  );
}
