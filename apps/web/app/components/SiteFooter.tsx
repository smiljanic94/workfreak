import Image from "next/image";

import type { Dict } from "../i18n";
import { langPath, type Lang } from "../i18n/langs";
import { controller, supportEmail } from "../legal";

export function SiteFooter({ lang, t }: { lang: Lang; t: Dict }) {
  return (
    <footer className="under">
      <div className="wrap footer">
        <span className="brand">
          <Image
            src="/workfreak-mark.png"
            alt=""
            width={34}
            height={34}
            unoptimized
          />
          Workfreak
        </span>
        <p>{t.footer.note}</p>
        <p>
          {t.footer.contact}
          <a href={`mailto:${supportEmail}`}>{supportEmail}</a>
          <a href={langPath(lang, "privacy")}>{t.privacy.policy}</a>
          <a href={langPath(lang, "terms")}>{t.footer.terms}</a>
        </p>
        <p className="company">{controller}</p>
      </div>
    </footer>
  );
}
