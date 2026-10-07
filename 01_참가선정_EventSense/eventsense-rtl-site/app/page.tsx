import type { Metadata } from "next";
import { redirect } from "next/navigation";

export const metadata: Metadata = {
  title: "EventSense-IP RTL System",
  description: "EventSense-IP RTL hierarchy and physical measurement paths.",
};

export default function Home() {
  redirect("/eventsense-rtl-system.html");
}
