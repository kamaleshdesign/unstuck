"use client";
import { useCallback, useEffect, useState } from "react";
import { FIGMA_PROVEN } from "./flags";
import OpenApp from "./scenes/OpenApp";
import Poster from "./scenes/Poster";
import { Finished } from "./scenes/Scene";
import Video from "./scenes/Video";

const SCENES = [OpenApp, Video, ...(FIGMA_PROVEN ? [Poster] : [])];
/** How long a result stays before the next sentence is said. */
const PAUSE = 1600;

/**
 * The drawn Mac that obeys a voice. One Mac carries out the sentences one after another, like a video.
 * Without motion or without JavaScript they are stacked, each showing its result.
 */
export default function MacStage() {
  const [one, setOne] = useState(false);
  const [on, setOn] = useState(0);
  const [done, setDone] = useState(false);
  const [run, setRun] = useState(0);

  useEffect(() => {
    const moving = matchMedia("(prefers-reduced-motion: no-preference)");
    const fit = () => setOne(moving.matches);
    fit();
    moving.addEventListener("change", fit);
    return () => moving.removeEventListener("change", fit);
  }, []);

  useEffect(() => {
    if (!one || !done || on === SCENES.length - 1) return;
    const next = setTimeout(() => { setDone(false); setOn(on + 1); }, PAUSE);
    return () => clearTimeout(next);
  }, [one, done, on]);

  const finished = useCallback(() => setDone(true), []);
  // Starting over is a fresh set of scenes.
  const again = () => { setOn(0); setDone(false); setRun(run + 1); };

  return (
    <section className="macstage" data-one={one} aria-labelledby="macstage-title">
      <h2 id="macstage-title" className="sr">What Unstuck does</h2>
      <Finished value={finished}>
        <div className="macpin" key={run}>
          {SCENES.map((Say, i) => <Say key={i} active={!one || i === on} />)}
        </div>
      </Finished>
      {one && <button type="button" className="pill light again" onClick={again}>Play again</button>}
    </section>
  );
}
