"use client";
import Scene from "./Scene";
import { useScene } from "./useScene";

const WORDS = "Design an Instagram poster for our Pongal event, orange and blue.".split(" ");
const TIMES = [2600, 3400, 5000];
const STEPS = ["Plan the poster", "Draw it in Figma"];
const LINES = ["Designing", "Drawing in Figma", "Your poster is ready."];
const LAYERS = ["Background", "Corner circles", "Title", "Card", "Footer"];

export default function Poster({ active }: { active: boolean }) {
  const scene = useScene(WORDS, TIMES, active);
  const { at } = scene;
  return (
    <Scene scene={scene} active={active} steps={STEPS} done={at >= 4 ? 2 : at >= 3 ? 1 : 0} lines={LINES} spoken={[4]}
      summary="A Pongal poster in orange and blue is built layer by layer, with every layer editable.">
      <div className="design" data-draw={at >= 3} data-picked={at >= 4}>
        <div className="edbar"><span>Pongal poster</span></div>
        <div className="designbody">
          <ul className="layers">{LAYERS.map((name, i) => <li key={name} style={{ "--i": i } as React.CSSProperties}>{name}</li>)}</ul>
          <div className="board">
            <div className="poster">
              <i className="layer bg" style={{ "--i": 0 } as React.CSSProperties} />
              <span className="layer circles" style={{ "--i": 1 } as React.CSSProperties}><i /><i /></span>
              <b className="layer title" style={{ "--i": 2 } as React.CSSProperties}>Celebrate Pongal</b>
              <span className="layer card" style={{ "--i": 3 } as React.CSSProperties}>Harvest festival</span>
              <span className="layer join" style={{ "--i": 4 } as React.CSSProperties}>Join us</span>
            </div>
            <span className="handles"><i /><i /><i /><i /></span>
          </div>
        </div>
      </div>
    </Scene>
  );
}
