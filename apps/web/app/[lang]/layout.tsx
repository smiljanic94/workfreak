import type { Metadata, Viewport } from "next";
import { Plus_Jakarta_Sans } from "next/font/google";

import "../globals.css";
import { dicts } from "../i18n";
import { langInfo, langPath, langs, type Lang } from "../i18n/langs";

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
  const { title, description, imageAlt } = dicts[lang].meta;
  const images = [
    { url: `/og/${lang}.png`, width: 1200, height: 630, alt: imageAlt },
  ];
  return {
    metadataBase: new URL("https://www.workfreak.me"),
    title,
    description,
    alternates: {
      canonical: langPath(lang),
      languages: {
        ...Object.fromEntries(langs.map((l) => [langInfo[l].tag, langPath(l)])),
        "x-default": "/",
      },
    },
    openGraph: {
      title,
      description,
      url: langPath(lang),
      siteName: "Workfreak",
      locale: langInfo[lang].locale,
      type: "website",
      images,
    },
    twitter: { card: "summary_large_image", title, description, images },
    robots: {
      index: true,
      follow: true,
    },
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
