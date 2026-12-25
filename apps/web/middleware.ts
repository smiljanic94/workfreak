import { NextResponse, type NextRequest } from "next/server";

const PREFERRED_HOSTNAME = "www.workfreak.me";

// Workfreak is archived: every page path shows the placeholder at "/".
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

  if (request.nextUrl.pathname !== "/") {
    const url = request.nextUrl.clone();
    url.pathname = "/";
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
