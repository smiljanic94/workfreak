import type { Lang } from "../langs";
import { de } from "./de";
import { en } from "./en";
import { es } from "./es";
import { fr } from "./fr";
import { sr, type Policy } from "./sr";

export const policies: Record<Lang, Policy> = { sr, en, de, es, fr };
