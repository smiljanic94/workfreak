"use client";

import { useEffect, useRef } from "react";

import {
  langCookie,
  langCookieOptions,
  langInfo,
  langPath,
  langs,
  type Lang,
  type Page,
} from "../i18n/langs";
import { Icon } from "./Icon";

/** Pamti izbor, da početna sledeći put otvori taj jezik, a ne jezik pregledača. */
function remember(lang: Lang) {
  const { path, maxAge, sameSite } = langCookieOptions;
  document.cookie = `${langCookie}=${lang}; path=${path}; max-age=${maxAge}; samesite=${sameSite}`;
}

/** Birač jezika. Jezici su obični linkovi, pa rade i dok se skripta ne učita. */
export function LanguagePicker({
  lang,
  page,
  label,
}: {
  lang: Lang;
  page: Page;
  label: string;
}) {
  const ref = useRef<HTMLDetailsElement>(null);

  // Spisak se zatvara na dodir sa strane i na Escape, kao svaki meni.
  useEffect(() => {
    const box = ref.current;
    if (!box) return;
    const outside = (event: Event) => {
      if (!box.contains(event.target as Node)) box.open = false;
    };
    const escape = (event: KeyboardEvent) => {
      if (event.key !== "Escape" || !box.open) return;
      box.open = false;
      box.querySelector("summary")?.focus();
    };
    document.addEventListener("pointerdown", outside);
    document.addEventListener("focusin", outside);
    document.addEventListener("keydown", escape);
    return () => {
      document.removeEventListener("pointerdown", outside);
      document.removeEventListener("focusin", outside);
      document.removeEventListener("keydown", escape);
    };
  }, []);

  return (
    <details className="lang-picker" ref={ref}>
      <summary aria-label={`${label}: ${langInfo[lang].name}`}>
        <Icon name="globe" size={20} />
        {lang.toUpperCase()}
      </summary>
      <ul>
        {langs.map((l) => (
          <li key={l}>
            {/* Svaki jezik je zaseban dokument sa svojim lang atributom, zato običan link. */}
            <a
              // „/sr“ zapamti srpski i vodi na stranu bez jezika, i kad skripta još nije učitana.
              href={
                l === "sr" ? (page ? `/sr/${page}` : "/sr") : langPath(l, page)
              }
              onClick={() => remember(l)}
              hrefLang={langInfo[l].tag}
              lang={langInfo[l].tag}
              aria-current={l === lang ? "page" : undefined}
            >
              {langInfo[l].name}
              {l === lang && <Icon name="check" size={18} stroke={2.4} />}
            </a>
          </li>
        ))}
      </ul>
    </details>
  );
}
