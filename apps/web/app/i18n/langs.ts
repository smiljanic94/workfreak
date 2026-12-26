/** Isti jezici i ista imena kao u aplikaciji (Language.swift). Srpski je na „/“, ostali na „/en“ i tako dalje. */
export const langs = ["sr", "en", "de", "es", "fr"] as const;

export type Lang = (typeof langs)[number];

export const isLang = (value: string): value is Lang =>
  (langs as readonly string[]).includes(value);

export const langPath = (lang: Lang) => (lang === "sr" ? "/" : `/${lang}`);

export const langInfo: Record<
  Lang,
  { name: string; tag: string; locale: string }
> = {
  sr: { name: "Srpski", tag: "sr-Latn", locale: "sr_RS" },
  en: { name: "English", tag: "en", locale: "en_GB" },
  de: { name: "Deutsch", tag: "de", locale: "de_DE" },
  es: { name: "Español", tag: "es", locale: "es_ES" },
  fr: { name: "Français", tag: "fr", locale: "fr_FR" },
};

/** Ubacuje vrednosti u tekst: fill("{1} od {2}", 2, 4) je „2 od 4“. */
export const fill = (text: string, ...values: (string | number)[]) =>
  text.replace(/\{(\d)\}/g, (_, n) => String(values[Number(n) - 1]));
