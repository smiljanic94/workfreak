import type { Metadata, Viewport } from "next";
import { Plus_Jakarta_Sans } from "next/font/google";

import "../globals.css";
import { dicts } from "../i18n";
import { langInfo, langs, type Lang } from "../i18n/langs";
import { pageMeta } from "../meta";

// latin-ext nosi č, ć, đ, š i ž.
const jakarta = Plus_Jakarta_Sans({
  subsets: ["latin", "latin-ext"],
  variable: "--font-jakarta",
  display: "swap",
});

type Props = { params: Promise<{ lang: string }> };

export const dynamicParams = false;

export const generateStaticParams = () => langs.map((lang) => ({ lang }));

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const lang = (await params).lang as Lang;
  return {
    metadataBase: new URL("https://www.workfreak.me"),
    ...pageMeta(lang, "", dicts[lang].meta),
    robots: { index: true, follow: true },
  };
}

export const viewport: Viewport = {
  width: "device-width",
  initialScale: 1,
  themeColor: "#f7d8bf",
};

export default async function RootLayout({
  children,
  params,
}: Props & { children: React.ReactNode }) {
  const lang = (await params).lang as Lang;
  return (
    <html lang={langInfo[lang].tag} className={jakarta.variable}>
      <body>{children}</body>
    </html>
  );
}
