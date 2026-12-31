import { dicts } from "../i18n";
import { langInfo, langPath, langs, type Lang } from "../i18n/langs";
import { siteUrl } from "../meta";
import { appStoreUrl, sourceUrl } from "./links";

/** Podaci o aplikaciji za pretraživače i AI alate, po rečniku schema.org. Na stranici se ne vide. */
export function AppData({ lang }: { lang: Lang }) {
  const data = {
    "@context": "https://schema.org",
    "@type": "MobileApplication",
    name: "Workfreak",
    description: dicts[lang].meta.description,
    url: siteUrl + langPath(lang),
    image: `${siteUrl}/og/${lang}.png`,
    applicationCategory: "HealthApplication",
    operatingSystem: "iOS 17, watchOS 10",
    inLanguage: langs.map((l) => langInfo[l].tag),
    isAccessibleForFree: true,
    offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
    license: `${sourceUrl}/blob/main/LICENSE`,
    sameAs: [sourceUrl],
    publisher: { "@type": "Organization", name: "WORKFREAK LLC", url: siteUrl },
    ...(appStoreUrl && { downloadUrl: appStoreUrl }),
  };
  return (
    <script
      type="application/ld+json"
      // „<“ u tekstu ne sme da zatvori oznaku.
      dangerouslySetInnerHTML={{
        __html: JSON.stringify(data).replace(/</g, "\\u003c"),
      }}
    />
  );
}
