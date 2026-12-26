import BigWord from "@/components/BigWord";
import Get from "@/components/Get";
import Header, { REPO } from "@/components/Header";
import Hero from "@/components/Hero";
import MacStage from "@/components/MacStage";
import Models from "@/components/Models";
import YesCard from "@/components/YesCard";

export default function Home() {
  return (
    <>
      <Header />
      <div className="sky" aria-hidden="true" />
      <main>
        <Hero />
        <MacStage />
        <YesCard />
        <Models />
        <Get />
      </main>
      <footer className="foot">
        <div className="footrow"><a href={REPO}>GitHub</a><p>An independent entry in the Sarvam Year-End Hackathon, not an official Sarvam product.</p></div>
        <BigWord />
      </footer>
    </>
  );
}
