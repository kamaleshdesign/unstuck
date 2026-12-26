export const REPO = "https://github.com/kamaleshdesign/unstuck";

/** The newest release on GitHub. The release must hold a file with exactly this name. */
export const DOWNLOAD = `${REPO}/releases/latest/download/Unstuck.dmg`;

export default function Header() {
  return (
    <header className="nav"><div>
      <a className="logo" href="/">Unstuck</a>
      <a className="pill dark" href={DOWNLOAD}>Download for Mac</a>
    </div></header>
  );
}
