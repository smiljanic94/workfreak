import type { Lang } from "../i18n/langs";

// Znak za hiljade i za decimale. Španski četvorocifrene brojeve piše bez razmaka, a veći se na sajtu ne pojavljuju.
// Ručno, a ne kroz Intl, da zapis bude isti na serveru i u svakom pregledaču.
const marks: Record<Lang, [string, string]> = {
  sr: [".", ","],
  en: [",", "."],
  de: [".", ","],
  es: ["", ","],
  fr: ["\u202f", ","],
};

/** Zapis brojeva na izabranom jeziku: 1.030 i 84,6 na srpskom. */
export function numbers(lang: Lang) {
  const [group, point] = marks[lang];
  return {
    fmt: (n: number) =>
      String(Math.round(n)).replace(/\B(?=(\d{3})+(?!\d))/g, group),
    dec: (n: number) => n.toFixed(1).replace(".", point),
    /** Bez suvišnih nula: 1, 1,5 ili 0,25. */
    short: (n: number) => String(n).replace(".", point),
  };
}
