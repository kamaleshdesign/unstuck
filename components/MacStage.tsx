"use client";
import { useEffect, useRef, useState } from "react";
import { FIGMA_PROVEN } from "./flags";
import OpenApp from "./scenes/OpenApp";
import Poster from "./scenes/Poster";
import Video from "./scenes/Video";

const SCENES = [OpenApp, Video, ...(FIGMA_PROVEN ? [Poster] : [])];
/** Room for the Mac to stay put while the page scrolls. Smaller screens get the scenes one below another. */
const ROOMY = "(min-width: 900px) and (min-height: 700px) and (prefers-reduced-motion: no-preference)";

/** The drawn Mac that obeys a voice. Everything the page says about features is shown here. */
export default function MacStage() {
  const box = useRef<HTMLElement>(null);
  const [sticky, setSticky] = useState(false);
  const [on, setOn] = useState(0);

  useEffect(() => {
    const roomy = matchMedia(ROOMY);
    // One scene for each screenful of scrolling.
    const scroll = () => {
      const r = box.current!.getBoundingClientRect(), travel = r.height - innerHeight;
      const part = travel > 0 ? Math.min(0.999, Math.max(0, -r.top / travel)) : 0;
      setOn(Math.floor(part * SCENES.length));
    };
    const fit = () => { setSticky(roomy.matches); scroll(); };
    fit();
    roomy.addEventListener("change", fit);
    addEventListener("scroll", scroll, { passive: true });
    return () => { roomy.removeEventListener("change", fit); removeEventListener("scroll", scroll); };
  }, []);

  return (
    <section ref={box} className="macstage" data-sticky={sticky} style={sticky ? { height: `${SCENES.length * 100}svh` } : undefined} aria-labelledby="macstage-title">
      <h2 id="macstage-title" className="sr">What Unstuck does</h2>
      <div className="macpin">
        {SCENES.map((Say, i) => <Say key={i} active={!sticky || i === on} />)}
      </div>
    </section>
  );
}
