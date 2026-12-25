"use client";
import { useRouter } from "next/navigation";
import { useEffect, useRef } from "react";
import { START_KEY, type Sample } from "@/lib/samples";
import { Ornament } from "./Art";
import SayBox from "./SayBox";
import Thread from "./Thread";

const KNOT = [{ id: "hero", done: false }];

export function useStart() {
  const router = useRouter();
  return (task: string, desk?: Sample["desk"]) => {
    sessionStorage.setItem(START_KEY, JSON.stringify({ task, desk }));
    router.push("/app");
  };
}

export default function Hero() {
  const start = useStart();
  const level = useRef(0), pull = useRef(0);
  useEffect(() => {
    // Scrolling pulls the big knot straight.
    const move = () => { pull.current = Math.min(1, Math.max(0, (scrollY - 40) / 420)); };
    move();
    addEventListener("scroll", move, { passive: true });
    return () => removeEventListener("scroll", move);
  }, []);
  return (
    <section className="hero">
      <Ornament />
      <p className="tag">For everything left for later</p>
      <h1>Say the task you keep avoiding</h1>
      <p className="lead">Unstuck writes the reply, plans the evening or compares the options while you watch.</p>
      <SayBox level={level} onSay={(t) => start(t)} label="Your task" placeholder="Reply to my client about the poster" button="Start" />
      <Thread className="herothread" loops={KNOT} level={level} pull={pull} />
    </section>
  );
}
