import Image from "next/image";

import type { Dict } from "../i18n";
import { appStoreUrl } from "./links";

/** Preuzimanje sa App Store-a. QR kod vodi na /app, pa ostaje isti i ako se adresa u prodavnici promeni. */
export function Download({ t }: { t: Dict["download"] }) {
  return (
    <div className="download">
      <div>
        <a className="store-badge" href={appStoreUrl}>
          <Image
            src="/app-store-badge.svg"
            alt={t.badge}
            width={168}
            height={56}
            priority
            unoptimized
          />
        </a>
        <p className="note">{t.note}</p>
      </div>
      <figure className="qr">
        <Image
          src="/app-qr.svg"
          alt={t.qr}
          width={132}
          height={132}
          unoptimized
        />
        <figcaption>{t.scan}</figcaption>
      </figure>
    </div>
  );
}
