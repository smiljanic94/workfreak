/** Isti jezici i ista imena kao u aplikaciji (Language.swift). Srpski je na „/“, ostali na „/en“ i tako dalje. */
export const langs = ["sr", "en", "de", "es", "fr"] as const;

export type Lang = (typeof langs)[number];

export const isLang = (value: string): value is Lang =>
  (langs as readonly string[]).includes(value);

/** Strane sajta, bez jezika. Prazna je početna. */
export const pages = ["", "key", "privacy", "terms"] as const;

export type Page = (typeof pages)[number];

export const isPage = (value: string): value is Page =>
  (pages as readonly string[]).includes(value);

export const langPath = (lang: Lang, page: Page = "") =>
  "/" + [lang === "sr" ? "" : lang, page].filter(Boolean).join("/");

/** Kolačić sa jezikom koji je posetilac sam izabrao. Ima prednost nad jezikom pregledača. */
export const langCookie = "lang";
export const langCookieOptions = {
  path: "/",
  maxAge: 365 * 24 * 60 * 60,
  sameSite: "lax",
} as const;

/** Ko ima ove jezike u pregledaču, čita i srpski. */
const readsSerbian = ["hr", "bs", "cnr", "sh"];

/**
 * Prvi podržan jezik iz zaglavlja Accept-Language, po redosledu posetioca. Ako nijedan nije podržan, engleski.
 * Bez zaglavlja je srpski, jer ga pretraživači ne šalju, a „/“ treba da im ostane srpska strana.
 */
export function detectLang(header: string | null): Lang {
  const wanted = (header ?? "")
    .split(",")
    .map((part) => {
      const [tag, q] = part
        .trim()
        .toLowerCase()
        .split(/\s*;\s*q=/);
      return { code: tag.split("-")[0], weight: q ? Number(q) : 1 };
    })
    .filter(({ code, weight }) => code && code !== "*" && weight > 0)
    .sort((a, b) => b.weight - a.weight);
  if (wanted.length === 0) return "sr";
  for (const { code } of wanted) {
    if (isLang(code)) return code;
    if (readsSerbian.includes(code)) return "sr";
  }
  return "en";
}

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
