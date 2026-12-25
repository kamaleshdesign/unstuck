import type { Metadata, Viewport } from "next";
import "@fontsource-variable/onest/index.css";
import "@fontsource-variable/newsreader/opsz.css";
import "./globals.css";

export const metadata: Metadata = {
  title: "Unstuck: say it, watch it get done",
  description: "Say the task you keep avoiding. Unstuck writes the reply, plans the evening or compares the options while you watch.",
  icons: { icon: "/icon.png" },
};
export const viewport: Viewport = { width: "device-width", initialScale: 1, themeColor: "#fcfcfc" };

export default function Layout({ children }: { children: React.ReactNode }) {
  return <html lang="en"><body>{children}</body></html>;
}
