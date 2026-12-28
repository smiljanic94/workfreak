import Image from "next/image";

import type { Dict } from "../i18n";
import { langPath, type Lang, type Page } from "../i18n/langs";
import { LanguagePicker } from "./LanguagePicker";
import { appStoreUrl } from "./links";

const links = [
  ["obrok", "meals"],
  ["trening", "training"],
  ["sat", "watch"],
  ["vidzeti", "widgets"],
  ["asistent", "assistant"],
  ["privatnost", "privacy"],
  ["kod", "code"],
] as const;

export function SiteHeader({
  lang,
  page = "",
  t,
  signup,
}: {
  lang: Lang;
  page?: Page;
  t: Dict["header"];
  signup: boolean;
}) {
  // Delovi su na početnoj, pa linkovi sa drugih strana prvo vode tamo.
  const home = page ? langPath(lang) : "";
  return (
    <header className="site-header">
      <a className="brand" href={`${home}#danas`}>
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
          <a key={id} href={`${home}#${id}`}>
            {t[key]}
          </a>
        ))}
      </nav>
      <div className="header-end">
        <LanguagePicker lang={lang} page={page} label={t.language} />
        {appStoreUrl || signup ? (
          <a className="button small" href={appStoreUrl || `${home}#preuzmi`}>
            <span className="wide">{appStoreUrl ? t.download : t.access}</span>
            <span className="narrow">
              {appStoreUrl ? t.downloadShort : t.accessShort}
            </span>
          </a>
        ) : (
          <span className="status">{t.soon}</span>
        )}
      </div>
    </header>
  );
}
