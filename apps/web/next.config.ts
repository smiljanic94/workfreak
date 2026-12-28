import type { NextConfig } from "next";

import { serverUrl } from "./app/components/serverUrl";
import { langs } from "./app/i18n/langs";
import { controller } from "./app/legal";

if (process.env.VERCEL_ENV === "production" && !controller) {
  throw new Error(
    "Politika privatnosti nema ime rukovaoca. Upiši ga u app/legal.ts."
  );
}

const dev = process.env.NODE_ENV === "development";

// Stranice su statične, pa Next.js svoje skripte upisuje u HTML bez jednokratne oznake. Zato „unsafe-inline“.
const csp = [
  "default-src 'self'",
  `script-src 'self' 'unsafe-inline'${dev ? " 'unsafe-eval'" : ""}`,
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data:",
  `connect-src 'self' ${serverUrl}`.trim(),
  "object-src 'none'",
  "base-uri 'self'",
  "form-action 'self'",
  "frame-ancestors 'none'",
].join("; ");

// Na strani /key korisnik lepi API ključ, pa pregledač odatle ne sme da pošalje ništa. U razvoju Next.js mora da se javlja sam sebi.
const keyCsp = [
  "default-src 'none'",
  `script-src 'self' 'unsafe-inline'${dev ? " 'unsafe-eval'" : ""}`,
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self'",
  "font-src 'self'",
  `connect-src ${dev ? "'self'" : "'none'"}`,
  "base-uri 'none'",
  "form-action 'none'",
  "frame-ancestors 'none'",
].join("; ");

const nextConfig: NextConfig = {
  reactStrictMode: true,
  poweredByHeader: false,
  headers: async () => [
    {
      source: "/:path*",
      headers: [
        { key: "Content-Security-Policy", value: csp },
        { key: "X-Frame-Options", value: "DENY" },
        { key: "X-Content-Type-Options", value: "nosniff" },
        { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
        {
          key: "Permissions-Policy",
          value: "camera=(), microphone=(), geolocation=()",
        },
      ],
    },
    // Posle opštih pravila, jer za isto zaglavlje važi poslednje.
    ...["/key", `/:lang(${langs.join("|")})/key`].map((source) => ({
      source,
      headers: [
        { key: "Content-Security-Policy", value: keyCsp },
        { key: "Referrer-Policy", value: "no-referrer" },
      ],
    })),
  ],
};

export default nextConfig;
