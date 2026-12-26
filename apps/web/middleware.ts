import { NextResponse, type NextRequest } from "next/server";

import { appStoreUrl } from "./app/components/links";
import {
  detectLang,
  isLang,
  langCookie,
  langCookieOptions,
  langPath,
} from "./app/i18n/langs";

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

  const { pathname } = request.nextUrl;
  const [, first, ...rest] = pathname.split("/");

  // Srpski iz birača: „/“ bi inače vratio posetioca na jezik pregledača, pa se izbor prvo zapamti.
  if (first === "sr") {
    const url = request.nextUrl.clone();
    url.pathname = "/";
    const response = NextResponse.redirect(url, 307);
    response.headers.set("cache-control", "no-store");
    response.cookies.set(langCookie, "sr", langCookieOptions);
    return response;
  }

  // Srpski je na „/“, a ostali jezici na „/en“, „/de“, „/es“ i „/fr“. Adresa sa jezikom se poštuje kakva jeste.
  if (isLang(first) && rest.length === 0) return NextResponse.next();

  const chosen = request.cookies.get(langCookie)?.value ?? "";
  const lang = isLang(first)
    ? first
    : isLang(chosen)
      ? chosen
      : detectLang(request.headers.get("accept-language"));

  // Početna vodi na adresu jezika. Privremeno je i ne kešira se, jer zavisi od posetioca.
  if (pathname === "/" && lang !== "sr") {
    const url = request.nextUrl.clone();
    url.pathname = langPath(lang);
    const response = NextResponse.redirect(url, 307);
    response.headers.set("cache-control", "no-store");
    response.headers.set("vary", "Accept-Language, Cookie");
    return response;
  }

  const url = request.nextUrl.clone();
  url.pathname = `/${lang}`;
  url.search = "";
  return NextResponse.rewrite(url);
}

export const config = {
  matcher: [
    // Skip Next.js internals, static files in /public and robots.txt
    "/((?!_next/|robots.txt|sw.js|sw-push.js|manifest.json|.*\.(?:svg|png|jpg|jpeg|gif|webp|ico|mp4|webm|txt)$).*)",
  ],
};
