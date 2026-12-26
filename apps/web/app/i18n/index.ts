import { de } from "./de";
import { en } from "./en";
import { es } from "./es";
import { fr } from "./fr";
import type { Lang } from "./langs";
import { sr, type Dict } from "./sr";

export type { Dict };

/** Svi prevodi. Uvozi ih samo stranica na serveru, da pregledač dobije tekst samo na svom jeziku. */
export const dicts: Record<Lang, Dict> = { sr, en, de, es, fr };
