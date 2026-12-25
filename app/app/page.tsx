import type { Metadata } from "next";
import Workspace from "@/components/Workspace";

export const metadata: Metadata = { title: "Unstuck desk" };
export default function Page() { return <Workspace />; }
