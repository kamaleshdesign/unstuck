import BigWord from "@/components/BigWord";
import Hero from "@/components/Hero";

export default function Home() {
  return (
    <>
      <header className="nav"><div>
        <a className="logo" href="/">Unstuck</a>
      </div></header>
      <div className="sky" aria-hidden="true" />
      <main>
        <Hero />
      </main>
      <footer className="foot">
        <div className="footrow"><p>Runs on Saaras, Sarvam-105B and Bulbul. An independent entry in the Sarvam Year-End Hackathon, not an official Sarvam product.</p></div>
        <BigWord />
      </footer>
    </>
  );
}
