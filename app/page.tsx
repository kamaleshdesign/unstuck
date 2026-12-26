import BigWord from "@/components/BigWord";
import Header from "@/components/Header";
import Hero from "@/components/Hero";
import MacStage from "@/components/MacStage";

export default function Home() {
  return (
    <>
      <Header />
      <div className="sky" aria-hidden="true" />
      <main>
        <Hero />
        <MacStage />
      </main>
      <footer className="foot">
        <div className="footrow"><p>Runs on Saaras, Sarvam-105B and Bulbul. An independent entry in the Sarvam Year-End Hackathon, not an official Sarvam product.</p></div>
        <BigWord />
      </footer>
    </>
  );
}
