import type { NextConfig } from "next";

import { serverUrl } from "./app/components/serverUrl";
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
  ],
};

export default nextConfig;
