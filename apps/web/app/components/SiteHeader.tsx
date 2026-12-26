import Image from "next/image";

import type { Dict } from "../i18n";
import type { Lang } from "../i18n/langs";
import { LanguagePicker } from "./LanguagePicker";
import { appStoreUrl } from "./links";

const links = [
  ["obrok", "meals"],
  ["trening", "training"],
  ["raspored", "schedule"],
  ["asistent", "assistant"],
  ["privatnost", "privacy"],
  ["kod", "code"],
] as const;

export function SiteHeader({
  lang,
  t,
  signup,
}: {
  lang: Lang;
  t: Dict["header"];
  signup: boolean;
}) {
  return (
    <header className="site-header">
      <a className="brand" href="#danas">
        <Image
          src="/workfreak-mark.png"
          alt=""
          width={34}
          height={34}
          priority
          unoptimized
        />
        <span>Workfreak</span>
      </a>
      <nav aria-label={t.sections}>
        {links.map(([id, key]) => (
          <a key={id} href={`#${id}`}>
            {t[key]}
          </a>
        ))}
      </nav>
      <div className="header-end">
        <LanguagePicker lang={lang} label={t.language} />
        {appStoreUrl || signup ? (
          <a className="button small" href={appStoreUrl || "#preuzmi"}>
            <span className="wide">{t.download}</span>
            <span className="narrow">{t.downloadShort}</span>
          </a>
        ) : (
          <span className="status">{t.soon}</span>
        )}
      </div>
    </header>
  );
}
