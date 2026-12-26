export const REPO = "https://github.com/kamaleshdesign/unstuck";

export default function Header() {
  return (
    <header className="nav"><div>
      <a className="logo" href="/">Unstuck</a>
      <a className="pill dark" href={REPO}>See it on GitHub</a>
    </div></header>
  );
}
