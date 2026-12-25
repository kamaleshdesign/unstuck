"use client";
import { useEffect, useRef, useState } from "react";

const calm = () => matchMedia("(prefers-reduced-motion: reduce)").matches;

/** The footer name. Letters rise into place, and one gradient keeps flowing across the whole word. */
export default function BigWord() {
  const box = useRef<HTMLDivElement>(null);
  const [hidden, setHidden] = useState(false); // Without JavaScript or with reduced motion the word is simply there.
  const [seen, setSeen] = useState(false); // The gradient only runs while it can be seen.
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined);

  useEffect(() => {
    const el = box.current!, word = el.firstElementChild as HTMLElement;
    // Every letter paints its own slice of one shared gradient, so it needs to know where it sits.
    const measure = () => {
      word.style.setProperty("--w", `${word.offsetWidth}px`);
      for (const s of word.children as HTMLCollectionOf<HTMLElement>) s.style.setProperty("--l", `${s.offsetLeft - word.offsetLeft}px`);
    };
    const size = new ResizeObserver(measure);
    size.observe(word);
    document.fonts.ready.then(measure);

    const view = new IntersectionObserver(([e]) => {
      setSeen(e.isIntersecting);
      if (calm()) return;
      if (e.intersectionRatio >= 0.5) setHidden(false);
      else if (!e.isIntersecting) setHidden(true); // Out of sight, so get ready for the next visit.
    }, { threshold: [0, 0.5] });
    view.observe(el);
    return () => { size.disconnect(); view.disconnect(); clearTimeout(timer.current); };
  }, []);

  function again() {
    if (calm()) return;
    clearTimeout(timer.current);
    setHidden(true);
    timer.current = setTimeout(() => setHidden(false), 650);
  }

  return (
    <div className="bigword" ref={box} data-hidden={hidden} data-seen={seen} aria-hidden="true" onClick={again}>
      <div className="letters7">
        {[..."unstuck"].map((c, i) => <span key={i} style={{ "--i": i } as React.CSSProperties}>{c}</span>)}
      </div>
    </div>
  );
}
