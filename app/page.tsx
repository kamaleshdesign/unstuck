import { Doorway, Icon, Ornament, Rosette, Sparkle } from "@/components/Art";
import BigWord from "@/components/BigWord";
import Hero from "@/components/Hero";
import Stage from "@/components/Stage";

const MODELS = [
  { name: "Saaras", art: "hear", n: 12, k: 0.3, line: "Hears you. Speak the way you would to a friend.", rows: ["Your task", "Your answers", "Your yes or no"] },
  { name: "Sarvam-105B", art: "think", n: 8, k: 0.42, line: "Works out what to do next, one small move at a time.", rows: ["Splits the task into steps", "Picks each move on the desk", "Asks when something is missing"] },
  { name: "Bulbul", art: "talk", n: 6, k: 0.6, line: "Talks back, so you can keep your eyes on the desk.", rows: ["Asks its questions", "Asks for your yes", "Tells you when it is done"] },
];

export default function Home() {
  return (
    <>
      <p className="strip"><Sparkle /><Sparkle /><Sparkle /><span>Made for the Sarvam Year-End Hackathon. <a href="#watch">See it work</a></span><Sparkle /><Sparkle /><Sparkle /></p>
      <header className="nav"><div>
        <a className="logo" href="/">Unstuck</a>
        <nav><a href="#watch">Watch it work</a><a href="#how">How it works</a><a href="#yes">Your yes</a><a href="#models">Models</a></nav>
        <span className="navend"><a className="pill dark" href="/app">Open the desk</a><a className="pill light" href="#places">Extension</a></span>
      </div></header>
      <div className="sky" aria-hidden="true" />
      <main>
        <Hero />

        <section id="watch" className="watch">
          <h2>One knot for each step.<br />Watch them come undone.</h2>
          <Stage />
        </section>

        <section id="how" className="band">
          <div className="bandhead"><div><h2>From “later” to done</h2><p>Four moments, usually in one sitting. You talk at the start and agree at the end.</p></div><a className="pill light" href="/app">Try your own task</a></div>
          <ol className="flow">
            <li className="rose" tabIndex={0}><small>01</small><h3>Say it</h3><p>Speak or type the task you have been avoiding.</p>
              <div className="mini"><p className="said">“Reply to Meena. The poster will be ready by 6.”</p></div></li>
            <li className="leaf" tabIndex={0}><small>02</small><h3>See it shrink</h3><p>It becomes a few tiny steps. The first one is easy.</p>
              <div className="mini"><ul><li>Read the message</li><li>Write two lines</li><li>Check it</li></ul></div></li>
            <li className="peri" tabIndex={0}><small>03</small><h3>Watch it happen</h3><p>The pointer fills in the desk in front of you.</p>
              <div className="mini"><b>Pongal poster</b><p>Hi Meena,<br />The Pongal poster will be ready by 6 today.</p><svg className="point" viewBox="0 0 30 34" aria-hidden="true"><path d="M3 2 27 19 16 20.5 10.5 31Z" fill="#ee7944" stroke="#fff" strokeWidth="2.5" strokeLinejoin="round" /></svg></div></li>
            <li className="gold" tabIndex={0}><small>04</small><h3>Give your yes</h3><p>Nothing opens or saves until you agree.</p>
              <div className="mini"><b>Open in Gmail?</b><p>You still press Send there.</p><span className="pill dark">Yes, do it</span></div></li>
          </ol>
        </section>

        <section id="yes" className="band yes">
          <h2>Nothing leaves without your yes</h2>
          <div className="yesgrid">
            <div className="door" role="img" aria-label="Example of a permission question: Click Open in Gmail, with the full reply shown, and the choices Yes or No.">
              <Doorway /><Rosette n={10} k={0.36} />
              <div className="ask" aria-hidden="true"><h3>Click “Open in Gmail”</h3><p>You still press Send there.</p>
                <dl><div><dt>Your reply</dt><dd>Hi Meena, the poster will be ready by 6 today.</dd></div></dl><div className="askbtns"><span className="pill dark">Yes, do it</span><span className="pill light">No</span></div></div>
            </div>
            <div>
              <dl className="stars">
                <div><Sparkle /><dt>It stops at the door</dt><dd>Before anything opens, saves or sends, you see the exact words. Say yes or no out loud, or tap.</dd></div>
                <div><Sparkle /><dt>The rule is in the code</dt><dd>The model cannot decide to skip the question.</dd></div>
                <div><Sparkle /><dt>You can always change it</dt><dd>Everything on the desk is yours to edit, before and after.</dd></div>
              </dl>
              <a className="pill dark wide" href="/app">Open the desk</a>
            </div>
          </div>
          <ul className="chips"><li className="c-blue"><Icon name="hand" />Asks first</li><li className="c-rose"><Icon name="stop" />Stops any time</li><li className="c-green"><Icon name="home" />Saved in your browser</li><li className="c-gold"><Icon name="key" />No account needed</li></ul>
        </section>

        <section id="models" className="band models">
          <h2>Three Sarvam models, one conversation</h2>
          <div className="modelgrid">{MODELS.map((m) => <article key={m.name}>
            <div className={`tile ${m.art}`}><Rosette n={m.n} k={m.k} className="far" /><Rosette n={m.n} k={m.k} /></div>
            <h3>{m.name}</h3><p>{m.line}</p><ul>{m.rows.map((r) => <li key={r}>{r}</li>)}</ul></article>)}</div>
        </section>

        <section id="places" className="band places">
          <h2>Use it here, or on other websites</h2>
          <div className="placegrid">
            <article><div className="tile talkblue"><Rosette n={9} k={0.38} /></div><div><h3>On this website</h3><p>Replies, plans and comparisons on the desk. Nothing to install.</p><a href="/app">Open the desk</a></div></article>
            <article><div className="tile think"><Rosette n={7} k={0.5} /></div><div><h3>Chrome extension</h3><p>An early version that works on the page you are on. Load the unzipped folder in Developer mode. It needs your own Sarvam API key.</p><a href="/unstuck-extension.zip" download>Download the extension</a></div></article>
          </div>
        </section>
      </main>
      <footer className="foot">
        <div className="footrow"><p>Runs on Saaras, Sarvam-105B and Bulbul. An independent entry in the Sarvam Year-End Hackathon, not an official Sarvam product.</p>
          <nav aria-label="Footer"><a href="/app">Open the desk</a><a href="#how">How it works</a><a href="#yes">Your yes</a><a href="#places">Chrome extension</a></nav></div>
        <BigWord />
      </footer>
    </>
  );
}
