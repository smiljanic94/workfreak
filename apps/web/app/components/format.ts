/** Srpski zapis broja: 1.030. Radi isto na serveru i u pregledaču. */
export const fmt = (n: number) =>
  String(Math.round(n)).replace(/\B(?=(\d{3})+(?!\d))/g, ".");

/** Decimalni zarez: 84,6. */
export const dec = (n: number, digits = 1) =>
  n.toFixed(digits).replace(".", ",");
