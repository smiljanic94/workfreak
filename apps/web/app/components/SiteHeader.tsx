import Image from "next/image";

const links = [
  ["obrok", "Obroci"],
  ["trening", "Trening"],
  ["raspored", "Raspored"],
  ["asistent", "Asistent"],
  ["privatnost", "Privatnost"],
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
      {signup ? (
        <a className="button small" href="#prijava">
          Zatraži poziv
        </a>
      ) : (
        <span className="status">U testiranju</span>
      )}
    </header>
  );
}
