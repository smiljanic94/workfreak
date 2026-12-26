import { NextResponse, type NextRequest } from "next/server";

import { appStoreUrl } from "./app/components/links";
import { isLang } from "./app/i18n/langs";

const PREFERRED_HOSTNAME = "www.workfreak.me";

// Stari linkovi prve web aplikacije otvaraju početnu stranicu.
export function middleware(request: NextRequest) {
  const hostname = request.nextUrl.hostname;
  const isLocalhost =
    hostname === "localhost" ||
    hostname === "127.0.0.1" ||
    hostname.startsWith("192.168.") ||
    hostname.startsWith("10.");

  if (!isLocalhost && request.nextUrl.protocol === "http:") {
    const url = request.nextUrl.clone();
    url.protocol = "https:";
    return NextResponse.redirect(url, 301);
  }

  if (!isLocalhost && hostname === PREFERRED_HOSTNAME.replace("www.", "")) {
    const url = request.nextUrl.clone();
    url.hostname = PREFERRED_HOSTNAME;
    return NextResponse.redirect(url, 301);
  }

  // Adresa iz QR koda. Privremeno preusmerenje, da pregledač ne zapamti staru adresu.
  if (request.nextUrl.pathname === "/app" && appStoreUrl) {
    return NextResponse.redirect(appStoreUrl, 302);
  }

  // Srpski je na „/“, a ostali jezici na „/en“, „/de“, „/es“ i „/fr“. Sve ostalo otvara početnu na tom jeziku.
  const [, first, ...rest] = request.nextUrl.pathname.split("/");
  if (first === "sr") {
    const url = request.nextUrl.clone();
    url.pathname = "/";
    return NextResponse.redirect(url, 308);
  }
  const lang = isLang(first) ? first : "sr";
  if (lang === "sr" || rest.length > 0) {
    const url = request.nextUrl.clone();
    url.pathname = `/${lang}`;
    url.search = "";
    return NextResponse.rewrite(url);
  }

  return NextResponse.next();
}

export const config = {
  matcher: [
    // Skip Next.js internals, static files in /public and robots.txt
    "/((?!_next/|robots.txt|sw.js|sw-push.js|manifest.json|.*\.(?:svg|png|jpg|jpeg|gif|webp|ico|mp4|webm|txt)$).*)",
  ],
};
