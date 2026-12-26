import Image from "next/image";

import { appStoreUrl } from "./links";

/** Preuzimanje sa App Store-a. QR kod vodi na /app, pa ostaje isti i ako se adresa u prodavnici promeni. */
export function Download() {
  return (
    <div className="download">
      <div>
        <a className="store-badge" href={appStoreUrl}>
          <Image
            src="/app-store-badge.svg"
            alt="Preuzmi na App Store-u"
            width={168}
            height={56}
            priority
            unoptimized
          />
        </a>
        <p className="note">
          Aplikacija je besplatna. Za asistenta treba pozivni kod.
        </p>
      </div>
      <figure className="qr">
        <Image
          src="/app-qr.svg"
          alt="QR kod za preuzimanje aplikacije"
          width={132}
          height={132}
          unoptimized
        />
        <figcaption>Skeniraj telefonom</figcaption>
      </figure>
    </div>
  );
}
