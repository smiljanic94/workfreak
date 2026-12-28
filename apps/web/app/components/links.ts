export const sourceUrl = "https://github.com/smiljanic94/workfreak";

/** Adresa aplikacije na App Store-u. Dok je prazna, stranica ne prikazuje preuzimanje, a /app otvara početnu. */
export const appStoreUrl = process.env.NEXT_PUBLIC_APP_STORE_URL ?? "";

/** Gde se pravi Anthropic API ključ. */
export const consoleKeysUrl = "https://platform.claude.com/keys/api-keys";

/** Gde se pravi OpenAI API ključ. */
export const openaiKeysUrl = "https://platform.openai.com/api-keys";
