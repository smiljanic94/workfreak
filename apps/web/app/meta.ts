import type { Metadata } from "next";

import { dicts } from "./i18n";
import { langInfo, langPath, langs, type Lang, type Page } from "./i18n/langs";

export const siteUrl = "https://www.workfreak.me";

/** Naslov, opis, slika za deljenje i veze ka istoj strani na ostalim jezicima. */
export function pageMeta(
  lang: Lang,
  page: Page,
  { title, description }: { title: string; description: string }
): Metadata {
  const images = [
    {
      url: `/og/${lang}.png`,
      width: 1200,
      height: 630,
      alt: dicts[lang].meta.imageAlt,
    },
  ];
  return {
    title,
    description,
    alternates: {
      canonical: langPath(lang, page),
      languages: {
        ...Object.fromEntries(
          langs.map((l) => [langInfo[l].tag, langPath(l, page)])
        ),
        "x-default": langPath("sr", page),
      },
    },
    openGraph: {
      title,
      description,
      url: langPath(lang, page),
      siteName: "Workfreak",
      locale: langInfo[lang].locale,
      type: "website",
      images,
    },
    twitter: { card: "summary_large_image", title, description, images },
  };
}
