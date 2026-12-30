import type { MetadataRoute } from "next";

import { langInfo, langPath, langs, pages } from "./i18n/langs";
import { siteUrl } from "./meta";

/** Sve strane na svim jezicima, svaka sa vezama ka istoj strani na ostalim jezicima. */
export default function sitemap(): MetadataRoute.Sitemap {
  return pages.flatMap((page) => {
    const languages = Object.fromEntries(
      langs.map((l) => [langInfo[l].tag, siteUrl + langPath(l, page)])
    );
    return langs.map((lang) => ({
      url: siteUrl + langPath(lang, page),
      alternates: { languages },
    }));
  });
}
