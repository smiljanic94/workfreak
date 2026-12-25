import type { Metadata, Viewport } from "next";
import { Plus_Jakarta_Sans } from "next/font/google";

import "./globals.css";

// latin-ext nosi č, ć, đ, š i ž.
const jakarta = Plus_Jakarta_Sans({
  subsets: ["latin", "latin-ext"],
  variable: "--font-jakarta",
  display: "swap",
});

const title = "Workfreak | Radi na sebi.";
const description =
  "Obroci, trening, san i raspored u jednoj iPhone aplikaciji, sa asistentom koji svaki predlog računa iz tvojih brojeva.";

export const metadata: Metadata = {
  metadataBase: new URL("https://www.workfreak.me"),
  title,
  description,
  alternates: { canonical: "/" },
  openGraph: {
    title,
    description,
    url: "/",
    siteName: "Workfreak",
    locale: "sr_RS",
    type: "website",
  },
  twitter: { card: "summary_large_image", title, description },
  robots: {
    index: true,
    follow: true,
  },
};

export const viewport: Viewport = {
  width: "device-width",
  initialScale: 1,
  themeColor: "#f7d8bf",
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="sr-Latn" className={jakarta.variable}>
      <body>{children}</body>
    </html>
  );
}
