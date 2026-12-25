/** Adresa servera iz okruženja. Prazna je ako nije podešena, i tada stranica nema formular. */
export const serverUrl = (process.env.NEXT_PUBLIC_SERVER_URL ?? "").replace(
  /\/+$/,
  ""
);
