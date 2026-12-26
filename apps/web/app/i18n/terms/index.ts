import type { Lang } from "../langs";
import { de } from "./de";
import { en } from "./en";
import { es } from "./es";
import { fr } from "./fr";
import { sr, type Terms } from "./sr";

export const terms: Record<Lang, Terms> = { sr, en, de, es, fr };
