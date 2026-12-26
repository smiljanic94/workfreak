import Image from "next/image";

import { appStoreUrl } from "./links";

const links = [
  ["obrok", "Obroci"],
  ["trening", "Trening"],
  ["raspored", "Raspored"],
  ["asistent", "Asistent"],
  ["privatnost", "Privatnost"],
  ["kod", "Kod"],
];

export function SiteHeader({ signup }: { signup: boolean }) {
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
        Workfreak
      </a>
      <nav aria-label="Odeljci">
        {links.map(([id, label]) => (
          <a key={id} href={`#${id}`}>
            {label}
          </a>
        ))}
      </nav>
      {appStoreUrl ? (
        <a className="button small" href={appStoreUrl}>
          Preuzmi aplikaciju
        </a>
      ) : signup ? (
        <a className="button small" href="#preuzmi">
          Preuzmi aplikaciju
        </a>
      ) : (
        <span className="status">Uskoro na App Store-u</span>
      )}
    </header>
  );
}
