import type { Metadata, Viewport } from "next";
import "@fontsource-variable/onest/index.css";
import "@fontsource-variable/newsreader/opsz.css";
import "./globals.css";

export const metadata: Metadata = {
  title: "Unstuck: say the task, your Mac starts it",
  description: "Unstuck is a voice agent for your Mac. Say Hey Unstuck, and it opens your apps and edits your video.",
  icons: { icon: "/icon.png" },
};
export const viewport: Viewport = { width: "device-width", initialScale: 1, themeColor: "#fcfcfc" };

export default function Layout({ children }: { children: React.ReactNode }) {
  return <html lang="en"><body>{children}</body></html>;
}
