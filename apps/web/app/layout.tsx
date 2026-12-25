import type { Metadata } from "next";
import { Inconsolata, Barriecito } from "next/font/google";

import "./globals.css";

const inconsolata = Inconsolata({
  subsets: ["latin"],
  variable: "--font-inconsolata",
  display: "swap",
});

const barriecito = Barriecito({
  subsets: ["latin"],
  weight: "400",
  variable: "--font-barriecito",
  display: "swap",
});

export const metadata: Metadata = {
  metadataBase: new URL("https://www.workfreak.me"),
  title: "Workfreak | Coming back soon",
  description: "Workfreak is being rebuilt. Something new is on the way.",
  robots: {
    index: true,
    follow: true,
  },
};

export const viewport = {
  width: "device-width",
  initialScale: 1,
  themeColor: "#071952",
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="en" className={`${inconsolata.variable} ${barriecito.variable}`}>
      <body>{children}</body>
    </html>
  );
}
