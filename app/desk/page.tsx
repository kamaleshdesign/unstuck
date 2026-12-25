import type { Metadata } from "next";
import Desk from "@/components/Desk";

export const metadata: Metadata = { title: "Desk", robots: { index: false } };
export default function Page() { return <Desk />; }
