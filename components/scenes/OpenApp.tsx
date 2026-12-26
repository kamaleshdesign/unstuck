"use client";
import Scene from "./Scene";
import { useScene } from "./useScene";

const WORDS = "Hey Unstuck, open Notes and make a new note.".split(" ");
const TIMES = [2100, 3100, 4200];
const STEPS = ["Open Notes", "Make a new note"];
const LINES = ["Opening Notes", "Making a new file in Notes", "Your new note is ready."];

export default function OpenApp({ active }: { active: boolean }) {
  const scene = useScene(WORDS, TIMES, active);
  const { at } = scene;
  return (
    <Scene scene={scene} active={active} steps={STEPS} done={at >= 4 ? 2 : at >= 3 ? 1 : 0} lines={LINES} spoken={[4]}
      summary="Notes opens with a new, empty note.">
      <div className="notes" data-open={at >= 2} data-new={at >= 3}>
        <div className="edbar"><span>Notes</span></div>
        <div className="notesbody">
          <ul><li className="fresh"><b /><i /></li><li><b /><i /></li><li><b /><i /></li></ul>
          <div className="page"><span className="cursor" /></div>
        </div>
      </div>
    </Scene>
  );
}
